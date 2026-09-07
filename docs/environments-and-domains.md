# Environments & Domains

## GitHub Environments vs. deployment environments

Two related but distinct concepts are both called "environment" here:

1. **The `environment` string** parsed from the tag (`testing`, `staging`,
   `production`, ...) — this drives the FQDN and which host/port config you
   pass in.
2. **GitHub's `environment:` key** on the `deploy`/`destroy` jobs — this is
   GitHub's own feature for environment-scoped secrets, required reviewers,
   and deployment history. `deploy-docker.yml` sets
   `environment: ${{ inputs.environment }}`, so as long as you create a
   matching GitHub Environment (`Settings → Environments`) named `testing`,
   `staging`, `production`, etc., you get approval gates and secret scoping
   for free, with **zero extra workflow code**.

Set this up once per application repo:

- `Settings → Environments → New environment → production`
- Add **required reviewers** (people who must approve before the job runs)
- Add environment secrets there (e.g. a production-only `DEPLOY_SSH_PRIVATE_KEY`
  if production runs on a different host than staging)

## FQDN derivation

Implemented in `.github/actions/parse-deploy-tag/action.yml`:

```
production:      <project>-<service>.<production_domain>
non-production:  <project>-<service>-<environment>.<pre_production_domain>
```

To change this scheme (e.g. to `<environment>.<project>-<service>.<domain>`),
edit the `FQDN=` lines in that one composite action — every workflow that
consumes its `fqdn` output picks up the change automatically, nothing else
needs to change.

## Adding a new environment

No workflow code changes needed. To add e.g. `uat`:

1. Push a tag like `deploy-webapp.mdticketing.uat.1.0.0`.
2. `parse-deploy-tag` computes `mdticketing-webapp-uat.<pre_production_domain>`
   automatically (it treats any non-`production` value as pre-production).
3. Create a GitHub Environment named `uat` if you want distinct
   secrets/approvals for it; otherwise it will fail at the `environment:`
   key if the name doesn't exist yet — create it first, even with no
   protection rules, the first time you use a new environment name.
4. Make sure DNS/wildcard covers the new subdomain (see
   [Nginx Reverse Proxy](./nginx-reverse-proxy.md)).

## Per-environment host/port choices

`host_port`, `container_port`, `deploy_ssh_host`, etc. are plain workflow
inputs — the calling workflow decides them, typically by branching on
`needs.parse-tag.outputs.environment` or by using different GitHub
Environments with different `vars.DEPLOY_SSH_HOST` values per environment
(preferred — keeps the calling YAML free of `if/else` chains).
