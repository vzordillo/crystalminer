#!/usr/bin/env python3
"""Hardened loopback-only OpenAI-compatible AI bridge for crystalminer.

Bridges local signed-in subscription CLIs (``claude``, ``agy``, ``codex``,
``gemini``) and local Ollama HTTP servers to an OpenAI-compatible Chat
Completions endpoint (``http://127.0.0.1:8787/v1/chat/completions``) using
only the Python 3 standard library.

Security invariants:
- Binds exclusively to loopback hosts (``127.0.0.1``, ``localhost``, ``::1``).
- Validates the ``Host`` header on every request (returns HTTP 403 otherwise).
- Rejects cross-site ``Sec-Fetch-Site`` and non-loopback ``Origin`` headers
  with HTTP 403, and never emits ``Access-Control-Allow-Origin: *``.
- Enforces an allowlist of backends (``claude``, ``agy``, ``codex``,
  ``gemini``, ``ollama``) and a strict sub-model regex that forbids leading
  ``-`` flags.
- Runs all CLI subprocesses with ``shell=False``, static argv lists, prompts
  piped via ``stdin`` (or ``--print=<prompt>`` for ``agy``), tool-disabled /
  sandboxed read-only flags, and an isolated empty temporary working directory
  (``tempfile.TemporaryDirectory``).
- Enforces body size (128 KiB), prompt length (64,000 chars), subprocess timeout
  (default 45 s, max 120 s), concurrency cap (default 2), and optional
  constant-time bearer token verification (``hmac.compare_digest``).
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import hmac
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler
from http.server import ThreadingHTTPServer
import json
import os
import re
import selectors
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
from typing import Any
from urllib import error as urllib_error
from urllib import parse as urllib_parse
from urllib import request as urllib_request
import uuid

ALLOWED_BIND_HOSTS: frozenset[str] = frozenset({"127.0.0.1", "localhost", "::1"})
ALLOWED_BACKENDS: frozenset[str] = frozenset({"claude", "agy", "codex", "gemini", "ollama"})
ORDERED_BACKENDS: tuple[str, ...] = ("claude", "agy", "codex", "gemini", "ollama")
FALLBACK_BIN_DIRS: tuple[str, ...] = (
    "~/.local/bin",
    "/opt/homebrew/bin",
    "/usr/local/bin",
)

# Sub-model must start with an alphanumeric character (forbids leading "-"),
# length 1..80, restricted to safe model identifier characters.
SUBMODEL_RE: re.Pattern[str] = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._:@/-]{0,79}$")

DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 8787
DEFAULT_BACKEND = "claude"
DEFAULT_OLLAMA_URL = "http://127.0.0.1:11434/v1/chat/completions"
DEFAULT_OLLAMA_MODEL = "llama3.2"
DEFAULT_TOKEN_ENV = "CRYSTALMINER_BRIDGE_TOKEN"
DEFAULT_TIMEOUT_SECONDS = 45
MIN_TIMEOUT_SECONDS = 5
MAX_TIMEOUT_SECONDS = 120
DEFAULT_SOCKET_TIMEOUT_SECONDS = 15
DEFAULT_MAX_CONCURRENCY = 2
MAX_CONCURRENCY_LIMIT = 8
MAX_BODY_BYTES = 131072
MAX_PROMPT_CHARS = 64000
MAX_CLI_OUTPUT_BYTES = 524288


class BridgeError(Exception):
    """Structured HTTP error raised during request validation or execution."""

    def __init__(
        self,
        status: int,
        message: str,
        error_type: str = "invalid_request_error",
    ) -> None:
        super().__init__(message)
        self.status = status
        self.message = message
        self.error_type = error_type


@dataclass(frozen=True)
class BridgeConfig:
    """Immutable configuration for the local AI bridge server."""

    host: str = DEFAULT_HOST
    port: int = DEFAULT_PORT
    default_backend: str = DEFAULT_BACKEND
    timeout: int = DEFAULT_TIMEOUT_SECONDS
    max_concurrency: int = DEFAULT_MAX_CONCURRENCY
    token_env: str = DEFAULT_TOKEN_ENV
    expected_token: str = ""
    ollama_url: str = DEFAULT_OLLAMA_URL
    default_ollama_model: str = DEFAULT_OLLAMA_MODEL


def validate_bind_host(host: str) -> str:
    """Validates that the requested bind host is strictly loopback.

    Args:
        host: Hostname or IP literal to bind.

    Returns:
        Normalized loopback host string.

    Raises:
        ValueError: If ``host`` is not a loopback address.
    """
    normalized = (host or "").strip().lower()
    if normalized not in ALLOWED_BIND_HOSTS:
        raise ValueError(
            f"Refusing non-loopback bind host {host!r}; allowed: "
            f"{sorted(ALLOWED_BIND_HOSTS)}"
        )
    return normalized


def _has_empty_port(netloc: str) -> bool:
    """Returns True when a host:port netloc ends with a bare colon and no port."""
    if not netloc:
        return False
    if netloc.startswith("["):
        return netloc.endswith("]:")
    return netloc.endswith(":")


def validate_loopback_url(url: str) -> str:
    """Validates that an upstream HTTP URL targets a loopback host only.

    Args:
        url: Upstream URL (for example the local Ollama endpoint).

    Returns:
        Normalized URL string.

    Raises:
        ValueError: If the URL scheme is not http/https or host is non-loopback.
    """
    cleaned = (url or "").strip()
    parsed = urllib_parse.urlsplit(cleaned)
    if parsed.scheme not in {"http", "https"}:
        raise ValueError(f"Unsupported URL scheme in {url!r}")
    if parsed.username is not None or parsed.password is not None:
        raise ValueError("Credentials in upstream URL are not allowed")
    if _has_empty_port(parsed.netloc):
        raise ValueError(f"Malformed empty port in {url!r}")
    hostname = (parsed.hostname or "").lower()
    if hostname not in ALLOWED_BIND_HOSTS:
        raise ValueError(
            f"Upstream URL must target loopback, got {hostname!r}"
        )
    port = parsed.port
    if port is not None and not (1 <= port <= 65535):
        raise ValueError(f"Invalid port {port!r} in {url!r}")
    return cleaned


def is_valid_loopback_host_header(host_header: str | None) -> bool:
    """Checks whether an HTTP ``Host`` header names a loopback host.

    Args:
        host_header: Raw ``Host`` header value from the incoming request.

    Returns:
        True iff the header is a well-formed loopback host (with optional port).
    """
    if not host_header or not isinstance(host_header, str):
        return False
    raw = host_header.strip()
    if not raw or any(ch.isspace() or ord(ch) < 32 for ch in raw):
        return False
    if any(ch in raw for ch in ("/", "?", "#", "@")) or _has_empty_port(raw):
        return False
    try:
        parsed = urllib_parse.urlsplit(f"http://{raw}")
        port = parsed.port
    except ValueError:
        return False
    if port is not None and not (1 <= port <= 65535):
        return False
    hostname = (parsed.hostname or "").lower()
    return hostname in ALLOWED_BIND_HOSTS


def is_allowed_sec_fetch_site(value: str | None) -> bool:
    """Checks the ``Sec-Fetch-Site`` header against cross-site browser requests.

    Args:
        value: Raw ``Sec-Fetch-Site`` header value, or None if absent.

    Returns:
        True if absent/empty or explicitly ``none`` / ``same-origin``.
    """
    if value is None or value.strip() == "":
        return True
    return value.strip().lower() in {"none", "same-origin"}


def is_allowed_origin(
    origin: str | None, expected_port: int | None = None
) -> bool:
    """Checks an optional ``Origin`` header against same-port loopback origins.

    Args:
        origin: Raw ``Origin`` header value, or None if absent.
        expected_port: Bound server port; when provided, the Origin port must match.

    Returns:
        True if absent/empty, or an http/https origin on a loopback host (matching port).
    """
    if origin is None or origin.strip() == "":
        return True
    raw = origin.strip()
    if any(ch.isspace() or ord(ch) < 32 for ch in raw):
        return False
    try:
        parsed = urllib_parse.urlsplit(raw)
        port = parsed.port
    except ValueError:
        return False
    if parsed.scheme not in {"http", "https"}:
        return False
    if parsed.username is not None or parsed.password is not None:
        return False
    if parsed.path not in {"", "/"} or parsed.query or parsed.fragment:
        return False
    if _has_empty_port(parsed.netloc):
        return False
    if port is not None and not (1 <= port <= 65535):
        return False
    if (parsed.hostname or "").lower() not in ALLOWED_BIND_HOSTS:
        return False
    if expected_port is not None:
        effective_port = port if port is not None else (
            443 if parsed.scheme == "https" else 80
        )
        if effective_port != expected_port:
            return False
    return True


def parse_model_spec(
    model: Any, default_backend: str = DEFAULT_BACKEND
) -> tuple[str, str | None]:
    """Parses and validates a ``model`` string as ``backend`` or ``backend:submodel``.

    Args:
        model: Requested ``model`` value from the JSON payload (may be None/empty).
        default_backend: Fallback backend when ``model`` is omitted or empty.

    Returns:
        Tuple of ``(backend, submodel_or_none)``.

    Raises:
        BridgeError: HTTP 400 if the backend is not allowlisted or the
            sub-model fails the strict identifier regex.
    """
    if model is None:
        spec = default_backend
    elif isinstance(model, str):
        spec = model.strip() or default_backend
    else:
        raise BridgeError(HTTPStatus.BAD_REQUEST, "Field 'model' must be a string.")

    if ":" in spec:
        backend_raw, submodel = spec.split(":", 1)
        backend = backend_raw.strip().lower()
        if backend not in ALLOWED_BACKENDS:
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                f"Unsupported backend {backend!r}. Allowed: {', '.join(ORDERED_BACKENDS)}.",
            )
        if not SUBMODEL_RE.fullmatch(submodel):
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                "Invalid model sub-parameter: must match ^[A-Za-z0-9][A-Za-z0-9._:@/-]{0,79}$.",
            )
        return backend, submodel

    backend = spec.lower()
    if backend not in ALLOWED_BACKENDS:
        raise BridgeError(
            HTTPStatus.BAD_REQUEST,
            f"Unsupported model/backend {spec!r}. Allowed: {', '.join(ORDERED_BACKENDS)}.",
        )
    return backend, None


def resolve_cli_binary(backend: str) -> str | None:
    """Resolves an allowlisted backend CLI executable on PATH or standard dirs.

    Checks ``shutil.which(backend)`` first, then falls back to
    ``~/.local/bin``, ``/opt/homebrew/bin``, and ``/usr/local/bin`` so local
    CLIs work even when launched from GUI environments with a minimal ``PATH``.

    Args:
        backend: Allowlisted backend name (``claude``, ``agy``, ``codex``,
            ``gemini``, or ``ollama``).

    Returns:
        Absolute or PATH-resolved executable file path, or None if not found.
    """
    if backend not in ALLOWED_BACKENDS:
        return None
    found = shutil.which(backend)
    if found and os.path.isfile(found) and os.access(found, os.X_OK):
        return found
    for directory in FALLBACK_BIN_DIRS:
        candidate = os.path.join(os.path.expanduser(directory), backend)
        if os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return candidate
    return None


def build_cli_argv(
    backend: str,
    submodel: str | None,
    *,
    binary: str | None = None,
    output_path: str | None = None,
    prompt: str | None = None,
    timeout: int = DEFAULT_TIMEOUT_SECONDS,
) -> list[str]:
    """Builds the static non-agentic, tool-disabled/sandboxed argv list for a CLI backend.

    Args:
        backend: Allowlisted CLI backend name (``claude``, ``agy``, ``codex``, ``gemini``).
        submodel: Optional validated model sub-parameter.
        binary: Optional resolved executable path for ``backend``.
        output_path: Optional file path for ``codex exec -o`` inside the
            isolated temporary working directory.
        prompt: Prompt text for CLI backends (such as ``agy``) that accept the
            prompt via ``--print=<prompt>`` rather than ``stdin``.
        timeout: Per-request timeout in seconds for CLI flags that support it.

    Returns:
        Argument vector suitable for ``subprocess.run(..., shell=False)``.

    Raises:
        BridgeError: HTTP 400 if ``backend`` is not a supported CLI backend or
            ``submodel`` is invalid.
    """
    if submodel is not None and not SUBMODEL_RE.fullmatch(submodel):
        raise BridgeError(HTTPStatus.BAD_REQUEST, "Invalid model sub-parameter.")
    exe = binary or backend
    if backend == "claude":
        argv = [
            exe,
            "-p",
            "--tools",
            "",
            "--no-session-persistence",
            "--output-format",
            "text",
        ]
        if submodel is not None:
            argv.extend(["--model", submodel])
        return argv
    if backend == "agy":
        clamped_timeout = max(MIN_TIMEOUT_SECONDS, min(MAX_TIMEOUT_SECONDS, int(timeout)))
        argv = [
            exe,
            "--output-format",
            "text",
            "--mode",
            "plan",
            "--sandbox",
            "--disable-slash-commands",
            "--print-timeout",
            f"{clamped_timeout}s",
        ]
        if submodel is not None:
            argv.extend(["--model", submodel])
        # Attach via "--print=" so prompts starting with "-" can never be parsed as flags.
        argv.append(f"--print={prompt or ''}")
        return argv
    if backend == "codex":
        argv = [
            exe,
            "exec",
            "--sandbox",
            "read-only",
            "--skip-git-repo-check",
            "--ephemeral",
            "--color",
            "never",
        ]
        if output_path:
            argv.extend(["-o", output_path])
        if submodel is not None:
            argv.extend(["-m", submodel])
        argv.append("-")
        return argv
    if backend == "gemini":
        argv = [
            exe,
            "--output-format",
            "text",
            "--approval-mode",
            "plan",
            "--skip-trust",
        ]
        if submodel is not None:
            argv.extend(["-m", submodel])
        argv.extend(["-p", ""])
        return argv
    raise BridgeError(HTTPStatus.BAD_REQUEST, f"Backend {backend!r} is not a CLI backend.")


def normalize_messages(raw_messages: Any) -> tuple[list[dict[str, str]], str]:
    """Validates OpenAI ``messages`` and builds a single CLI prompt string.

    Args:
        raw_messages: ``messages`` field from the Chat Completions request body.

    Returns:
        Tuple of ``(normalized_messages, formatted_prompt)``.

    Raises:
        BridgeError: HTTP 400 on malformed messages or when prompt exceeds
            ``MAX_PROMPT_CHARS``.
    """
    if not isinstance(raw_messages, list) or not raw_messages:
        raise BridgeError(
            HTTPStatus.BAD_REQUEST,
            "Field 'messages' must be a non-empty list.",
        )
    normalized: list[dict[str, str]] = []
    prompt_parts: list[str] = []
    total_chars = 0
    for item in raw_messages:
        if not isinstance(item, dict):
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                "Each entry in 'messages' must be an object.",
            )
        role = item.get("role")
        if role not in {"system", "user", "assistant"}:
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                "Message role must be 'system', 'user', or 'assistant'.",
            )
        content = item.get("content")
        if isinstance(content, list):
            chunks: list[str] = []
            for part in content:
                if isinstance(part, dict) and isinstance(part.get("text"), str):
                    chunks.append(part["text"])
            text = "".join(chunks)
        elif isinstance(content, str):
            text = content
        else:
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                "Message content must be a string.",
            )
        text = text.replace("\x00", "").strip()
        if not text:
            continue
        total_chars += len(text)
        if total_chars > MAX_PROMPT_CHARS:
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                f"Prompt exceeds maximum length of {MAX_PROMPT_CHARS} characters.",
            )
        normalized.append({"role": role, "content": text})
        prompt_parts.append(f"[{role.upper()}]\n{text}")

    if not normalized:
        raise BridgeError(
            HTTPStatus.BAD_REQUEST,
            "At least one non-empty message is required.",
        )
    prompt = "\n\n".join(prompt_parts) + "\n\n[ASSISTANT]\n"
    if len(prompt) > MAX_PROMPT_CHARS:
        raise BridgeError(
            HTTPStatus.BAD_REQUEST,
            f"Prompt exceeds maximum length of {MAX_PROMPT_CHARS} characters.",
        )
    return normalized, prompt


def _format_completion(model_id: str, content: str) -> dict[str, Any]:
    """Formats assistant text as an OpenAI-compatible Chat Completions object."""
    return {
        "id": f"chatcmpl-{uuid.uuid4().hex[:24]}",
        "object": "chat.completion",
        "created": int(time.time()),
        "model": model_id,
        "choices": [
            {
                "index": 0,
                "message": {"role": "assistant", "content": content},
                "finish_reason": "stop",
            }
        ],
        "usage": {
            "prompt_tokens": 0,
            "completion_tokens": 0,
            "total_tokens": 0,
        },
    }


def _extract_ollama_text(payload: Any) -> str:
    """Extracts assistant text from an OpenAI-compatible Ollama JSON reply."""
    if not isinstance(payload, dict):
        raise BridgeError(
            HTTPStatus.BAD_GATEWAY,
            "Local Ollama server sent an unreadable reply.",
            "upstream_error",
        )
    choices = payload.get("choices")
    if not isinstance(choices, list) or not choices:
        raise BridgeError(
            HTTPStatus.BAD_GATEWAY,
            "Local Ollama server returned no choices.",
            "upstream_error",
        )
    first = choices[0]
    message = first.get("message") if isinstance(first, dict) else None
    content = message.get("content") if isinstance(message, dict) else None
    if not isinstance(content, str) or not content.strip():
        raise BridgeError(
            HTTPStatus.BAD_GATEWAY,
            "Local Ollama server returned an empty reply.",
            "upstream_error",
        )
    return content.strip()


class _NoRedirectHandler(urllib_request.HTTPRedirectHandler):
    """Blocks HTTP redirects so loopback-validated requests cannot bounce off-host."""

    def redirect_request(
        self,
        req: urllib_request.Request,
        fp: Any,
        code: int,
        msg: str,
        headers: Any,
        newurl: str,
    ) -> None:
        return None


_OLLAMA_OPENER = urllib_request.build_opener(
    urllib_request.ProxyHandler({}),
    _NoRedirectHandler(),
)


def _ollama_open(req: urllib_request.Request, timeout: int) -> Any:
    """Opens a direct loopback Ollama request without proxies or HTTP redirects."""
    return _OLLAMA_OPENER.open(req, timeout=timeout)


def run_ollama_backend(
    config: BridgeConfig,
    submodel: str | None,
    messages: list[dict[str, str]],
    max_tokens: int | None,
    temperature: float | None,
) -> str:
    """Forwards a request directly to the local Ollama HTTP endpoint via stdlib."""
    body: dict[str, Any] = {
        "model": submodel or config.default_ollama_model,
        "messages": messages,
    }
    if max_tokens is not None:
        body["max_tokens"] = max_tokens
    if temperature is not None:
        body["temperature"] = temperature
    encoded = json.dumps(body).encode("utf-8")
    req = urllib_request.Request(
        config.ollama_url,
        data=encoded,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with _ollama_open(req, timeout=config.timeout) as resp:
            raw = resp.read(262144)
    except urllib_error.HTTPError as exc:
        raise BridgeError(
            HTTPStatus.BAD_GATEWAY,
            f"Local Ollama server returned HTTP {exc.code}.",
            "upstream_error",
        ) from exc
    except (urllib_error.URLError, TimeoutError, OSError) as exc:
        raise BridgeError(
            HTTPStatus.BAD_GATEWAY,
            "Local Ollama server could not be reached.",
            "upstream_error",
        ) from exc
    try:
        parsed = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, ValueError, RecursionError) as exc:
        raise BridgeError(
            HTTPStatus.BAD_GATEWAY,
            "Local Ollama server sent invalid JSON.",
            "upstream_error",
        ) from exc
    return _extract_ollama_text(parsed)


def _terminate_process_group(proc: subprocess.Popen[bytes]) -> None:
    """Terminates a CLI subprocess and any descendants in its process group."""
    if os.name == "nt":
        try:
            subprocess.run(
                ["taskkill", "/PID", str(proc.pid), "/T", "/F"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=2.0,
                check=False,
            )
        except (OSError, subprocess.SubprocessError):
            pass
    else:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError, OSError):
            pass
    try:
        proc.kill()
    except (ProcessLookupError, OSError):
        pass
    try:
        proc.wait(timeout=1.0)
    except (subprocess.TimeoutExpired, OSError):
        pass


def _run_cli_process_posix(
    argv: list[str],
    *,
    input_bytes: bytes,
    cwd: str,
    env: dict[str, str],
    timeout: int,
) -> subprocess.CompletedProcess[str]:
    """Runs a CLI command on POSIX with non-blocking pipes and bounded selector draining."""
    in_r, in_w = (-1, -1)
    if input_bytes:
        in_r, in_w = os.pipe()
    out_r, out_w = os.pipe()
    err_r, err_w = os.pipe()
    open_fds: set[int] = {
        fd for fd in (in_r, in_w, out_r, out_w, err_r, err_w) if fd >= 0
    }

    def _close_fd(fd: int) -> None:
        if fd in open_fds:
            open_fds.remove(fd)
            try:
                os.close(fd)
            except OSError:
                pass

    proc: subprocess.Popen[bytes] | None = None
    sel = selectors.DefaultSelector()
    stdout_chunks: list[bytes] = []
    stderr_chunks: list[bytes] = []
    kept_by_fd: dict[int, int] = {out_r: 0, err_r: 0}
    sink_by_fd: dict[int, list[bytes]] = {
        out_r: stdout_chunks,
        err_r: stderr_chunks,
    }
    in_offset = 0
    deadline = time.monotonic() + timeout
    post_exit_deadline: float | None = None
    terminated_group = False

    try:
        proc = subprocess.Popen(
            argv,
            stdin=in_r if in_r >= 0 else subprocess.DEVNULL,
            stdout=out_w,
            stderr=err_w,
            cwd=cwd,
            env=env,
            shell=False,
            start_new_session=True,
        )
        _close_fd(in_r)
        _close_fd(out_w)
        _close_fd(err_w)

        os.set_blocking(out_r, False)
        os.set_blocking(err_r, False)
        sel.register(out_r, selectors.EVENT_READ)
        sel.register(err_r, selectors.EVENT_READ)
        if in_w >= 0:
            os.set_blocking(in_w, False)
            sel.register(in_w, selectors.EVENT_WRITE)

        while sel.get_map():
            now = time.monotonic()
            if proc.poll() is None:
                if now >= deadline:
                    raise subprocess.TimeoutExpired(cmd=argv, timeout=timeout)
                wait_s = min(0.05, deadline - now)
            else:
                if not terminated_group:
                    terminated_group = True
                    _terminate_process_group(proc)
                    if in_w in open_fds:
                        try:
                            sel.unregister(in_w)
                        except KeyError:
                            pass
                        _close_fd(in_w)
                    post_exit_deadline = min(deadline, time.monotonic() + 0.15)
                assert post_exit_deadline is not None
                wait_s = max(0.0, post_exit_deadline - now)

            events = sel.select(timeout=wait_s)
            if (
                not events
                and post_exit_deadline is not None
                and time.monotonic() >= post_exit_deadline
            ):
                break

            for key, _mask in events:
                fd = key.fd
                if fd == in_w:
                    try:
                        written = os.write(
                            in_w,
                            memoryview(input_bytes)[
                                in_offset : in_offset + 16384
                            ],
                        )
                        in_offset += written
                        if in_offset >= len(input_bytes):
                            sel.unregister(in_w)
                            _close_fd(in_w)
                    except (BlockingIOError, InterruptedError):
                        continue
                    except (BrokenPipeError, OSError):
                        sel.unregister(in_w)
                        _close_fd(in_w)
                else:
                    while True:
                        try:
                            chunk = os.read(fd, 65536)
                        except (BlockingIOError, InterruptedError):
                            break
                        except OSError:
                            chunk = b""
                        if not chunk:
                            sel.unregister(fd)
                            _close_fd(fd)
                            break
                        kept = kept_by_fd[fd]
                        if kept < MAX_CLI_OUTPUT_BYTES:
                            take = chunk[: MAX_CLI_OUTPUT_BYTES - kept]
                            sink_by_fd[fd].append(take)
                            kept_by_fd[fd] = kept + len(take)
                        if (
                            post_exit_deadline is not None
                            and time.monotonic() >= post_exit_deadline
                        ):
                            break

            if (
                post_exit_deadline is not None
                and time.monotonic() >= post_exit_deadline
            ):
                break

        remaining = max(0.0, deadline - time.monotonic())
        returncode = proc.wait(timeout=remaining)
    finally:
        if proc is not None:
            _terminate_process_group(proc)
        sel.close()
        for fd in list(open_fds):
            _close_fd(fd)

    stdout_text = b"".join(stdout_chunks).decode("utf-8", errors="replace")
    stderr_text = b"".join(stderr_chunks).decode("utf-8", errors="replace")
    return subprocess.CompletedProcess(
        args=argv,
        returncode=returncode,
        stdout=stdout_text,
        stderr=stderr_text,
    )


def _run_cli_process(
    argv: list[str],
    *,
    input_text: str,
    cwd: str,
    env: dict[str, str],
    timeout: int,
) -> subprocess.CompletedProcess[str]:
    """Runs a CLI command in an isolated process group without hanging on inherited pipes."""
    input_bytes = input_text.encode("utf-8")
    if os.name != "nt":
        return _run_cli_process_posix(
            argv,
            input_bytes=input_bytes,
            cwd=cwd,
            env=env,
            timeout=timeout,
        )

    creationflags = getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)
    proc = subprocess.Popen(
        argv,
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        cwd=cwd,
        env=env,
        shell=False,
        creationflags=creationflags,
    )
    assert proc.stdin is not None
    assert proc.stdout is not None
    assert proc.stderr is not None

    stdout_chunks: list[bytes] = []
    stderr_chunks: list[bytes] = []

    def _drain_stream(stream: Any, sink: list[bytes]) -> None:
        kept = 0
        try:
            while True:
                chunk = stream.read(16384)
                if not chunk:
                    break
                if kept < MAX_CLI_OUTPUT_BYTES:
                    take = chunk[: MAX_CLI_OUTPUT_BYTES - kept]
                    sink.append(take)
                    kept += len(take)
        except (OSError, ValueError):
            pass

    def _feed_stdin(stream: Any, data: bytes) -> None:
        try:
            if data:
                stream.write(data)
                stream.flush()
        except (BrokenPipeError, OSError, ValueError):
            pass
        finally:
            try:
                stream.close()
            except (OSError, ValueError):
                pass

    out_thread = threading.Thread(
        target=_drain_stream, args=(proc.stdout, stdout_chunks), daemon=True
    )
    err_thread = threading.Thread(
        target=_drain_stream, args=(proc.stderr, stderr_chunks), daemon=True
    )
    in_thread = threading.Thread(
        target=_feed_stdin,
        args=(proc.stdin, input_bytes),
        daemon=True,
    )
    out_thread.start()
    err_thread.start()
    in_thread.start()

    try:
        returncode = proc.wait(timeout=timeout)
    finally:
        # Kill the entire process group so orphaned children cannot survive on
        # timeout or hold inherited stdout/stderr pipes open after parent exit.
        _terminate_process_group(proc)
        in_thread.join(timeout=1.0)
        out_thread.join(timeout=1.0)
        err_thread.join(timeout=1.0)
        for thread, stream in (
            (out_thread, proc.stdout),
            (err_thread, proc.stderr),
        ):
            if not thread.is_alive() and not stream.closed:
                try:
                    stream.close()
                except (OSError, BufferError, ValueError):
                    pass

    stdout_text = b"".join(stdout_chunks).decode("utf-8", errors="replace")
    stderr_text = b"".join(stderr_chunks).decode("utf-8", errors="replace")
    return subprocess.CompletedProcess(
        args=argv,
        returncode=returncode,
        stdout=stdout_text,
        stderr=stderr_text,
    )


def run_cli_backend(
    config: BridgeConfig,
    backend: str,
    submodel: str | None,
    prompt: str,
) -> str:
    """Executes an allowlisted CLI backend in an isolated empty temp directory."""
    if backend == "agy" and os.name == "nt" and len(prompt) > 30000:
        raise BridgeError(
            HTTPStatus.BAD_REQUEST,
            "Prompt exceeds Windows command-line limit for the 'agy' backend (max 30000 chars).",
        )
    binary = resolve_cli_binary(backend) or backend
    child_env = {
        key: value
        for key, value in os.environ.items()
        if key != config.token_env
    }
    codex_reply = ""
    try:
        with tempfile.TemporaryDirectory(prefix="cm_ai_bridge_") as workdir:
            output_path = (
                os.path.join(workdir, "codex_last_message.txt")
                if backend == "codex"
                else None
            )
            argv = build_cli_argv(
                backend,
                submodel,
                binary=binary,
                output_path=output_path,
                prompt=prompt if backend == "agy" else None,
                timeout=config.timeout,
            )
            proc = _run_cli_process(
                argv,
                input_text="" if backend == "agy" else prompt,
                cwd=workdir,
                env=child_env,
                timeout=config.timeout,
            )
            if (
                output_path
                and os.path.isfile(output_path)
                and not os.path.islink(output_path)
            ):
                with open(output_path, "r", encoding="utf-8", errors="replace") as fh:
                    codex_reply = fh.read(262144).strip()
    except FileNotFoundError as exc:
        raise BridgeError(
            HTTPStatus.SERVICE_UNAVAILABLE,
            f"Backend CLI '{backend}' is not installed.",
            "backend_unavailable",
        ) from exc
    except subprocess.TimeoutExpired as exc:
        raise BridgeError(
            HTTPStatus.GATEWAY_TIMEOUT,
            f"Backend '{backend}' timed out after {config.timeout}s.",
            "timeout",
        ) from exc
    except OSError as exc:
        raise BridgeError(
            HTTPStatus.BAD_GATEWAY,
            f"Backend '{backend}' failed to start.",
            "upstream_error",
        ) from exc

    if proc.returncode != 0:
        raise BridgeError(
            HTTPStatus.BAD_GATEWAY,
            f"Backend '{backend}' exited with status {proc.returncode}.",
            "upstream_error",
        )
    reply = codex_reply or (proc.stdout or "").strip()
    if not reply:
        raise BridgeError(
            HTTPStatus.BAD_GATEWAY,
            f"Backend '{backend}' returned an empty reply.",
            "upstream_error",
        )
    return reply


class BridgeHTTPServer(ThreadingHTTPServer):
    """Loopback-only threaded HTTP server carrying bridge config and semaphore."""

    allow_reuse_address = True
    daemon_threads = True

    def __init__(self, config: BridgeConfig) -> None:
        host = validate_bind_host(config.host)
        validate_loopback_url(config.ollama_url)
        if not (0 <= config.port <= 65535):
            raise ValueError(f"Invalid port: {config.port}")
        if config.default_backend not in ALLOWED_BACKENDS:
            raise ValueError(f"Invalid default backend: {config.default_backend!r}")
        if host == "::1":
            self.address_family = socket.AF_INET6
        self.config = config
        self.semaphore = threading.BoundedSemaphore(config.max_concurrency)
        super().__init__((host, config.port), BridgeRequestHandler)


class BridgeRequestHandler(BaseHTTPRequestHandler):
    """HTTP request handler implementing OpenAI-compatible bridge endpoints."""

    server: BridgeHTTPServer
    protocol_version = "HTTP/1.1"
    timeout = DEFAULT_SOCKET_TIMEOUT_SECONDS
    _body_consumed: bool = False

    def setup(self) -> None:
        if hasattr(self.request, "settimeout"):
            super().setup()
        else:
            saved_timeout = self.timeout
            self.timeout = None
            try:
                super().setup()
            finally:
                self.timeout = saved_timeout

    def parse_request(self) -> bool:
        self._body_consumed = False
        if not super().parse_request():
            return False
        cl_headers = self.headers.get_all("Content-Length") or []
        if len(cl_headers) > 1 or any("," in value for value in cl_headers):
            self.close_connection = True
            self._send_error_json(
                HTTPStatus.BAD_REQUEST,
                "Multiple Content-Length headers are not allowed.",
            )
            return False
        te = self.headers.get("Transfer-Encoding")
        cl = cl_headers[0] if cl_headers else None
        if te is None and (
            (cl is not None and cl.strip() == "0")
            or (cl is None and self.command in {"GET", "HEAD", "OPTIONS"})
        ):
            self._body_consumed = True
        return True

    def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
        """Logs minimal sanitized request lines to stderr without sensitive headers."""
        message = (format % args).translate(self._control_char_table)
        sys.stderr.write(f"[ai_bridge] {message}\n")

    def send_error(
        self, code: int, message: str | None = None, explain: str | None = None
    ) -> None:
        """Returns compact JSON errors and enforces transport guards on unimplemented verbs."""
        del explain
        self._body_consumed = False
        self.close_connection = True
        if (
            code == HTTPStatus.NOT_IMPLEMENTED
            and getattr(self, "headers", None) is not None
            and not self._check_transport_guards()
        ):
            return
        self._send_error_json(
            code,
            message or HTTPStatus(code).phrase,
            "invalid_request_error",
        )

    def _send_json(
        self,
        status: int,
        payload: dict[str, Any],
        extra_headers: dict[str, str] | None = None,
    ) -> None:
        if not getattr(self, "_body_consumed", False):
            self.close_connection = True
        encoded = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        try:
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(encoded)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            has_conn_hdr = False
            if extra_headers:
                for key, value in extra_headers.items():
                    if key.lower() == "connection":
                        has_conn_hdr = True
                    self.send_header(key, value)
            if self.close_connection and not has_conn_hdr:
                self.send_header("Connection", "close")
            self.end_headers()
            self.wfile.write(encoded)
            self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            self.close_connection = True

    def _send_error_json(
        self,
        status: int,
        message: str,
        error_type: str = "invalid_request_error",
        extra_headers: dict[str, str] | None = None,
    ) -> None:
        self._send_json(
            status,
            {"error": {"message": message, "type": error_type}},
            extra_headers=extra_headers,
        )

    def _check_transport_guards(self) -> bool:
        """Validates Host, Sec-Fetch-Site, and Origin headers on every request."""
        hosts = self.headers.get_all("Host") or []
        if len(hosts) != 1 or not is_valid_loopback_host_header(hosts[0]):
            self._send_error_json(
                HTTPStatus.FORBIDDEN,
                "Forbidden host header.",
                "forbidden",
            )
            return False
        fetch_sites = self.headers.get_all("Sec-Fetch-Site") or []
        if len(fetch_sites) > 1 or any(
            not is_allowed_sec_fetch_site(val) for val in fetch_sites
        ):
            self._send_error_json(
                HTTPStatus.FORBIDDEN,
                "Cross-site browser requests are forbidden.",
                "forbidden",
            )
            return False
        origins = self.headers.get_all("Origin") or []
        expected_port = self.server.server_address[1]
        if len(origins) > 1 or any(
            not is_allowed_origin(val, expected_port=expected_port)
            for val in origins
        ):
            self._send_error_json(
                HTTPStatus.FORBIDDEN,
                "Non-loopback Origin header is forbidden.",
                "forbidden",
            )
            return False
        return True

    def _check_bearer_auth(self) -> bool:
        """Verifies optional constant-time Bearer token authentication."""
        expected = self.server.config.expected_token
        if not expected:
            return True
        auth_headers = self.headers.get_all("Authorization") or []
        if len(auth_headers) != 1:
            self._send_error_json(
                HTTPStatus.UNAUTHORIZED,
                "Missing or malformed Bearer token.",
                "authentication_error",
                extra_headers={"WWW-Authenticate": "Bearer"},
            )
            return False
        auth = auth_headers[0].strip()
        parts = auth.split(None, 1)
        if len(parts) != 2 or parts[0].lower() != "bearer":
            self._send_error_json(
                HTTPStatus.UNAUTHORIZED,
                "Missing or malformed Bearer token.",
                "authentication_error",
                extra_headers={"WWW-Authenticate": "Bearer"},
            )
            return False
        if not hmac.compare_digest(
            parts[1].encode("utf-8"), expected.encode("utf-8")
        ):
            self._send_error_json(
                HTTPStatus.UNAUTHORIZED,
                "Invalid Bearer token.",
                "authentication_error",
                extra_headers={"WWW-Authenticate": "Bearer"},
            )
            return False
        return True

    def _read_bounded_json_body(self) -> dict[str, Any]:
        """Reads and parses a JSON object body capped at MAX_BODY_BYTES."""
        ct_headers = self.headers.get_all("Content-Type") or []
        if len(ct_headers) != 1:
            raise BridgeError(
                HTTPStatus.UNSUPPORTED_MEDIA_TYPE,
                "Use Content-Type: application/json.",
            )
        media_type = ct_headers[0].split(";", 1)[0].strip().lower()
        if media_type != "application/json":
            raise BridgeError(
                HTTPStatus.UNSUPPORTED_MEDIA_TYPE,
                "Use Content-Type: application/json.",
            )
        if self.headers.get("Transfer-Encoding") is not None:
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                "Transfer-Encoding is not supported; provide Content-Length.",
            )
        cl_headers = self.headers.get_all("Content-Length") or []
        if len(cl_headers) > 1 or any("," in value for value in cl_headers):
            self._body_consumed = False
            self.close_connection = True
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                "Multiple Content-Length headers are not allowed.",
            )
        raw_len = cl_headers[0] if cl_headers else None
        if raw_len is None:
            raise BridgeError(
                HTTPStatus.LENGTH_REQUIRED,
                "Content-Length header is required.",
            )
        raw_stripped = raw_len.strip()
        if raw_stripped.startswith("-") and raw_stripped[1:].isdigit():
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                "Invalid negative Content-Length.",
            )
        if not raw_stripped.isascii() or not raw_stripped.isdigit():
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                "Invalid Content-Length header.",
            )
        content_length = int(raw_stripped)
        if content_length > MAX_BODY_BYTES:
            raise BridgeError(
                HTTPStatus.REQUEST_ENTITY_TOO_LARGE,
                f"Request body exceeds {MAX_BODY_BYTES} bytes.",
            )
        try:
            raw = self.rfile.read(content_length)
        except (TimeoutError, socket.timeout) as exc:
            self.close_connection = True
            raise BridgeError(
                HTTPStatus.REQUEST_TIMEOUT,
                "Request body read timed out.",
                "timeout",
            ) from exc
        if len(raw) != content_length:
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                "Incomplete request body.",
            )
        self._body_consumed = True
        if len(raw) > MAX_BODY_BYTES:
            raise BridgeError(
                HTTPStatus.REQUEST_ENTITY_TOO_LARGE,
                f"Request body exceeds {MAX_BODY_BYTES} bytes.",
            )
        try:
            parsed = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, ValueError, RecursionError) as exc:
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                "Request body must be valid UTF-8 JSON.",
            ) from exc
        if not isinstance(parsed, dict):
            raise BridgeError(
                HTTPStatus.BAD_REQUEST,
                "Request body must be a JSON object.",
            )
        return parsed

    def do_GET(self) -> None:  # noqa: N802
        if not self._check_transport_guards():
            return
        path = urllib_parse.urlsplit(self.path).path
        if path == "/health":
            cfg = self.server.config
            detected = {
                name: (resolve_cli_binary(name) is not None)
                for name in ORDERED_BACKENDS
            }
            available = {
                name: detected[name]
                for name in ("claude", "agy", "codex", "gemini")
            }
            available["ollama"] = True
            self._send_json(
                HTTPStatus.OK,
                {
                    "status": "ok",
                    "host": cfg.host,
                    "port": self.server.server_address[1],
                    "auth_required": bool(cfg.expected_token),
                    "backends": list(ORDERED_BACKENDS),
                    "detected_binaries": detected,
                    "available_clis": available,
                    "max_body_bytes": MAX_BODY_BYTES,
                    "max_prompt_chars": MAX_PROMPT_CHARS,
                },
            )
            return
        if path == "/v1/models":
            if not self._check_bearer_auth():
                return
            self._send_json(
                HTTPStatus.OK,
                {
                    "object": "list",
                    "data": [
                        {
                            "id": name,
                            "object": "model",
                            "owned_by": "local_bridge",
                        }
                        for name in ORDERED_BACKENDS
                    ],
                },
            )
            return
        self._send_error_json(HTTPStatus.NOT_FOUND, "Not found.", "not_found")

    def do_POST(self) -> None:  # noqa: N802
        if not self._check_transport_guards():
            return
        path = urllib_parse.urlsplit(self.path).path
        if path != "/v1/chat/completions":
            self._send_error_json(HTTPStatus.NOT_FOUND, "Not found.", "not_found")
            return
        if not self._check_bearer_auth():
            return
        try:
            body = self._read_bounded_json_body()
            backend, submodel = parse_model_spec(
                body.get("model"),
                default_backend=self.server.config.default_backend,
            )
            messages, prompt = normalize_messages(body.get("messages"))
            max_tokens_raw = body.get("max_tokens")
            max_tokens = (
                max(16, min(4096, int(max_tokens_raw)))
                if isinstance(max_tokens_raw, int) and not isinstance(max_tokens_raw, bool)
                else None
            )
            temp_raw = body.get("temperature")
            temperature = (
                max(0.0, min(2.0, float(temp_raw)))
                if isinstance(temp_raw, (int, float)) and not isinstance(temp_raw, bool)
                else None
            )
        except BridgeError as exc:
            self._send_error_json(exc.status, exc.message, exc.error_type)
            return

        if not self.server.semaphore.acquire(blocking=False):
            self._send_error_json(
                HTTPStatus.TOO_MANY_REQUESTS,
                "Bridge busy: too many concurrent requests.",
                "rate_limit_error",
            )
            return
        try:
            if backend == "ollama":
                reply_text = run_ollama_backend(
                    self.server.config,
                    submodel,
                    messages,
                    max_tokens,
                    temperature,
                )
            else:
                reply_text = run_cli_backend(
                    self.server.config,
                    backend,
                    submodel,
                    prompt,
                )
        except BridgeError as exc:
            self._send_error_json(exc.status, exc.message, exc.error_type)
            return
        finally:
            self.server.semaphore.release()

        model_id = f"{backend}:{submodel}" if submodel else backend
        self._send_json(HTTPStatus.OK, _format_completion(model_id, reply_text))

    def do_OPTIONS(self) -> None:  # noqa: N802
        if not self._check_transport_guards():
            return
        self._send_error_json(
            HTTPStatus.METHOD_NOT_ALLOWED,
            "Method not allowed.",
            "invalid_request_error",
        )


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    """Parses command-line flags for the local AI bridge."""
    parser = argparse.ArgumentParser(
        description=(
            "Loopback-only OpenAI-compatible local AI bridge for crystalminer "
            "(supports claude, agy, codex, gemini CLIs and local ollama)."
        )
    )
    parser.add_argument(
        "--host",
        default=DEFAULT_HOST,
        help=f"Loopback host to bind (default: {DEFAULT_HOST}; allowed: 127.0.0.1, localhost, ::1).",
    )
    parser.add_argument(
        "--port",
        type=int,
        default=DEFAULT_PORT,
        help=f"TCP port to listen on (default: {DEFAULT_PORT}).",
    )
    parser.add_argument(
        "--default-backend",
        default=DEFAULT_BACKEND,
        choices=ORDERED_BACKENDS,
        help=f"Fallback backend when request omits model (default: {DEFAULT_BACKEND}).",
    )
    parser.add_argument(
        "--timeout",
        type=int,
        default=DEFAULT_TIMEOUT_SECONDS,
        help=(
            f"Per-request timeout in seconds, clamped to "
            f"{MIN_TIMEOUT_SECONDS}..{MAX_TIMEOUT_SECONDS} "
            f"(default: {DEFAULT_TIMEOUT_SECONDS})."
        ),
    )
    parser.add_argument(
        "--max-concurrency",
        type=int,
        default=DEFAULT_MAX_CONCURRENCY,
        help=(
            f"Max concurrent backend requests, clamped to "
            f"1..{MAX_CONCURRENCY_LIMIT} (default: {DEFAULT_MAX_CONCURRENCY})."
        ),
    )
    parser.add_argument(
        "--token-env",
        default=DEFAULT_TOKEN_ENV,
        help=(
            f"Environment variable holding optional Bearer token "
            f"(default: {DEFAULT_TOKEN_ENV})."
        ),
    )
    parser.add_argument(
        "--ollama-url",
        default=DEFAULT_OLLAMA_URL,
        help=f"Loopback Ollama Chat Completions URL (default: {DEFAULT_OLLAMA_URL}).",
    )
    parser.add_argument(
        "--ollama-model",
        default=DEFAULT_OLLAMA_MODEL,
        help=f"Default Ollama model when 'ollama' has no submodel (default: {DEFAULT_OLLAMA_MODEL}).",
    )
    return parser.parse_args(argv)


def build_config_from_args(args: argparse.Namespace) -> BridgeConfig:
    """Validates parsed CLI arguments and constructs a BridgeConfig."""
    host = validate_bind_host(args.host)
    ollama_url = validate_loopback_url(args.ollama_url)
    if not (1 <= args.port <= 65535):
        raise ValueError(f"Port must be between 1 and 65535, got {args.port}")
    timeout = max(MIN_TIMEOUT_SECONDS, min(MAX_TIMEOUT_SECONDS, args.timeout))
    max_concurrency = max(1, min(MAX_CONCURRENCY_LIMIT, args.max_concurrency))
    token_env = (args.token_env or DEFAULT_TOKEN_ENV).strip()
    expected_token = os.environ.get(token_env, "").strip()
    return BridgeConfig(
        host=host,
        port=args.port,
        default_backend=args.default_backend,
        timeout=timeout,
        max_concurrency=max_concurrency,
        token_env=token_env,
        expected_token=expected_token,
        ollama_url=ollama_url,
        default_ollama_model=args.ollama_model,
    )


def main(argv: list[str] | None = None) -> int:
    """CLI entry point for running the local AI bridge."""
    args = parse_args(argv)
    try:
        config = build_config_from_args(args)
        server = BridgeHTTPServer(config)
    except ValueError as exc:
        sys.stderr.write(f"error: {exc}\n")
        return 2
    auth_mode = f"bearer ({config.token_env})" if config.expected_token else "open (loopback only)"
    sys.stderr.write(
        f"[ai_bridge] Listening on http://{config.host}:{config.port}/v1 "
        f"(default={config.default_backend}, timeout={config.timeout}s, "
        f"concurrency={config.max_concurrency}, auth={auth_mode})\n"
    )
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
