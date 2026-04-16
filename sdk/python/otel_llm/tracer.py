"""OTLP tracer bootstrap."""

from __future__ import annotations

import os

from opentelemetry import trace
from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor

_INITIALISED = False


def init(
    service_name: str,
    otlp_endpoint: str | None = None,
    environment: str | None = None,
    extra_attributes: dict[str, str] | None = None,
) -> trace.Tracer:
    """Bootstrap a global TracerProvider that exports OTLP/HTTP to the gateway."""
    global _INITIALISED

    endpoint = otlp_endpoint or os.environ.get(
        "OTEL_EXPORTER_OTLP_ENDPOINT", "http://otel-gateway.observability.svc:4318"
    )
    env = environment or os.environ.get("DEPLOYMENT_ENV", "dev")

    if _INITIALISED:
        return trace.get_tracer(service_name)

    attrs: dict[str, str] = {
        "service.name": service_name,
        "deployment.environment": env,
    }
    if extra_attributes:
        attrs.update(extra_attributes)

    provider = TracerProvider(resource=Resource.create(attrs))
    provider.add_span_processor(
        BatchSpanProcessor(OTLPSpanExporter(endpoint=f"{endpoint.rstrip('/')}/v1/traces"))
    )
    trace.set_tracer_provider(provider)
    _INITIALISED = True
    return trace.get_tracer(service_name)
