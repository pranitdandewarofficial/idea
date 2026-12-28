#!/usr/bin/env bash
# Run the whole product locally: FastAPI on 127.0.0.1:8000, Vite on :5173.
# The API stays localhost-only by design; the browser talks only to Vite, which
# proxies /api and /ws. Ctrl-C stops both.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

[ -x backend/.venv/bin/python ] || {
  echo "!! backend/.venv is missing. Run ./scripts/setup.sh first."
  exit 1
}
[ -d frontend/node_modules ] || {
  echo "!! frontend/node_modules is missing. Run ./scripts/setup.sh first."
  exit 1
}

# Read scalar launch values without sourcing the file: Bash parsing would
# corrupt JSON-style values such as PRANIT_CORS_ORIGINS.
if [ -f backend/.env ]; then
  mapfile -t LAUNCH_VALUES < <(backend/.venv/bin/python - <<'PY'
from dotenv import dotenv_values

values = dotenv_values("backend/.env")
print(values.get("PRANIT_HOST") or "127.0.0.1")
print(values.get("PRANIT_PORT") or "8000")
print(values.get("PORT") or "5173")
PY
)
else
  LAUNCH_VALUES=("127.0.0.1" "8000" "5173")
fi

BACKEND_HOST="${PRANIT_HOST:-${LAUNCH_VALUES[0]}}"
BACKEND_PORT="${PRANIT_PORT:-${LAUNCH_VALUES[1]}}"
FRONTEND_PORT="${PORT:-${LAUNCH_VALUES[2]}}"

PIDS=()
cleanup() {
  trap - EXIT INT TERM
  for pid in "${PIDS[@]:-}"; do
    kill "$pid" 2>/dev/null || true
  done
  wait 2>/dev/null || true
}
trap cleanup EXIT INT TERM

echo "==> Backend  http://${BACKEND_HOST}:${BACKEND_PORT}  (localhost only)"
(cd backend && exec .venv/bin/python -m uvicorn app.main:app \
    --host "$BACKEND_HOST" --port "$BACKEND_PORT" --log-level info) &
PIDS+=("$!")

# Wait for the API before starting the UI, so the first page load succeeds.
for _ in $(seq 1 60); do
  if curl -sf "http://${BACKEND_HOST}:${BACKEND_PORT}/api/health" >/dev/null 2>&1; then
    break
  fi
  sleep 0.5
done

echo "==> Frontend http://localhost:${FRONTEND_PORT}"
(cd frontend && exec ./node_modules/.bin/vite --host 0.0.0.0 --port "$FRONTEND_PORT") &
PIDS+=("$!")

TOKEN_FILE="$(cd backend && .venv/bin/python -c 'from app.config import settings; print(settings.data_dir / "api_token")')"
if [ -f "$TOKEN_FILE" ]; then
  echo
  echo "    API token (also on the Settings screen): $(cat "$TOKEN_FILE")"
fi
echo
echo "    Open http://localhost:${FRONTEND_PORT} - Ctrl-C stops both processes."

wait
