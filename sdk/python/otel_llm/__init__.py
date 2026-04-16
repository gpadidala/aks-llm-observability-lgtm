"""otel_llm — @observe decorator + gen_ai semantic convention emitter.

Usage::

    from otel_llm import init, observe

    init(service_name="my-app", otlp_endpoint="http://otel-gateway:4318")

    @observe(model="Qwen2.5-7B-Instruct")
    def ask(prompt: str) -> str:
        ...

Owner: @obs-platform
"""

from otel_llm.cost import CostCalculator, load_pricing
from otel_llm.decorator import observe
from otel_llm.tracer import init

__all__ = ["init", "observe", "CostCalculator", "load_pricing"]
__version__ = "0.1.0"
