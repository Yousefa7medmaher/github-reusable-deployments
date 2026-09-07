# Versioning This Tooling Repo

Because `deploy-docker.yml` and `destroy-docker.yml` check themselves out
via `tooling_repository`/`tooling_ref` to fetch `scripts/` and `templates/`,
and because application repos reference the workflow files themselves via
`uses: .../<workflow>.yml@<ref>`, **this repo's tag/ref is a real production
dependency** for every consuming repo, not just documentation.

## Rules

1. Cut a semver tag (`v1.0.0`, `v1.1.0`, ...) for every change that affects
   behavior — new inputs are a `minor`, breaking changes to existing
   inputs/outputs or script behavior are a `major`.
2. Move a floating major tag (`v1`) to always point at the latest compatible
   release, so consumers who pin `@v1` get non-breaking fixes automatically:
   ```bash
   git tag -f v1 v1.3.0
   git push origin v1 --force
   ```
3. **Production** application workflows should pin `tooling_ref` (and the
   `uses:` ref) to an exact tag (`v1.3.0`), not the floating `v1`, so a
   force-moved tag can never change production behavior without a deliberate
   redeploy. Non-production environments can safely track `v1` to get fixes
   sooner.
4. Never delete a tag that any application repo's workflow file still
   references — treat published tags as immutable public API.

## Suggested `CHANGELOG.md` discipline

Keep a `CHANGELOG.md` at the repo root (Keep a Changelog format) and update
it in the same PR that changes any workflow input, script behavior, or
template. The five minutes this costs pays for itself the first time a
deploy behaves unexpectedly after an update and someone needs to find out
what changed.
