# Security

## Reporting a vulnerability

Report a vulnerability in this repository privately, through its
**Security** tab: choose **Report a vulnerability**. Do not open a public
issue or pull request for it.

Licensed operators can also report through the support channel named in
their license agreement.

Include the image tag or digest, the affected file, package or tool, the
steps to reproduce and the impact you expect. Leave out real credentials,
tokens and runner logs from a customer tenant.

## Scope

- The image definition: the `Dockerfile`, `entrypoint.sh` and the token
  scripts
- The packages and tools baked into the published
  `ghcr.io/nrit-solutions/alz-runner` image
- The build, scan, sign and release workflows under `.github/workflows/`

Vulnerabilities in the GitHub Actions runner itself or in an upstream base
image belong with their maintainers. Vulnerabilities in the PR-ops engine
belong with the engine: report them on `nrit-solutions/tfpr`. Problems in
how a tenant deploys the runners belong with `nrit-solutions/nrit-alz-bootstrap`.

## What happens next

The report is acknowledged within one business day. A vulnerability rated
critical is fixed within ten business days of confirming it, as a release
of the image. Other fixes ship in the next release.

## Weekly scan of the published image

The `scan-published` workflow scans the image that `latest` points at, by
digest, every Monday and on demand (`workflow_dispatch`). It uses the release
scan's settings: trivy, CRITICAL only, fixed findings only, and the same
`.trivyignore`. It builds, pushes, signs and tags nothing.

When the Vulnerability scan step fails with a findings table, the published
image has a CRITICAL vulnerability with a fix available. Releases stay
manual, so the fix is a release cut by hand. Find the package in the table.
Most inputs are pinned (the base image digest, the az CLI, the Actions
runner, checkov, conftest), so bump the pin that carries the fix first; only
an Ubuntu apt package is fixed by a plain rebuild. Then tag `vX.Y.Z` on main
at the level the changelog calls for, and roll the new digest out to the
bootstrap pin. A run that fails before the table, on the registry, the trivy
database or a timeout, found nothing: rerun it. Waive a finding in
`.trivyignore` only with a reason, a date and a re-check condition.

GitHub emails the failure of a scheduled run to the person who last changed
its cron line, and turns schedules off in a repository with no activity for
60 days. If the workflow shows as disabled in the Actions tab, enable it
again.
