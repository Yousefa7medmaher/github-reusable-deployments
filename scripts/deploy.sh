#!/usr/bin/env bash
# deploy.sh
# Runs ON THE DOCKER HOST (invoked over SSH by the deploy-docker.yml workflow).
#
# Strategy: rename-and-verify rollback.
#   1. Pull the new image.
#   2. If a container with the target name is already running, rename it to
#      "<name>__previous" instead of removing it immediately.
#   3. Start the new container bound to 127.0.0.1:<host_port> only
#      (never expose app ports publicly; nginx/the tunnel is the only path in).
#   4. Health-check the new container locally.
#   5. On success: remove the "__previous" container.
#      On failure: stop/remove the new container, rename "__previous" back,
#      and exit non-zero so the pipeline fails loudly instead of leaving the
#      environment half-upgraded.
#
# Required environment variables:
#   CONTAINER_NAME     e.g. mdticketing-webapp-testing
#   IMAGE              full image ref, e.g. registry.example.com/org/app:1.2.3
#   HOST_PORT          port on 127.0.0.1 the container will be bound to
#   CONTAINER_PORT     port the app listens on inside the container
#   HEALTH_CHECK_PATH  e.g. /healthz
#   RESTART_POLICY     default: unless-stopped
#   DOCKER_NETWORK     optional docker network name
#   ENV_FILE           optional path to a .env file with runtime variables
#   EXTRA_DOCKER_ARGS  optional additional `docker run` args (e.g. volumes)

set -euo pipefail

: "${CONTAINER_NAME:?CONTAINER_NAME is required}"
: "${IMAGE:?IMAGE is required}"
: "${HOST_PORT:?HOST_PORT is required}"
: "${CONTAINER_PORT:?CONTAINER_PORT is required}"
: "${HEALTH_CHECK_PATH:=/healthz}"
: "${RESTART_POLICY:=unless-stopped}"
: "${DOCKER_NETWORK:=}"
: "${ENV_FILE:=}"
: "${EXTRA_DOCKER_ARGS:=}"
HEALTH_RETRIES="${HEALTH_RETRIES:-10}"
HEALTH_INTERVAL_SECONDS="${HEALTH_INTERVAL_SECONDS:-3}"

PREVIOUS_NAME="${CONTAINER_NAME}__previous"

log() { echo "[deploy] $*"; }

log "Pulling image: $IMAGE"
docker pull "$IMAGE"

if docker inspect "$CONTAINER_NAME" >/dev/null 2>&1; then
  log "Renaming existing container '$CONTAINER_NAME' -> '$PREVIOUS_NAME' for rollback safety"
  # Drop any stale previous container from an earlier failed deploy
  docker rm -f "$PREVIOUS_NAME" >/dev/null 2>&1 || true
  docker rename "$CONTAINER_NAME" "$PREVIOUS_NAME"
  docker stop "$PREVIOUS_NAME" >/dev/null
fi

DOCKER_RUN_ARGS=(
  -d
  --name "$CONTAINER_NAME"
  --restart "$RESTART_POLICY"
  -p "127.0.0.1:${HOST_PORT}:${CONTAINER_PORT}"
)

if [ -n "$DOCKER_NETWORK" ]; then
  DOCKER_RUN_ARGS+=(--network "$DOCKER_NETWORK")
fi

if [ -n "$ENV_FILE" ] && [ -f "$ENV_FILE" ]; then
  DOCKER_RUN_ARGS+=(--env-file "$ENV_FILE")
fi

# shellcheck disable=SC2206
if [ -n "$EXTRA_DOCKER_ARGS" ]; then
  EXTRA_ARR=($EXTRA_DOCKER_ARGS)
  DOCKER_RUN_ARGS+=("${EXTRA_ARR[@]}")
fi

log "Starting new container '$CONTAINER_NAME' from $IMAGE on 127.0.0.1:${HOST_PORT}"
docker run "${DOCKER_RUN_ARGS[@]}" "$IMAGE"

rollback() {
  log "Health check FAILED. Rolling back."
  docker logs --tail 100 "$CONTAINER_NAME" || true
  docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
  if docker inspect "$PREVIOUS_NAME" >/dev/null 2>&1; then
    docker start "$PREVIOUS_NAME" >/dev/null
    docker rename "$PREVIOUS_NAME" "$CONTAINER_NAME"
    log "Restored previous container as '$CONTAINER_NAME'"
  else
    log "No previous container to restore (this was a first-time deploy)."
  fi
  exit 1
}

log "Waiting for health check: http://127.0.0.1:${HOST_PORT}${HEALTH_CHECK_PATH}"
attempt=0
until curl --fail --silent --max-time 3 "http://127.0.0.1:${HOST_PORT}${HEALTH_CHECK_PATH}" >/dev/null; do
  attempt=$((attempt + 1))
  if [ "$attempt" -ge "$HEALTH_RETRIES" ]; then
    rollback
  fi
  sleep "$HEALTH_INTERVAL_SECONDS"
done

log "Health check passed."

if docker inspect "$PREVIOUS_NAME" >/dev/null 2>&1; then
  log "Removing previous container '$PREVIOUS_NAME'"
  docker rm -f "$PREVIOUS_NAME" >/dev/null
fi

log "Deploy complete: $CONTAINER_NAME -> $IMAGE"
