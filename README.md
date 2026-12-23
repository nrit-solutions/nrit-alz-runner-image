# nrit-alz-runner-image

The self-hosted runner image for the NRIT ALZ platform, built once here and
published as a public, signed, SemVer-tagged image:

```text
ghcr.io/nrit-solutions/alz-runner
```

Customers do not build this image. The bootstrap imports the pinned digest
into an in-tenant ACR with `az acr import` (server-side, anonymous, no
tokens), and the AVM runner module points the Container App job at that
registry. One artifact, scanned and signed once, patched everywhere by a
version bump.

## What is in the image

The upstream AVM `github-runner-aca` image plus one tools layer:

| Layer | Contents |
| --- | --- |
| Base | `mcr.microsoft.com/azure-powershell:ubuntu-24.04` (pinned by digest), the az CLI (pinned via `AZURE_CLI_VERSION`), the GitHub Actions runner (pinned via `GH_RUNNER_VERSION` and `GH_RUNNER_SHA256`), helper scripts |
| NRIT tools | `checkov` (pinned with hashes in `requirements/checkov.txt`) and `conftest` (pinned by build arg), for the nrit-tfpr policy and scan hook gates; `zstd`, so `actions/cache` does not fall back to gzip |

`checkov` is Python-only with no static binary, which is why it lives in the
image. `infracost` is a static binary the engine installs per run when the
`TFPR_EXTRA_TOOLS` variable names it, so it is not baked. Terraform,
Terragrunt, and the engine runtime are never baked: each job installs them at
the versions the consumer's `mise.toml` and engine pin name, so a toolchain
bump never needs an image release. See
[The runner image](https://docs.nrit.cloud/setup/runner-and-apps/#the-runner-image). The pins are `ARG` defaults at the top of each layer
in the `Dockerfile`, plus `requirements/checkov.txt`; bumping one is a normal
PR plus a release.

## Pinned build inputs

Every input the build downloads itself is pinned and verified, so a
tampered download fails the build:

| Input | Pin | Updated by |
| --- | --- | --- |
| Base image | Digest in the `FROM` line, tag kept in the same reference | Dependabot (`docker`), digest updates only |
| az CLI | `AZURE_CLI_VERSION`, an exact package version from the Microsoft apt repository; apt checks the repository signature against the Microsoft key committed in `keys/microsoft.asc` | Renovate (`deb` datasource) |
| GitHub Actions runner | `GH_RUNNER_VERSION` (the release tag) and `GH_RUNNER_SHA256` (the linux-x64 tarball), checked with `sha256sum -c` | Renovate, both lines in one PR |
| checkov | `requirements/checkov.txt`, every package with its hashes, installed with `--require-hashes --only-binary :all:` | By hand, see below |
| conftest | `CONFTEST_VERSION` and `CONFTEST_SHA256`, checked with `sha256sum -c` | By hand |

The Ubuntu packages installed with `apt-get` (including `apt-get upgrade` and
the runner's `installdependencies.sh`) come from the live Ubuntu archive.
apt checks their signatures, but their versions deliberately follow the
archive: a rebuild picks up Ubuntu security fixes, which is what keeps a
rebuild for CVEs a patch release (see Releasing).

### Bumping checkov

Edit the version in `requirements/checkov.in`, then regenerate the hashed
file for the image's Python (Ubuntu 24.04 ships 3.12, amd64):

```sh
uv pip compile requirements/checkov.in --upgrade --generate-hashes --only-binary :all: \
  --python-version 3.12 --python-platform x86_64-manylinux_2_39 \
  -o requirements/checkov.txt
```

Build the image and check that `checkov --version` prints the new version.
`--upgrade` moves the transitive pins to their latest releases too, so
review the diff. The image builds for linux/amd64 only.

## Provenance

Everything above the NRIT markers in the `Dockerfile` is vendored from
`Azure/avm-container-images-cicd-agents-and-runners` at ref `9b4c292` (the
`github-runner-aca` folder), the same source the AVM runner module builds by
default. The four helper scripts (`install_actions.sh`, `token.sh`,
`entrypoint.sh`, `app_token.sh`) are copied from there. The NRIT changes
on top of upstream:

- the pinned build inputs above: upstream builds from a floating base tag,
  installs the az CLI with `curl | bash` and downloads the latest runner
  without a hash check, and a tagged image must not float,
- `CMD ["./run.sh"]` instead of upstream's direct listener start, so a runner
  that GitHub asks to update re-launches after the update and runs its job.
  GitHub stops handing jobs to a runner about 30 days after a newer release;
  with the direct start an old image exited on the update and left jobs
  queued (#19). The pin still sets what the image ships; an image older than
  GitHub's current runner updates at start-up until it is bumped,
- a watchdog in `entrypoint.sh` that stops an ephemeral runner with no job
  after `RUNNER_IDLE_TIMEOUT` seconds (default 600, `0` turns it off). If a
  job the runner could serve was already queued when it came online, the
  runner logs a `RUNNER_STALLED:` line and exits 1,
- the tools layer described above,
- the job user: upstream runs jobs as root with passwordless `sudo`; this
  image runs them as `runner` and ships no `sudo` (see below).

## Job user

Jobs run PR-authored code, so they run as the `runner` user (uid 1001), not
root. The entrypoint stays root and holds the runner registration secrets
(the private key of the runners GitHub App, which registers runners, arrives as `APP_PRIVATE_KEY` in the container
environment and remains in `/proc/1/environ` for the life of the container).
A non-root job cannot read that file, and without `sudo` it cannot become
root. CI checks both on every pull request.

`RUN_AS_ROOT=true` on the container restores the upstream behaviour. Do not
set it for a runner that serves pull-request workflows.

To pick up a newer upstream base: re-copy the upstream files at a new ref,
re-apply the marked NRIT blocks, update the ref in this README and the
`Dockerfile` comments, and release.

## Releasing

Tag `vX.Y.Z` on main. The release workflow runs in this order:

1. It builds the image and pushes it to GHCR by digest only, with no tag.
2. It scans that digest from the registry and fails on CRITICAL
   vulnerabilities (trivy, fixed ones only).
3. It signs the digest with cosign (keyless, GitHub OIDC), then generates the
   SPDX SBOM and signs it.
4. Only then does it point `X.Y.Z` at the digest, and `latest` too when the
   tag rules below allow it, as an exact copy of the manifest. It fails
   unless the tags resolve to the signed digest.
5. It creates the GitHub release with the SBOM attached.

Two rules guard the tags:

- A published release tag never moves. If `X.Y.Z` already exists in the
  registry on another digest, the run fails and says so. If it exists on the
  same digest, the run keeps it and goes on. A re-run builds the image
  again, and that build almost always has a new digest, so a re-run after
  `X.Y.Z` was published is refused. To recover from a failure after that
  point, release a new version.
- `latest` moves only to the newest stable release. The version must be a
  plain `X.Y.Z`, with no pre-release suffix such as `-rc.1`, and the highest
  `X.Y.Z` among the repository's `v*` tags, fetched again just before the
  tags are written. Otherwise the run tags `X.Y.Z` only and logs why `latest` stayed.
  So a patch to an older line, or a release candidate, never moves `latest`.
  The GitHub release is marked latest, or pre-release, to match. A higher
  tag whose release failed holds `latest` back, which fails safe: delete the
  failed tag and release a new version to move it again.

A run that fails before signing leaves an untagged, unsigned digest behind;
one that fails after signing also leaves its signature. Either way no public
tag points at an image that was not scanned and signed. The
scanned, the signed and the tagged image are one digest. The run's last step
prints it; that digest is what the bootstrap pins. Pull requests run steps 1,
2 and 4 against a throwaway registry inside the `build` job, without signing,
and test both tag rules there: a new version, a re-run on the same digest, a
refused move to another digest, an older patch and a pre-release.

The pinned version and digest are in
[Runner image pin](https://docs.nrit.cloud/reference/versions/#runner-image-pin).
Record every release in `CHANGELOG.md`
(Keep a Changelog).

The `scan-published` workflow rescans the published `latest` digest every
week with the same settings, so a new fixable CRITICAL finding shows up
between releases. A failed run asks for a release by hand; see
[SECURITY.md](SECURITY.md#weekly-scan-of-the-published-image).

Versioning is SemVer on the image contract: a tool or runner bump is minor,
a rebuild for CVEs is patch, removing or renaming a baked tool is major.

## Verifying a release

```sh
cosign verify ghcr.io/nrit-solutions/alz-runner:<version> \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-identity-regexp '^https://github.com/nrit-solutions/nrit-alz-runner-image/'

cosign verify-blob --bundle sbom.spdx.json.bundle \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-identity-regexp '^https://github.com/nrit-solutions/nrit-alz-runner-image/' \
  sbom.spdx.json
```

The SBOM and its signature bundle are assets on the GitHub release for the
tag, not an in-registry attestation: the full SPDX document is over 16 MB,
which both the public Rekor log and GitHub attestations reject as a payload.
`sign-blob` records only the hash in the transparency log, so the SBOM stays
complete and still verifies keyless.

## Consuming

Per customer, the bootstrap imports the digest into the in-tenant ACR:

```sh
az acr import --name <acr> \
  --source ghcr.io/nrit-solutions/alz-runner@sha256:<digest> \
  --image alz-runner:<version>
```

The import is anonymous (the package is public) and preserves the digest, so
the signature and SBOM verify against the imported copy too. Sovereignty
customers who must build from source set the bootstrap's
`runner_image_build_ref` to a release tag or full commit SHA of this
repository. An in-tenant ACR build task then builds this repository's root,
with no build arguments and no token. Keep the Dockerfile buildable that way:
every `ARG` needs a working default, and the build context must stay the
repository root.

## Related repositories

- `nrit-alz-bootstrap`: imports this image by digest into each customer's
  registry and points the runner jobs at it.
- `nrit-alz-customer-template`: the template the bootstrap generates each
  customer's live repository from. Its jobs run on this image.
- `tfpr`: the engine entrypoint whose plan and apply jobs run on this image.

## License

Apache License 2.0, see [LICENSE](LICENSE). The files vendored from the AVM
runner images stay under their MIT license, see [NOTICE](NOTICE).
