# Inputs Reference

## `.github/actions/parse-deploy-tag`

| Input | Required | Default | Description |
|---|---|---|---|
| `tag` | yes | — | The tag to parse, typically `${{ github.ref_name }}` |
| `production_domain` | yes | — | Domain suffix for `production` |
| `pre_production_domain` | yes | — | Domain suffix for every non-production env |
| `health_check_path` | no | `/healthz` | Appended to the computed FQDN for `uptime_check_url` |

**Outputs:** `action`, `service_name`, `project_name`, `environment`,
`version`, `is_production`, `fqdn`, `uptime_check_url`.

## `.github/actions/setup-ssh`

| Input | Required | Default | Description |
|---|---|---|---|
| `ssh-private-key` | yes | — | PEM private key content (from a secret) |
| `host` | yes | — | Host to `ssh-keyscan` |
| `port` | no | `22` | SSH port |

## `build-push.yml`

### Inputs

| Input | Type | Default | Description |
|---|---|---|---|
| `image_name` | string | — | e.g. `myorg/app` (no registry, no tag) |
| `registry` | string | `docker.io` | `docker.io`, `ghcr.io`, or `host:port` of a private registry |
| `context` | string | `.` | Build context |
| `dockerfile` | string | `Dockerfile` | Relative to `context` |
| `platforms` | string | `linux/amd64` | Comma-separated buildx platforms, e.g. `linux/amd64,linux/arm64` |
| `build_args` | string | `""` | Newline-separated `KEY=VALUE` |
| `tags` | string | — | Newline/comma-separated tags (without registry/image prefix) |
| `push` | boolean | `true` | Set `false` to build-only (PR validation) |
| `use_cache` | boolean | `true` | GitHub Actions layer cache |
| `runner` | string | `ubuntu-latest` | Runner label |

### Secrets

| Secret | Required | Description |
|---|---|---|
| `registry_username` | yes | Registry login username |
| `registry_password` | yes | Registry password / access token (never a raw account password for Docker Hub — use a token) |

### Outputs

`image_ref` (primary pushed ref), `image_digest`.

## `deploy-docker.yml`

### Inputs

| Input | Type | Default | Description |
|---|---|---|---|
| `environment` | string | — | Also used as the GitHub Environment name (approvals, environment secrets) |
| `container_name` | string | — | Docker container name on the host |
| `image` | string | — | Full image ref to deploy |
| `container_port` | string | — | Port the app listens on inside the container |
| `host_port` | string | — | Port on `127.0.0.1` of the docker host |
| `fqdn` | string | — | Public hostname |
| `health_check_path` | string | `/healthz` | Used for both local and external checks |
| `restart_policy` | string | `unless-stopped` | Docker restart policy |
| `docker_network` | string | `""` | Optional docker network to attach to |
| `extra_docker_args` | string | `""` | Extra flags appended to `docker run` (e.g. volumes) |
| `deploy_ssh_host` / `_user` / `_port` | string | `_port` defaults to `22` | Docker host connection details |
| `use_ssh_tunnel` | boolean | `false` | `true` when nginx is on a different host |
| `nginx_ssh_host` / `_user` / `_port` | string | `_port` defaults to `22` | Only used when `use_ssh_tunnel: true` |
| `tunnel_local_port` | string | `""` | Port on the nginx host the tunnel exposes locally |
| `tunnel_user` | string | `tunnel` | System user the systemd tunnel unit runs as |
| `tooling_repository` | string | — | This repo's `org/name`, so the workflow can check out its own scripts |
| `tooling_ref` | string | `main` | Pin this to a tag in production (see [Versioning](./versioning.md)) |
| `runner` | string | `ubuntu-latest` | Runner label |

### Secrets

| Secret | Required | Description |
|---|---|---|
| `deploy_ssh_private_key` | yes | Key for the docker host |
| `nginx_ssh_private_key` | only if `use_ssh_tunnel: true` | Key for the nginx/edge host |
| `app_env_file` | no | Full contents of a runtime `.env` file, written to the host with `umask 077`, never logged |

### Outputs

`public_url` — `https://<fqdn>`.

## `destroy-docker.yml`

Same connection inputs as `deploy-docker.yml` (`deploy_ssh_*`,
`nginx_ssh_*`, `use_ssh_tunnel`, `tooling_repository`, `tooling_ref`,
`runner`), plus `container_name` and `fqdn`. Refuses to run when
`environment == 'production'` regardless of who triggers it — see
[Security Best Practices](./security-best-practices.md) for the additional
actor-based restriction recommended in the calling workflow.
