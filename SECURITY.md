# Security Policy

## Reporting Vulnerabilities

Report security issues to: security@agnosticos.org

Do **not** open public issues for security vulnerabilities.

## What counts as a vulnerability

A finding is a vulnerability when **an attacker who does not already control your own code, your build or the
dependencies you chose** can cross a boundary, and by that run code, corrupt memory, get past an authentication or
authorization check, read a secret, tamper with a trusted artifact, or stop a service from a remote or unprivileged
position. Where that attacker reaches Cyrius code:

- **The network**: the TLS stacks (native and libssl), `net`, `http`, `ws`, sandhi, DNS answers
- **Another user of the same machine**: shared temporary directories, files written or run from places others can
  write to, permissions, rooted paths on Windows
- **The release and download channel**: release signatures, the installer, pinned tags and the lock's commit pins, the
  chain from the seed to `cycc`
- **Privilege and authentication helpers**: `pam`, set-id programs
- **Secrets**: key material that reaches an attacker, by timing or on the wire

If you cannot name the attacker and the boundary in one line, it is a bug. Please open a public issue for it, however
severe it is. These are bugs:

- a miscompile, a compiler crash or accepted bad syntax. The compiler is not a sandbox for untrusted source: compiling
  a program trusts it as much as running it does
- what a manifest, a repository or a directory that you chose makes the `cyrius` tool do. A dependency's code already
  runs in your build
- a fault in this project's own development and CI scripts

The boundaries, and what holds each, are in [the threat model](docs/development/threat-model.md).

## The bootstrap chain

The ~29 KB `bootstrap/asm` binary is the committed root of trust. **Two distinct checks** back it:

1. **The asm root, derived again independently** (`bootstrap/verify.sh`): rebuilds `bootstrap/asm` from the archived
   **Rust seed** (`archive/seed/`) with a different toolchain and compares the bytes, so the binary does not attest
   itself. It needs rustc and cargo, so it is run by hand on a clean machine and is **not** in CI.
2. **The closure from that root** (`scripts/seed-derive-cycc.sh`): asm assembles `cybs` (`bootstrap/cybs.cyr`), `cybs`
   reproduces the asm binary and compiles `src/main.cyr` to gen1, and gen1's output gen2 equals `build/cycc` and
   reproduces itself. CI's `trust-root-attest` job runs it, with `build-cycc-verify.sh` beside it, and it runs before
   every release.

Resistance to a trusting-trust attack needs **both**: a backdoor in `build/cycc` would have to live in the committed asm
binary, which the first check catches, or in the source of `cybs.cyr` and `main.cyr`, which can be read.

## Supported Versions

Cyrius releases follow semver. Security fixes land on the latest minor and
the prior minor; older lines are best-effort. **v5.0.0+ is
the recommended minimum** (cycc IR + cyrius.cyml manifest). v5.0.1+ adds
alloc/vec overflow guards. v5.1.0+ adds macOS Mach-O.

| Version | Supported |
|---------|-----------|
| 6.8.x | Yes (current) |
| 6.7.x | Yes |
| 6.0.x – 6.6.x | Best-effort |
| 5.x.x (5.0.0+) | Best-effort |
| < 5.0.0 | No |

## Release Integrity & Signing (v6.2.31, the release-signing hardening item)

Releases are protected by a **sovereign** signing chain — cyrius's own crypto,
no external `minisign` / `gpg`:

1. **Per-artifact checksums.** Every release tarball ships a `.sha256` sidecar.
   The installers ([`scripts/install.sh`](scripts/install.sh),
   [`scripts/ci.sh`](scripts/ci.sh), [`scripts/install.ps1`](scripts/install.ps1))
   verify it **fail-closed** before extracting (the release-integrity hardening item, v6.2.30) — HTTPS +
   checksum is the first-install floor.
2. **Detached Ed25519 signature.** When the signing key (`CYRIUS_RELEASE_SK`) is
   configured, the release also publishes `SHA256SUMS` (the aggregate of all
   per-tarball hashes) and `SHA256SUMS.sig`, an **Ed25519** signature produced by
   [`cyrsign`](programs/cyrsign.cyr) over sigil's in-tree curve. (A release built
   without the key publishes `SHA256SUMS` only; installers fall back to the
   checksum floor.) The public key is committed at
   [`keys/cyrius-release.ed25519.pub`](keys/cyrius-release.ed25519.pub) and
   embedded in the installers as the trust anchor; the secret key lives only as
   the CI secret `CYRIUS_RELEASE_SK` and never touches the repo.

**Verify a release manually** (the always-available, fully-sovereign path):

```sh
cyrsign verify SHA256SUMS SHA256SUMS.sig keys/cyrius-release.ed25519.pub   # exit 0 = authentic
sha256sum -c SHA256SUMS                                                    # then check the tarball
```

**Trust model.** The signature guards every **signed upgrade** (`cyriusly`/CI verify the
new download with a trusted prior `cyrsign` before installing) and all **manual**
verification. A very first `curl | sh` has no prior verifier, so its floor is
HTTPS + the `.sha256` (trust-on-first-use); the signature applies from the next
upgrade on. Key rotation: `cyrsign keygen` → replace `CYRIUS_RELEASE_SK` + commit
the new `.pub` (see [`keys/README.md`](keys/README.md)).

## Response

We aim to respond to security reports within 48 hours and provide fixes within 7 days for critical issues.
