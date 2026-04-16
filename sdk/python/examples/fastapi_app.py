"""Minimal FastAPI app wrapping a vLLM-served model with otel_llm."""

from __future__ import annotations

from typing import Any

from fastapi import FastAPI
from openai import OpenAI

from otel_llm import init, observe
from otel_llm.cost import load_pricing
from otel_llm.decorator import set_session, set_user

tracer = init(
    service_name="example-chat",
    otlp_endpoint="http://otel-gateway.observability.svc:4318",
    extra_attributes={"gen_ai.system": "vllm"},
)
cost = load_pricing("/etc/llm/model-pricing.yaml")
client = OpenAI(base_url="http://llm-d-gateway.inference.svc:8000/v1", api_key="local")

app = FastAPI()


@observe(model="Qwen2.5-7B-Instruct", cost_calculator=cost)
def chat(messages: list[dict[str, str]]) -> Any:
    return client.chat.completions.create(
        model="Qwen2.5-7B-Instruct",
        messages=messages,
        max_tokens=512,
    )


@app.post("/ask")
def ask(payload: dict[str, Any]) -> dict[str, Any]:
    set_session(payload.get("session_id", "anon"))
    set_user(payload.get("user_id", "anon"))
    result = chat(payload["messages"])
    return {"content": result.choices[0].message.content, "usage": result.usage.model_dump()}
