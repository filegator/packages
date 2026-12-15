#!/usr/bin/env bash
# Build .deb packages from FileGator release tarballs.
# Usage: build-debs.sh <tag> <tarballs-dir> <output-dir>
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "usage: $0 <tag> <tarballs-dir> <output-dir>" >&2
  exit 2
fi

tag=$1
tarballs_dir=$2
out_dir=$3

case "$tag" in
  v[0-9]*) ;;
  *)
    echo "tag must start with v and a version: $tag" >&2
    exit 2
    ;;
esac

# Debian sorts ~ before the empty string, so v8.0.0-rc1 becomes 8.0.0~rc1.
deb_version=$(printf '%s' "${tag#v}" | sed 's/-/~/g')
if ! printf '%s' "$deb_version" | grep -Eq '^[0-9][0-9A-Za-z.+~]*$'; then
  echo "tag does not map to a valid Debian version: $tag -> $deb_version" >&2
  exit 2
fi

repo_root=$(cd "$(dirname "$0")/.." && pwd)
packaging="$repo_root/packaging"

# Debian architecture -> release tarball platform name.
architectures=(
  "amd64:amd64"
  "arm64:arm64"
  "armhf:armv7"
  "i386:386"
)

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$out_dir"

for entry in "${architectures[@]}"; do
  arch=${entry%%:*}
  platform=${entry#*:}
  tarball="$tarballs_dir/filegator_${tag}_linux_${platform}.tar.gz"
  if [ ! -f "$tarball" ]; then
    echo "missing tarball: $tarball" >&2
    exit 1
  fi

  root="$work/root-$arch"
  mkdir -p "$root/DEBIAN" \
    "$root/usr/bin" \
    "$root/usr/lib/systemd/system" \
    "$root/usr/share/doc/filegator"

  bin_dir="$work/bin-$arch"
  mkdir -p "$bin_dir"
  tar -xzf "$tarball" -C "$bin_dir" filegator
  if [ ! -f "$bin_dir/filegator" ]; then
    echo "tarball does not contain filegator: $tarball" >&2
    exit 1
  fi
  install -m 0755 "$bin_dir/filegator" "$root/usr/bin/filegator"
  install -m 0644 "$packaging/systemd/filegator.service" \
    "$root/usr/lib/systemd/system/filegator.service"
  install -m 0644 "$packaging/debian/copyright" \
    "$root/usr/share/doc/filegator/copyright"
  install -m 0755 "$packaging/debian/postinst" "$root/DEBIAN/postinst"
  install -m 0755 "$packaging/debian/prerm" "$root/DEBIAN/prerm"
  install -m 0755 "$packaging/debian/postrm" "$root/DEBIAN/postrm"

  installed_size=$(du -sk "$root" | cut -f1)
  cat > "$root/DEBIAN/control" <<EOF
Package: filegator
Version: $deb_version
Section: web
Priority: optional
Architecture: $arch
Depends: ca-certificates, adduser
Installed-Size: $installed_size
Maintainer: FileGator <noreply@filegator.io>
Description: self-hosted web file manager
 FileGator is a self-hosted, open-source web file manager served by a
 single static binary. Application state lives under /srv/filegator.
EOF

  # Normalize permissions so the package layout does not depend on the runner umask.
  find "$root" -type d -exec chmod 0755 {} +
  find "$root" -type f ! -path "$root/DEBIAN/*" -exec chmod u=rwX,go=rX {} +

  dpkg-deb --root-owner-group --build "$root" \
    "$out_dir/filegator_${deb_version}_${arch}.deb"
done
