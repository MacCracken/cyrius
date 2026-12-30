# Release signing keys

`cyrius-release.ed25519.pub` is the public key of the Cyrius releases: an Ed25519 key, as 64 hex digits. `cyrsign
verify` checks a release's `SHA256SUMS.sig` against it. [SECURITY.md](../SECURITY.md#how-a-release-is-protected) says
how a release is protected and how to check one by hand.

The three installers (`scripts/install.sh`, `scripts/ci.sh`, `scripts/install.ps1`) carry the same key in their text, for
they run where no repository is.

The secret key is never in the repository. It is the GitHub Actions secret `CYRIUS_RELEASE_SK`, which the release
workflow's signing step reads. A pair is made with:

```sh
cyrsign keygen
#   seed <64 hex digits>   the secret: goes into CYRIUS_RELEASE_SK. Keep a copy offline, and never commit it.
#   pub  <64 hex digits>   the public key: goes into keys/cyrius-release.ed25519.pub
```

## Changing the key

1. Run `cyrsign keygen`.
2. Put the new seed into the secret `CYRIUS_RELEASE_SK`.
3. Commit the new public key here and in the three installers.

The next release is signed with the new key. The release workflow checks its own signature against the key in this folder
and stops when the two do not match.

⚠ An installer also installs releases that are older than itself: `CYRIUS_VERSION=<version>` asks for one, and so can
`cyriusly install <version>`. One that holds only the new key refuses every release that the old key signed. So the old
key has to stay in the installers beside the new one, and today each of them holds, and checks against, one key.
