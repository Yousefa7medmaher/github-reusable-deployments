#!/usr/bin/env bash
# nginx-vhost.sh
# Runs ON THE NGINX HOST. Renders templates/nginx-vhost.conf.template for a
# given FQDN + proxy target, installs it, validates it, and reloads nginx.
# Never restarts nginx outright (that would drop in-flight connections);
# `nginx -s reload` is graceful.
#
# Required environment variables:
#   FQDN               public hostname, e.g. mdticketing-webapp-testing.mobidevlabs.tech
#   PROXY_TARGET        host:port nginx should proxy to, e.g. 127.0.0.1:18080
#   HEALTH_CHECK_PATH   e.g. /healthz
#   ACTION              "enable" (default) or "disable"
#
# Expects the rendered template to already be present at
# /tmp/nginx-vhost.conf.template on this host (copied there by the workflow).

set -euo pipefail

: "${FQDN:?FQDN is required}"
: "${ACTION:=enable}"
TEMPLATE_PATH="${TEMPLATE_PATH:-/tmp/nginx-vhost.conf.template}"
SITES_AVAILABLE="/etc/nginx/sites-available"
SITES_ENABLED="/etc/nginx/sites-enabled"

log() { echo "[nginx-vhost] $*"; }

if [ "$ACTION" = "disable" ]; then
  log "Disabling vhost for $FQDN"
  rm -f "${SITES_ENABLED}/${FQDN}.conf"
  nginx -t
  nginx -s reload
  log "Vhost disabled and nginx reloaded."
  exit 0
fi

: "${PROXY_TARGET:?PROXY_TARGET is required}"
: "${HEALTH_CHECK_PATH:=/healthz}"

log "Rendering vhost for $FQDN -> $PROXY_TARGET"
export FQDN PROXY_TARGET HEALTH_CHECK_PATH
envsubst '${FQDN} ${PROXY_TARGET} ${HEALTH_CHECK_PATH}' \
  < "$TEMPLATE_PATH" > "${SITES_AVAILABLE}/${FQDN}.conf"

ln -sf "${SITES_AVAILABLE}/${FQDN}.conf" "${SITES_ENABLED}/${FQDN}.conf"

log "Validating nginx config"
nginx -t

log "Reloading nginx"
nginx -s reload

log "Vhost active for https://${FQDN} -> ${PROXY_TARGET}"
log "If this is a brand-new domain, run certbot to provision TLS (see docs/nginx-reverse-proxy.md)."
