from pathlib import Path

from otel_llm.cost import CostCalculator, ModelPrice, load_pricing


def test_usd_basic() -> None:
    calc = CostCalculator(
        {"Qwen2.5-7B-Instruct": ModelPrice(input_per_token=5e-7, output_per_token=1.5e-6)}
    )
    assert calc.usd("Qwen2.5-7B-Instruct", 1000, 500) == 1000 * 5e-7 + 500 * 1.5e-6


def test_unknown_model_is_zero() -> None:
    calc = CostCalculator({})
    assert calc.usd("nope", 10, 10) == 0.0


def test_load_pricing(tmp_path: Path) -> None:
    p = tmp_path / "prices.yaml"
    p.write_text(
        """
models:
  a:
    input_per_token: 0.000001
    output_per_token: 0.000002
"""
    )
    calc = load_pricing(p)
    assert "a" in calc.known_models()
    assert calc.usd("a", 1_000_000, 1_000_000) == 3.0
