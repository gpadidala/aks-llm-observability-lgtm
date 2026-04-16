"""Cost calculation from the YAML price book."""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import Any

import yaml


@dataclass(frozen=True)
class ModelPrice:
    input_per_token: float
    output_per_token: float
    currency: str = "USD"


class CostCalculator:
    """Looks up per-model pricing and returns USD cost for a request."""

    def __init__(self, prices: dict[str, ModelPrice]) -> None:
        self._prices = prices

    def usd(self, model: str, input_tokens: int, output_tokens: int) -> float:
        price = self._prices.get(model)
        if price is None:
            return 0.0
        return input_tokens * price.input_per_token + output_tokens * price.output_per_token

    def known_models(self) -> list[str]:
        return sorted(self._prices.keys())


def load_pricing(path: str | Path) -> CostCalculator:
    raw: dict[str, Any] = yaml.safe_load(Path(path).read_text())
    models: dict[str, ModelPrice] = {}
    for name, cfg in raw.get("models", {}).items():
        models[name] = ModelPrice(
            input_per_token=float(cfg["input_per_token"]),
            output_per_token=float(cfg["output_per_token"]),
            currency=str(cfg.get("currency", "USD")),
        )
    return CostCalculator(models)
