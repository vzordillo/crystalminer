"""Unit and integration tests for tools/ai_bridge.py."""

from __future__ import annotations

import io
import http.client
import json
import os
from pathlib import Path
import re
import signal
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))

import ai_bridge  # noqa: E402


class _FakeSocket:
    """In-memory socket adapter exercising BridgeRequestHandler over HTTP/1.1 bytes."""

    def __init__(self, raw_request: bytes) -> None:
        self._rfile = io.BytesIO(raw_request)
        self._wfile = io.BytesIO()
        self.timeout: float | None = None

    def settimeout(self, timeout: float | None) -> None:
        self.timeout = timeout

    def makefile(self, mode: str, *_args: object, **_kwargs: object) -> io.BytesIO:
        if "r" in mode:
            return self._rfile
        return self._wfile

    def sendall(self, data: bytes) -> None:
        self._wfile.write(data)

    def close(self) -> None:
        pass

    def response_bytes(self) -> bytes:
        return self._wfile.getvalue()


class _BridgeHarness:
    """In-process HTTP/1.1 test harness for BridgeRequestHandler (no TCP port needed)."""

    def __init__(self, config: ai_bridge.BridgeConfig) -> None:
        ai_bridge.validate_bind_host(config.host)
        ai_bridge.validate_loopback_url(config.ollama_url)
        self.config = config
        self.port = config.port or 8787
        self.server_address = (config.host, self.port)
        self.semaphore = threading.BoundedSemaphore(config.max_concurrency)

    def request(
        self,
        method: str,
        path: str,
        body: bytes | None = None,
        headers: dict[str, str] | None = None,
    ) -> tuple[int, dict[str, str], dict[str, object]]:
        req_headers = {"Host": f"127.0.0.1:{self.port}", "Connection": "close"}
        if headers:
            req_headers.update(headers)
        if body is not None and "Content-Length" not in req_headers:
            req_headers["Content-Length"] = str(len(body))
        lines = [f"{method} {path} HTTP/1.1"]
        for key, value in req_headers.items():
            lines.append(f"{key}: {value}")
        raw = ("\r\n".join(lines) + "\r\n\r\n").encode("latin-1") + (body or b"")
        sock = _FakeSocket(raw)
        with mock.patch("sys.stderr", new_callable=io.StringIO):
            ai_bridge.BridgeRequestHandler(sock, ("127.0.0.1", 54321), self)
        raw_resp = sock.response_bytes()
        head, _, payload_bytes = raw_resp.partition(b"\r\n\r\n")
        head_lines = head.decode("latin-1").split("\r\n")
        status_code = int(head_lines[0].split(" ", 2)[1])
        resp_headers: dict[str, str] = {}
        for line in head_lines[1:]:
            if ":" in line:
                k, v = line.split(":", 1)
                resp_headers[k.strip().lower()] = v.strip()
        payload = json.loads(payload_bytes.decode("utf-8"))
        return status_code, resp_headers, payload


