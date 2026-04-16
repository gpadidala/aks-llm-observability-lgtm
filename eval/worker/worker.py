"""LLM-as-a-Judge eval worker.

Pulls sampled traces from Tempo (HTTP API), runs a judge model via the llm-d
gateway against each prompt/completion pair, and writes the rubric scores back
into Mimir (remote_write) + Loki (push API).
"""

from __future__ import annotations

import json
import os
import time
from dataclasses import dataclass
from pathlib import Path

import requests  # type: ignore[import-untyped]
import yaml

TEMPO_URL = os.environ.get("TEMPO_URL", "http://tempo-query-frontend.observability.svc:3200")
LOKI_URL = os.environ.get("LOKI_URL", "http://loki-gateway.observability.svc")
MIMIR_URL = os.environ.get("MIMIR_URL", "http://mimir-nginx.observability.svc")
JUDGE_URL = os.environ.get("JUDGE_URL", "http://llm-d-gateway.inference.svc:8000/v1")
JUDGE_MODEL = os.environ.get("JUDGE_MODEL", "Qwen2.5-7B-Instruct")
RUBRIC_DIR = Path(os.environ.get("RUBRIC_DIR", "/etc/eval/judges"))
POLL_INTERVAL_S = int(os.environ.get("POLL_INTERVAL_S", "30"))


@dataclass
class Span:
    trace_id: str
    span_id: str
    model: str
    prompt: str
    completion: str
    session_id: str | None
    user_id: str | None


def load_rubrics() -> dict[str, str]:
    rubrics: dict[str, str] = {}
    for f in RUBRIC_DIR.glob("*.yaml"):
        data = yaml.safe_load(f.read_text())
        rubrics[data["name"]] = data["prompt"]
    return rubrics


def search_recent_spans(since_seconds: int = 60) -> list[Span]:
    end = int(time.time())
    start = end - since_seconds
    params = {
        "q": '{resource.service.name=~".+" && span.gen_ai.system!=""}',
        "start": start,
        "end": end,
        "limit": 100,
    }
    r = requests.get(f"{TEMPO_URL}/api/search", params=params, timeout=10)
    r.raise_for_status()
    spans: list[Span] = []
    for trace in r.json().get("traces", []):
        for ss in trace.get("spanSet", {}).get("spans", []):
            attrs = {a["key"]: a["value"].get("stringValue", "") for a in ss.get("attributes", [])}
            spans.append(
                Span(
                    trace_id=trace["traceID"],
                    span_id=ss["spanID"],
                    model=attrs.get("gen_ai.request.model", ""),
                    prompt=attrs.get("gen_ai.prompt", ""),
                    completion=attrs.get("gen_ai.completion", ""),
                    session_id=attrs.get("llm.session.id") or None,
                    user_id=attrs.get("llm.user.id") or None,
                )
            )
    return spans


def judge(span: Span, rubric_name: str, rubric_prompt: str) -> float:
    prompt = rubric_prompt.format(prompt=span.prompt[:2000], completion=span.completion[:2000])
    body = {
        "model": JUDGE_MODEL,
        "messages": [
            {"role": "system", "content": "You are an impartial evaluation judge."},
            {"role": "user", "content": prompt},
        ],
        "temperature": 0.0,
        "max_tokens": 64,
    }
    r = requests.post(f"{JUDGE_URL}/chat/completions", json=body, timeout=30)
    r.raise_for_status()
    text = r.json()["choices"][0]["message"]["content"].strip()
    try:
        return float(text.split()[0])
    except (ValueError, IndexError):
        return 0.0


def push_log(span: Span, rubric: str, score: float) -> None:
    body = {
        "streams": [
            {
                "stream": {
                    "app": "eval-worker",
                    "rubric": rubric,
                    "model": span.model,
                    "level": "info",
                },
                "values": [
                    [
                        str(int(time.time() * 1e9)),
                        json.dumps(
                            {
                                "trace_id": span.trace_id,
                                "span_id": span.span_id,
                                "rubric": rubric,
                                "score": score,
                                "session_id": span.session_id,
                                "user_id": span.user_id,
                            }
                        ),
                    ]
                ],
            }
        ]
    }
    requests.post(f"{LOKI_URL}/loki/api/v1/push", json=body, timeout=5).raise_for_status()


def push_metric(span: Span, rubric: str, score: float) -> None:
    line = (
        f'llm_eval_score{{rubric="{rubric}",model="{span.model}"}} '
        f"{score} {int(time.time() * 1000)}\n"
    )
    requests.post(
        f"{MIMIR_URL}/api/v1/push",
        data=line.encode(),
        headers={"Content-Type": "text/plain"},
        timeout=5,
    )


def tick() -> None:
    rubrics = load_rubrics()
    for span in search_recent_spans(POLL_INTERVAL_S * 2):
        if not span.prompt or not span.completion:
            continue
        for name, rubric in rubrics.items():
            score = judge(span, name, rubric)
            push_log(span, name, score)
            push_metric(span, name, score)


def main() -> None:
    while True:
        try:
            tick()
        except Exception as exc:  # noqa: BLE001
            print(f"eval tick failed: {exc}", flush=True)
        time.sleep(POLL_INTERVAL_S)


if __name__ == "__main__":
    main()
