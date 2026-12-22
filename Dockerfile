# NRIT change: base pinned by digest (tag ubuntu-24.04); Dependabot bumps the digest.
FROM mcr.microsoft.com/azure-powershell:ubuntu-24.04@sha256:47f0592fc50d74552c8ca01d38c55f5aadd8b59ae023aeae876472ea58de18f2

# To make it easier for build and release pipelines to run apt-get,
# configure apt to not require confirmation (assume the -y argument by default)
ENV DEBIAN_FRONTEND=noninteractive
RUN echo "APT::Get::Assume-Yes \"true\";" > /etc/apt/apt.conf.d/90assumeyes

RUN apt-get update \
  && apt-get upgrade -y \
  && apt-get install -y --no-install-recommends \
  ca-certificates \
  curl \
  jq \
  git \
  dumb-init \
  gosu \
  iputils-ping \
  libcurl4 \
  libunwind8 \
  netcat-openbsd \
  ruby \
  unzip \
  dnsutils \
  nodejs

SHELL ["/bin/bash", "-eo", "pipefail", "-c"]

# NRIT change: az CLI from the signed Microsoft apt repo at a Renovate-tracked version, not upstream's curl | bash.
ARG AZURE_CLI_VERSION=2.94.1-1~noble
COPY keys/microsoft.asc /etc/apt/keyrings/microsoft.asc
# gnupg, lsb-release and apt-transport-https came with upstream's install script and jobs may use them.
RUN printf '%s\n' \
  "Types: deb" \
  "URIs: https://packages.microsoft.com/repos/azure-cli/" \
  "Suites: noble" \
  "Components: main" \
  "Architectures: $(dpkg --print-architecture)" \
  "Signed-By: /etc/apt/keyrings/microsoft.asc" \
  > /etc/apt/sources.list.d/azure-cli.sources \
  && apt-get update \
  && apt-get install -y --no-install-recommends "azure-cli=${AZURE_CLI_VERSION}" gnupg lsb-release apt-transport-https \
  && rm -rf /var/lib/apt/lists/*

# NRIT change: no sudo. Jobs run as this user (see entrypoint.sh) and must
# not be able to read the registration secrets held by the root-owned
# entrypoint (nrit-alz-runner-image#6).
RUN groupadd -g 121 runner \
  && useradd -mr -d /home/runner -u 1001 -g 121 runner

ENV AGENT_TOOLSDIRECTORY=/opt/hostedtoolcache
RUN mkdir -p /opt/hostedtoolcache

# NRIT addition: runner tag and linux-x64 tarball SHA-256, bumped together by Renovate; TARGETPLATFORM comes from buildx.
ARG GH_RUNNER_VERSION=v2.339.1
ARG GH_RUNNER_SHA256=54f810059f43463d2caf9d57fec2fc04fab8f57fd207c6d77be57ff7f07ba11f
ARG TARGETPLATFORM

WORKDIR /actions-runner
COPY install_actions.sh /actions-runner

RUN chmod +x /actions-runner/install_actions.sh \
  && /actions-runner/install_actions.sh "${GH_RUNNER_VERSION}" "${TARGETPLATFORM}" "${GH_RUNNER_SHA256}" \
  && rm /actions-runner/install_actions.sh \
  && chown runner /_work /actions-runner /opt/hostedtoolcache

# NRIT additions: gate tools; everything above, except the marked NRIT blocks, is AVM github-runner-aca at ref 9b4c292 (see README).
ARG CONFTEST_VERSION=0.71.1
ARG CONFTEST_SHA256=c3f6b2a753bd56e377a1e51a95ae3e057f926f2e9139f7d5b5dfbbaf810f7985
# zstd: without it actions/cache falls back to gzip, which compresses the
# provider cache much slower.
RUN apt-get update \
  && apt-get install -y --no-install-recommends python3 python3-pip zstd \
  && rm -rf /var/lib/apt/lists/*
# Hashed wheels only; regenerate with "Bumping checkov" in the README.
COPY requirements/checkov.txt /tmp/checkov-requirements.txt
RUN pip3 install --no-cache-dir --break-system-packages --require-hashes --only-binary :all: -r /tmp/checkov-requirements.txt \
  && rm /tmp/checkov-requirements.txt
RUN curl -sSfL -O "https://github.com/open-policy-agent/conftest/releases/download/v${CONFTEST_VERSION}/conftest_${CONFTEST_VERSION}_Linux_x86_64.tar.gz" \
  && echo "${CONFTEST_SHA256}  conftest_${CONFTEST_VERSION}_Linux_x86_64.tar.gz" | sha256sum -c - \
  && tar -C /usr/local/bin -xzf "conftest_${CONFTEST_VERSION}_Linux_x86_64.tar.gz" conftest \
  && rm -f "conftest_${CONFTEST_VERSION}_Linux_x86_64.tar.gz" \
  && conftest --version \
  && checkov --version \
  && zstd --version

COPY token.sh entrypoint.sh app_token.sh queued_jobs.sh /
RUN chmod +x /token.sh /entrypoint.sh /app_token.sh /queued_jobs.sh

ENTRYPOINT ["/entrypoint.sh"]
# NRIT change: run.sh re-launches the listener after a runner self-update; upstream's
# direct listener start exits on update and leaves the job queued (#19).
CMD ["./run.sh"]
