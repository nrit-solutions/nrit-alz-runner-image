#!/usr/bin/env bash
# Tags <image>@<digest> as <version>, never moving a published one, plus latest for the newest stable release.
set -euo pipefail

[ "$#" -eq 3 ] || { echo "usage: release-tags.sh <image> <digest> <version>" >&2; exit 2; }
image="$1"
digest="$2"
version="$3"

stable='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
prerelease='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)-[0-9A-Za-z.-]+$'
if ! [[ "$version" =~ $stable || "$version" =~ $prerelease ]]; then
  echo "refusing to release ${version}: not a SemVer X.Y.Z or X.Y.Z-pre.release version" >&2
  exit 1
fi

inspect_err="$(mktemp)"
trap 'rm -f "$inspect_err"' EXIT

# Prints the digest, or nothing when the tag is missing; any other registry error stops the run.
published_digest() {
  if docker buildx imagetools inspect "${image}:$1" --format '{{.Manifest.Digest}}' < /dev/null 2> "$inspect_err"; then
    return 0
  fi
  if grep -q ': not found' "$inspect_err"; then
    return 0
  fi
  cat "$inspect_err" >&2
  echo "could not tell whether ${image}:$1 is published" >&2
  exit 1
}

published="$(published_digest "$version")"
if [ -z "$published" ]; then
  echo "${image}:${version} is not published yet"
elif [ "$published" = "$digest" ]; then
  echo "${image}:${version} already points at ${digest}"
else
  echo "refusing to move ${image}:${version}: it is published on ${published} and this run built ${digest}. A published release tag never moves; release a new version instead." >&2
  exit 1
fi

move_latest=false
if [[ "$version" =~ $prerelease ]]; then
  echo "not moving latest: ${version} is a pre-release"
else
  release_tags="$(git tag --list 'v*')"
  newest="$(printf '%s\n' "$release_tags" | sed 's/^v//' | { grep -E "$stable" || true; } | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1)"

  if [ "$newest" = "$version" ]; then
    echo "moving latest: ${version} is the newest stable release"
    move_latest=true
  else
    echo "not moving latest: ${version} is not the newest stable release (${newest:-no v* tag found})"
  fi
fi

if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "latest=${move_latest}" >> "$GITHUB_OUTPUT"
fi

tags=("$version")
if [ "$move_latest" = true ]; then
  tags+=(latest)
fi
"$(dirname "$0")/promote.sh" "$image" "$digest" "${tags[@]}"
