# Tagging Convention

This tooling is triggered by git tags, mirroring the original GitLab pipeline
convention so migration is a drop-in replacement.

## Format

```
deploy-<service>.<project>.<env>.<semver>
destroy-<service>.<project>.<env>.<semver>
```

| Segment | Description | Example |
|---|---|---|
| `<service>` | Deployable unit within the project | `webapp`, `backend`, `worker` |
| `<project>` | Product/tenant grouping | `mdticketing` |
| `<env>` | Target environment | `testing`, `staging`, `production` |
| `<semver>` | Strict `MAJOR.MINOR.PATCH` | `1.0.0` |

### Examples

```
deploy-webapp.mdticketing.testing.1.0.0
deploy-webapp.mdticketing.production.1.0.0
destroy-webapp.mdticketing.testing.1.0.0
```

`destroy-*` tags are rejected outright for `production` by
`destroy-docker.yml`'s built-in guard, and should additionally be restricted
to specific GitHub usernames in the calling workflow's `if:` condition (see
`examples/full-pipeline.yml`).

## How it's parsed

The `parse-deploy-tag` composite action uses a single regex to extract every
field in one pass:

```
^(deploy|destroy)-([a-z0-9-]+)\.([a-z0-9-]+)\.([a-z0-9-]+)\.([0-9]+\.[0-9]+\.[0-9]+)$
```

If a pushed tag doesn't match, the job fails immediately with a clear error
instead of silently deploying with garbage values — **fail fast on malformed
input** is the whole point of parsing the tag in its own dedicated job.

## Why tags instead of branches

- A tag is immutable — once `deploy-webapp.mdticketing.production.1.4.0` is
  pushed, its meaning can never silently change. Branches (`main`, `deploy`)
  can be force-pushed and re-trigger unexpectedly.
- The version is visible in the trigger itself, which makes the deployment
  history readable directly from `git tag -l` / the GitHub Releases/Tags UI,
  without needing to open the Actions log.
- It cleanly supports **re-deploying an older version** (e.g. as a manual
  rollback) by just re-pushing the same tag reference, or the same `<semver>`
  segment from a different branch state — you decide your own re-tag policy.

## Recommended repo protections

- Protect tag pushes to `deploy-*.production.*` and `destroy-*` patterns
  (Settings → Tags → Protected tags, or an org-level ruleset) so only
  release managers/CI bots can create them.
- Pair this with GitHub **Environments** (see
  [Security Best Practices](./security-best-practices.md)) so `production`
  additionally requires a manual approval, independent of who can push tags.
