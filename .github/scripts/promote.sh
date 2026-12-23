#!/usr/bin/env bash
# Points each tag at <image>@<digest>, then fails unless every tag resolves to that digest.
set -euo pipefail

check_only=false
if [ "${1:-}" = "--check-only" ]; then
  check_only=true
  shift
fi
[ "$#" -ge 3 ] || { echo "usage: promote.sh [--check-only] <image> <digest> <tag>..." >&2; exit 2; }

image="$1"
digest="$2"
shift 2

if [ "$check_only" = false ]; then
  tag_args=()
  for tag in "$@"; do
    tag_args+=(--tag "${image}:${tag}")
  done
  # Copy the manifest as is, so the tags carry the signed digest, not a new wrapping index.
  docker buildx imagetools create --prefer-index=false "${tag_args[@]}" "${image}@${digest}"
fi

status=0
for tag in "$@"; do
  resolved="$(docker buildx imagetools inspect "${image}:${tag}" --format '{{.Manifest.Digest}}')"
  if [ "$resolved" = "$digest" ]; then
    echo "${image}:${tag} -> ${resolved}"
  else
    echo "${image}:${tag} resolves to ${resolved}, expected ${digest}" >&2
    status=1
  fi
done
exit "$status"
