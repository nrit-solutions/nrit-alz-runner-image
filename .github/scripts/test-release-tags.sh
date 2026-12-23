#!/usr/bin/env bash
# Runs release-tags.sh through every release case against a throwaway registry.
set -euo pipefail

[ "$#" -eq 2 ] || { echo "usage: test-release-tags.sh <image> <digest>" >&2; exit 2; }
image="$1"
digest="$2"
release_tags="$(cd "$(dirname "$0")" && pwd)/release-tags.sh"

# A wrapping index gives the same image a second digest to release.
docker buildx imagetools create --prefer-index=true --tag "${image}:other" "${image}@${digest}"
other="$(docker buildx imagetools inspect "${image}:other" --format '{{.Manifest.Digest}}')"
[ "$other" != "$digest" ] || { echo "the wrapping index kept the digest"; exit 1; }

repo="$(mktemp -d)"
log="$(mktemp)"
trap 'rm -rf "$repo" "$log"' EXIT
git -C "$repo" init -q
git -C "$repo" -c user.name=test -c user.email=test@example.invalid commit -q --allow-empty -m init

resolve() {
  docker buildx imagetools inspect "${image}:$1" --format '{{.Manifest.Digest}}'
}

expect() {
  local tag="$1" want="$2" got
  got="$(resolve "$tag")"
  [ "$got" = "$want" ] || { echo "FAIL: ${tag} resolves to ${got}, expected ${want}"; exit 1; }
}

release() {
  local version="$1" release_digest="$2"
  git -C "$repo" tag -f "v${version}" >/dev/null
  (cd "$repo" && "$release_tags" "$image" "$release_digest" "$version") > "$log" 2>&1
}

step() { echo "--- $*"; }

step "new version: 1.0.0 gets X.Y.Z and latest"
git -C "$repo" tag v0.9.0
release 1.0.0 "$digest" || { cat "$log"; exit 1; }
cat "$log"
expect 1.0.0 "$digest"
expect latest "$digest"

step "re-run on the same digest is a no-op"
release 1.0.0 "$digest" || { cat "$log"; exit 1; }
cat "$log"
grep -q "1.0.0 already points at ${digest}" "$log"
expect 1.0.0 "$digest"

step "existing version on another digest is refused"
if release 1.0.0 "$other"; then
  cat "$log"
  echo "FAIL: 1.0.0 moved to another digest"
  exit 1
fi
cat "$log"
grep -q "refusing to move ${image}:1.0.0" "$log"
expect 1.0.0 "$digest"
expect latest "$digest"

step "the newest stable moves latest"
release 1.1.0 "$other" || { cat "$log"; exit 1; }
cat "$log"
expect 1.1.0 "$other"
expect latest "$other"

step "older patch does not move latest"
release 1.0.1 "$digest" || { cat "$log"; exit 1; }
cat "$log"
grep -q "not moving latest: 1.0.1 is not the newest stable release (1.1.0)" "$log"
expect 1.0.1 "$digest"
expect latest "$other"

step "pre-release does not move latest"
release 2.0.0-rc.1 "$digest" || { cat "$log"; exit 1; }
cat "$log"
grep -q "not moving latest: 2.0.0-rc.1 is a pre-release" "$log"
expect 2.0.0-rc.1 "$digest"
expect latest "$other"

step "versions compare as numbers: 1.10.0 is newer than 1.9.0"
release 1.9.0 "$digest" || { cat "$log"; exit 1; }
cat "$log"
expect latest "$digest"
release 1.10.0 "$other" || { cat "$log"; exit 1; }
cat "$log"
expect latest "$other"

step "a registry error is not taken as unpublished"
if (cd "$repo" && "$release_tags" "localhost:1/unreachable" "$digest" 1.0.0) > "$log" 2>&1; then
  cat "$log"
  echo "FAIL: release went on without reaching the registry"
  exit 1
fi
cat "$log"
grep -q "could not tell whether localhost:1/unreachable:1.0.0 is published" "$log"

step "a version that is not SemVer is refused"
if release 1.2 "$digest"; then
  cat "$log"
  echo "FAIL: 1.2 was released"
  exit 1
fi
cat "$log"
grep -q "refusing to release 1.2: not a SemVer" "$log"

echo "all release tag cases passed"
