# Architecture

## What this repository is

A **tooling repository** of reusable GitHub Actions workflows and composite
actions that any number of application repositories can call. It replaces a
GitLab CI pipeline (build → deploy/destroy over SSH, driven by a tag naming
convention) with an equivalent, more configurable GitHub Actions setup.

Nothing in here runs on its own — application repositories reference these
workflows with `uses: YOUR_ORG/reusable-deploy-workflows/.github/workflows/<name>.yml@<ref>`.

## Components

| Component | Type | Purpose |
|---|---|---|
| `parse-deploy-tag` | composite action | Parses `deploy-<service>.<project>.<env>.<semver>` tags into structured outputs |
| `setup-ssh` | composite action | Loads a private key into an ssh-agent and pins the host key |
| `build-push.yml` | reusable workflow | Builds a Docker image and pushes it to **any** registry (Docker Hub, GHCR, private) |
| `deploy-docker.yml` | reusable workflow | Deploys the image over SSH, configures nginx + domain routing, optional SSH tunnel |
| `destroy-docker.yml` | reusable workflow | Tears down a non-production deployment |
| `scripts/*.sh` | shell scripts | Executed **on the remote hosts** over SSH — this is where the actual Docker/nginx/systemd logic lives |
| `templates/*.template` | config templates | Rendered with `envsubst` on the remote host (nginx vhost, autossh systemd unit) |

## Why scripts live in the tooling repo, not inline in YAML

Keeping the actual logic in `scripts/*.sh` (rather than long inline `run:`
blocks) gives you:

- **Testability** — you can run `shellcheck scripts/*.sh` and even execute
  them locally against a test host without touching GitHub Actions at all.
- **Single source of truth** — the deploy workflow checks out this repo at a
  pinned ref and pipes the script over SSH, so every consuming app repo runs
  the exact same, reviewed logic.
- **Small diffs** — a fix to the rollback logic is one commit here, not a
  copy-pasted YAML edit in every application repo.

## Two supported network topologies

```
Topology A — nginx and the app share a host (simplest)
┌─────────────────────────────┐
│         docker-host          │
│  ┌────────┐    ┌──────────┐  │
│  │ nginx  │───▶│ container│  │       Internet ──▶ nginx:443 (TLS)
│  │ :80/443│    │127.0.0.1:│  │
│  └────────┘    │  18080   │  │
│                └──────────┘  │
└─────────────────────────────┘

Topology B — nginx on a public edge host, app on a private host (use_ssh_tunnel: true)
┌───────────────┐        SSH tunnel         ┌───────────────┐
│  edge-host    │  127.0.0.1:28080 ────────▶│  docker-host  │
│  (public IP)  │  (autossh, systemd)       │  (private IP) │
│  nginx :443   │                           │  container    │
│    │          │                           │  127.0.0.1:   │
│    ▼          │                           │    18080      │
│  proxy_pass   │                           └───────────────┘
│  127.0.0.1:   │
│    28080      │
└───────────────┘
        ▲
        │ Internet (TLS)
```

In both topologies **the application container is never bound to a public
interface** — only to `127.0.0.1`. Public exposure is always through nginx,
and only nginx's `:80`/`:443` are open to the internet at the firewall level.
See [SSH Tunnel Topology](./ssh-tunnel-topology.md) for the full reasoning
and [Security Best Practices](./security-best-practices.md) for the firewall
rules this assumes.

## End-to-end flow (deploy)

1. A tag matching `deploy-<service>.<project>.<env>.<semver>` is pushed.
2. `parse-tag` job parses it into `service_name`, `project_name`,
   `environment`, `version`, `fqdn`, etc.
3. `build-push.yml` builds the image and pushes it with a version tag and a
   `-latest` tag.
4. `deploy-docker.yml`:
   a. SSHes into the docker host and runs `deploy.sh` (pull, rename-and-verify
      rollback strategy, health check on `127.0.0.1:<host_port>`).
   b. If `use_ssh_tunnel: true`, SSHes into the nginx/edge host and ensures a
      persistent `autossh` systemd tunnel is up.
   c. SSHes into the nginx host and renders/reloads the nginx vhost for the
      target FQDN, pointing at either the tunnel's local port or the docker
      host's port directly.
   d. Runs an **external** health check against the public HTTPS URL — this
      is the only step that proves the whole chain (DNS → TLS → nginx →
      tunnel → container) actually works end to end.
5. On failure at any point, `deploy.sh`'s rollback restores the previous
   container automatically; nginx/tunnel steps fail the job loudly rather
   than silently leaving a broken vhost in place.
