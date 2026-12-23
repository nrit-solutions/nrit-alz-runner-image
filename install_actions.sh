#!/bin/bash -e
GH_RUNNER_VERSION=$1
TARGETPLATFORM=$2
GH_RUNNER_SHA256=$3

# NRIT change: amd64 only, the pinned hash is for the linux-x64 tarball.
if [[ -n $TARGETPLATFORM && $TARGETPLATFORM != "linux/amd64" ]]; then
  echo "Only linux/amd64 is supported, got $TARGETPLATFORM" >&2
  exit 1
fi
export TARGET_ARCH="x64"

# NRIT change: no fallback to the latest release.
if [[ $GH_RUNNER_VERSION == "" || $GH_RUNNER_SHA256 == "" ]]; then
  echo "GH_RUNNER_VERSION and GH_RUNNER_SHA256 are required" >&2
  exit 1
fi

ReplaceWith=""
GH_RUNNER_VERSION=${GH_RUNNER_VERSION/v/${ReplaceWith}}

curl -fL -o actions.tar.gz "https://github.com/actions/runner/releases/download/v${GH_RUNNER_VERSION}/actions-runner-linux-${TARGET_ARCH}-${GH_RUNNER_VERSION}.tar.gz"
echo "${GH_RUNNER_SHA256}  actions.tar.gz" | sha256sum -c -
tar -zxf actions.tar.gz
rm -f actions.tar.gz
./bin/installdependencies.sh
mkdir /_work
