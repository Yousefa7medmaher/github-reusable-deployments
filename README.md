<p align="center"><img src="./.github/assets/header.svg" width="100%" alt="Reusable deployments. Push a tag, and these workflows build the image, deploy it over SSH and route the domain through nginx."/></p>

Reusable GitHub Actions workflows for building Docker images and deploying
them over SSH, with configurable registries, environments, domain/subdomain
routing through nginx, and an optional SSH-tunnel topology for cases where
nginx and the application run on different hosts.

This is a GitHub Actions equivalent of a tag-driven GitLab CI pipeline
(`deploy-<service>.<project>.<env>.<semver>` / `destroy-...`), generalized so
any number of application repositories can reuse the same, reviewed
deployment logic instead of copy-pasting YAML.

**Start here → [`docs/README.md`](./docs/README.md)**

## <img src="./.github/assets/icon-structure.svg" width="30" align="top" alt=""/> Repository layout

```
.github/
  workflows/
    build-push.yml       # reusable: build & push a Docker image to any registry
    deploy-docker.yml     # reusable: deploy over SSH, nginx routing, optional SSH tunnel
    destroy-docker.yml    # reusable: tear down a non-production deployment
  actions/
    parse-deploy-tag/     # composite: parses deploy-/destroy- tags
    setup-ssh/             # composite: loads a key into ssh-agent + pins host key
scripts/                   # shell scripts executed on remote hosts over SSH
templates/                 # nginx vhost + systemd tunnel unit templates (envsubst)
examples/                  # copy-paste starting points for a consuming app repo
docs/                      # full documentation (read docs/README.md first)
```

## <img src="./.github/assets/icon-install.svg" width="30" align="top" alt=""/> Quick start (as a consuming application repo)

1. Fork/copy this repo, or use it as-is if `YOUR_ORG/reusable-deploy-workflows`
   already exists in your org.
2. In your application repo, copy `examples/full-pipeline.yml` to
   `.github/workflows/deploy.yml` and replace the placeholders
   (`YOUR_ORG/...`, image name, domain).
3. Follow [`docs/ssh-and-secrets-setup.md`](./docs/ssh-and-secrets-setup.md)
   to provision deploy users/keys and add the required GitHub
   secrets/variables.
4. Push a tag: `git tag deploy-webapp.myproject.testing.1.0.0 && git push --tags`.

## <img src="./.github/assets/icon-install.svg" width="30" align="top" alt=""/> Requirements on target hosts

- Docker host: Docker Engine, `curl` (for the local health check in
  `deploy.sh`).
- Nginx/edge host: `nginx`, `envsubst` (part of `gettext-base`/`gettext`),
  and `autossh` + `systemd` if using the SSH-tunnel topology.

## <img src="./.github/assets/icon-license.svg" width="30" align="top" alt=""/> License

Add your organization's license of choice here.
