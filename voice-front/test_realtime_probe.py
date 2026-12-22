#!/usr/bin/env python3
"""Run realtime_probe.py against local fake Realtime servers (no network, no GPU).

    nix shell nixpkgs#python312 nixpkgs#python312Packages.websockets -c \\
      python voice-front/test_realtime_probe.py

Three fakes: "ga" (strict like the HF server: needs session.type, no
force_message), "lenient" (accepts everything, like xAI), "mute" (never answers
anything but session.created), and "strict-proto" (HTTP 403 unless the client
offers the 'realtime' subprotocol).
"""

from __future__ import annotations

import asyncio
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import realtime_probe as probe  # noqa: E402
from websockets.asyncio.server import serve  # noqa: E402


def make_handler(mode: str):
    async def handler(ws):
        await ws.send(json.dumps({"type": "session.created", "session": {"type": "realtime"}}))
        async for raw in ws:
            ev = json.loads(raw)
            t = ev.get("type")
            if mode == "mute":
                continue
            if t == "session.update":
                sess = ev.get("session") or {}
                if mode == "ga" and sess.get("type") != "realtime":
                    await ws.send(
                        json.dumps(
                            {"type": "error", "error": {"type": "invalid_request_error", "message": "session.type required"}}
                        )
                    )
                    continue
                audio = (sess.get("audio") or {}).get("input") or {}
                if mode == "ga" and (audio.get("format") or {}).get("rate") == 16000:
                    await ws.send(
                        json.dumps({"type": "error", "error": {"type": "invalid_request_error", "message": "rate 16000 unsupported"}})
                    )
                    continue
                await ws.send(json.dumps({"type": "session.updated", "session": sess}))
            elif t == "conversation.item.create":
                item_type = (ev.get("item") or {}).get("type")
                if mode == "ga" and item_type not in ("message", "function_call_output"):
                    await ws.send(
                        json.dumps(
                            {"type": "error", "error": {"type": "unknown_or_invalid_event", "message": f"Unknown or invalid event: {t}"}}
                        )
                    )
                else:
                    await ws.send(json.dumps({"type": "conversation.item.created", "item": ev.get("item")}))
            elif t == "response.create":
                await ws.send(json.dumps({"type": "response.created", "response": {"status": "in_progress"}}))
                for _ in range(3):
                    await ws.send(json.dumps({"type": "response.output_audio.delta", "delta": "AAAA"}))
                await ws.send(json.dumps({"type": "response.output_audio_transcript.done", "transcript": "Probe ok."}))
                await ws.send(json.dumps({"type": "response.done", "response": {"status": "completed"}}))
            elif t == "input_audio_buffer.append" and mode == "ga":
                pass  # accepted silently

    return handler


async def run_against(mode: str) -> dict:
    def process_request(connection, request):
        if mode == "strict-proto" and "realtime" not in (request.headers.get("Sec-WebSocket-Protocol") or ""):
            return connection.respond(403, "no\n")
        return None

    # Like the HF server (Starlette): select "realtime" when offered, else none.
    kwargs = {"select_subprotocol": lambda _conn, offered: "realtime" if "realtime" in offered else None}
    if mode == "strict-proto":
        kwargs["process_request"] = process_request
    async with serve(make_handler("ga" if mode == "strict-proto" else mode), "127.0.0.1", 0, **kwargs) as server:
        port = server.sockets[0].getsockname()[1]
        url = f"ws://user:pw@127.0.0.1:{port}/v1/realtime?api_key=SHOULD_NOT_APPEAR"
        return await probe.run_probe(url, timeout=1.0, response_timeout=3.0)


class ProbeAgainstFakes(unittest.TestCase):
    def test_ga_server(self):
        rep = asyncio.run(run_against("ga"))
        s = rep["steps"]
        v = s["a_handshake"]["variants"]
        self.assertEqual(s["a_handshake"]["status"], "ok")
        self.assertEqual(v["realtime"]["selected_subprotocol"], "realtime")
        self.assertIsNone(v["none"]["selected_subprotocol"])
        self.assertIsNone(v["xai-client-secret.probe"]["selected_subprotocol"])
        self.assertEqual(s["b_grok_session_update"]["status"], "rejected")
        self.assertIn("session.type required", s["b_grok_session_update"]["error"]["message"])
        self.assertEqual(s["c_ga_session_update"]["status"], "ok")
        self.assertEqual(s["d_force_message"]["status"], "rejected")
        shapes = s["d_force_message"]["shapes"]
        self.assertEqual(shapes["control_message_input_text"]["result"], "accepted")
        self.assertEqual(shapes["force_message_content"]["result"], "rejected")
        self.assertEqual(s["e_response_create"]["status"], "ok")
        self.assertEqual(s["e_response_create"]["audio_delta_events"], 3)
        self.assertEqual(s["e_response_create"]["transcript"], "Probe ok.")
        self.assertEqual(s["e_response_create"]["response_status"], "completed")
        self.assertEqual(s["f_audio_append"]["status"], "ok")
        self.assertIn("session.type required", s["f_audio_append"]["session_update_error"]["message"])
        blob = json.dumps(rep)
        self.assertNotIn("SHOULD_NOT_APPEAR", blob)
        self.assertNotIn("user:pw", blob)
        self.assertEqual(rep["url"].split("/v1")[0].rsplit(":", 1)[0], "ws://127.0.0.1")
        table = probe.human_table(rep)
        self.assertIn("b_grok_session_update", table)
        self.assertIn("rejected", table)

    def test_lenient_server(self):
        rep = asyncio.run(run_against("lenient"))
        s = rep["steps"]
        self.assertEqual(s["b_grok_session_update"]["status"], "ok")
        self.assertEqual(s["c_ga_session_update"]["status"], "ok")
        self.assertEqual(s["d_force_message"]["status"], "ok")
        self.assertEqual(s["e_response_create"]["status"], "ok")
        self.assertIsNone(s["f_audio_append"]["session_update_error"])

    def test_mute_server_times_out_but_every_step_runs(self):
        rep = asyncio.run(run_against("mute"))
        s = rep["steps"]
        self.assertEqual(s["b_grok_session_update"]["status"], "timeout")
        self.assertEqual(s["c_ga_session_update"]["status"], "timeout")
        self.assertEqual(s["d_force_message"]["status"], "inconclusive")
        self.assertEqual(s["e_response_create"]["status"], "timeout")
        self.assertEqual(s["f_audio_append"]["status"], "ok")

    def test_partial_handshake(self):
        rep = asyncio.run(run_against("strict-proto"))
        v = rep["steps"]["a_handshake"]["variants"]
        self.assertEqual(rep["steps"]["a_handshake"]["status"], "partial")
        self.assertFalse(v["none"]["connected"])
        self.assertTrue(v["realtime"]["connected"])
        self.assertFalse(v["xai-client-secret.probe"]["connected"])
        # later steps run on the first variant that connected ('realtime')
        self.assertEqual(rep["subprotocol_used"], "realtime")
        self.assertEqual(rep["steps"]["c_ga_session_update"]["status"], "ok")

    def test_dead_port_reports_failed_and_skips(self):
        rep = asyncio.run(probe.run_probe("ws://127.0.0.1:1/v1/realtime", timeout=0.5))
        self.assertEqual(rep["steps"]["a_handshake"]["status"], "failed")
        self.assertEqual(rep["steps"]["e_response_create"]["status"], "skipped")


if __name__ == "__main__":
    unittest.main(verbosity=2)
