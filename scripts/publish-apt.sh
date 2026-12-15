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
suites=(stable testing)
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
  all="$tmp/Packages-$arch"
  apt-ftparchive packages pool > "$all"

  # Pre-releases carry a ~ and never belong in stable.
  awk -v RS='' -v ORS='\n\n' '!/Version: .*~/' "$all" > "$tmp/stable-$arch"
  cp "$all" "$tmp/testing-$arch"

  for suite in "${suites[@]}"; do
    target="dists/$suite/main/binary-$arch"
    mkdir -p "$target"
    cp "$tmp/$suite-$arch" "$target/Packages"
    gzip -9n -c "$target/Packages" > "$target/Packages.gz"
  done
done

key_id=$(gpg --list-secret-keys --with-colons | awk -F: '$1 == "sec" {print $5; exit}')
if [ -z "$key_id" ]; then
  echo "no signing key found in GNUPGHOME" >&2
  exit 1
fi
gpg --batch --yes --export "$key_id" > filegator-archive-keyring.gpg

for suite in "${suites[@]}"; do
  conf="$tmp/release-$suite.conf"
  cat > "$conf" <<EOF
APT::FTPArchive::Release {
  Origin "FileGator";
  Label "FileGator";
  Suite "$suite";
  Codename "$suite";
  Architectures "amd64 arm64 armhf i386";
  Components "main";
  Description "FileGator APT repository";
};
EOF
  apt-ftparchive -c "$conf" release "dists/$suite" > "dists/$suite/Release"
  gpg_sign --clearsign -o "dists/$suite/InRelease" "dists/$suite/Release"
  gpg_sign --detach-sign --armor -o "dists/$suite/Release.gpg" "dists/$suite/Release"
done