class AiBridgeSecurityTests(unittest.TestCase):
    """Tests security boundaries, validation, and OpenAI response shapes."""

    def test_loopback_host_restriction(self) -> None:
        for allowed in ("127.0.0.1", "localhost", "::1", " LOCALHOST "):
            self.assertIn(
                ai_bridge.validate_bind_host(allowed),
                ai_bridge.ALLOWED_BIND_HOSTS,
            )
        for forbidden in ("0.0.0.0", "::", "192.168.1.10", "example.com", ""):
            with self.assertRaises(ValueError):
                ai_bridge.validate_bind_host(forbidden)
            with self.assertRaises(ValueError):
                ai_bridge.BridgeHTTPServer(
                    ai_bridge.BridgeConfig(host=forbidden, port=0)
                )
        # Non-loopback upstream Ollama URL is also refused.
        with self.assertRaises(ValueError):
            ai_bridge.validate_loopback_url("http://10.0.0.5:11434/v1/chat/completions")
        # CLI main returns exit code 2 on non-loopback --host.
        with mock.patch("sys.stderr", new_callable=io.StringIO):
            rc = ai_bridge.main(["--host", "0.0.0.0"])
        self.assertEqual(rc, 2)

    def test_host_origin_sec_fetch_site_and_no_wildcard_cors(self) -> None:
        bridge = _BridgeHarness(ai_bridge.BridgeConfig(host="127.0.0.1", port=8787))

        # Valid loopback health check: 200 and no Access-Control-Allow-Origin.
        status, headers, body = bridge.request("GET", "/health")
        self.assertEqual(status, 200)
        self.assertEqual(body["status"], "ok")
        self.assertNotIn("access-control-allow-origin", headers)

        # DNS-rebinding Host header rejected with 403.
        status, headers, _ = bridge.request(
            "GET", "/health", headers={"Host": "evil.example:8787"}
        )
        self.assertEqual(status, 403)
        self.assertNotIn("access-control-allow-origin", headers)

        # Missing Host header rejected with 403.
        status, _, _ = bridge.request("GET", "/health", headers={"Host": ""})
        self.assertEqual(status, 403)

        # Bracketed IPv6 loopback Host accepted.
        status, _, _ = bridge.request("GET", "/health", headers={"Host": "[::1]:8787"})
        self.assertEqual(status, 200)

        # Cross-site Sec-Fetch-Site rejected with 403.
        for bad_site in ("cross-site", "same-site"):
            status, _, _ = bridge.request(
                "GET", "/health", headers={"Sec-Fetch-Site": bad_site}
            )
            self.assertEqual(status, 403, f"expected 403 for {bad_site}")

        # Non-loopback Origin rejected with 403.
        for bad_origin in (
            "https://attacker.example",
            "http://192.168.1.5:8080",
            "http://127.0.0.1.evil.example",
            "null",
        ):
            status, _, _ = bridge.request(
                "GET", "/v1/models", headers={"Origin": bad_origin}
            )
            self.assertEqual(status, 403, f"expected 403 for {bad_origin}")

        # Loopback Origin + same-origin Sec-Fetch-Site succeeds, no wildcard CORS.
        status, headers, models = bridge.request(
            "GET",
            "/v1/models",
            headers={
                "Origin": "http://localhost:8787",
                "Sec-Fetch-Site": "same-origin",
            },
        )
        self.assertEqual(status, 200)
        self.assertNotIn("access-control-allow-origin", headers)
        self.assertEqual(models["object"], "list")

        # OPTIONS does not emit Access-Control-Allow-Origin: *.
        status, headers, _ = bridge.request("OPTIONS", "/v1/chat/completions")
        self.assertEqual(status, 405)
        self.assertNotIn("access-control-allow-origin", headers)

    def test_invalid_model_and_flag_injection_returns_400(self) -> None:
        bridge = _BridgeHarness(ai_bridge.BridgeConfig(host="127.0.0.1", port=8787))
        bad_models = [
            "bash",
            "python3",
            "claude:--dangerously-skip-permissions",
            "claude:-p",
            "agy:--dangerously-skip-permissions",
            "agy:-p",
            "agy:--mode=auto",
            "codex:--sandbox=danger-full-access",
            "gemini:-y",
            "claude:model;id",
            "claude:model with spaces",
            "claude:",
            "agy:",
            "claude:" + ("a" * 81),
            123,
        ]
        for bad_model in bad_models:
            payload = json.dumps(
                {
                    "model": bad_model,
                    "messages": [{"role": "user", "content": "Hello"}],
                }
            ).encode("utf-8")
            status, _, body = bridge.request(
                "POST",
                "/v1/chat/completions",
                body=payload,
                headers={"Content-Type": "application/json"},
            )
            self.assertEqual(status, 400, f"model={bad_model!r} body={body}")

    def test_body_size_limit_returns_413_and_prompt_cap_returns_400(self) -> None:
        self.assertEqual(ai_bridge.MAX_BODY_BYTES, 131072)
        self.assertEqual(ai_bridge.MAX_PROMPT_CHARS, 64000)
        bridge = _BridgeHarness(ai_bridge.BridgeConfig(host="127.0.0.1", port=8787))

        # A real 25,000-char Luanti tutor.lua prompt succeeds with HTTP 200.
        captured_prompts: list[str] = []

        def fake_large_run(argv, **kwargs):  # type: ignore[no-untyped-def]
            captured_prompts.append(str(kwargs["input_text"]))
            return subprocess.CompletedProcess(
                args=argv, returncode=0, stdout="Large prompt handled.", stderr=""
            )

        large_payload = json.dumps(
            {
                "model": "claude:sonnet",
                "messages": [
                    {"role": "system", "content": "S" * 24500},
                    {"role": "user", "content": "U" * 500},
                ],
            }
        ).encode("utf-8")
        self.assertGreater(len(large_payload), 25000)
        self.assertLess(len(large_payload), ai_bridge.MAX_BODY_BYTES)
        with (
            mock.patch("ai_bridge.resolve_cli_binary", return_value="/usr/local/bin/claude"),
            mock.patch("ai_bridge._run_cli_process", side_effect=fake_large_run),
        ):
            status, _, data = bridge.request(
                "POST",
                "/v1/chat/completions",
                body=large_payload,
                headers={"Content-Type": "application/json"},
            )
        self.assertEqual(status, 200, f"25k prompt should pass: {data}")
        self.assertEqual(len(captured_prompts), 1)
        self.assertGreater(len(captured_prompts[0]), 25000)
        self.assertEqual(data["choices"][0]["message"]["content"], "Large prompt handled.")

        # A real 25,000-char Luanti tutor.lua prompt also succeeds on agy via --print=<prompt>.
        captured_agy_argv: list[list[str]] = []

        def fake_large_agy_run(argv, **kwargs):  # type: ignore[no-untyped-def]
            captured_agy_argv.append(list(argv))
            self.assertEqual(kwargs["input_text"], "")
            return subprocess.CompletedProcess(
                args=argv, returncode=0, stdout="Large agy prompt handled.", stderr=""
            )

        large_agy_payload = json.dumps(
            {
                "model": "agy:gemini-4-hydrogen-low",
                "messages": [
                    {"role": "system", "content": "S" * 24500},
                    {"role": "user", "content": "U" * 500},
                ],
            }
        ).encode("utf-8")
        with (
            mock.patch("ai_bridge.resolve_cli_binary", return_value="/usr/local/bin/agy"),
            mock.patch("ai_bridge._run_cli_process", side_effect=fake_large_agy_run),
        ):
            status, _, data = bridge.request(
                "POST",
                "/v1/chat/completions",
                body=large_agy_payload,
                headers={"Content-Type": "application/json"},
            )
        self.assertEqual(status, 200, f"25k agy prompt should pass: {data}")
        self.assertEqual(len(captured_agy_argv), 1)
        self.assertTrue(captured_agy_argv[0][-1].startswith("--print="))
        self.assertGreater(len(captured_agy_argv[0][-1]), 25000)
        self.assertEqual(data["choices"][0]["message"]["content"], "Large agy prompt handled.")

        oversized = b"{" + (b" " * (ai_bridge.MAX_BODY_BYTES + 10)) + b"}"
        status, _, _ = bridge.request(
            "POST",
            "/v1/chat/completions",
            body=oversized,
            headers={"Content-Type": "application/json"},
        )
        self.assertEqual(status, 413)

        too_long_prompt = json.dumps(
            {
                "model": "claude",
                "messages": [{"role": "user", "content": "x" * 64050}],
            }
        ).encode("utf-8")
        self.assertLess(len(too_long_prompt), ai_bridge.MAX_BODY_BYTES)
        status, _, body = bridge.request(
            "POST",
            "/v1/chat/completions",
            body=too_long_prompt,
            headers={"Content-Type": "application/json"},
        )
        self.assertEqual(status, 400)
        self.assertIn("64000", str(body))

    def test_bearer_token_enforcement_401_and_200(self) -> None:
        secret = "bridge-secret-token-value"
        bridge = _BridgeHarness(
            ai_bridge.BridgeConfig(
                host="127.0.0.1", port=8787, expected_token=secret
            )
        )
        # Missing token -> 401 on /v1/models and /v1/chat/completions.
        status, _, _ = bridge.request("GET", "/v1/models")
        self.assertEqual(status, 401)
        status, _, _ = bridge.request(
            "POST",
            "/v1/chat/completions",
            body=b'{"model":"claude","messages":[{"role":"user","content":"hi"}]}',
            headers={"Content-Type": "application/json"},
        )
        self.assertEqual(status, 401)

        # Wrong token -> 401.
        status, _, _ = bridge.request(
            "GET",
            "/v1/models",
            headers={"Authorization": "Bearer wrong-token"},
        )
        self.assertEqual(status, 401)

        # Correct token -> 200.
        status, _, models = bridge.request(
            "GET",
            "/v1/models",
            headers={"Authorization": f"Bearer {secret}"},
        )
        self.assertEqual(status, 200)
        self.assertEqual(len(models["data"]), 5)
        self.assertIn("agy", [entry["id"] for entry in models["data"]])

    def test_cli_subprocesses_use_empty_temp_cwd_shell_false_and_tool_disabled_flags(
        self,
    ) -> None:
        bridge = _BridgeHarness(
            ai_bridge.BridgeConfig(
                host="127.0.0.1",
                port=8787,
                token_env="CRYSTALMINER_BRIDGE_TOKEN",
                expected_token="top-secret",
            )
        )
        recorded_calls: list[dict[str, object]] = []

        def fake_run(argv, **kwargs):  # type: ignore[no-untyped-def]
            cwd = kwargs["cwd"]
            self.assertTrue(os.path.isdir(cwd))
            self.assertEqual(os.listdir(cwd), [], "temp cwd must be empty")
            self.assertTrue(
                Path(cwd).name.startswith("cm_ai_bridge_"),
                f"unexpected cwd {cwd}",
            )
            self.assertNotEqual(Path(cwd).resolve(), REPO_ROOT.resolve())
            self.assertNotIn("CRYSTALMINER_BRIDGE_TOKEN", kwargs["env"])
            recorded_calls.append({"argv": list(argv), "input": kwargs["input_text"], "cwd": cwd})
            # For codex with -o <output_path>, simulate writing the clean final reply to file.
            if "-o" in argv:
                out_path = argv[argv.index("-o") + 1]
                self.assertEqual(Path(out_path).parent.resolve(), Path(cwd).resolve())
                Path(out_path).write_text("A mirror swaps left and right.\n", encoding="utf-8")
                return subprocess.CompletedProcess(
                    args=argv, returncode=0, stdout="[codex noisy log banner]\n", stderr=""
                )
            return subprocess.CompletedProcess(
                args=argv, returncode=0, stdout="A mirror swaps left and right.\n", stderr=""
            )

        def fake_resolve(backend: str) -> str:
            return f"/opt/bin/{backend}"

        cases = [
            (
                "claude",
                lambda _cwd: [
                    "/opt/bin/claude",
                    "-p",
                    "--tools",
                    "",
                    "--no-session-persistence",
                    "--output-format",
                    "text",
                ],
            ),
            (
                "claude:opus",
                lambda _cwd: [
                    "/opt/bin/claude",
                    "-p",
                    "--tools",
                    "",
                    "--no-session-persistence",
                    "--output-format",
                    "text",
                    "--model",
                    "opus",
                ],
            ),
            (
                "agy",
                lambda _cwd: [
                    "/opt/bin/agy",
                    "--output-format",
                    "text",
                    "--mode",
                    "plan",
                    "--sandbox",
                    "--disable-slash-commands",
                    "--print-timeout",
                    "45s",
                    "--print=[SYSTEM]\nBe concise.\n\n[USER]\nWhat is a mirror plane?\n\n[ASSISTANT]\n",
                ],
            ),
            (
                "agy:gemini-4-hydrogen-low",
                lambda _cwd: [
                    "/opt/bin/agy",
                    "--output-format",
                    "text",
                    "--mode",
                    "plan",
                    "--sandbox",
                    "--disable-slash-commands",
                    "--print-timeout",
                    "45s",
                    "--model",
                    "gemini-4-hydrogen-low",
                    "--print=[SYSTEM]\nBe concise.\n\n[USER]\nWhat is a mirror plane?\n\n[ASSISTANT]\n",
                ],
            ),
            (
                "agy:claude-sonnet-5-5-low",
                lambda _cwd: [
                    "/opt/bin/agy",
                    "--output-format",
                    "text",
                    "--mode",
                    "plan",
                    "--sandbox",
                    "--disable-slash-commands",
                    "--print-timeout",
                    "45s",
                    "--model",
                    "claude-sonnet-5-5-low",
                    "--print=[SYSTEM]\nBe concise.\n\n[USER]\nWhat is a mirror plane?\n\n[ASSISTANT]\n",
                ],
            ),
            (
                "codex",
                lambda cwd: [
                    "/opt/bin/codex",
                    "exec",
                    "--sandbox",
                    "read-only",
                    "--skip-git-repo-check",
                    "--ephemeral",
                    "--color",
                    "never",
                    "-o",
                    os.path.join(cwd, "codex_last_message.txt"),
                    "-",
                ],
            ),
            (
                "codex:o4-mini",
                lambda cwd: [
                    "/opt/bin/codex",
                    "exec",
                    "--sandbox",
                    "read-only",
                    "--skip-git-repo-check",
                    "--ephemeral",
                    "--color",
                    "never",
                    "-o",
                    os.path.join(cwd, "codex_last_message.txt"),
                    "-m",
                    "o4-mini",
                    "-",
                ],
            ),
            (
                "gemini",
                lambda _cwd: [
                    "/opt/bin/gemini",
                    "--output-format",
                    "text",
                    "--approval-mode",
                    "plan",
                    "--skip-trust",
                    "-p",
                    "",
                ],
            ),
            (
                "gemini:gemini-2.5-flash",
                lambda _cwd: [
                    "/opt/bin/gemini",
                    "--output-format",
                    "text",
                    "--approval-mode",
                    "plan",
                    "--skip-trust",
                    "-m",
                    "gemini-2.5-flash",
                    "-p",
                    "",
                ],
            ),
        ]

        with (
            mock.patch.dict(os.environ, {"CRYSTALMINER_BRIDGE_TOKEN": "top-secret"}),
            mock.patch("ai_bridge.resolve_cli_binary", side_effect=fake_resolve),
            mock.patch("ai_bridge._run_cli_process", side_effect=fake_run),
        ):
            for model_spec, expected_argv_fn in cases:
                recorded_calls.clear()
                payload = json.dumps(
                    {
                        "model": model_spec,
                        "messages": [
                            {"role": "system", "content": "Be concise."},
                            {"role": "user", "content": "What is a mirror plane?"},
                        ],
                    }
                ).encode("utf-8")
                status, _, data = bridge.request(
                    "POST",
                    "/v1/chat/completions",
                    body=payload,
                    headers={
                        "Content-Type": "application/json",
                        "Authorization": "Bearer top-secret",
                    },
                )
                self.assertEqual(status, 200, f"{model_spec}: {data}")
                self.assertEqual(len(recorded_calls), 1)
                call = recorded_calls[0]
                self.assertEqual(call["argv"], expected_argv_fn(str(call["cwd"])))
                if model_spec.startswith("agy"):
                    self.assertEqual(call["input"], "")
                    self.assertIn("What is a mirror plane?", str(call["argv"][-1]))
                else:
                    self.assertIn("What is a mirror plane?", str(call["input"]))
                # Temp directory (and any codex output file inside it) must be cleaned up.
                self.assertFalse(os.path.exists(str(call["cwd"])))
                # OpenAI response schema checks.
                self.assertEqual(data["object"], "chat.completion")
                self.assertEqual(data["model"], model_spec)
                self.assertTrue(str(data["id"]).startswith("chatcmpl-"))
                self.assertIsInstance(data["created"], int)
                choices = data["choices"]
                self.assertIsInstance(choices, list)
                self.assertEqual(choices[0]["finish_reason"], "stop")
                self.assertEqual(choices[0]["message"]["role"], "assistant")
                self.assertEqual(
                    choices[0]["message"]["content"],
                    "A mirror swaps left and right.",
                )

    def test_codex_falls_back_to_stdout_when_output_file_empty(self) -> None:
        bridge = _BridgeHarness(ai_bridge.BridgeConfig(host="127.0.0.1", port=8787))

        def fake_codex_empty_file(argv, **kwargs):  # type: ignore[no-untyped-def]
            out_path = argv[argv.index("-o") + 1]
            Path(out_path).write_text("   \n", encoding="utf-8")
            return subprocess.CompletedProcess(
                args=argv, returncode=0, stdout="Fallback stdout reply.\n", stderr=""
            )

        payload = json.dumps(
            {
                "model": "codex",
                "messages": [{"role": "user", "content": "Hi"}],
            }
        ).encode("utf-8")
        with (
            mock.patch("ai_bridge.resolve_cli_binary", return_value="/opt/bin/codex"),
            mock.patch("ai_bridge._run_cli_process", side_effect=fake_codex_empty_file),
        ):
            status, _, data = bridge.request(
                "POST",
                "/v1/chat/completions",
                body=payload,
                headers={"Content-Type": "application/json"},
            )
        self.assertEqual(status, 200)
        self.assertEqual(data["choices"][0]["message"]["content"], "Fallback stdout reply.")

    def test_resolve_cli_binary_and_health_detected_binaries(self) -> None:
        with tempfile.TemporaryDirectory(prefix="cm_bin_test_") as tmp:
            bin_dir = Path(tmp) / "local_bin"
            bin_dir.mkdir()
            # Executable claude and agy binaries in fallback dir.
            claude_bin = bin_dir / "claude"
            claude_bin.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
            claude_bin.chmod(stat.S_IRWXU)
            agy_bin = bin_dir / "agy"
            agy_bin.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
            agy_bin.chmod(stat.S_IRWXU)
            # Non-executable codex file must be ignored.
            codex_nonexec = bin_dir / "codex"
            codex_nonexec.write_text("not executable", encoding="utf-8")
            codex_nonexec.chmod(stat.S_IRUSR | stat.S_IWUSR)
            # Directory named gemini must be ignored.
            (bin_dir / "gemini").mkdir()

            with (
                mock.patch("ai_bridge.shutil.which", return_value=None),
                mock.patch.object(ai_bridge, "FALLBACK_BIN_DIRS", (str(bin_dir),)),
            ):
                self.assertEqual(ai_bridge.resolve_cli_binary("claude"), str(claude_bin))
                self.assertEqual(ai_bridge.resolve_cli_binary("agy"), str(agy_bin))
                self.assertIsNone(ai_bridge.resolve_cli_binary("codex"))
                self.assertIsNone(ai_bridge.resolve_cli_binary("gemini"))
                self.assertIsNone(ai_bridge.resolve_cli_binary("ollama"))
                self.assertIsNone(ai_bridge.resolve_cli_binary("bash"))

                bridge = _BridgeHarness(
                    ai_bridge.BridgeConfig(
                        host="127.0.0.1",
                        port=8787,
                        expected_token="secret-never-in-health",
                    )
                )
                status, _, health = bridge.request("GET", "/health")
                self.assertEqual(status, 200)
                self.assertEqual(
                    health["detected_binaries"],
                    {
                        "claude": True,
                        "agy": True,
                        "codex": False,
                        "gemini": False,
                        "ollama": False,
                    },
                )
                self.assertEqual(
                    health["available_clis"],
                    {
                        "claude": True,
                        "agy": True,
                        "codex": False,
                        "gemini": False,
                        "ollama": True,
                    },
                )
                self.assertEqual(health["max_body_bytes"], 131072)
                self.assertEqual(health["max_prompt_chars"], 64000)
                # Verify zero path or credential leakage in /health.
                serialized = json.dumps(health)
                self.assertNotIn(str(bin_dir), serialized)
                self.assertNotIn("secret-never-in-health", serialized)
                for val in health["detected_binaries"].values():
                    self.assertIsInstance(val, bool)

            # shutil.which hit takes precedence over fallback dirs when executable.
            which_bin = Path(tmp) / "which_gemini"
            which_bin.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
            which_bin.chmod(stat.S_IRWXU)
            with (
                mock.patch("ai_bridge.shutil.which", return_value=str(which_bin)),
                mock.patch.object(ai_bridge, "FALLBACK_BIN_DIRS", (str(bin_dir),)),
            ):
                self.assertEqual(ai_bridge.resolve_cli_binary("gemini"), str(which_bin))

    def test_ollama_uses_direct_stdlib_http_without_subprocess(self) -> None:
        bridge = _BridgeHarness(ai_bridge.BridgeConfig(host="127.0.0.1", port=8787))
        captured: dict[str, object] = {}

        class _FakeResponse:
            def __enter__(self) -> _FakeResponse:
                return self

            def __exit__(self, *args: object) -> None:
                return None

            def read(self, _limit: int = -1) -> bytes:
                return json.dumps(
                    {
                        "choices": [
                            {
                                "message": {
                                    "role": "assistant",
                                    "content": "Crystals have 1, 2, 3, 4 or 6-fold axes.",
                                }
                            }
                        ]
                    }
                ).encode("utf-8")

        def fake_urlopen(req, timeout=None):  # type: ignore[no-untyped-def]
            captured["url"] = req.full_url
            captured["body"] = json.loads(req.data.decode("utf-8"))
            captured["timeout"] = timeout
            return _FakeResponse()

        with (
            mock.patch("ai_bridge._ollama_open", side_effect=fake_urlopen),
            mock.patch(
                "ai_bridge._run_cli_process",
                side_effect=AssertionError("ollama must not invoke subprocess"),
            ),
        ):
            payload = json.dumps(
                {
                    "model": "ollama:llama3.2:latest",
                    "messages": [{"role": "user", "content": "Allowed axes?"}],
                    "max_tokens": 200,
                    "temperature": 0.2,
                }
            ).encode("utf-8")
            status, _, data = bridge.request(
                "POST",
                "/v1/chat/completions",
                body=payload,
                headers={"Content-Type": "application/json"},
            )
        self.assertEqual(status, 200)
        self.assertEqual(captured["url"], "http://127.0.0.1:11434/v1/chat/completions")
        self.assertEqual(captured["body"]["model"], "llama3.2:latest")
        self.assertEqual(
            data["choices"][0]["message"]["content"],
            "Crystals have 1, 2, 3, 4 or 6-fold axes.",
        )

    def test_concurrency_semaphore_returns_429_when_saturated(self) -> None:
        bridge = _BridgeHarness(
            ai_bridge.BridgeConfig(host="127.0.0.1", port=8787, max_concurrency=1)
        )
        entered = threading.Event()
        release = threading.Event()

        def slow_run(argv, **kwargs):  # type: ignore[no-untyped-def]
            entered.set()
            release.wait(timeout=5)
            return subprocess.CompletedProcess(
                args=argv, returncode=0, stdout="Done.", stderr=""
            )

        with mock.patch("ai_bridge._run_cli_process", side_effect=slow_run):
            payload = json.dumps(
                {
                    "model": "claude",
                    "messages": [{"role": "user", "content": "Slow question"}],
                }
            ).encode("utf-8")
            first_result: list[int] = []

            def run_first() -> None:
                st, _, _ = bridge.request(
                    "POST",
                    "/v1/chat/completions",
                    body=payload,
                    headers={"Content-Type": "application/json"},
                )
                first_result.append(st)

            worker = threading.Thread(target=run_first)
            worker.start()
            self.assertTrue(entered.wait(timeout=3))
            status2, _, _ = bridge.request(
                "POST",
                "/v1/chat/completions",
                body=payload,
                headers={"Content-Type": "application/json"},
            )
            self.assertEqual(status2, 429)
            release.set()
            worker.join(timeout=3)
            self.assertEqual(first_result, [200])

    def test_backend_errors_map_to_502_503_504_without_leaking_secrets(self) -> None:
        secret = "super-secret-bridge-token"
        bridge = _BridgeHarness(
            ai_bridge.BridgeConfig(
                host="127.0.0.1", port=8787, expected_token=secret
            )
        )
        payload = json.dumps(
            {
                "model": "claude",
                "messages": [{"role": "user", "content": "Hello"}],
            }
        ).encode("utf-8")
        auth_headers = {
            "Content-Type": "application/json",
            "Authorization": f"Bearer {secret}",
        }

        for backend_model in ("claude", "agy:gemini-4-hydrogen-low"):
            model_payload = json.dumps(
                {
                    "model": backend_model,
                    "messages": [{"role": "user", "content": "Hello"}],
                }
            ).encode("utf-8")
            with mock.patch("ai_bridge._run_cli_process", side_effect=FileNotFoundError):
                status, _, body = bridge.request(
                    "POST", "/v1/chat/completions", body=model_payload, headers=auth_headers
                )
                self.assertEqual(status, 503)
                self.assertNotIn(secret, json.dumps(body))

            with mock.patch(
                "ai_bridge._run_cli_process",
                side_effect=subprocess.TimeoutExpired(cmd=[backend_model], timeout=45),
            ):
                status, _, body = bridge.request(
                    "POST", "/v1/chat/completions", body=model_payload, headers=auth_headers
                )
                self.assertEqual(status, 504)
                self.assertNotIn(secret, json.dumps(body))

            with mock.patch(
                "ai_bridge._run_cli_process",
                return_value=subprocess.CompletedProcess(
                    args=[backend_model], returncode=1, stdout="", stderr=f"failed {secret}"
                ),
            ):
                status, _, body = bridge.request(
                    "POST", "/v1/chat/completions", body=model_payload, headers=auth_headers
                )
                self.assertEqual(status, 502)
                self.assertNotIn(secret, json.dumps(body))


