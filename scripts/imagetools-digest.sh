#!/usr/bin/env bash
# Print the digest of an OCI image reference.
#
# `docker buildx imagetools inspect` can fail transiently right after
# `docker buildx imagetools create` pushed a manifest: the tag exists but a
# child manifest is not readable yet, and buildx reports that as exit 255
# without a message. The release workflow therefore retries with backoff
# instead of failing the release on a momentary registry inconsistency.
set -euo pipefail

ref="${1:?usage: imagetools-digest.sh <ref> [attempts]}"
attempts="${2:-8}"
delay=1
stderr_file="$(mktemp)"
trap 'rm -f "${stderr_file}"' EXIT

for attempt in $(seq 1 "${attempts}"); do
  if out="$(docker buildx imagetools inspect "${ref}" 2>"${stderr_file}")"; then
    digest="$(printf '%s\n' "${out}" | awk '/^Digest:/ {print $NF; exit}')"
    if [ -n "${digest}" ]; then
      printf '%s\n' "${digest}"
      exit 0
    fi
    echo "imagetools inspect returned no digest for ${ref} (attempt ${attempt})" >&2
  else
    status=$?
    echo "imagetools inspect failed for ${ref} (attempt ${attempt}, exit ${status})" >&2
    sed 's/^/  /' "${stderr_file}" >&2 || true
  fi
  sleep "${delay}"
  if [ "${delay}" -lt 8 ]; then
    delay=$((delay * 2))
  fi
done

echo "imagetools inspect never succeeded for ${ref}" >&2
exit 1
