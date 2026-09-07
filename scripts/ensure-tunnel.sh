#!/usr/bin/env bash
# ensure-tunnel.sh
# Runs ON THE NGINX HOST (only needed when nginx and the docker host are
# different machines). Renders templates/autossh-tunnel.service.template,
# installs it as a systemd unit if missing or changed, and (re)starts it.
#
# Required environment variables:
#   TUNNEL_NAME        unique id, e.g. mdticketing-webapp-testing
#   LOCAL_PORT         port on the nginx host nginx will proxy to
#   REMOTE_PORT        port on the docker host the container is bound to (127.0.0.1)
#   REMOTE_HOST        docker host address
#   REMOTE_USER        ssh user on the docker host
#   REMOTE_SSH_PORT    ssh port on the docker host (default 22)
#   TUNNEL_USER        local system user the tunnel service runs as
#
# Expects:
#   - templates/autossh-tunnel.service.template staged at /tmp/autossh-tunnel.service.template
#   - the tunnel's private key already placed at /etc/ssh-tunnels/${TUNNEL_NAME}.key
#     (owned by TUNNEL_USER, mode 600) -- see docs/ssh-and-secrets-setup.md

set -euo pipefail

: "${TUNNEL_NAME:?TUNNEL_NAME is required}"
: "${LOCAL_PORT:?LOCAL_PORT is required}"
: "${REMOTE_PORT:?REMOTE_PORT is required}"
: "${REMOTE_HOST:?REMOTE_HOST is required}"
: "${REMOTE_USER:?REMOTE_USER is required}"
: "${REMOTE_SSH_PORT:=22}"
: "${TUNNEL_USER:?TUNNEL_USER is required}"

TEMPLATE_PATH="${TEMPLATE_PATH:-/tmp/autossh-tunnel.service.template}"
UNIT_PATH="/etc/systemd/system/tunnel-${TUNNEL_NAME}.service"
KEY_PATH="/etc/ssh-tunnels/${TUNNEL_NAME}.key"

log() { echo "[ensure-tunnel] $*"; }

if [ ! -f "$KEY_PATH" ]; then
  echo "::error::Expected tunnel key at $KEY_PATH -- provision it once, out of band, before running this script." >&2
  exit 1
fi

export TUNNEL_NAME LOCAL_PORT REMOTE_PORT REMOTE_HOST REMOTE_USER REMOTE_SSH_PORT TUNNEL_USER

RENDERED="$(mktemp)"
envsubst '${TUNNEL_NAME} ${LOCAL_PORT} ${REMOTE_PORT} ${REMOTE_HOST} ${REMOTE_USER} ${REMOTE_SSH_PORT} ${TUNNEL_USER}' \
  < "$TEMPLATE_PATH" > "$RENDERED"

if [ -f "$UNIT_PATH" ] && cmp -s "$RENDERED" "$UNIT_PATH"; then
  log "Tunnel unit unchanged."
else
  log "Installing/updating tunnel unit at $UNIT_PATH"
  cp "$RENDERED" "$UNIT_PATH"
  systemctl daemon-reload
fi
rm -f "$RENDERED"

systemctl enable --now "tunnel-${TUNNEL_NAME}.service"
systemctl restart "tunnel-${TUNNEL_NAME}.service"

sleep 1
if systemctl is-active --quiet "tunnel-${TUNNEL_NAME}.service"; then
  log "Tunnel tunnel-${TUNNEL_NAME} is active: 127.0.0.1:${LOCAL_PORT} -> ${REMOTE_HOST}:${REMOTE_PORT}"
else
  echo "::error::Tunnel failed to start. Check: journalctl -u tunnel-${TUNNEL_NAME}.service" >&2
  exit 1
fi
