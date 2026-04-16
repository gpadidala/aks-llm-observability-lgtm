from __future__ import annotations

from types import SimpleNamespace
from typing import Any

from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import SimpleSpanProcessor
from opentelemetry.sdk.trace.export.in_memory_span_exporter import InMemorySpanExporter
from opentelemetry import trace

from otel_llm.cost import CostCalculator, ModelPrice
from otel_llm.decorator import observe, set_session, set_user


def _setup_tracer() -> InMemorySpanExporter:
    exporter = InMemorySpanExporter()
    provider = TracerProvider()
    provider.add_span_processor(SimpleSpanProcessor(exporter))
    trace.set_tracer_provider(provider)
    return exporter


def _fake_response(prompt_tokens: int, completion_tokens: int, content: str) -> Any:
    return SimpleNamespace(
        usage=SimpleNamespace(prompt_tokens=prompt_tokens, completion_tokens=completion_tokens),
        choices=[SimpleNamespace(message=SimpleNamespace(content=content))],
        model="Qwen2.5-7B-Instruct",
    )


def test_observe_records_gen_ai_attributes() -> None:
    exporter = _setup_tracer()
    calc = CostCalculator(
        {"Qwen2.5-7B-Instruct": ModelPrice(input_per_token=5e-7, output_per_token=1.5e-6)}
    )

    @observe(model="Qwen2.5-7B-Instruct", cost_calculator=calc)
    def call(prompt: str) -> Any:
        return _fake_response(100, 50, "hi")

    set_session("sess-1")
    set_user("user-7")
    call(prompt="hello")

    spans = exporter.get_finished_spans()
    assert len(spans) == 1
    attrs = dict(spans[0].attributes or {})
    assert attrs["gen_ai.system"] == "vllm"
    assert attrs["gen_ai.request.model"] == "Qwen2.5-7B-Instruct"
    assert attrs["gen_ai.usage.input_tokens"] == 100
    assert attrs["gen_ai.usage.output_tokens"] == 50
    assert attrs["llm.session.id"] == "sess-1"
    assert attrs["llm.user.id"] == "user-7"
    assert attrs["llm.cost.usd"] > 0
    assert attrs["gen_ai.completion"] == "hi"
