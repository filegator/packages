#!/usr/bin/env bash
# Remove old .deb files from the pool, keeping the newest N versions per architecture.
# Usage: prune-pool.sh <apt-root> <keep>
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "usage: $0 <apt-root> <keep>" >&2
  exit 2
fi

apt_root=$1
keep=$2
if ! printf '%s' "$keep" | grep -Eq '^[1-9][0-9]*$'; then
  echo "keep must be a positive integer: $keep" >&2
  exit 2
fi

pool_dir="$apt_root/pool/main/f/filegator"
[ -d "$pool_dir" ] || exit 0

for arch in amd64 arm64 armhf i386; do
  shopt -s nullglob
  files=("$pool_dir"/filegator_*_"$arch".deb)
  shopt -u nullglob
  [ "${#files[@]}" -gt 0 ] || continue

  # Extract the Debian version from each filename and sort with version semantics.
  versions=()
  while IFS= read -r version; do
    versions+=("$version")
  done < <(
    for f in "${files[@]}"; do
      name=$(basename "$f")
      name=${name#filegator_}
      name=${name%_"$arch".deb}
      printf '%s\n' "$name"
    done | sort -V
  )

  count=${#versions[@]}
  if [ "$count" -le "$keep" ]; then
    continue
  fi

  remove=$((count - keep))
  for ((i = 0; i < remove; i++)); do
    rm -f "$pool_dir/filegator_${versions[$i]}_${arch}.deb"
  done
done
