#!/usr/bin/env bash
# healthcheck.sh
# Runs on the GitHub Actions runner (NOT over SSH) after the deploy + nginx
# steps complete. Confirms the service is actually reachable from the public
# internet through nginx/TLS, not just healthy on localhost.
#
# Required environment variables:
#   URL         full https URL to check, e.g. https://app-testing.example.com/healthz
#   RETRIES     default 15
#   INTERVAL    seconds between attempts, default 5

set -euo pipefail
: "${URL:?URL is required}"
: "${RETRIES:=15}"
: "${INTERVAL:=5}"

echo "[healthcheck] Checking $URL (up to $RETRIES attempts, ${INTERVAL}s apart)"

for ((i = 1; i <= RETRIES; i++)); do
  if curl --fail --silent --show-error --max-time 5 "$URL" >/dev/null; then
    echo "[healthcheck] OK on attempt $i"
    exit 0
  fi
  echo "[healthcheck] attempt $i/$RETRIES failed, retrying in ${INTERVAL}s..."
  sleep "$INTERVAL"
done

echo "::error::Health check failed after $RETRIES attempts against $URL"
exit 1
