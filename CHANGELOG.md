# Changelog

Every release of the `ghcr.io/nrit-solutions/alz-runner` image. The version
is the image tag; the digest printed by the release run is the value the
bootstrap pins. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the image
follows Semantic Versioning on its contract: tool or runner bumps are minor,
CVE rebuilds are patch, removing or renaming a baked tool is major.

## [Unreleased]

## [2.6.0] - 2026-12-23

### Added

- The `scan-published` workflow scans the image that `latest` points at, by
  digest, every week and on `workflow_dispatch`, with the release scan's
  trivy settings and `.trivyignore`. It fails on a fixable CRITICAL finding,
  needs only `contents: read`, and builds, pushes, signs and tags nothing.
  SECURITY.md says what a failed run means and that the fix is a release
  cut by hand. No image change.
- Pull requests lint Markdown with markdownlint-cli2, also when they change
  only docs. The rules live in `.markdownlint-cli2.jsonc`. No image change.
- `AGENTS.md` names the checks to run before a review: the Markdown lint
  always, plus the image build when a change touches more than docs. No
  image change.
- `GH_RUNNER_SHA256`: the runner tarball is downloaded with `curl -fL` and
  must match this SHA-256, so a tampered or failed download fails the build.
  Renovate updates it together with `GH_RUNNER_VERSION`.
- `AZURE_CLI_VERSION`: the az CLI version, tracked by Renovate. The
  Microsoft apt key is committed in `keys/microsoft.asc`. `gnupg`,
  `lsb-release` and `apt-transport-https`, which the old install script
  brought in, stay installed.
- Dependabot proposes base image digest updates (`docker` ecosystem).

### Changed

- Every input the build downloads itself is pinned and verified. The base image is pinned by digest. The az
  CLI installs from the Microsoft apt repository at a pinned version instead
  of `curl | bash`. checkov and its dependencies install from the hashed
  `requirements/checkov.txt` with `--require-hashes --only-binary :all:`;
  the `CHECKOV_VERSION` build argument is gone, the version lives in
  `requirements/checkov.in`. `docker build .` with no build arguments still
  builds the image.
- `GH_RUNNER_VERSION` now holds the release tag (`v2.339.1`); a value without
  the `v` still works. An empty version or hash fails the build instead of
  downloading the latest runner. A build for a platform other than
  linux/amd64 fails with a clear error instead of a hash mismatch.
- conftest is checked against `CONFTEST_SHA256`, kept in the repository,
  instead of the `checksums.txt` from the same release as the tarball.
- The release workflow publishes exactly the image it scanned and signed. It
  pushes the image by digest with no tag, scans that digest from the registry,
  signs it and its SBOM, and only then tags it. It fails unless the tags
  resolve to the signed digest. It used to scan one
  build, push a second, and move the public tags before signing. The workflow
  name and its tag trigger are unchanged, so the documented `cosign verify`
  identity still holds. Pull requests run the push by digest, the scan, the
  retag and the digest check against a throwaway registry, without signing.
  No image change.
- A published release tag never moves. The release fails, and says why, when
  `X.Y.Z` already exists in the registry on another digest; on the same
  digest it keeps the tag and goes on. `latest` moves only when the version is a stable `X.Y.Z` and the
  highest among the repository's `v*` tags, so an older patch or a
  pre-release tags `X.Y.Z` only and logs why. The GitHub release is marked
  latest, or pre-release, to match. It used to move both tags on every `v*`
  tag. Pull requests test each case against the throwaway
  registry. No image change.
- The GitHub Actions runner 2.338.2 to 2.339.1. It no longer bundles Node 20:
  actions that declare `node20` or older still load and run on Node 24, and the
  `ACTIONS_ALLOW_USE_UNSECURE_NODE_VERSION` opt-out no longer works.
- The release workflow takes the Dependabot action bumps:
  `docker/login-action` 4.8.0, `sigstore/cosign-installer` 4.1.4 (cosign 3.0.6
  to 3.1.5) and `anchore/sbom-action` 0.24.4. No image change.

### Removed

- The pip, PyJWT and certifi lifts inside the az CLI's bundled Python. az
  2.94.1 ships fixed versions and the vulnerability scan stays clean
  without them.
- The `.trivyignore` waivers for CVE-2026-137199 (cross-spawn) and
  CVE-2026-59873 (node-tar). The vulnerable copies sat in the npm of the
  bundled Node 20, which runner 2.339.1 no longer ships.

## [2.5.0] - 2026-11-17

### Added

- `zstd`. Without it `actions/cache` falls back to gzip on the runner. On
  2026-11-17 a 222 MB provider cache took 8 s to unpack and 32 s to compress
  inside a plan job. Cache entries saved with gzip are not read by a runner
  with zstd, so the first job on the new image saves each cache once more.

## [2.4.0] - 2026-11-09

### Changed

