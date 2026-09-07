# Security Best Practices

## Principle of least privilege, applied concretely

- **Dedicated deploy users**, never `root`, never your personal account (see
  [SSH & Secrets Setup](./ssh-and-secrets-setup.md)).
- **Scoped `sudo`** on the nginx host — only the exact commands the scripts
  run, via `/etc/sudoers.d/ci-deploy`, never `ALL=(ALL) NOPASSWD: ALL`.
- **`permitopen`-restricted tunnel keys** — the autossh key can forward to
  one port and do nothing else, enforced in `authorized_keys` itself, not
  just by convention.
- **Registry tokens, not passwords** — `registry_password` should be a
  scoped access token (Docker Hub access token, GHCR PAT with `write:packages`
  only) so it can be revoked without changing your account password.

## GitHub Environments as a policy boundary

Use one GitHub Environment per deployment environment (`testing`, `staging`,
`production`):

- **Required reviewers** on `production` turns every production deploy into
  an explicit, auditable human approval — without adding a single line of
  workflow YAML (the `environment:` key on the job is all it takes).
- **Environment-scoped secrets** mean a compromised `testing` workflow run
  never has access to the production SSH key, even if an attacker fully
  controls that job.
- **Deployment history** — GitHub records every environment deployment with
  status, giving you an audit trail independent of your own logging.

## Restricting `destroy`

`destroy-docker.yml` refuses to run when `inputs.environment == 'production'`
as a hard-coded guard — this cannot be bypassed by workflow input mistakes.
Additionally restrict *who* can trigger destroys at the calling-workflow
level, mirroring the original GitLab rule:

```yaml
if: >
  needs.parse-tag.outputs.action == 'destroy' &&
  needs.parse-tag.outputs.is_production == 'false' &&
  (github.actor == 'jakob' || github.actor == 'Abukamel')
```

Prefer checking against a GitHub **team** membership via the API/a small
composite action once you have more than a couple of names to maintain —
hard-coded usernames in `if:` conditions get stale.

## Tag protection

Protect `deploy-*.production.*` tag patterns (Settings → Tags → Protected
tags, or an org ruleset) so only people/bots with explicit release
permission can create a tag that triggers a production deploy at all. This
is a second, independent layer on top of the GitHub Environment approval —
protected tags stop the *trigger*, environment approval stops the *run*.

## Rollback is not optional

`deploy.sh`'s rename-and-verify strategy means a failed health check always
restores the previous known-good container automatically, without human
intervention, within the same pipeline run. Treat any change to that
rollback logic as security-sensitive: a deploy script that "optimizes away"
the rollback path trades a rare inconvenience (a slightly slower deploy) for
a much worse one (a bad deploy staying live because nobody caught it).

## Never bind application ports publicly

Every container is started with `-p 127.0.0.1:<host_port>:<container_port>`.
Reviewers of changes to `deploy.sh`/`extra_docker_args` should specifically
watch for someone changing this to `-p <host_port>:<container_port>`
(dropping the `127.0.0.1:` prefix) — that single character change is the
difference between "only nginx can reach this" and "the whole internet can."

## Secrets in transit and at rest

- `app_env_file` is piped to the remote host over the existing SSH
  connection and written with `umask 077` (owner-read/write only) — it is
  never passed as a command-line argument (which would leak into shell
  history / `ps` output) and never echoed to the Actions log.
- Avoid printing `${{ secrets.* }}` in any `run:` step, including for
  debugging — GitHub redacts known secret values in logs, but only for exact
  matches, so a secret that's been transformed (base64, substring, etc.)
  before printing will **not** be masked.

## Supply-chain hygiene for the workflows themselves

- Pin third-party actions (`docker/build-push-action`, etc.) to a specific
  major version tag as done in this repo, and consider pinning to a full
  commit SHA for anything security-sensitive.
- Pin `tooling_ref` (this repo's own ref) to a released tag in every
  application repo's production workflow — never `main` — so a change here
  can't silently alter production deploy behavior the moment it's merged.
  See [Versioning](./versioning.md).
