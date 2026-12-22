#!/usr/bin/env python3
"""Probe an OpenAI-Realtime-GA server (huggingface/speech-to-speech) with the
traffic Hermes's Discord "grok-live" voice wire would send, and report what the
server accepts or rejects.

Run it from any box with nix (needs only the `websockets` package):

    voice-front/realtime-probe.sh ws://hephaestus.tail41ca60.ts.net:8765/v1/realtime

The wrapper runs `nix shell --impure --expr '<python312.withPackages websockets>'`.
The shorter `nix shell nixpkgs#python312 nixpkgs#python312Packages.websockets -c
python ...` does NOT work: it puts websockets on PATH, not on python's import path
(verified: ImportError), so only python312.withPackages gives python the module.

Steps (each on its own fresh connection, so one failure never aborts the rest):

  a  WebSocket handshake three ways: no subprotocol, 'realtime',
     'xai-client-secret.probe'. Reports which connect and which subprotocol the
     server selected.
  b  Grok-shaped session.update (top-level voice/instructions/turn_detection,
     audio.input.format 16 kHz, no session.type, ask/steer/cancel_hermes tools).
  c  GA-shaped session.update (session.type 'realtime', audio.input.format
     24 kHz, audio.input.turn_detection, audio.output.voice, instructions).
  d  conversation.item.create with item type force_message (xAI-only), in two
     shapes, next to a control message item the GA server documents.
  e  response.create with per-response instructions 'Say exactly: probe ok.'
     counting response.output_audio.delta events, capturing the
     response.output_audio_transcript.done text and the response.done status.
  f  One second of synthetic 16 kHz PCM16 silence via input_audio_buffer.append.
  g  A compact JSON report (last line of stdout) plus a human summary table.

Exit code: 0 when at least one handshake connected, 2 when none did.
Nothing secret is sent or printed: the subprotocol token is a fixed dummy and
URL credentials / query strings are redacted in the report.
"""

from __future__ import annotations

import argparse
import asyncio
import base64
import json
import sys
import time
from typing import Any
from urllib.parse import urlsplit, urlunsplit

try:
    import websockets
except ImportError:  # pragma: no cover - only hit on a box without the package
    sys.exit(
        "missing `websockets`; run via voice-front/realtime-probe.sh <url> "
        "(python312.withPackages (p: [ p.websockets ]))"
    )

# Offered subprotocols, in the order the handshake step tries them.
HANDSHAKES: list[tuple[str, list[str] | None]] = [
    ("none", None),
    ("realtime", ["realtime"]),
    ("xai-client-secret.probe", ["xai-client-secret.probe"]),
]

GROK_INSTRUCTIONS = "You are a voice assistant probe. Answer in one short sentence."

GROK_TOOLS = [
    {
        "type": "function",
        "name": "ask_hermes",
        "description": "Ask the Hermes agent to do something and report back.",
        "parameters": {
            "type": "object",
            "properties": {"request": {"type": "string"}},
            "required": ["request"],
        },
    },
    {
        "type": "function",
        "name": "steer_hermes",
        "description": "Send extra guidance to the running Hermes task.",
        "parameters": {
            "type": "object",
            "properties": {"guidance": {"type": "string"}},
            "required": ["guidance"],
        },
    },
    {
        "type": "function",
        "name": "cancel_hermes",
        "description": "Cancel the running Hermes task.",
        "parameters": {"type": "object", "properties": {}},
    },
]


def grok_session_update() -> dict[str, Any]:
    """The session.update shape the grok-live client sends (no session.type)."""
    return {
        "type": "session.update",
        "session": {
            "voice": "eve",
            "instructions": GROK_INSTRUCTIONS,
            "turn_detection": {"type": "server_vad", "silence_duration_ms": 700},
            "audio": {
                "input": {
                    "format": {"type": "audio/pcm", "rate": 16000},
                    "transcription": {"model": "grok-stt"},
                },
                "output": {"format": {"type": "audio/pcm", "rate": 24000}},
            },
            "tools": GROK_TOOLS,
        },
    }