class AiBridgeKeepAliveAndProcessGroupTests(unittest.TestCase):
    """Live TCP keep-alive and real subprocess process-group regression tests (BUG-13, BUG-14)."""

    def test_bug13_handler_socket_timeout_configured(self) -> None:
        self.assertIsNotNone(
            ai_bridge.BridgeRequestHandler.timeout,
            "BridgeRequestHandler must set a finite per-connection socket timeout",
        )
        self.assertGreater(ai_bridge.BridgeRequestHandler.timeout or 0, 0)

    def test_bug13_http11_keepalive_unconsumed_post_errors(self) -> None:
        cfg = ai_bridge.BridgeConfig(
            host="127.0.0.1", port=0, expected_token="secret-123"
        )
        with mock.patch("sys.stderr", new_callable=io.StringIO):
            srv = ai_bridge.BridgeHTTPServer(cfg)
        port = srv.server_address[1]
        server_thread = threading.Thread(target=srv.serve_forever, daemon=True)
        server_thread.start()
        try:
            body = b'{\n"model":"claude",\n"messages":[{"role":"user","content":"hi"}]\n}'

            # 1. Raw TCP check: unconsumed 401 POST must emit Connection: close and zero
            # trailing HTTP/0.9 400 HTML bytes from parsing the unread body as a second request.
            with socket.create_connection(("127.0.0.1", port), timeout=2) as raw_sock:
                req = (
                    f"POST /v1/chat/completions HTTP/1.1\r\n"
                    f"Host: 127.0.0.1:{port}\r\n"
                    f"Authorization: Bearer wrong\r\n"
                    f"Content-Type: application/json\r\n"
                    f"Content-Length: {len(body)}\r\n\r\n"
                ).encode("latin-1") + body
                with mock.patch("sys.stderr", new_callable=io.StringIO):
                    raw_sock.sendall(req)
                    chunks: list[bytes] = []
                    while True:
                        chunk = raw_sock.recv(4096)
                        if not chunk:
                            break
                        chunks.append(chunk)
                wire = b"".join(chunks)

            head_bytes, _, tail_bytes = wire.partition(b"\r\n\r\n")
            head_lower = head_bytes.decode("latin-1").lower()
            self.assertIn("connection: close", head_lower)
            self.assertNotIn(b"Error code: 400", tail_bytes)
            parsed_err = json.loads(tail_bytes.decode("utf-8"))
            self.assertEqual(parsed_err["error"]["type"], "authentication_error")

            # 2. Persistent HTTPConnection check across 403, 404, 401, and 413 unconsumed POSTs:
            # subsequent GET /health on the same HTTPConnection must succeed cleanly with 200.
            oversized = b"{" + (b" " * (ai_bridge.MAX_BODY_BYTES + 32)) + b"}"
            error_cases = [
                (
                    403,
                    "/v1/chat/completions",
                    body,
                    {
                        "Host": f"127.0.0.1:{port}",
                        "Origin": "https://evil.example",
                        "Content-Type": "application/json",
                    },
                ),
                (
                    404,
                    "/v1/unknown",
                    body,
                    {
                        "Host": f"127.0.0.1:{port}",
                        "Authorization": "Bearer secret-123",
                        "Content-Type": "application/json",
                    },
                ),
                (
                    401,
                    "/v1/chat/completions",
                    body,
                    {
                        "Host": f"127.0.0.1:{port}",
                        "Authorization": "Bearer wrong",
                        "Content-Type": "application/json",
                    },
                ),
                (
                    413,
                    "/v1/chat/completions",
                    oversized,
                    {
                        "Host": f"127.0.0.1:{port}",
                        "Authorization": "Bearer secret-123",
                        "Content-Type": "application/json",
                    },
                ),
            ]
            for expected_status, path, req_body, hdrs in error_cases:
                conn = http.client.HTTPConnection("127.0.0.1", port, timeout=2)
                try:
                    with mock.patch("sys.stderr", new_callable=io.StringIO):
                        conn.request("POST", path, body=req_body, headers=hdrs)
                        r1 = conn.getresponse()
                        _ = r1.read()
                        self.assertEqual(r1.status, expected_status)
                        self.assertEqual(
                            (r1.getheader("Connection") or "").lower(), "close"
                        )
                        conn.request(
                            "GET", "/health", headers={"Host": f"127.0.0.1:{port}"}
                        )
                        r2 = conn.getresponse()
                        health = json.loads(r2.read().decode("utf-8"))
                        self.assertEqual(r2.status, 200)
                        self.assertEqual(health["status"], "ok")
                finally:
                    conn.close()

            # 3. Consumed-body POST (e.g. 400 invalid model) preserves keep-alive socket reuse.
            conn = http.client.HTTPConnection("127.0.0.1", port, timeout=2)
            try:
                bad_model_body = b'{"model":"invalid_backend","messages":[{"role":"user","content":"hi"}]}'
                with mock.patch("sys.stderr", new_callable=io.StringIO):
                    conn.request(
                        "POST",
                        "/v1/chat/completions",
                        body=bad_model_body,
                        headers={
                            "Host": f"127.0.0.1:{port}",
                            "Authorization": "Bearer secret-123",
                            "Content-Type": "application/json",
                        },
                    )
                    r1 = conn.getresponse()
                    _ = r1.read()
                    self.assertEqual(r1.status, 400)
                    self.assertIsNotNone(conn.sock)
                    first_fileno = conn.sock.fileno()
                    conn.request(
                        "GET", "/health", headers={"Host": f"127.0.0.1:{port}"}
                    )
                    r2 = conn.getresponse()
                    _ = r2.read()
                    self.assertEqual(r2.status, 200)
                    self.assertIsNotNone(conn.sock)
                    self.assertEqual(conn.sock.fileno(), first_fileno)
            finally:
                conn.close()
        finally:
            srv.shutdown()
            srv.server_close()
            server_thread.join(timeout=2)

    @staticmethod
    def _pid_alive(pid: int) -> bool:
        try:
            os.kill(pid, 0)
            return True
        except ProcessLookupError:
            return False
        except PermissionError:
            return True

    def test_bug14_cli_process_group_cleanup_on_timeout(self) -> None:
        with tempfile.TemporaryDirectory(prefix="cm_pg_test_") as tmp_dir:
            # Case A: CLI spawns a child process and hangs past timeout -> 504 and child killed.
            hang_cli = Path(tmp_dir) / "claude_hang"
            hang_pid_file = Path(tmp_dir) / "hang_child.pid"
            hang_cli.write_text(
                f"#!{sys.executable}\n"
                "import subprocess, sys, time\n"
                "p = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(30)'])\n"
                f"open({str(hang_pid_file)!r}, 'w', encoding='utf-8').write(str(p.pid))\n"
                "time.sleep(30)\n",
                encoding="utf-8",
            )
            hang_cli.chmod(stat.S_IRWXU)

            with mock.patch("ai_bridge.resolve_cli_binary", return_value=str(hang_cli)):
                with self.assertRaises(ai_bridge.BridgeError) as ctx:
                    ai_bridge.run_cli_backend(
                        ai_bridge.BridgeConfig(timeout=1), "claude", None, "hello"
                    )
            self.assertEqual(ctx.exception.status, 504)
            self.assertTrue(hang_pid_file.is_file(), "hang CLI spawned child")
            hang_cpid = int(hang_pid_file.read_text(encoding="utf-8").strip())
            deadline = time.monotonic() + 0.5
            while time.monotonic() < deadline and self._pid_alive(hang_cpid):
                time.sleep(0.02)
            hang_alive = self._pid_alive(hang_cpid)
            if hang_alive:
                try:
                    os.kill(hang_cpid, signal.SIGKILL)
                except OSError:
                    pass
            self.assertFalse(
                hang_alive,
                "spawned child process must be killed when CLI times out",
            )

    def test_bug14_cli_inherited_stdout_no_hang_and_orphan_cleanup(self) -> None:
        with tempfile.TemporaryDirectory(prefix="cm_pg_inherit_") as tmp_dir:
            # Case B: CLI spawns background child inheriting stdout/stderr, prints reply, and exits 0
            # immediately -> must return reply promptly without hanging until timeout, and kill orphan.
            inherit_cli = Path(tmp_dir) / "claude_inherit"
            inherit_pid_file = Path(tmp_dir) / "inherit_child.pid"
            inherit_cli.write_text(
                f"#!{sys.executable}\n"
                "import subprocess, sys\n"
                "p = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(30)'])\n"
                f"open({str(inherit_pid_file)!r}, 'w', encoding='utf-8').write(str(p.pid))\n"
                "print('Crystal answer ready!', flush=True)\n",
                encoding="utf-8",
            )
            inherit_cli.chmod(stat.S_IRWXU)

            reply: str | None = None
            inherit_err: Exception | None = None
            t0 = time.monotonic()
            try:
                with mock.patch(
                    "ai_bridge.resolve_cli_binary", return_value=str(inherit_cli)
                ):
                    reply = ai_bridge.run_cli_backend(
                        ai_bridge.BridgeConfig(timeout=2), "claude", None, "hello"
                    )
            except Exception as exc:  # noqa: BLE001
                inherit_err = exc
            elapsed = time.monotonic() - t0

            inherit_alive = False
            if inherit_pid_file.is_file():
                inherit_cpid = int(inherit_pid_file.read_text(encoding="utf-8").strip())
                deadline = time.monotonic() + 0.5
                while time.monotonic() < deadline and self._pid_alive(inherit_cpid):
                    time.sleep(0.02)
                inherit_alive = self._pid_alive(inherit_cpid)
                if inherit_alive:
                    try:
                        os.kill(inherit_cpid, signal.SIGKILL)
                    except OSError:
                        pass

            self.assertIsNone(
                inherit_err,
                f"CLI that exited 0 with inherited-stdout child raised {inherit_err!r}",
            )
            self.assertEqual(reply, "Crystal answer ready!")
            self.assertLess(elapsed, 1.5, "must not block on inherited stdout pipe")
            self.assertFalse(
                inherit_alive,
                "orphaned background child inheriting stdout must be terminated",
            )

    def test_r2_14_duplicate_content_length_rejected_with_400_and_closes_socket(
        self,
    ) -> None:
        cfg = ai_bridge.BridgeConfig(
            host="127.0.0.1", port=8787, expected_token="secret-123"
        )
        harness = _BridgeHarness(cfg)
        smuggled = b"GET /health HTTP/1.1\r\nHost: 127.0.0.1:8787\r\n\r\n"
        valid_body = b'{"model":"claude","messages":[{"role":"user","content":"hi"}]}'

        raw_cases = [
            (
                "unauthenticated duplicate Content-Length (0 then N)",
                (
                    b"POST /v1/chat/completions HTTP/1.1\r\n"
                    b"Host: 127.0.0.1:8787\r\n"
                    b"Content-Type: application/json\r\n"
                    b"Content-Length: 0\r\n"
                    + f"Content-Length: {len(smuggled)}\r\n\r\n".encode("latin-1")
                    + smuggled
                ),
            ),
            (
                "authenticated duplicate Content-Length (0 then N)",
                (
                    b"POST /v1/chat/completions HTTP/1.1\r\n"
                    b"Host: 127.0.0.1:8787\r\n"
                    b"Authorization: Bearer secret-123\r\n"
                    b"Content-Type: application/json\r\n"
                    b"Content-Length: 0\r\n"
                    + f"Content-Length: {len(smuggled)}\r\n\r\n".encode("latin-1")
                    + smuggled
                ),
            ),
            (
                "identical duplicate Content-Length (N and N)",
                (
                    b"POST /v1/chat/completions HTTP/1.1\r\n"
                    b"Host: 127.0.0.1:8787\r\n"
                    b"Authorization: Bearer secret-123\r\n"
                    b"Content-Type: application/json\r\n"
                    + f"Content-Length: {len(valid_body)}\r\n".encode("latin-1")
                    + f"Content-Length: {len(valid_body)}\r\n\r\n".encode("latin-1")
                    + valid_body
                    + smuggled
                ),
            ),
            (
                "GET request with duplicate Content-Length (0 then N)",
                (
                    b"GET /health HTTP/1.1\r\n"
                    b"Host: 127.0.0.1:8787\r\n"
                    b"Content-Length: 0\r\n"
                    + f"Content-Length: {len(smuggled)}\r\n\r\n".encode("latin-1")
                    + smuggled
                ),
            ),
            (
                "comma-folded multiple Content-Length values",
                (
                    b"POST /v1/chat/completions HTTP/1.1\r\n"
                    b"Host: 127.0.0.1:8787\r\n"
                    b"Authorization: Bearer secret-123\r\n"
                    b"Content-Type: application/json\r\n"
                    + f"Content-Length: 0, {len(smuggled)}\r\n\r\n".encode("latin-1")
                    + smuggled
                ),
            ),
        ]

        for label, raw_req in raw_cases:
            s_server, s_client = socket.socketpair()
            server_closed_eof = False
            chunks: list[bytes] = []

            def _serve_conn(conn: socket.socket = s_server) -> None:
                try:
                    with mock.patch("sys.stderr", new_callable=io.StringIO):
                        ai_bridge.BridgeRequestHandler(
                            conn, ("127.0.0.1", 54321), harness
                        )
                finally:
                    conn.close()

            t = threading.Thread(target=_serve_conn, daemon=True)
            try:
                s_client.settimeout(0.5)
                t.start()
                s_client.sendall(raw_req)
                while True:
                    try:
                        chunk = s_client.recv(4096)
                    except (TimeoutError, socket.timeout):
                        break
                    if not chunk:
                        server_closed_eof = True
                        break
                    chunks.append(chunk)
            finally:
                try:
                    s_client.close()
                except OSError:
                    pass
                t.join(timeout=2.0)

            wire = b"".join(chunks)
            status_lines = [
                m.decode("latin-1")
                for m in re.findall(rb"HTTP/1\.1 [0-9]{3} [^\r\n]+", wire)
            ]
            head_bytes, _, body_bytes = wire.partition(b"\r\n\r\n")
            head_lower = head_bytes.decode("latin-1").lower()
            self.assertEqual(
                status_lines,
                ["HTTP/1.1 400 Bad Request"],
                f"{label}: expected single 400 response (no smuggled 200), got {status_lines}",
            )
            self.assertIn(
                "connection: close",
                head_lower,
                f"{label}: missing Connection: close header",
            )
            self.assertTrue(
                server_closed_eof,
                f"{label}: server did not close keep-alive socket after duplicate Content-Length",
            )
            parsed = json.loads(body_bytes.decode("utf-8"))
            self.assertEqual(parsed["error"]["type"], "invalid_request_error")

    def test_r2_15_setsid_grandchild_inheriting_pipes_does_not_block_timeout_or_close(
        self,
    ) -> None:
        if not hasattr(os, "setsid"):
            self.skipTest("os.setsid requires POSIX")
        spawned_pids: list[Path] = []
        with tempfile.TemporaryDirectory(prefix="cm_setsid_test_") as tmp_dir:
            try:
                # Case 1: Parent hangs past timeout=1 while setsid grandchild sleeps 4.5s holding stdout & stderr.
                hang_cli = Path(tmp_dir) / "claude_setsid_hang"
                hang_pid_file = Path(tmp_dir) / "setsid_hang.pid"
                spawned_pids.append(hang_pid_file)
                hang_cli.write_text(
                    f"#!{sys.executable}\n"
                    "import os, subprocess, sys, time\n"
                    f"m = {str(hang_pid_file)!r}\n"
                    "code = f'import os, time; os.setsid(); open({m!r}, \"w\").write(str(os.getpid())); time.sleep(4.5)'\n"
                    "subprocess.Popen([sys.executable, '-c', code], stdin=subprocess.DEVNULL, stdout=sys.stdout, stderr=sys.stderr, close_fds=False)\n"
                    "deadline = time.monotonic() + 2.0\n"
                    "while not os.path.exists(m) and time.monotonic() < deadline:\n"
                    "    time.sleep(0.01)\n"
                    "time.sleep(10)\n",
                    encoding="utf-8",
                )
                hang_cli.chmod(stat.S_IRWXU)

                t0 = time.monotonic()
                with mock.patch(
                    "ai_bridge.resolve_cli_binary", return_value=str(hang_cli)
                ):
                    with self.assertRaises(ai_bridge.BridgeError) as ctx:
                        ai_bridge.run_cli_backend(
                            ai_bridge.BridgeConfig(timeout=1), "claude", None, "hello"
                        )
                dt_timeout = time.monotonic() - t0
                self.assertEqual(ctx.exception.status, 504)
                self.assertLess(
                    dt_timeout,
                    2.8,
                    f"setsid grandchild blocked stream.close() past timeout ({dt_timeout:.2f}s)",
                )

                # Case 2: Parent prints reply and exits 0 promptly while setsid grandchild sleeps 4.5s holding stdout & stderr.
                ok_cli = Path(tmp_dir) / "claude_setsid_ok"
                ok_pid_file = Path(tmp_dir) / "setsid_ok.pid"
                spawned_pids.append(ok_pid_file)
                ok_cli.write_text(
                    f"#!{sys.executable}\n"
                    "import os, subprocess, sys, time\n"
                    f"m = {str(ok_pid_file)!r}\n"
                    "code = f'import os, time; os.setsid(); open({m!r}, \"w\").write(str(os.getpid())); time.sleep(4.5)'\n"
                    "subprocess.Popen([sys.executable, '-c', code], stdin=subprocess.DEVNULL, stdout=sys.stdout, stderr=sys.stderr, close_fds=False)\n"
                    "deadline = time.monotonic() + 2.0\n"
                    "while not os.path.exists(m) and time.monotonic() < deadline:\n"
                    "    time.sleep(0.01)\n"
                    "print('Detached daemon ok!', flush=True)\n",
                    encoding="utf-8",
                )
                ok_cli.chmod(stat.S_IRWXU)

                t1 = time.monotonic()
                with mock.patch(
                    "ai_bridge.resolve_cli_binary", return_value=str(ok_cli)
                ):
                    reply = ai_bridge.run_cli_backend(
                        ai_bridge.BridgeConfig(timeout=5), "claude", None, "hello"
                    )
                dt_ok = time.monotonic() - t1
                self.assertEqual(reply, "Detached daemon ok!")
                self.assertLess(
                    dt_ok,
                    2.5,
                    f"setsid grandchild blocked exit-0 CLI return ({dt_ok:.2f}s)",
                )
            finally:
                for pf in spawned_pids:
                    if pf.is_file():
                        try:
                            gpid = int(pf.read_text(encoding="utf-8").strip())
                            os.kill(gpid, signal.SIGKILL)
                        except (OSError, ValueError):
                            pass

    def test_r3_security_hardening_regressions(self) -> None:
        secret = "bridge-secret-token"
        bridge = _BridgeHarness(
            ai_bridge.BridgeConfig(
                host="127.0.0.1", port=8787, expected_token=secret
            )
        )

        # 1. Non-ASCII byte in Authorization header returns 401 cleanly (no TypeError crash).
        status, _, _ = bridge.request(
            "GET",
            "/v1/models",
            headers={"Authorization": "Bearer caf\xe9"},
        )
        self.assertEqual(status, 401)

        # 2. Missing or non-JSON Content-Type on POST returns 415.
        status, _, _ = bridge.request(
            "POST",
            "/v1/chat/completions",
            body=b'{"model":"claude","messages":[{"role":"user","content":"hi"}]}',
            headers={
                "Authorization": f"Bearer {secret}",
                "Content-Type": "text/plain",
            },
        )
        self.assertEqual(status, 415)

        # 3. Cross-port loopback Origin rejected with 403; exact-port loopback Origin accepted.
        status, _, _ = bridge.request(
            "GET",
            "/health",
            headers={"Origin": "http://localhost:3000"},
        )
        self.assertEqual(status, 403)
        status, _, _ = bridge.request(
            "GET",
            "/health",
            headers={"Origin": "http://localhost:8787"},
        )
        self.assertEqual(status, 200)

        # 4. Duplicate Host / Origin / Sec-Fetch-Site / Authorization headers rejected.
        for extra_headers, expected_status in (
            (b"Host: 127.0.0.1:8787\r\nHost: evil.example\r\n", 403),
            (b"Host: 127.0.0.1:8787\r\nOrigin: http://localhost:8787\r\nOrigin: https://evil.example\r\n", 403),
            (b"Host: 127.0.0.1:8787\r\nSec-Fetch-Site: same-origin\r\nSec-Fetch-Site: cross-site\r\n", 403),
            (
                f"Host: 127.0.0.1:8787\r\nAuthorization: Bearer {secret}\r\nAuthorization: Bearer other\r\n".encode("latin-1"),
                401,
            ),
        ):
            raw = b"GET /v1/models HTTP/1.1\r\n" + extra_headers + b"Connection: close\r\n\r\n"
            sock = _FakeSocket(raw)
            with mock.patch("sys.stderr", new_callable=io.StringIO):
                ai_bridge.BridgeRequestHandler(sock, ("127.0.0.1", 54321), bridge)
            head = sock.response_bytes().split(b"\r\n", 1)[0]
            code = int(head.split(b" ")[1])
            self.assertEqual(code, expected_status, f"raw={raw!r} got {head!r}")

        # 5. >4300-digit integer in JSON body returns 400 cleanly (no unhandled ValueError).
        huge_int_body = (
            b'{"model":"claude","messages":[{"role":"user","content":"hi"}],"max_tokens":'
            + (b"9" * 4500)
            + b"}"
        )
        status, _, _ = bridge.request(
            "POST",
            "/v1/chat/completions",
            body=huge_int_body,
            headers={
                "Authorization": f"Bearer {secret}",
                "Content-Type": "application/json",
            },
        )
        self.assertEqual(status, 400)

        # 6. Empty trailing colon and port 0 rejected in URL / Host / Origin validators.
        with self.assertRaises(ValueError):
            ai_bridge.validate_loopback_url("http://127.0.0.1:0/v1/chat/completions")
        with self.assertRaises(ValueError):
            ai_bridge.validate_loopback_url("http://127.0.0.1:/v1/chat/completions")
        self.assertFalse(ai_bridge.is_valid_loopback_host_header("127.0.0.1:"))
        self.assertFalse(ai_bridge.is_allowed_origin("http://127.0.0.1:"))

        # 7. _OLLAMA_OPENER disables HTTP redirects and proxies.
        handlers = ai_bridge._OLLAMA_OPENER.handlers
        self.assertTrue(any(isinstance(h, ai_bridge._NoRedirectHandler) for h in handlers))
        self.assertTrue(
            all(
                not isinstance(h, ai_bridge.urllib_request.ProxyHandler) or h.proxies == {}
                for h in handlers
            )
        )
        no_redir = ai_bridge._NoRedirectHandler()
        self.assertIsNone(
            no_redir.redirect_request(
                ai_bridge.urllib_request.Request("http://127.0.0.1:11434/v1/chat/completions"),
                None,
                302,
                "Found",
                {},
                "http://169.254.169.254/latest/meta-data/",
            )
        )

        # 8. log_message escapes ANSI control characters and unimplemented DELETE returns JSON + enforces Host guard.
        stderr_buf = io.StringIO()
        raw_bad_del = b"DELETE /health\x1b[31mINJECT HTTP/1.1\r\nHost: evil.example\r\nConnection: close\r\n\r\n"
        sock = _FakeSocket(raw_bad_del)
        with mock.patch("sys.stderr", stderr_buf):
            ai_bridge.BridgeRequestHandler(sock, ("127.0.0.1", 54321), bridge)
        self.assertNotIn("\x1b", stderr_buf.getvalue())
        resp_bytes = sock.response_bytes()
        self.assertIn(b"403", resp_bytes.split(b"\r\n", 1)[0])
        self.assertIn(b"application/json", resp_bytes.lower())


if __name__ == "__main__":
    unittest.main()
