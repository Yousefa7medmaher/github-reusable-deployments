# Documentation Index

This folder documents the reusable GitHub Actions deployment tooling in this
repository. Read them in this order the first time:

1. [Architecture](./architecture.md) — the big picture: what talks to what.
2. [Tagging Convention](./tagging-convention.md) — how deploys/destroys are triggered.
3. [Inputs Reference](./inputs-reference.md) — every input/secret for every reusable workflow.
4. [SSH & Secrets Setup](./ssh-and-secrets-setup.md) — keys, users, GitHub secrets/environments.
5. [Nginx Reverse Proxy](./nginx-reverse-proxy.md) — domains, subdomains, TLS.
6. [SSH Tunnel Topology](./ssh-tunnel-topology.md) — when nginx and the app run on different hosts.
7. [Environments & Domains](./environments-and-domains.md) — how FQDNs are derived per environment.
8. [Security Best Practices](./security-best-practices.md) — least privilege, approvals, rollback.
9. [Versioning](./versioning.md) — how to pin/upgrade this tooling safely.
10. [Troubleshooting](./troubleshooting.md) — common failures and how to read them.

If you only read one page, read **Architecture** first — everything else
builds on that mental model.