def ga_session_update() -> dict[str, Any]:
    """The OpenAI Realtime GA shape."""
    return {
        "type": "session.update",
        "session": {
            "type": "realtime",
            "instructions": GROK_INSTRUCTIONS,
            "audio": {
                "input": {
                    "format": {"type": "audio/pcm", "rate": 24000},
                    "turn_detection": {"type": "server_vad", "silence_duration_ms": 700},
                },
                "output": {
                    "format": {"type": "audio/pcm", "rate": 24000},
                    "voice": "alloy",
                },
            },
        },
    }


def redact_url(url: str) -> str:
    """Drop credentials and query string from a URL before it goes in a report."""
    parts = urlsplit(url)
    host = parts.hostname or ""
    if parts.port:
        host = f"{host}:{parts.port}"
    return urlunsplit((parts.scheme, host, parts.path, "", ""))


def error_of(event: dict[str, Any]) -> dict[str, Any]:
    err = event.get("error") or {}
    return {
        "type": err.get("type"),
        "code": err.get("code"),
        "message": err.get("message"),
    }


class Session:
    """One connection plus an event recorder."""

    def __init__(self, ws: Any) -> None:
        self.ws = ws
        self.events: list[dict[str, Any]] = []

    async def send(self, event: dict[str, Any]) -> None:
        await self.ws.send(json.dumps(event))

    async def recv(self, timeout: float) -> dict[str, Any] | None:
        """Next JSON event, or None on timeout. Raises on connection close."""
        try:
            raw = await asyncio.wait_for(self.ws.recv(), timeout)
        except asyncio.TimeoutError:
            return None
        if isinstance(raw, bytes):
            return {"type": "<binary>", "bytes": len(raw)}
        try:
            event = json.loads(raw)
        except ValueError:
            return {"type": "<non-json>", "text": raw[:200]}
        if not isinstance(event, dict):
            return {"type": "<non-object>"}
        self.events.append(event)
        return event

    async def collect(self, until: set[str], timeout: float) -> tuple[list[dict[str, Any]], str]:
        """Read events until one has a type in `until`, the deadline passes, or the
        socket closes. Returns (events, why) with why in hit/timeout/closed."""
        got: list[dict[str, Any]] = []
        deadline = time.monotonic() + timeout
        while True:
            left = deadline - time.monotonic()
            if left <= 0:
                return got, "timeout"
            try:
                event = await self.recv(left)
            except Exception as exc:  # ConnectionClosed and friends
                got.append({"type": "<closed>", "detail": describe_exc(exc)})
                return got, "closed"
            if event is None:
                return got, "timeout"
            got.append(event)
            if event.get("type") in until:
                return got, "hit"


def describe_exc(exc: BaseException) -> str:
    text = f"{type(exc).__name__}: {exc}"
    return text[:300]


class Opener:
    """Opens a connection and reads session.created, retrying while the server's
    pipeline slot from the previous connection is still being released."""

    def __init__(self, url: str, subprotocols: list[str] | None, timeout: float) -> None:
        self.url = url
        self.subprotocols = subprotocols
        self.timeout = timeout

    async def open(self) -> tuple[Session, dict[str, Any] | None]:
        last: Exception | None = None
        for attempt in range(6):
            ws = None
            try:
                ws = await websockets.connect(
                    self.url,
                    subprotocols=self.subprotocols,  # type: ignore[arg-type]
                    open_timeout=self.timeout,
                    max_size=None,
                )
                sess = Session(ws)
                first = await sess.recv(self.timeout)
                if first is not None and first.get("type") == "error":
                    if error_of(first).get("type") == "session_limit_reached" and attempt < 5:
                        await ws.close()
                        await asyncio.sleep(1.0)
                        continue
                return sess, first
            except Exception as exc:
                last = exc
                if ws is not None:
                    try:
                        await ws.close()
                    except Exception:
                        pass
                if attempt < 5 and "1008" in str(exc):
                    await asyncio.sleep(1.0)
                    continue
                break
        assert last is not None
        raise last


