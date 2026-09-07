# SSH & Secrets Setup

## 1. Generate dedicated deploy keys (never reuse personal keys)

On your workstation (or a secure bastion), generate one key **per role**:

```bash
ssh-keygen -t ed25519 -f deploy_docker_host -C "ci-deploy@docker-host" -N ""
ssh-keygen -t ed25519 -f deploy_nginx_host  -C "ci-deploy@nginx-host"  -N ""
```

Why separate keys per host/role instead of one shared key:

- A leaked key only grants access to one machine's deploy account, not both.
- You can revoke/rotate one without touching the other pipeline.

## 2. Create a locked-down deploy user on each remote host

```bash
sudo useradd --system --create-home --shell /bin/bash ci-deploy
sudo usermod -aG docker ci-deploy      # only on the docker host
sudo mkdir -p /home/ci-deploy/.ssh
sudo cp deploy_docker_host.pub /home/ci-deploy/.ssh/authorized_keys
sudo chown -R ci-deploy:ci-deploy /home/ci-deploy/.ssh
sudo chmod 700 /home/ci-deploy/.ssh
sudo chmod 600 /home/ci-deploy/.ssh/authorized_keys
```

On the nginx host, additionally grant **only** the specific `sudo` rights the
scripts need (not full root) via `/etc/sudoers.d/ci-deploy`:

```
ci-deploy ALL=(root) NOPASSWD: /usr/sbin/nginx -t
ci-deploy ALL=(root) NOPASSWD: /usr/sbin/nginx -s reload
ci-deploy ALL=(root) NOPASSWD: /usr/bin/tee /etc/nginx/sites-available/*
ci-deploy ALL=(root) NOPASSWD: /bin/ln -sf /etc/nginx/sites-available/* /etc/nginx/sites-enabled/*
ci-deploy ALL=(root) NOPASSWD: /bin/rm -f /etc/nginx/sites-enabled/*
ci-deploy ALL=(root) NOPASSWD: /bin/systemctl restart tunnel-*
ci-deploy ALL=(root) NOPASSWD: /bin/systemctl enable tunnel-*
ci-deploy ALL=(root) NOPASSWD: /bin/systemctl disable tunnel-*
ci-deploy ALL=(root) NOPASSWD: /bin/systemctl daemon-reload
```

This is the single most important habit in this whole setup: **the CI user
should never have unrestricted sudo**, even though it's only used by
automation.

## 3. Provision the tunnel key (topology B only)

If `use_ssh_tunnel: true`, the *nginx host* also needs a key to reach the
*docker host* directly (independent of GitHub Actions — the tunnel is a
long-lived systemd service, not something the workflow keeps open):

```bash
ssh-keygen -t ed25519 -f tunnel_key -C "autossh-tunnel" -N ""
sudo mkdir -p /etc/ssh-tunnels
sudo cp tunnel_key /etc/ssh-tunnels/<container_name>.key
sudo chown tunnel:tunnel /etc/ssh-tunnels/<container_name>.key
sudo chmod 600 /etc/ssh-tunnels/<container_name>.key
# ... and add tunnel_key.pub to the docker host's ci-deploy (or a dedicated
# `tunnel` user's) authorized_keys, restricted to port-forwarding only:
#   command="echo 'no shell access'",no-pty,no-X11-forwarding,no-agent-forwarding,permitopen="127.0.0.1:18080" ssh-ed25519 AAAA...
```

The `permitopen` restriction in `authorized_keys` is what makes this key
useless for anything except forwarding to that one port — even if it leaks,
it cannot open a shell or reach other ports.

## 4. Add secrets/variables to GitHub

In each **application repo** (or at the org level if shared):

| Type | Name | Value |
|---|---|---|
| Secret | `DEPLOY_SSH_PRIVATE_KEY` | contents of `deploy_docker_host` (private key) |
| Secret | `NGINX_SSH_PRIVATE_KEY` | contents of `deploy_nginx_host` (only if topology B) |
| Secret | `DOCKERHUB_TOKEN` | a Docker Hub **access token**, not your account password |
| Secret | `APP_ENV_FILE` | full contents of the runtime `.env` (optional) |
| Variable | `DEPLOY_SSH_HOST` | docker host IP/hostname |
| Variable | `DEPLOY_SSH_USER` | `ci-deploy` |
| Variable | `NGINX_SSH_HOST` | edge host IP/hostname (topology B) |
| Variable | `NGINX_SSH_USER` | `ci-deploy` |

Prefer scoping secrets to **GitHub Environments** (`Settings → Environments →
production`) rather than repo-wide secrets, so a `testing`-tagged deploy run
never even has access to the production private key. See
[Security Best Practices](./security-best-practices.md).

## 5. Sanity-check before wiring up CI

```bash
ssh -i deploy_docker_host ci-deploy@<docker-host> "docker ps"
ssh -i deploy_nginx_host  ci-deploy@<nginx-host>  "nginx -t"
```

If either of these fails, fix it locally before debugging it through GitHub
Actions logs — it's always faster.
