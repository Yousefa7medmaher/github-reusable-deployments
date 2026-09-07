# SSH Tunnel Topology (nginx and the app on different hosts)

## When you need this

Set `use_ssh_tunnel: true` when the nginx/edge host that terminates public
traffic is **not** the same machine as the docker host running your
container — the common case when the docker host sits in a private subnet
with no public IP at all, and only the edge host is internet-facing.

## How it works

1. On the **nginx host**, a `systemd` service runs `autossh`, which opens a
   persistent SSH connection to the **docker host** and forwards
   `127.0.0.1:<tunnel_local_port>` (on the nginx host) to
   `127.0.0.1:<host_port>` (on the docker host) — see
   `templates/autossh-tunnel.service.template`.
2. Nginx's `proxy_pass` then points at `127.0.0.1:<tunnel_local_port>` — from
   nginx's point of view it's just talking to localhost; it has no idea the
   traffic is actually being forwarded across the network.
3. `autossh` (not plain `ssh`) is used specifically because it monitors the
   tunnel and reconnects automatically if it drops — a plain `ssh -L` process
   that dies leaves nginx proxying to a closed port with no automatic
   recovery.
4. `ExitOnForwardFailure=yes` plus systemd's `Restart=always` means: if the
   forward can't be established (e.g. the docker host is temporarily
   unreachable), the whole `ssh` process exits, and systemd retries every 5
   seconds until it succeeds — you get automatic recovery without a custom
   watchdog script.

## Why not just open the docker host's port to the internet instead?

You could, but then:

- The container port becomes a direct attack surface, bypassing nginx's rate
  limiting, TLS termination, and request filtering.
- Firewall rules must track every service's port instead of just `22`
  (tunnel) inbound to the docker host and `80`/`443` inbound to the edge
  host.
- Rotating/restricting the docker host's exposure to "SSH from this one edge
  host's IP only" is far simpler to reason about and audit than "these N
  application ports from anywhere."

## `ensure-tunnel.sh` idempotency

`scripts/ensure-tunnel.sh` renders the systemd unit from the template and
only rewrites/reloads it if the content actually changed (`cmp`). This means
re-running a deploy for a service whose tunnel is already correctly
configured is a fast no-op on the tunnel side — it does not bounce an
already-healthy tunnel just because the pipeline ran again.

## One tunnel per service, or one tunnel for many?

This tooling provisions **one tunnel per service** (`tunnel-<container_name>`)
mapping to **one port on each side**. Trade-offs:

- **Pros:** a problem with one service's tunnel can't affect another's; you
  can restart/rotate keys per service independently.
- **Cons:** more systemd units and more local ports to track on the nginx
  host as the number of services grows.

If you outgrow this (dozens of services), consider a single multiplexed
tunnel with one `-L` flag per service in the same `autossh` invocation, or
moving to a proper overlay network (Tailscale/WireGuard) between the hosts —
at that scale, a VPN mesh is usually less operational overhead than N
individual SSH tunnels. This tooling deliberately starts simple; don't
introduce that complexity before you need it.

## Firewall checklist for topology B

| Host | Inbound allowed from | Port |
|---|---|---|
| nginx/edge host | Internet | 80, 443 |
| nginx/edge host | Your admin IPs | 22 |
| docker host | nginx/edge host's IP only | 22 |
| docker host | nowhere else | — |