async def close_quietly(sess: Session | None) -> None:
    if sess is None:
        return
    try:
        await asyncio.wait_for(sess.ws.close(), 3.0)
    except Exception:
        pass
    await asyncio.sleep(0.3)  # let the server release its pipeline slot


def step(status: str, **kw: Any) -> dict[str, Any]:
    return {"status": status, **kw}


def event_types(events: list[dict[str, Any]], limit: int = 12) -> list[str]:
    return [str(e.get("type")) for e in events][:limit]


def first_error(events: list[dict[str, Any]]) -> dict[str, Any] | None:
    for e in events:
        if e.get("type") == "error":
            return error_of(e)
    return None


def session_hint(events: list[dict[str, Any]]) -> dict[str, Any]:
    """A few facts from session.created/updated, never the whole payload."""
    for e in events:
        if e.get("type") in ("session.updated", "session.created"):
            s = e.get("session") or {}
            audio = s.get("audio") or {}
            return {
                "session_type": s.get("type"),
                "input_format": (audio.get("input") or {}).get("format"),
                "output_format": (audio.get("output") or {}).get("format"),
                "voice": (audio.get("output") or {}).get("voice"),
            }
    return {}


# --- steps ------------------------------------------------------------------


async def step_a(opener_for: Any, timeout: float) -> tuple[dict[str, Any], list[str] | None]:
    """Handshake three ways. Returns the step plus the subprotocol list to use
    for the later steps (the first variant that connected, else None)."""
    results: dict[str, Any] = {}
    chosen: list[str] | None = None
    chosen_set = False
    for label, protos in HANDSHAKES:
        sess = None
        try:
            sess, first = await opener_for(protos).open()
            results[label] = {
                "connected": True,
                "selected_subprotocol": sess.ws.subprotocol,
                "first_event": None if first is None else first.get("type"),
            }
            if first is not None and first.get("type") == "error":
                results[label]["error"] = error_of(first)
            if not chosen_set:
                chosen, chosen_set = protos, True
        except Exception as exc:
            results[label] = {"connected": False, "error": describe_exc(exc)}
        finally:
            await close_quietly(sess)
    ok = [k for k, v in results.items() if v["connected"]]
    status = "ok" if len(ok) == len(HANDSHAKES) else ("partial" if ok else "failed")
    return step(status, variants=results), chosen


async def update_step(opener: Opener, payload: dict[str, Any], timeout: float) -> dict[str, Any]:
    sess = None
    try:
        sess, first = await opener.open()
        await sess.send(payload)
        got, why = await sess.collect({"session.updated", "error"}, timeout)
        err = first_error(got)
        if err is not None:
            return step("rejected", error=err, events=event_types(got))
        if why == "hit":
            return step("ok", events=event_types(got), session=session_hint(got))
        return step(
            "timeout" if why == "timeout" else "closed",
            events=event_types(got),
            note="no session.updated or error",
        )
    except Exception as exc:
        return step("error", error=describe_exc(exc))
    finally:
        await close_quietly(sess)


def force_message_shapes() -> list[tuple[str, dict[str, Any]]]:
    text = "Probe force message."
    return [
        (
            "control_message_input_text",
            {
                "type": "conversation.item.create",
                "item": {
                    "type": "message",
                    "role": "user",
                    "content": [{"type": "input_text", "text": text}],
                },
            },
        ),
        (
            "force_message_content",
            {
                "type": "conversation.item.create",
                "item": {
                    "type": "force_message",
                    "role": "assistant",
                    "content": [{"type": "input_text", "text": text}],
                },
            },
        ),
        (
            "force_message_text",
            {
                "type": "conversation.item.create",
                "item": {"type": "force_message", "text": text},
            },
        ),
    ]


