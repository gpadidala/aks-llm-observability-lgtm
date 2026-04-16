# otel_llm

`@observe` decorator + OpenTelemetry GenAI semantic-convention emitter for the LGTM LLM platform.

```python
from otel_llm import init, observe
from otel_llm.cost import load_pricing

init("my-service", otlp_endpoint="http://otel-gateway:4318")
cost = load_pricing("config/model-pricing.yaml")

@observe(model="Qwen2.5-7B-Instruct", cost_calculator=cost)
def chat(messages):
    return client.chat.completions.create(model="Qwen2.5-7B-Instruct", messages=messages)
```

Produces a span with `gen_ai.system`, `gen_ai.request.model`, `gen_ai.usage.input_tokens`, `gen_ai.usage.output_tokens`, `gen_ai.prompt`, `gen_ai.completion`, `gen_ai.response.latency_ms`, `llm.cost.usd`, `llm.session.id`, `llm.user.id`. Session/user are set via context vars with `set_session()` / `set_user()`.

Dev loop:

```bash
pip install -e .[dev,openai]
ruff check .
mypy --strict otel_llm
pytest
```
