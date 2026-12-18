#!/usr/bin/env bash
# Generate APT metadata for the staging tree and sign it.
# Expects an initialized GNUPGHOME with the APT signing key imported and
# GPG_PASSPHRASE in the environment.
# Usage: publish-apt.sh <apt-dir>
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "usage: $0 <apt-dir>" >&2
  exit 2
fi
if [ -z "${GPG_PASSPHRASE:-}" ]; then
  echo "GPG_PASSPHRASE is not set" >&2
  exit 2
fi
if [ -z "${GNUPGHOME:-}" ]; then
  echo "GNUPGHOME is not set" >&2
  exit 2
fi

apt_dir=$1
cd "$apt_dir"

architectures=(amd64 arm64 armhf i386)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
passphrase_file="$tmp/passphrase"
printf '%s' "$GPG_PASSPHRASE" > "$passphrase_file"
chmod 0600 "$passphrase_file"

gpg_sign() {
  gpg --batch --yes --pinentry-mode loopback \
    --passphrase-file "$passphrase_file" "$@" >/dev/null 2>&1
}

mkdir -p pool/main/f/filegator

for arch in "${architectures[@]}"; do
  target="dists/stable/main/binary-$arch"
  mkdir -p "$target"
  apt-ftparchive packages pool > "$target/Packages"
  gzip -9n -c "$target/Packages" > "$target/Packages.gz"

  # Immutable copies addressed by their own checksum. APT uses these when the
  # Release file advertises Acquire-By-Hash: yes, so a cached copy of the
  # mutable Packages.gz can never be paired with a newer Release file.
  # Older hashes already present in the published tree are kept for caches
  # and clients that still hold an older Release file.
  for algo in SHA256 SHA512; do
    sum="${algo,,}sum"
    mkdir -p "$target/by-hash/$algo"
    for file in Packages Packages.gz; do
      hash=$("$sum" "$target/$file" | cut -d' ' -f1)
      cp "$target/$file" "$target/by-hash/$algo/$hash"
    done
  done
done

key_id=$(gpg --list-secret-keys --with-colons | awk -F: '$1 == "sec" {print $5; exit}')
if [ -z "$key_id" ]; then
  echo "no signing key found in GNUPGHOME" >&2
  exit 1
fi
gpg --batch --yes --export "$key_id" > filegator-archive-keyring.gpg

conf="$tmp/release-stable.conf"
cat > "$conf" <<EOF
APT::FTPArchive::Release {
  Origin "FileGator";
  Label "FileGator";
  Suite "stable";
  Codename "stable";
  Architectures "amd64 arm64 armhf i386";
  Components "main";
  Description "FileGator APT repository";
};
EOF
apt-ftparchive -c "$conf" \
  -o APT::FTPArchive::Release::Acquire-By-Hash=yes \
  release "dists/stable" > "dists/stable/Release"
gpg_sign --clearsign -o "dists/stable/InRelease" "dists/stable/Release"
gpg_sign --detach-sign --armor -o "dists/stable/Release.gpg" "dists/stable/Release"