async def step_d(opener: Opener, timeout: float) -> dict[str, Any]:
    """Each shape goes on its own connection so a closed socket does not hide the next."""
    shapes: dict[str, Any] = {}
    for label, payload in force_message_shapes():
        sess = None
        try:
            sess, _ = await opener.open()
            await sess.send(payload)
            got, why = await sess.collect({"conversation.item.created", "error"}, timeout)
            err = first_error(got)
            if err is not None:
                shapes[label] = {"result": "rejected", "error": err}
            elif why == "hit":
                shapes[label] = {"result": "accepted", "events": event_types(got)}
            else:
                shapes[label] = {"result": why, "events": event_types(got), "note": "no ack and no error"}
        except Exception as exc:
            shapes[label] = {"result": "error", "error": describe_exc(exc)}
        finally:
            await close_quietly(sess)
    forced = [v["result"] for k, v in shapes.items() if k.startswith("force_message")]
    if "accepted" in forced:
        status = "ok"
    elif forced and all(r == "rejected" for r in forced):
        status = "rejected"
    else:
        status = "inconclusive"
    return step(status, shapes=shapes)


async def step_e(opener: Opener, timeout: float) -> dict[str, Any]:
    sess = None
    try:
        sess, _ = await opener.open()
        await sess.send(
            {
                "type": "response.create",
                "response": {"instructions": "Say exactly: probe ok."},
            }
        )
        deltas = 0
        transcript: str | None = None
        done_status: str | None = None
        done_details: Any = None
        err: dict[str, Any] | None = None
        types: list[str] = []
        deadline = time.monotonic() + timeout
        why = "timeout"
        while True:
            left = deadline - time.monotonic()
            if left <= 0:
                break
            try:
                event = await sess.recv(left)
            except Exception as exc:
                why = "closed"
                err = err or {"type": "closed", "message": describe_exc(exc)}
                break
            if event is None:
                break
            t = str(event.get("type"))
            if t not in types:
                types.append(t)
            if t == "response.output_audio.delta":
                deltas += 1
            elif t == "response.output_audio_transcript.done":
                transcript = event.get("transcript")
            elif t == "error":
                err = error_of(event)
                why = "error"
                break
            elif t == "response.done":
                resp = event.get("response") or {}
                done_status = resp.get("status")
                done_details = resp.get("status_details")
                why = "done"
                break
        if err is not None:
            status = "rejected"
        elif why == "done" and done_status == "completed" and deltas > 0:
            status = "ok"
        elif why == "done":
            status = "completed-no-audio" if done_status == "completed" else "failed"
        else:
            status = why
        out = step(
            status,
            audio_delta_events=deltas,
            transcript=transcript,
            response_status=done_status,
            event_types_seen=types[:20],
        )
        if done_details:
            out["status_details"] = done_details
        if err is not None:
            out["error"] = err
        return out
    except Exception as exc:
        return step("error", error=describe_exc(exc))
    finally:
        await close_quietly(sess)


async def step_f(opener: Opener, timeout: float) -> dict[str, Any]:
    sess = None
    try:
        sess, _ = await opener.open()
        # Announce the 16 kHz input format first, as the grok client does.
        await sess.send(grok_session_update())
        pre, _why = await sess.collect({"session.updated", "error"}, timeout)
        pre_err = first_error(pre)
        # 1 s of 16 kHz mono PCM16 silence = 32000 bytes, sent as ten 100 ms chunks.
        chunk = base64.b64encode(b"\x00" * 3200).decode("ascii")
        for _ in range(10):
            await sess.send({"type": "input_audio_buffer.append", "audio": chunk})
            await asyncio.sleep(0.02)
        got, _why = await sess.collect({"error"}, min(timeout, 2.0))
        err = first_error(got)
        out: dict[str, Any] = {"events_after_audio": event_types(got), "session_update_error": pre_err}
        if err is not None:
            return step("rejected", error=err, **out)
        if got and got[-1].get("type") == "<closed>":
            return step("closed", note=got[-1].get("detail"), **out)
        return step("ok", **out)
    except Exception as exc:
        return step("error", error=describe_exc(exc))
    finally:
        await close_quietly(sess)


# --- orchestration ------------------------------------------------------------


