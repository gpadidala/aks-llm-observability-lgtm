"""@observe decorator — wraps an OpenAI-compatible call and emits a span
following OpenTelemetry GenAI semantic conventions.

The wrapped callable must return an object exposing either:
  - a `.usage` attribute with `prompt_tokens` / `completion_tokens`, or
  - a `{"usage": {"prompt_tokens": ..., "completion_tokens": ...}}` mapping.
"""

from __future__ import annotations

import contextvars
import functools
import time
from collections.abc import Callable
from typing import Any, TypeVar, cast

from opentelemetry import trace
from opentelemetry.trace import Status, StatusCode

from otel_llm.cost import CostCalculator

F = TypeVar("F", bound=Callable[..., Any])

_current_session: contextvars.ContextVar[str | None] = contextvars.ContextVar(
    "otel_llm_session", default=None
)
_current_user: contextvars.ContextVar[str | None] = contextvars.ContextVar(
    "otel_llm_user", default=None
)


def set_session(session_id: str) -> None:
    _current_session.set(session_id)


def set_user(user_id: str) -> None:
    _current_user.set(user_id)


def _extract_usage(result: Any) -> tuple[int, int]:
    usage = getattr(result, "usage", None)
    if usage is None and isinstance(result, dict):
        usage = result.get("usage")
    if usage is None:
        return (0, 0)
    if isinstance(usage, dict):
        return (int(usage.get("prompt_tokens", 0)), int(usage.get("completion_tokens", 0)))
    return (int(getattr(usage, "prompt_tokens", 0)), int(getattr(usage, "completion_tokens", 0)))


def observe(
    *,
    model: str,
    system: str = "vllm",
    cost_calculator: CostCalculator | None = None,
    record_prompt: bool = True,
    record_completion: bool = True,
) -> Callable[[F], F]:
    """Wrap a call to an LLM client. Emits a span with gen_ai.* attributes."""

    def decorator(fn: F) -> F:
        tracer = trace.get_tracer("otel_llm")

        @functools.wraps(fn)
        def wrapper(*args: Any, **kwargs: Any) -> Any:
            name = f"{system}.{fn.__name__}"
            start = time.perf_counter()
            with tracer.start_as_current_span(name) as span:
                span.set_attribute("gen_ai.system", system)
                span.set_attribute("gen_ai.request.model", model)
                if (sid := _current_session.get()) is not None:
                    span.set_attribute("llm.session.id", sid)
                if (uid := _current_user.get()) is not None:
                    span.set_attribute("llm.user.id", uid)

                if record_prompt:
                    prompt = kwargs.get("prompt") or kwargs.get("messages")
                    if prompt is not None:
                        span.set_attribute("gen_ai.prompt", str(prompt)[:4096])

                try:
                    result = fn(*args, **kwargs)
                except Exception as exc:
                    span.set_status(Status(StatusCode.ERROR, str(exc)))
                    span.record_exception(exc)
                    raise

                duration_ms = (time.perf_counter() - start) * 1000.0
                span.set_attribute("gen_ai.response.latency_ms", duration_ms)

                in_tokens, out_tokens = _extract_usage(result)
                span.set_attribute("gen_ai.usage.input_tokens", in_tokens)
                span.set_attribute("gen_ai.usage.output_tokens", out_tokens)
                span.set_attribute(
                    "gen_ai.response.model", getattr(result, "model", model) or model
                )

                if cost_calculator is not None:
                    cost = cost_calculator.usd(model, in_tokens, out_tokens)
                    span.set_attribute("llm.cost.usd", cost)

                if record_completion:
                    content = _first_completion(result)
                    if content:
                        span.set_attribute("gen_ai.completion", content[:4096])

                return result

        return cast(F, wrapper)

    return decorator


def _first_completion(result: Any) -> str | None:
    choices = getattr(result, "choices", None)
    if choices is None and isinstance(result, dict):
        choices = result.get("choices")
    if not choices:
        return None
    first = choices[0]
    if hasattr(first, "message") and hasattr(first.message, "content"):
        content = first.message.content
        return str(content) if content is not None else None
    if isinstance(first, dict):
        msg = first.get("message") or {}
        return str(msg.get("content")) if msg.get("content") is not None else None
    return None