- The idle watchdog tells a quiet repository from a stall. A runner that got
  no job while a job it could serve was already queued logs one
  `RUNNER_STALLED:` line and exits 1, the 2026-11-05 failure mode, which the
  clean exit hid. With nothing queued, or when the queue cannot be read, it
  exits 0 as before. Reading the queue needs Actions read, which the runners
  App already has (#22).

## [2.3.0] - 2026-11-09

### Changed

- The image starts the runner through `run.sh` instead of the listener
  directly. A runner older than GitHub's current release downloads the update
  at start-up and runs its job, where it used to exit with code 4 and leave the
  job queued: the cause of the 2026-11-05 outage (#19). The runner that runs
  can therefore be newer than `GH_RUNNER_VERSION`; bumping the pin removes the
  start-up download.

### Added

- An ephemeral runner that gets no job within `RUNNER_IDLE_TIMEOUT` seconds
  (default 600, `0` turns it off) stops and exits cleanly, so the job does not
  retry it. A runner GitHub never serves, as in the 2026-11-05 outage, now
  costs ten minutes instead of the two-hour replica timeout (#19).
- Renovate opens a pull request that bumps `GH_RUNNER_VERSION` when GitHub
  releases a new Actions runner (`.github/renovate.json`; Dependabot still owns
  the workflow actions).

## [2.2.0] - 2026-11-09

### Changed

- The GitHub Actions runner 2.336.0 to 2.338.2. GitHub stopped handing
  jobs to 2.336.0 about 30 days after 2.338.0 shipped, and the ephemeral
  runners exited while trying to update, so live's queued jobs were never
  picked up from 2026-11-05 (nrit-alz-live#468).

## [2.1.0] - 2026-10-31

### Changed

- checkov 3.3.8 to 3.4.0 and conftest 0.68.2 to 0.71.1, the versions the
  nrit-tfpr scan and policy gates run. No change to how the gates call them.
- The workflows take the Dependabot action bumps:
  `docker/setup-buildx-action` 4.4.1 (#3), `docker/build-push-action` 7.4.0
  (#4), `docker/login-action` 4.7.0 (#14) and `anchore/sbom-action` 0.24.3
  (#5).

### Added

- `SECURITY.md` names private vulnerability reporting on this repository as
  the route for security problems, with scope and response times.
- The repository is public, so releases, release notes and the signed SBOM
  are visible to every consumer (#10). It ships under Apache-2.0 with a
  NOTICE that keeps the MIT license of the vendored AVM files.

## [2.0.1] - 2026-10-22

### Security

- The az CLI's bundled Python gets certifi 2026.10.19 or later and pip
  26.2.2 or later. Its own certifi 2024.7.4 and the certifi 2026.6.17 that
  its pip 26.2.1 vendors trust emSign root CAs whose intermediate keys were
  compromised (GHSA-6q48-6c7w-9gw2, critical), and the release scan failed
  every build on them. Closes #12.

## [2.0.0] - 2026-10-12

### Changed

- **Breaking:** jobs run as the `runner` user (uid 1001) instead of root, and
  `sudo` is no longer installed. A probe on 2026-10-12 confirmed that a job
  step running as root could read the runners App private key from the
  entrypoint's environment (`/proc/1/environ`); a non-root job cannot. Any
  workflow step that relied on root or `sudo` on the self-hosted runner
  breaks. Nothing in the engine, the gate scripts or the consumer callers
  did. `RUN_AS_ROOT=true` restores the old behaviour for a single
  deployment and is not recommended. Closes #6.
- `gosu` added so the entrypoint can drop privileges, as the upstream
  entrypoint already expected.

### Security

- PyJWT lifted to 2.14.0 or later inside the az CLI's bundled Python
  (CVE-2026-102268, critical). The release scan had failed on it since
  2026-10-08. Drop the step once an az release ships the fix.
- CI and release free the hosted runner's disk before the trivy scan; the
  image export no longer runs out of space.

## [1.0.0] - 2026-08-20

### Added

- First published image, replacing the per-customer ACR build tasks. Contents
  match what those tasks built: the vendored AVM `github-runner-aca` base at
  ref `9b4c292` with the GitHub Actions runner (now pinned, 2.336.0), az CLI,
  plus the NRIT tools layer with checkov 3.3.8 and conftest 0.68.2 for the
  nrit-tf-pr-ops hook gates.
- Release pipeline: trivy scan failing on fixed CRITICAL findings, cosign
  keyless signature on the image digest, and the full SPDX SBOM published
  as a cosign-signed asset on the GitHub release (the document is too large
  for the public Rekor log and for GitHub attestations, so sign-blob
  records its hash in the transparency log instead).

### Known waived findings

- CVE-2026-59873 (node-tar gzip-bomb DoS) in the npm bundled inside the
  GitHub Actions runner. No runner release ships the fixed tar yet; waived
  in `.trivyignore` with the re-check condition documented there.
