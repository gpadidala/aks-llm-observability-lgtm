#!/usr/bin/env bash
set -euo pipefail
NS_INF=${NS_INF:-inference}

kubectl -n "$NS_INF" run k6 --rm -i --restart=Never \
  --image=grafana/k6:0.53.0 \
  --command -- sh -c "cat > /tmp/k6.js << 'EOF'
$(cat "$(dirname "$0")/k6-llm.js")
EOF
k6 run /tmp/k6.js"
