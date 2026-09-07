# Nginx Reverse Proxy, Domains & TLS

## How routing works

Every deployed service gets its own nginx server block, keyed by FQDN, that
proxies to `127.0.0.1:<port>` — either the container's port directly
(topology A) or the local end of an SSH tunnel (topology B). See
`templates/nginx-vhost.conf.template` for the exact config that gets
rendered, and [Architecture](./architecture.md) for the two topologies.

The container itself **never listens on a public interface**. This is
enforced by `deploy.sh`, which always runs:

```
docker run -p 127.0.0.1:<host_port>:<container_port> ...
```

Nginx (or the tunnel) is the *only* path from the internet to the app.

## Subdomain scheme

| Environment | FQDN pattern | Example |
|---|---|---|
| non-production | `<project>-<service>-<env>.<domain>` | `mdticketing-webapp-testing.mobidevlabs.tech` |
| production | `<project>-<service>.<domain>` | `mdticketing-webapp.mobidevlabs.tech` |

This is computed automatically by `parse-deploy-tag` — see
[Environments & Domains](./environments-and-domains.md) for the exact logic
and how to customize it (e.g. if you prefer `<env>.<project>.<domain>`
instead).

## DNS

Point either:

- A wildcard record `*.<domain>` at the nginx/edge host's public IP (least
  maintenance — every new service/environment just works), or
- Individual `A`/`CNAME` records per FQDN if you want DNS changes to be an
  explicit, reviewed step before a new service can go live.

## TLS with Let's Encrypt (certbot)

The rendered vhost only defines the `:80` server block. Provision TLS once
per new FQDN, on the nginx host:

```bash
sudo apt-get install -y certbot python3-certbot-nginx
sudo certbot --nginx -d <fqdn> --non-interactive --agree-tos -m you@example.com
```

Certbot edits the vhost file in place to add the `:443` block and the
`80 → 443` redirect, and installs its own renewal timer
(`systemctl list-timers | grep certbot`). Because `nginx-vhost.sh` always
re-renders the **same file path**, running it again later (e.g. re-deploying
the same service) will **overwrite certbot's HTTPS block**. Two ways to
handle this safely:

1. **Recommended:** run certbot once for each new FQDN as a manual,
   documented step the first time a service is deployed, and treat
   subsequent `nginx-vhost.sh` runs as idempotent no-ops for existing FQDNs
   (add a guard: skip re-render if the file already contains a `listen 443`
   block). This is the simplest mental model — CI manages routing, humans
   manage certs.
2. Automate it by extending `nginx-vhost.sh` to check
   `certbot certificates -d <fqdn>` and invoke certbot automatically for new
   FQDNs. Do this once you're comfortable with the manual flow and want
   fully hands-off provisioning of new services.

## Testing a vhost change without downtime

`nginx-vhost.sh` always runs `nginx -t` before `nginx -s reload`. If `-t`
fails, the script exits non-zero (and the workflow fails) **without**
reloading — the previously running nginx config keeps serving traffic
untouched. This is why a syntax error in one service's config can never take
down every other service on the same nginx host.
