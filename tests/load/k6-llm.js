// Owner: @obs-platform
// k6 load test against the llm-d gateway. Soaks at 20 RPS for 5 minutes.
//
//   make load ENV=dev
import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE = __ENV.BASE_URL || 'http://llm-d-gateway.inference.svc:8000';

export const options = {
  scenarios: {
    soak: {
      executor: 'constant-arrival-rate',
      rate: 20,
      timeUnit: '1s',
      duration: '5m',
      preAllocatedVUs: 50,
      maxVUs: 200,
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<2000'],
  },
};

export default function () {
  const payload = JSON.stringify({
    model: 'Qwen2.5-7B-Instruct',
    messages: [{ role: 'user', content: 'Summarize OpenTelemetry in one sentence.' }],
    max_tokens: 64,
  });
  const res = http.post(`${BASE}/v1/chat/completions`, payload, {
    headers: {
      'Content-Type': 'application/json',
      'x-session-id': `k6-${__VU}`,
    },
  });
  check(res, {
    'status 200': (r) => r.status === 200,
    'has content': (r) => r.json('choices.0.message.content') !== undefined,
  });
  sleep(0.1);
}
