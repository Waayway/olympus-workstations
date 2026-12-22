#!/usr/bin/env python3
"""OpenAI-compatible audio endpoints over the bench speech stack.

Gives Hermes's Discord voice (and anything else that speaks OpenAI audio)
local ears and mouth on this machine:

- ``POST /v1/audio/speech``         -> Qwen3-TTS, whole clip (no streaming
  gaps; ``ROCM`` wheel puts it on the GPU)
- ``POST /v1/audio/transcriptions`` -> Parakeet TDT (nano-parakeet)
- ``GET  /health``

Run behind a firewall that only allows the tailnet; bind with
``--host 0.0.0.0 --port 8790`` (see speech-api.sh). Environment:

- ``TTS_MODEL``   default ``Qwen/Qwen3-TTS-12Hz-1.7B-CustomVoice``
- ``TTS_SPEAKER`` custom-voice speaker, default ``serena``
- ``TTS_LANG``    default ``en``
"""

from __future__ import annotations

import io
import os
import shutil
import subprocess
import traceback
from typing import Any

import numpy as np
import soundfile as sf
from fastapi import FastAPI, File, UploadFile
from fastapi.responses import JSONResponse, Response

_ENV = os.environ


def _env(name: str, default: str) -> str:
    return _ENV.get(name, default).strip() or default


TTS_MODEL = _env("TTS_MODEL", "Qwen/Qwen3-TTS-12Hz-1.7B-CustomVoice")
TTS_SPEAKER = _env("TTS_SPEAKER", "Aiden")  # preset of the CustomVoice model
TTS_LANG = _env("TTS_LANG", "auto")  # the qwentts runtime knows "auto", not "en"

app = FastAPI(title="bench speech api")

_tts: Any = None
_stt: Any = None


def tts():
    global _tts
    if _tts is None:
        from faster_qwen3_tts.model import FasterQwen3TTS

        _tts = FasterQwen3TTS.from_pretrained(TTS_MODEL, backend="ggml")
    return _tts


def stt():
    global _stt
    if _stt is None:
        from nano_parakeet import from_pretrained

        # The bench venv carries the CPU torch wheel; nano-parakeet defaults to
        # cuda and asserts otherwise. STT_DEVICE=auto keeps CUDA if ever wanted.
        device = _env("STT_DEVICE", "cpu")
        _stt = from_pretrained(device=device)
    return _stt


def _pcm_to_wav(pcm: bytes, rate: int) -> bytes:
    buf = io.BytesIO()
    sf.write(buf, np.frombuffer(pcm, dtype=np.int16), rate, format="WAV")
    return buf.getvalue()


_CONTAINERS = {
    "mp3": (["-f", "mp3"], "audio/mpeg"),
    "opus": (["-f", "ogg", "-c:a", "libopus", "-b:a", "64k"], "audio/ogg"),
    "ogg": (["-f", "ogg", "-c:a", "libopus", "-b:a", "64k"], "audio/ogg"),
}


def _encode(pcm: bytes, rate: int, fmt: str) -> tuple[bytes, str]:
    """Encode mono PCM16 into the format the caller asked for.

    Players decode by container, so raw PCM answered to an mp3/opus request
    plays as silence. mp3 and opus go through ffmpeg; wav (and anything
    unknown, or ffmpeg missing or failing) answers a real WAV file instead.
    """
    fmt = (fmt or "wav").strip().lower()
    spec = _CONTAINERS.get(fmt)
    ffmpeg = shutil.which("ffmpeg")
    if spec is None or ffmpeg is None:
        return _pcm_to_wav(pcm, rate), "audio/wav"
    args, media_type = spec
    proc = subprocess.run(
        [ffmpeg, "-hide_banner", "-loglevel", "error",
         "-f", "s16le", "-ar", str(rate), "-ac", "1", "-i", "pipe:0",
         *args, "pipe:1"],
        input=pcm, capture_output=True, check=False,
    )
    if proc.returncode != 0 or not proc.stdout:
        return _pcm_to_wav(pcm, rate), "audio/wav"
    return proc.stdout, media_type


def _resample(arr: np.ndarray, sr_in: int, sr_out: int) -> np.ndarray:
    if sr_in == sr_out:
        return arr
    n = int(round(len(arr) * sr_out / sr_in))
    return np.interp(np.linspace(0, len(arr) - 1, n), np.arange(len(arr)), arr)


@app.get("/health")
async def health():
    return {"ok": True, "tts": TTS_MODEL}


@app.post("/v1/audio/speech")
async def speech(payload: dict):
    try:
        return await _speech(payload)
    except Exception as exc:  # surface the real error: no ssh to the logs
        return JSONResponse(
            {"error": repr(exc), "traceback": traceback.format_exc()[-1500:]},
            status_code=500,
        )


async def _speech(payload: dict):
    text = str(payload.get("input", "")).strip()
    if not text:
        return JSONResponse({"error": "input must be a non-empty string"}, 400)
    model = tts()
    audio_list, sr = model.generate_custom_voice(
        text=text,
        speaker=TTS_SPEAKER,
        language=TTS_LANG,
        non_streaming_mode=True,
    )
    parts = [np.asarray(a, dtype=np.float32).ravel() for a in audio_list]
    arr = np.concatenate(parts) if parts else np.zeros(0, dtype=np.float32)
    if arr.size and np.max(np.abs(arr)) > 1.5:
        pcm = arr.astype(np.int16)  # already integer-scaled
    else:
        pcm = (np.clip(arr, -1.0, 1.0) * 32767.0).astype(np.int16)
    body, media_type = _encode(
        pcm.tobytes(), int(sr), str(payload.get("response_format", "wav"))
    )
    return Response(body, media_type=media_type)


@app.post("/v1/audio/transcriptions")
async def transcribe(file: UploadFile = File(...)):
    try:
        return await _transcribe(file)
    except Exception as exc:
        return JSONResponse(
            {"error": repr(exc), "traceback": traceback.format_exc()[-1500:]},
            status_code=500,
        )


async def _transcribe(file: UploadFile):
    data = await file.read()
    arr, sr = sf.read(io.BytesIO(data))
    arr = np.asarray(arr, dtype=np.float32)
    if arr.ndim > 1:
        arr = arr.mean(axis=1)
    arr = _resample(arr, sr, 16000)
    text = stt().transcribe(arr)
    return {"text": str(text)}
