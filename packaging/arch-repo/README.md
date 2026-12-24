# pacman repository (Arch Linux, CachyOS)

[arch-repo.yml](../../.github/workflows/arch-repo.yml) publishes a signed pacman repository on GitHub Pages:
<https://davidedg.github.io/ckb-next-ddg/>, with the instructions for users. It builds
[../aur/PKGBUILD](../aur/PKGBUILD) as found in the latest `v*.ddg.*` tag contained in `master`.

It runs every 8 hours and when a release is tagged:

| Published package | Action |
|---|---|
| same release, binaries load on today's Arch | nothing |
| same release, missing libraries or symbols (e.g. a new quazip soname) | rebuild, `pkgrel` + 1 |
| older release, or none | build the latest release, `pkgrel` of its PKGBUILD |
| cannot be checked | the run fails, nothing is published |

The web page, [index.html.in](index.html.in), is published together with a package: after changing only the page, force a
rebuild or wait for the next one. Its commands must work in both bash and fish, the default shell of CachyOS.

A rebuild changes `pkgrel` only in the published package: no commit, no tag, no GitHub release.

## One-time setup

1. Create a dedicated signing key, without passphrase, and keep an offline backup of it:
   ```bash
   export GNUPGHOME=$(mktemp -d)
   gpg --batch --passphrase '' --quick-gen-key 'ckb-next-ddg pacman repository' rsa4096 sign never
   gpg --list-keys --with-colons | awk -F: '$1 == "fpr" {print $10; exit}'   # the fingerprint
   gpg --armor --export-secret-keys > ckb-next-ddg-signing.key               # the private key
   ```
2. Settings > Environments: create `signing`, deployment branches `master` only, with the environment secret
   `GPG_PRIVATE_KEY` (the content of the private key file).
3. Settings > Secrets and variables > Actions > Variables: repository variable `GPG_KEY_ID`, the fingerprint.
4. Settings > Pages > Source: GitHub Actions.

## Runs by hand

```bash
gh workflow run arch-repo.yml -f force=true -f dry_run=true   # build, sign and test, publish nothing
gh workflow run arch-repo.yml                                 # check now, publish if needed
gh workflow run arch-repo.yml -f force=true                   # rebuild with pkgrel + 1
```

Releases need no extra step: push `master` first, then the tag. GitHub disables scheduled workflows after 60 days
without activity in the repository; enable the workflow again from the Actions page.
