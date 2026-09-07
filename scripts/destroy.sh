#!/usr/bin/env bash
# destroy.sh
# Runs ON THE DOCKER HOST. Stops and removes a container previously created
# by deploy.sh. Intended to be gated to non-production environments and
# specific users at the workflow level (see docs/security-best-practices.md).
#
# Required environment variables:
#   CONTAINER_NAME

set -euo pipefail
: "${CONTAINER_NAME:?CONTAINER_NAME is required}"

log() { echo "[destroy] $*"; }

if docker inspect "$CONTAINER_NAME" >/dev/null 2>&1; then
  log "Stopping and removing container '$CONTAINER_NAME'"
  docker rm -f "$CONTAINER_NAME"
else
  log "Container '$CONTAINER_NAME' does not exist, nothing to do."
fi

# Also clean up a stale rollback container if one was left behind.
PREVIOUS_NAME="${CONTAINER_NAME}__previous"
if docker inspect "$PREVIOUS_NAME" >/dev/null 2>&1; then
  log "Removing leftover rollback container '$PREVIOUS_NAME'"
  docker rm -f "$PREVIOUS_NAME"
fi

log "Destroy complete for '$CONTAINER_NAME'"
