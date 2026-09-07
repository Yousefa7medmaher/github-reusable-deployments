# Troubleshooting

## "Tag 'X' does not match required pattern"

The pushed tag doesn't match
`^(deploy|destroy)-[a-z0-9-]+\.[a-z0-9-]+\.[a-z0-9-]+\.[0-9]+\.[0-9]+\.[0-9]+$`.
Check for uppercase letters, a missing segment, or a non-strict-semver
version (`1.0` instead of `1.0.0`). See
[Tagging Convention](./tagging-convention.md).

## Deploy job hangs at "Setup SSH"

`ssh-keyscan` can hang if the host is unreachable (wrong IP, firewall
blocking the runner, host down). GitHub-hosted runners have dynamic IPs —
if your firewall allowlists specific IPs, either use a self-hosted runner
with a static/known IP, or allowlist GitHub's published Actions IP ranges
(`https://api.github.com/meta`, look for the `actions` block) instead of
guessing.

## "Health check FAILED. Rolling back." in `deploy.sh`

The new container started but never answered
`http://127.0.0.1:<host_port><health_check_path>` within
`HEALTH_RETRIES × HEALTH_INTERVAL_SECONDS` seconds. The step's logs include
`docker logs --tail 100` of the failed container — read that first. Common
causes: the app takes longer than the default ~30s to boot (raise
`HEALTH_RETRIES`), the health path is wrong for this service, or the app
crashes on missing env vars (check `app_env_file` was actually provided).

## External health check passes locally on the host but fails from the internet

This isolates the problem to the nginx layer or DNS, not the app:

1. `curl -v https://<fqdn>/healthz` from your own machine — check the TLS
   cert (expired? wrong domain?) and the HTTP status code.
2. On the nginx host: `sudo nginx -T | grep -A5 <fqdn>` to confirm the vhost
   was actually written and enabled (`sites-enabled`, not just
   `sites-available`).
3. If using a tunnel: `systemctl status tunnel-<container_name>` and
   `journalctl -u tunnel-<container_name> -n 50` — a failed/flapping tunnel
   means nginx is proxying to a closed port.

## `ensure-tunnel.sh` fails with "Expected tunnel key at ..."

The tunnel's private key must be provisioned **once, out of band**, before
the pipeline ever runs (it's a long-lived systemd credential, not something
CI generates per run — see
[SSH & Secrets Setup](./ssh-and-secrets-setup.md), step 3). This is
intentional: the pipeline should not be able to mint new SSH trust between
hosts on its own.

## `nginx -t` fails after a template change

The workflow step that renders and reloads nginx fails *before* reloading if
`nginx -t` reports an error, so the previous config keeps serving traffic —
nothing is down. Fix the template, re-run the deploy job (the render step is
idempotent and safe to repeat).

## Destroy job fails with "not permitted against the production environment"

This is a hard-coded guard in `destroy-docker.yml`, not a bug. There is no
input or override to bypass it — if you truly need to remove a production
deployment, do it as a deliberate manual operation outside this workflow, or
open a PR to add an explicit, separately-reviewed "production teardown"
workflow rather than relaxing this guard.

## A change to `scripts/*.sh` didn't take effect

`deploy-docker.yml` checks out `tooling_repository` at `tooling_ref`. If an
application repo pins `tooling_ref: v1.2.0` and you only changed `main`, the
change won't be picked up until you cut a new tag and the app repo updates
its pin. See [Versioning](./versioning.md).
