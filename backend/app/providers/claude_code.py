"""Claude Code CLI adapter.

The CLI runs with its built-in file tools only. Shell execution stays in the
application's policy-checked tool runner.
"""

from __future__ import annotations

import asyncio
import json
import os
import shutil
import signal
import time
from pathlib import Path

from ..config import settings
from ..security.paths import DENY_NAMES
from ..security.redact import redact_text, truncate
from .base import Capabilities, CompletionResult, ProviderAdapter, ProviderError, ProviderTimeoutError


class ClaudeCodeAdapter(ProviderAdapter):
    kind = "claude_code"
    capabilities = Capabilities(
        supports_system_prompt=True,
        supports_tools=True,
        supports_cancellation=True,
        max_context_tokens=200_000,
        model_discovery=False,
    )
    denied_file_rules = tuple(
        f"{action}({pattern})"
        for action in ("Read", "Write", "Edit")
        for pattern in sorted({
            "./.env.*",
            "./**/.env.*",
            *(f"./{name}" for name in DENY_NAMES),
            *(f"./**/{name}" for name in DENY_NAMES),
            "./.git/**",
            "./**/.git/**",
            "./.data/**",
            "./**/.data/**",
            "../**",
        })
    )

    def _executable(self) -> str:
        executable = shutil.which("claude")
        if not executable:
            raise ProviderError(
                "Claude Code CLI was not found on the backend PATH. Install Claude Code, "
                "sign in as the same OS user that runs this backend, then restart it."
            )
        return executable

    async def _invoke(
        self,
        args: list[str],
        *,
        cwd: Path,
        timeout: float,
    ) -> tuple[int, str, str, float]:
        started = time.perf_counter()
        env = {
            key: value
            for key, value in os.environ.items()
            if key in {
                "PATH", "HOME", "USER", "LOGNAME", "LANG", "LC_ALL",
                "LC_CTYPE", "XDG_CONFIG_HOME", "TMPDIR",
            }
        }
        env.update({"CI": "1", "NO_COLOR": "1", "TERM": "dumb"})
        try:
            process = await asyncio.create_subprocess_exec(
                *args,
                cwd=str(cwd),
                env=env,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
                start_new_session=(os.name == "posix"),
            )
        except FileNotFoundError as exc:
            raise ProviderError(f"Could not start Claude Code CLI: {exc}") from exc

        try:
            stdout, stderr = await asyncio.wait_for(process.communicate(), timeout=timeout)
        except asyncio.TimeoutError as exc:
            if process.returncode is None:
                try:
                    if os.name == "posix":
                        os.killpg(process.pid, signal.SIGTERM)
                    else:
                        process.terminate()
                except (ProcessLookupError, PermissionError, OSError):
                    process.terminate()
                try:
                    await asyncio.wait_for(process.communicate(), timeout=5)
                except asyncio.TimeoutError:
                    process.kill()
                    await process.communicate()
            raise ProviderTimeoutError(f"Claude Code CLI timed out after {timeout:g} seconds.") from exc
        except asyncio.CancelledError:
            if process.returncode is None:
                try:
                    if os.name == "posix":
                        os.killpg(process.pid, signal.SIGTERM)
                    else:
                        process.terminate()
                except (ProcessLookupError, PermissionError, OSError):
                    process.terminate()
                try:
                    await asyncio.wait_for(process.communicate(), timeout=5)
                except asyncio.TimeoutError:
                    process.kill()
                    await process.communicate()
            raise

        return (
            int(process.returncode or 0),
            stdout.decode("utf-8", errors="replace"),
            stderr.decode("utf-8", errors="replace"),
            round((time.perf_counter() - started) * 1000, 2),
        )

    @staticmethod
    def _parse_result(stdout: str) -> dict:
        try:
            payload = json.loads(stdout)
        except json.JSONDecodeError as exc:
            raise ProviderError(
                f"Claude Code returned invalid JSON output: {truncate(redact_text(stdout), 500)}"
            ) from exc
        if not isinstance(payload, dict):
            raise ProviderError("Claude Code returned an unexpected response shape.")
        return payload

    async def test(self) -> tuple[bool, str, float]:
        started = time.perf_counter()
        try:
            executable = self._executable()
            code, _, _, latency = await self._invoke(
                [executable, "auth", "status"],
                cwd=Path.home(),
                timeout=min(self.timeout, 30),
            )
            if code != 0:
                return False, "Claude Code CLI is not authenticated for the backend OS user.", latency
            return True, f"Claude Code CLI is installed and authenticated ({latency:.0f} ms); no model call was made.", latency
        except ProviderError as exc:
            return False, exc.message, (time.perf_counter() - started) * 1000
        except Exception as exc:
            return False, f"Claude Code check failed: {type(exc).__name__}: {exc}", (
                time.perf_counter() - started
            ) * 1000

    async def complete(
        self,
        *,
        model: str | None,
        system: str,
        user: str,
        max_tokens: int = 1024,
        temperature: float = 0.3,
        timeout: float | None = None,
        working_directory: Path | None = None,
        agent_tools: list[str] | None = None,
    ) -> CompletionResult:
        del max_tokens, temperature
        executable = self._executable()
        chosen = model or self.default_model or "sonnet"
        native_tools: list[str] = []
        if working_directory is not None:
            allowed = set(agent_tools or [])
            read_tools = {"read_file", "list_dir", "workspace_tree", "search_in_workspace"}
            if allowed & read_tools:
                native_tools.extend(("Read", "Glob", "Grep"))
            if "write_file" in allowed:
                native_tools.append("Write")
            if "edit_file" in allowed:
                native_tools.append("Edit")

        system_prompt = system
        if working_directory is not None:
            system_prompt += (
                "\n\nClaude Code integration limits: use only your available native file tools "
                "within this project workspace. Bash and external MCP tools are disabled. "
                "For shell, test, lint, or type-check work, request the corresponding PRANIT "
                "tool using its fenced JSON tool-call protocol."
            )

        args = [
            executable, "-p", user,
            "--output-format", "json",
            "--model", chosen,
            "--max-turns", str(max(1, settings.agent_tool_rounds)),
            "--tools", ",".join(native_tools),
            "--strict-mcp-config",
            "--disallowedTools", *self.denied_file_rules,
            "--append-system-prompt", system_prompt,
        ]
        started = time.perf_counter()
        code, stdout, stderr, latency = await self._invoke(
            args,
            cwd=working_directory or Path.home(),
            timeout=timeout or self.timeout,
        )
        payload = self._parse_result(stdout)
        if code != 0 or payload.get("is_error"):
            message = payload.get("result") or stderr or "Claude Code reported an error."
            raise ProviderError(truncate(redact_text(str(message)), 2000))

        usage = payload.get("usage") or {}
        text = payload.get("result")
        if not isinstance(text, str) or not text.strip():
            raise ProviderError("Claude Code completed without returning a text result.")
        return CompletionResult(
            text=text,
            model=str(payload.get("model") or chosen),
            tokens_in=int(usage.get("input_tokens") or 0),
            tokens_out=int(usage.get("output_tokens") or 0),
            latency_ms=latency,
            finish_reason="stop",
            raw={"cli_duration_ms": payload.get("duration_ms"), "native_tools": native_tools},
            provider_id=self.provider_id,
            provider_kind=self.kind,
        )
