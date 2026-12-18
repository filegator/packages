# FileGator packages

Public packaging repository for FileGator distribution artifacts. The first
format is a signed Debian/Ubuntu APT repository published to GitHub Pages at
`https://packages.filegator.io/apt`.

The repository is format-agnostic: each format lives under its own path on the
same Pages site (for example `/apt`, and later `/rpm` if needed) so source URLs
never change when a format is added.

## Layout

```text
.github/workflows/publish.yml   publish workflow (hourly poll or manual tag input)
packaging/systemd/              systemd unit shipped in the package
packaging/debian/               maintainer scripts and copyright
scripts/build-debs.sh           build .deb files from release tarballs
scripts/prune-pool.sh           keep the newest N versions per architecture
scripts/publish-apt.sh          build Packages/Release indexes and sign them
```

The published tree lives on the `gh-pages` branch, which is an orphan branch
force-pushed as a single root commit on every publish. The previous tree is kept
in the force-updated `backup/previous` tag for rollback.

## Publishing

The workflow polls the latest final release of `filegator/filegator` once an
hour and skips it if all four architectures are already in the pool. It can
also be run manually through `workflow_dispatch` with a tag input such as
`v8.1.3`; a manual run always republishes that tag.

Required secrets in the protected `packages` environment:

- `GPG_PRIVATE_KEY` — ASCII-armored private key of the dedicated APT signing key.
- `GPG_PASSPHRASE` — passphrase for that key.

The public key is exported to `/apt/filegator-archive-keyring.gpg` on every
publish.

Only final releases (`v8.1.3` → `8.1.3`) are published, to the `stable` suite;
pre-release tags are rejected. The pool retains the newest three versions per
architecture.

## APT indexes and cache safety

`scripts/publish-apt.sh` writes `Packages` and `Packages.gz` for each
architecture, copies them to immutable
`by-hash/SHA256/<hash>` and `by-hash/SHA512/<hash>` paths, and generates
`Release` with `Acquire-By-Hash: yes`. APT fetches indexes by hash, so a CDN
serving an older mutable `Packages.gz` cannot produce a checksum mismatch
against a newer `Release`; older by-hash copies stay in the published tree for
clients or caches still holding an earlier `Release`.

## Local build

With release tarballs downloaded into a directory:

```sh
scripts/build-debs.sh v8.1.3 /path/to/tarballs /path/to/output
```

The script expects `filegator_<tag>_linux_{amd64,arm64,armv7,386}.tar.gz` and
builds `filegator_<debian-version>_{amd64,arm64,armhf,i386}.deb`.

## Maintainer scripts

`postinst` creates the `filegator` user/group and `/srv/filegator`, and never
enables or starts the service on a fresh install. On upgrade it reloads the
systemd unit and restarts `filegator.service` only if it was active, so a
stopped or disabled service stays stopped. `prerm` stops and disables the
service only on `remove` or `purge`; `postrm` leaves `/srv/filegator` in place.
