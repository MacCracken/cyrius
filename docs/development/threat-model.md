# Cyrius Threat Model

> **Scope**: the cyrius compiler, its toolchain and its standard library, and the programs that they
> build (ELF, Mach-O, PE, cx bytecode). The language depends on nothing external; the library can use
> the system's libssl and libc (*Trust Boundaries*).
>
> **Last reviewed**: 2026-12-30, sentence by sentence against 6.8.7. The attack surface was not
> audited again: the last full audit is named in the Security ledger row of
> [state.md](state.md). A vulnerability has an id of the project, `CYRIUS-YYYY-NNNN`, in
> [the ledger](../audit/2026-10-08-security-ledger.md).

## What this model covers

A finding is a **vulnerability** when an attacker who does not already control the victim's own code,
build or chosen dependencies can cross a boundary: to run code, corrupt memory, get past an
authentication or authorization check, read a secret, tamper with a trusted artifact, or deny a
service from a remote or unprivileged position. The attacker and the boundary can be named in one
line. Everything else is a **bug**, however severe, and is filed in `docs/development/issues/`
(CLAUDE.md § *Security Audit Process*; the user, 2026-10-08).

## Trust Boundaries

| Boundary | Trust Level |
|----------|-------------|
| 29KB seed binary (bootstrap/asm) | **Source-level** root of trust — auditable, committed, byte-exact. The seed assembles `cybs`, which compiles `src/main.cyr` to a compiler whose output is the committed `build/cycc`, byte for byte: `build/cycc` is **derived from the 29 KB seed** by a machine. `scripts/seed-derive-cycc.sh` does it before every release (`release-gate.sh` step 2). That the compiler reproduces itself does NOT show this: cybs is far more limited than cycc. The seed itself is made again from the archived Rust seed by `bootstrap/verify.sh`, by hand (needs rustc and cargo; see [SECURITY.md](../../SECURITY.md)). |
| Source code (src/, lib/, programs/) | Trusted — developer-controlled |
| Source being compiled (the developer's own program and the dependencies they chose) | Not a boundary — the compiler is not a sandbox for untrusted source: compiling a program trusts it as much as running it does (a miscompile or a crash on it is a bug, never a vulnerability — CLAUDE.md § *Security Audit Process*, the user's 2026-10-08 rule) |
| Syscall interface (Linux kernel) | Trusted — OS provides memory isolation |
| Generated binaries | As trusted as their source and the compiler. That the compiler reproduces itself on every platform tests the code generation it uses; it proves no program right |
| `~/.cyrius/dlopen-helper` | Trusted **for non-setuid callers only** — built by `install.sh` from `programs/dlopen-helper.c` with the host C compiler; `lib/fdlopen.cyr` starts the system's glibc with it, for the libssl backend. Without it that backend is off, which is no security risk. **⚠ NOT trusted for set-id callers:** the path is inside the *invoking user's* `$HOME`, and whoever starts a setuid program owns that and can replace the file, which would then run **as root**. So `fdlopen_init_trusted()` takes the root-owned `/usr/lib/cyrius/dlopen-helper` alone, checks it (a regular file of uid 0, no symlink, not writable by group or others), never reads `$HOME`, and fails closed (`FDL_ERR_UNTRUSTED`, -9). In a secure exec (the kernel's `AT_SECURE`, a real and effective uid or gid that differ, or an auxv the process may not read) every fdlopen entry takes that path by itself since 6.7.18 (CYRIUS-2026-0041), `lib/tls.cyr`'s libssl backend too. `fdlopen_trusted_only(1)` asks for it in any process. |
| fds 0, 1 and 2 of a set-id Linux program | Untrusted — the unprivileged caller chooses them, and can start the program with one closed (`2>&-`), so that its first open takes the number and its diagnostics are written into that file with its privileges. The start-up code of every Linux executable (since 6.7.22; cyrld-linked ones too) opens `/dev/null` on a closed one when the kernel sets `AT_SECURE`, before any program code, and exits 127 when it cannot. What an OPEN std fd points at stays the caller's choice, as under libc. The Mach-O start-up has no such check, and macOS was not verified with a real set-id exec. |
| Linked `libssl.so.3` / `libcrypto.so.3` (**opt-in** legacy backend) | System-trusted — the host's OpenSSL. **Default builds use the in-tree native stack** (`lib/tls_native.cyr` + sigil crypto/x509) and load no libssl, so OpenSSL CVEs do not apply. They apply transitively only to a program that loads it: one built with `-D CYRIUS_TLS_LIBSSL` (a libssl-only build), a default build that selects it at run time with `tls_set_backend(TLS_BACKEND_LIBSSL)`, or one that calls `tls_dlsym` (which loads libssl whatever the backend). |

## Attack Surface

Where an attacker's input or files reach Cyrius code. The ids are the ledger's.

| Attacker | What they reach | What holds it |
|------|------|------------|
| **A network peer or a host on the path: TLS** | The handshake and record parsers, chain, hostname, EKU and client-certificate checks of both backends | The chain is checked against the OS trust store and the leaf is bound to the host by default, on both backends; records are capped at the protocol's 2^14 bytes; the work one certificate message can cost has a limit (`CYRIUS-2026-0052`); a deadline can be set on every connection (`tls_set_deadline`) |
| **A network peer: plain sockets, HTTP, WebSocket, sandhi** | Lengths and counts the peer chooses, allocations made from them, waits, a write to a connection that was reset | A length from the wire is checked before it is used (a WebSocket frame: 1 MB on a server, 16 MB on a client); the send and receive timeouts and the `http_get` deadline end a wait; a reset peer gives `-EPIPE` and no signal (`CYRIUS-2026-0021`, `-0025`) |
| **A host that forges DNS answers** | The resolvers | Each query has a random id, and an answer has to carry it and the question that was asked (`CYRIUS-2026-0062`), and to come from the nameserver's address and port; on agnos, whose kernel has no connected datagram socket, `lib/net.cyr` draws the source port and compares the sender itself; the resolver does not authenticate DNS, so a program that needs to know its peer uses TLS |
| **Whoever supplies a document or a text** that a program parses | The JSON readers, protobuf, PDF, the Unicode case tables | Bounded nesting (`CYRIUS-2026-0057`), lengths checked for sign and wrap (`-0061`), a budget for what a PDF inflates to (`-0045`). The decoders are the program's to feed: give them a length limit where the source is remote |
| **Another user of the same machine** | Predictable names in shared directories, planted links, permissions | The CLI works in a private directory and does not fall back to a shared name; a temp file is created exclusively and follows no link (`CYRIUS-2026-0034`, `-0046`) |
| **Another user of the same Windows machine** | Rooted Unix paths, which Windows reads on the current drive, where any user may create `C:\etc` | No such path is opened in a Windows build (`CYRIUS-2026-0012`, `-0055`, `-0056`) |
| **The invoker of a set-id program** | The environment, `$HOME`, closed standard descriptors, an inherited signal disposition | `AT_SECURE` selects the root-owned helper (`-0041`) and reopens closed descriptors (`-0059`); `lib/pam.cyr` fails closed when it cannot read its helper's exit status (`-0029`) |
| **The release and download channel** | The tarballs, the signature, the installer | A checksum on every download and an Ed25519 signature that an installed, trusted `cyrsign` checks at an upgrade; a stripped signature is refused there (`-0035`). The first install rests on HTTPS and the checksum |
| **Whoever can repoint a dependency's tag** | `cyrius deps` | The lock pins the commit of each tag. The first resolve trusts what it finds; a later one refuses a tag that moved (`-0030`, `-0032`) |
| **A compromised compiler binary** | Everything built with it | `build/cycc` is derived from the seed and reproduces itself, on five kinds of real machine, before every release (`release-gate.sh` steps 1, 2 and 4). This speaks for the compiler's own code generation, not for what a platform's loader accepts (`docs/architecture/cyrius.md` § "Self-hosting: two scopes of byte-identity") |
| **A compromised seed** | The whole chain | `bootstrap/verify.sh` rebuilds the seed from the archived Rust seed with another toolchain, by hand; the seed is small enough to read |
| **Whoever can time a private-key operation or read memory left behind** | Signing, key exchange, session keys | ECDSA and RSA signing and the key exchanges run on sigil's constant-time engines (`-0023`), and keys and scratch are wiped after use. sigil's `SECURITY.md` lists the timing exceptions that are left, a table in software AES among them. A secret left in memory that reaches nobody is hardening, with no id |

## Not an attack surface

The compiler reads the developer's own source, and the tools act on manifests, repositories and
directories the developer chose. A fault there is a bug. These protections keep a mistake from
passing in silence; they are not a sandbox.

| Area | What the compiler or tool does |
|------|------------|
| **Compiler tables** | The token arrays (`ADDTOK`), the identifier table (`LEXID`), the fn / var / fixup tables and the code buffer check their caps and stop with a named error. The last four grow on demand up to a hard ceiling (sizes: the HEAP MAP in `src/main.cyr`; usage: `CYRIUS_STATS=1` or `cyrius capacity`) |
| **Heap layout** | Guard checks, the documented HEAP MAP, the check suite's heap audit |
| **Include paths** | `READFILE` (`src/frontend/lex/readfile.cyr`) refuses an include path with a `..` component or an absolute path, unless `CYRIUS_ALLOW_PARENT_INCLUDES=1` / `CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1` is set. `cyrius deny` reports both shapes |
| **`alloc` sizes** | `alloc` refuses a size ≤ 0 or above `ALLOC_MAX` before rounding it, and returns 0 when the kernel refuses a chunk |
| **Inline asm** | `asm { ... }` emits the bytes it is given, by design |

## Known Limitations

| Limitation | Impact | Planned Fix |
|-----------|--------|-------------|
| No memory safety | Buffer overflows in user programs possible | Partial, opt-in: the **bounds-checked mode** (`--bounds`, `CYRIUS_BOUNDS=1`, `[build] bounds = true` or a `#bounds` line) checks typed-array subscripts against their N, slice reads and writes, and a negative `*T` subscript, exiting 134 on a violation; raw `load*` / `store*` and `*p` stay unchecked, and `@unsafe { }` turns the checks off. A slice index is checked in every build (`slice bounds violation`, exit 134). No ownership / borrow checker is on the roadmap. |
| No stack canaries (accepted, v6.3.21) | A write past the end of a local buffer can change the return address, and nothing notices when the function returns | None. Three other things stand in its place, and none of them is the same: a closed page below every thread stack turns a stack that is **used up** into a SIGSEGV; code and data are in **separate segments**, so bytes written to the stack or the heap cannot be run, though code that is already in the program can be returned into; and **`--pie`** makes addresses hard to guess. They are preferred to the cost of a canary in every call. Look again when a consumer shows a real case |
| PIE/ASLR is opt-in | A program has a predictable layout | `--pie` / `CYRIUS_PIE=1` emits `ET_DYN`, so that a Linux loader places it at random (x86_64, aarch64 and riscv64). The default is `ET_EXEC`. An arm64 Mach-O is always position-independent; an x86_64 Mach-O and a Windows program have a fixed base |
| No sandboxing | Generated binaries have full syscall access | None scheduled (not on the roadmap) |
| Compiler table caps | A program past a table's cap does not compile | Each cap exits with a named error; the fn / var / fixup tables and the code buffer grow on demand up to a hard ceiling; `cyrius capacity` reports usage and `--check` gates it in CI |

## Security Scanning

`cyrius vet` and `cyrius deny` are the two passes of the `cyaudit` tool (`programs/cyaudit.cyr`),
dispatched by the `cyrius` CLI. Both read only the named file's own `include` lines (not
recursively) — neither scans code for patterns.

