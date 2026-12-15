# FileGator packages

Public packaging repository for FileGator distribution artifacts. The first
format is a signed Debian/Ubuntu APT repository published to GitHub Pages at
`https://packages.filegator.io/apt`.

The repository is format-agnostic: each format lives under its own path on the
same Pages site (for example `/apt`, and later `/rpm` if needed) so source URLs
never change when a format is added.

## Layout

```text
.github/workflows/publish.yml   publish workflow (dispatch or manual, tag input)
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

The workflow runs on `repository_dispatch` (type `release`, payload `tag`) sent
by the main `filegator/filegator` release workflow, or manually through
`workflow_dispatch` with a tag input such as `v8.1.3`.

Required secrets in the protected `packages` environment:

- `GPG_PRIVATE_KEY` — ASCII-armored private key of the dedicated APT signing key.
- `GPG_PASSPHRASE` — passphrase for that key.

The public key is exported to `/apt/filegator-archive-keyring.gpg` on every
publish.

Final releases (`v8.1.3` → `8.1.3`) are indexed in the `stable` suite;
pre-releases (`v8.0.0-rc1` → `8.0.0~rc1`) appear in `testing` and never in
`stable`. The pool retains the newest five versions per architecture.

## Local build

With release tarballs downloaded into a directory:

```sh
scripts/build-debs.sh v8.1.3 /path/to/tarballs /path/to/output
```

The script expects `filegator_<tag>_linux_{amd64,arm64,armv7,386}.tar.gz` and
builds `filegator_<debian-version>_{amd64,arm64,armhf,i386}.deb`.
