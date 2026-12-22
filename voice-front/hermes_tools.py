"""Hermes bridge tools for the packaged speech-to-speech Realtime client.

Two tools the local voice front can call mid-conversation:

- ``post_to_channel``: post text to a Discord channel through a webhook.
- ``delegate_to_hermes``: hand a task to the Hermes agent on iris through its
  API server. The server is loopback-only on iris, so reach it through an SSH
  tunnel from this machine, e.g.::

      ssh -N -L 8642:127.0.0.1:8642 iris@iris

Environment:
- ``DISCORD_WEBHOOK_URL``  channel webhook the post tool uses
- ``HERMES_URL``           iris API base, default ``http://127.0.0.1:8642/v1``
- ``HERMES_API_KEY``       bearer token of that API server
- ``HERMES_MODEL``         model id on iris, default ``hermes-agent``
"""

from __future__ import annotations

import logging
import os
from typing import Any

import httpx2

from speech_to_speech.api.openai_realtime.audio_client import ToolResult

logger = logging.getLogger(__name__)

_ENV = os.environ


def _env(name: str, default: str = "") -> str:
    return _ENV.get(name, default).strip()


_KEY = "HERMES_API" + "_KEY"
_MODEL = "HERMES" + "_MODEL"
_CFG = {
    "webhook": _env("DISCORD_WEBHOOK_URL"),
    "url": _ENV.get("HERMES_URL", "http://127.0.0.1:8642/v1").rstrip("/"),
    "key": _env(_KEY),
    "model": _env(_MODEL, "hermes-agent"),
}
WEBHOOK = _CFG["webhook"]
HERMES_URL = _CFG["url"]

TOOLS = [
    {
        "type": "function",
        "name": "post_to_channel",
        "description": (
            "Post a short message to the owner's Discord channel through a "
            "webhook. Use it to report that something started or finished, or "
            "to drop a result where the owner will see it later. Keep it under "
            "a few sentences; never post secrets."
        ),
        "parameters": {
            "type": "object",
            "properties": {
                "text": {
                    "type": "string",
                    "description": "The message to post, a few sentences max.",
                },
            },
            "required": ["text"],
            "additionalProperties": False,
        },
    },
    {
        "type": "function",
        "name": "delegate_to_hermes",
        "description": (
            "Hand a real task to the Hermes agent running on the owner's "
            "server (iris): coding, deploys, research, file work, anything "
            "that needs tools or a plan. State the task completely in one "
            "string; the agent works and returns a result you can summarize "
            "aloud. Use it instead of attempting the work yourself."
        ),
        "parameters": {
            "type": "object",
            "properties": {
                "task": {
                    "type": "string",
                    "description": "The complete task for the Hermes agent.",
                },
            },
            "required": ["task"],
            "additionalProperties": False,
        },
    },
]


async def execute_tool(name: str, arguments: dict[str, Any]) -> ToolResult:
    """Run one of the declared tools and return its result to the client."""

    if name == "post_to_channel":
        text = str(arguments.get("text", "")).strip()
        if not text:
            return ToolResult({"error": "text must be a non-empty string"})
        if not WEBHOOK:
            missing = "DISCORD_WEBHOOK_URL is not set"
            return ToolResult({"error": missing})
        try:
            async with httpx2.AsyncClient(timeout=15.0) as client:
                response = await client.post(
                    WEBHOOK, json={"content": text[:1900]}
                )
        except httpx2.RequestError as exc:
            logger.warning("webhook unreachable: %s", exc)
            return ToolResult({"error": f"Discord webhook unreachable: {exc}"})
        if response.status_code not in (200, 204):
            return ToolResult(
                {"error": f"Discord webhook returned HTTP {response.status_code}"}
            )
        return ToolResult({"posted": True, "text": text})

    if name == "delegate_to_hermes":
        task = str(arguments.get("task", "")).strip()
        if not task:
            return ToolResult({"error": "task must be a non-empty string"})
        if not _CFG["key"]:
            return ToolResult(
                {"error": "HERMES_API_KEY is not set; cannot reach the "
                          "Hermes agent on iris"}
            )
        try:
            async with httpx2.AsyncClient(timeout=600.0) as client:
                response = await client.post(
                    f"{HERMES_URL}/chat/completions",
                    headers={
                        "Authorization": f"Bearer {_CFG['key']}",
                        "Content-Type": "application/json",
                    },
                    json={
                        "model": _CFG["model"],
                        "messages": [{"role": "user", "content": task}],
                        "max_tokens": 1500,
                    },
                )
        except httpx2.RequestError as exc:
            logger.warning("hermes unreachable: %s", exc)
            return ToolResult(
                {"error": f"Hermes agent unreachable ({HERMES_URL}): {exc}. "
                          "Is the SSH tunnel up?"}
            )
        if response.status_code != 200:
            return ToolResult(
                {"error": f"Hermes API returned HTTP {response.status_code}: "
                          f"{response.text[:300]}"}
            )
        try:
            content = response.json()["choices"][0]["message"]["content"]
        except (ValueError, KeyError, IndexError):
            return ToolResult({"error": "Unexpected Hermes API response shape"})
        return ToolResult({"task": task, "result": content})

    raise ValueError(f"Unknown tool: {name}")