`cyrius vet <file>` audits include dependencies: it lists every include as `OK`, `UNTRUST` (outside
`lib/`, `src/`, `programs/`, `cbt/` and `kernel/`, or with a `..` component anywhere) or `MISSING`,
and exits 1 when any is untrusted or missing.

`cyrius deny <file>` enforces the include policy: each absolute include path and each include with
a `..` path component is a violation, and it exits with the violation count (capped at 255); a
file it cannot read is an error (exit 1).

## Reporting

- Security issues: report as [SECURITY.md](../../SECURITY.md) says (security@agnosticos.org; do
  not open a public issue)
- Response SLA: 48 hours
- Disclosure: 90-day coordinated

## Stdlib TLS surface

`lib/tls.cyr` has two backends behind one verb contract —
[`lib-tls-contract.md`](lib-tls-contract.md) is the full surface and its invariants.
**The default, with no flag:** the native stack `lib/tls_native.cyr`: TLS 1.2 and 1.3, client and
server, peers authenticated by ECDSA P-256 / P-384, RSA (PSS, PKCS#1 v1.5) and Ed25519, AES-128/256-GCM
and ChaCha20-Poly1305, EMS, ALPN, client certificates, the OS trust store with intermediate
certificates, and the leaf bound to the host name. No OpenSSL: the cryptography is sigil's, in the
tree. It is tested against OpenSSL and against a public server. **Opt-in:** the libssl backend
(`-D CYRIUS_TLS_LIBSSL`, or `tls_set_backend(TLS_BACKEND_LIBSSL)` at run time) uses OpenSSL's
`libssl.so.3` through fdlopen, on x86_64 Linux; it runs on the main thread only and refuses a call from
any other. A program asks `tls_available()` and the `tls_supports_*()` probes what it has: sandhi
fails a TLS open when `tls_available()` is 0 and sends no early data when
`tls_supports_early_data()` is 0.

**Security caveats for TLS users**:
- 0-RTT exists on the libssl backend only, and replay-attack mitigation for it is the
  **consumer's** responsibility (sandhi sends early data only for replay-safe methods). Stdlib
  enforces no replay window.
- By default a client connect verifies the peer's chain against the OS trust store and binds its
  leaf to `host`, on both backends (the trust store and verify mode are set before a connect hook
  runs; the host binding is applied after it, from the hook's final verify mode).
  `tls_set_verify(handle, 0, 0)` in a hook turns both off, and the hook owns the consequence. On libssl a verify callback that accepts
  errors also accepts a wrong chain or name (OpenSSL reports both through it); the native backend
  runs no callback and fails closed. Override the defaults only for mTLS / pinning.
- Whoever is on the path can break a TLS 1.3 connection before it is encrypted, with a forged alert or by cutting it. A
  program that then tries again with TLS 1.2 on its own hands them the choice of the version. One that calls
  `tls_set_fallback(handle)` in the hook of the second try does not: a server that has TLS 1.3 refuses it, or its signed
  random gives the attack away (RFC 7507; RFC 8446 §4.1.3, which the native server keeps since 6.8.8).

## Design Principles

- No external language dependencies, so no registry's supply chain
- The same source always gives the same bytes
- The compiler reproduces itself after every change of it
- The fixed heap layout is documented and checked
- `scripts/release-gate.sh` is green before every tag
