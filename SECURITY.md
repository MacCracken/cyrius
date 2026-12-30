# Security Policy

## Reporting a vulnerability

Write to security@agnosticos.org. Do **not** open a public issue.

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

Everything starts from the seed, `bootstrap/asm`: a 29 KB assembler that the repository holds as a binary. **Two checks**
back it:

1. **The seed, built again with another toolchain** (`bootstrap/verify.sh`). It builds the first version of the seed,
   which was written in Rust (`archive/seed/`), makes `bootstrap/asm` with it and compares the bytes. So the binary does
   not vouch for itself. This needs `rustc` and `cargo`: it is run by hand and is **not** in CI.
2. **The compiler, derived from the seed** (`scripts/seed-derive-cycc.sh`). The seed assembles `cybs`
   (`bootstrap/cybs.cyr`). `cybs` reproduces the seed and compiles `src/main.cyr`. The compiler that comes out compiles
   it again, and that result has to equal `build/cycc` and to reproduce itself. CI's `trust-root-attest` job runs this,
   and so does every release before it goes out.

A backdoor that a compiler hides in what it compiles, itself included, is caught only by **both**. In `build/cycc` it
would have to come from the seed, which the first check rebuilds, or from the source of `cybs.cyr` and `main.cyr`, which
can be read.

## Supported versions

A security fix goes into the latest minor version and the one before it. For older ones it is best effort.

| Version | Security fixes |
|---------|-----------|
| 6.8.x | Yes (current) |
| 6.7.x | Yes |
| 5.0.0 – 6.6.x | Best effort |
| < 5.0.0 | No |

## How a release is protected

Cyrius signs and checks its releases with its own cryptography. Neither `minisign` nor `gpg` takes part.

1. **A checksum for every archive.** Each `.tar.gz` has a `.sha256` beside it. The installers
   ([`install.sh`](scripts/install.sh), [`ci.sh`](scripts/ci.sh), [`install.ps1`](scripts/install.ps1)) check it before
   they unpack an archive from the release page, and refuse one that has no checksum or does not match. A file that you
   name yourself is yours to check: `CYRIUS_INSTALL_TARBALL` uses a `.sha256` that lies beside the archive and does
   without one, and `install.ps1 -Stage <folder>` checks nothing.
2. **A signature for every release since 6.2.31.** `SHA256SUMS` lists the checksum of every archive, and
   `SHA256SUMS.sig` is an Ed25519 signature over that file, made by [`cyrsign`](programs/cyrsign.cyr) with the library's
   own Ed25519. The release workflow refuses to publish without it.
3. **The keys.** The public key is [`keys/cyrius-release.ed25519.pub`](keys/cyrius-release.ed25519.pub), and the
   installers carry it too. The secret key is held by the release workflow alone and is never in the repository. See
   [`keys/README.md`](keys/README.md).

**What an installer checks.** With a Cyrius already on the machine, its `cyrsign` checks the signature of the new
release. A release from 6.2.31 on whose signature is missing is then refused, because somebody has taken it away.
`CYRIUS_ALLOW_UNSIGNED=1` (or `install.ps1 -AllowUnsigned`) overrides that. A first install has no earlier `cyrsign` to
trust, so it rests on HTTPS and the checksum. The signature counts from the next upgrade on.

**Check a release by hand.** Download `SHA256SUMS`, `SHA256SUMS.sig` and the archive into one folder, and take the
public key from a checkout of this repository, not from the release. With a `cyrsign` that you trust:

```sh
cyrsign verify SHA256SUMS SHA256SUMS.sig <checkout>/keys/cyrius-release.ed25519.pub   # "signature OK", exit code 0
sha256sum -c --ignore-missing SHA256SUMS                                              # then the archive
```

## Response

We aim to answer a security report within 48 hours, and to fix a critical problem within 7 days.