async def run_probe(
    url: str,
    *,
    timeout: float = 5.0,
    response_timeout: float = 60.0,
) -> dict[str, Any]:
    def opener_for(protos: list[str] | None) -> Opener:
        return Opener(url, protos, timeout)

    report: dict[str, Any] = {"url": redact_url(url), "steps": {}}
    steps = report["steps"]

    try:
        a, chosen = await step_a(opener_for, timeout)
    except Exception as exc:  # defensive: step_a already guards each variant
        a, chosen = step("error", error=describe_exc(exc)), None
    steps["a_handshake"] = a
    report["subprotocol_used"] = chosen[0] if chosen else None

    if a["status"] == "failed":
        for key in ("b_grok_session_update", "c_ga_session_update", "d_force_message", "e_response_create", "f_audio_append"):
            steps[key] = step("skipped", note="no handshake connected")
        return report

    opener = opener_for(chosen)
    steps["b_grok_session_update"] = await update_step(opener, grok_session_update(), timeout)
    steps["c_ga_session_update"] = await update_step(opener, ga_session_update(), timeout)
    steps["d_force_message"] = await step_d(opener, timeout)
    steps["e_response_create"] = await step_e(opener, response_timeout)
    steps["f_audio_append"] = await step_f(opener, timeout)
    return report


def detail_of(key: str, s: dict[str, Any]) -> str:
    if s.get("status") == "skipped":
        return s.get("note") or "skipped"
    if key == "a_handshake":
        parts = []
        for label, v in s.get("variants", {}).items():
            if v.get("connected"):
                parts.append(f"{label}->sel={v.get('selected_subprotocol')!r}")
            else:
                parts.append(f"{label}->FAIL({v.get('error')})")
        return "; ".join(parts)
    if key == "d_force_message":
        parts = []
        for label, v in s.get("shapes", {}).items():
            err = v.get("error")
            msg = f" {err.get('type')}: {err.get('message')}" if isinstance(err, dict) else (f" {err}" if err else "")
            parts.append(f"{label}={v.get('result')}{msg}")
        return "; ".join(parts)
    if key == "e_response_create":
        bits = [f"deltas={s.get('audio_delta_events')}", f"transcript={s.get('transcript')!r}", f"done={s.get('response_status')}"]
        err = s.get("error")
        if isinstance(err, dict):
            bits.append(f"error={err.get('type')}: {err.get('message')}")
        elif err:
            bits.append(f"error={err}")
        return " ".join(bits)
    err = s.get("error")
    if isinstance(err, dict):
        return f"{err.get('type')}: {err.get('message')}"
    if err:
        return str(err)
    if s.get("session_update_error"):
        e = s["session_update_error"]
        return f"session.update error {e.get('type')}: {e.get('message')}"
    return s.get("note") or ", ".join(s.get("events", s.get("events_after_audio", [])) or [])


def human_table(report: dict[str, Any]) -> str:
    rows = [("step", "status", "detail")]
    for key, s in report["steps"].items():
        rows.append((key, s.get("status", "?"), detail_of(key, s)))
    w0 = max(len(r[0]) for r in rows)
    w1 = max(len(r[1]) for r in rows)
    lines = [f"Realtime probe: {report['url']}  (subprotocol used for later steps: {report.get('subprotocol_used')})"]
    for i, (a, b, c) in enumerate(rows):
        lines.append(f"{a:<{w0}}  {b:<{w1}}  {c}")
        if i == 0:
            lines.append(f"{'-' * w0}  {'-' * w1}  {'-' * 6}")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("url", help="ws://host:8765/v1/realtime")
    ap.add_argument("--timeout", type=float, default=5.0, help="per-step wait in seconds (default 5)")
    ap.add_argument(
        "--response-timeout",
        type=float,
        default=60.0,
        help="wait for response.done in step e (default 60; the first reply loads models)",
    )
    ap.add_argument("--out", help="also write the JSON report to this file")
    args = ap.parse_args(argv)

    report = asyncio.run(run_probe(args.url, timeout=args.timeout, response_timeout=args.response_timeout))
    print(human_table(report))
    print()
    blob = json.dumps(report, separators=(",", ":"), sort_keys=True)
    print(blob)
    if args.out:
        with open(args.out, "w", encoding="utf-8") as fh:
            fh.write(blob + "\n")
    return 0 if report["steps"]["a_handshake"]["status"] != "failed" else 2


if __name__ == "__main__":
    sys.exit(main())
