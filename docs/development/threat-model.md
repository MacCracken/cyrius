# Cyrius Threat Model

> **Scope**: Cyrius is a systems language compiler and toolchain.
> It generates native binaries (ELF / Mach-O / PE, plus cx bytecode) from source code.
> Zero external **language** dependencies. Zero unsafe code in
> compiler/stdlib by construction (assembly up). Stdlib **may**
> bridge to system libraries (libssl, libc) via the v5.6.37
> fdlopen-bootstrapped helper — see Trust Boundaries below.
>
> **Last reviewed**: 2026-12-27, against CLAUDE.md's rule for what a vulnerability is. The attack
> surface was not audited again: the last full security audit is named in the Security ledger row
> of `docs/development/state.md`.
> Seed boundary: `seed → cybs → cycc` is byte-identical-derivable, enforced every release by
> `scripts/release-gate.sh` (step 2). Native TLS is the *default* backend (since v6.1.21), PIE/ASLR
> is opt-in (`--pie`, since v6.1.6), stack canaries are accepted-with-rationale (see Known
> Limitations), and the binary-release trust root is the committed `build/cycc`. Vulnerabilities
> carry project ids `CYRIUS-YYYY-NNNN`, recorded in `docs/audit/2026-10-08-security-ledger.md`.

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
| 29KB seed binary (bootstrap/asm) | **Source-level** root of trust — auditable, committed, byte-exact. The seed assembles `cybs`, which compiles `src/main.cyr` to a `cycc` that self-hosts byte-identical to the committed `build/cycc` — so `build/cycc` is **machine-derivable from the 29 KB seed** (no bridge). Enforced every release by `scripts/seed-derive-cycc.sh` (= `release-gate.sh` step 2). NOTE: the cycc self-host fixpoint does NOT cover this chain — cybs is far more limited (v6.3.0 seed break). The seed itself is re-derived out of band from the archived Rust seed by `bootstrap/verify.sh` (needs rustc / cargo; see SECURITY.md). |
| Source code (src/, lib/, programs/) | Trusted — developer-controlled |
| Source being compiled (the developer's own program and the dependencies they chose) | Not a boundary — the compiler is not a sandbox for untrusted source: compiling a program trusts it as much as running it does (a miscompile or a crash on it is a bug, never a vulnerability — CLAUDE.md § *Security Audit Process*, the user's 2026-10-08 rule) |
| Syscall interface (Linux kernel) | Trusted — OS provides memory isolation |
| Generated binaries | Untrusted until verified — self-hosting proves compiler correctness |
| `~/.cyrius/dlopen-helper` (v5.6.37+) | Trusted **for non-setuid callers only** — built by `install.sh` from `programs/dlopen-helper.c` with the host C compiler (`cc` / `gcc`); used by `fdlopen.cyr` to bootstrap real glibc for libssl bridge. Missing helper = TLS / libssl features disabled at runtime, not a security risk. **⚠ NOT trusted for setuid-root callers:** the path resolves inside the *invoking user's* `$HOME`, which a non-root caller of a setuid binary owns and can replace — `fdlopen` would then `execve` it **as root** (arbitrary root code execution). Setuid consumers (e.g. shakti) get the trusted path: `fdlopen_init_trusted()` (v6.1.29) resolves the root-owned `/usr/lib/cyrius/dlopen-helper`, `lstat`-verifies it (regular file, uid 0, not symlink, not group/other-writable), never consults `$HOME`, and fails closed (`FDL_ERR_UNTRUSTED` = -9) — and since 6.7.18 (CYRIUS-2026-0041) every fdlopen entry (`fdlopen_init_full`, `fdlopen_helper_available`, so `lib/tls.cyr`'s libssl backend too) takes that path by itself in a secure exec: the kernel's `AT_SECURE`, a real/effective uid or gid mismatch, or an auxv the process may not read. `fdlopen_trusted_only(1)` asks for it in any process. |
| fds 0, 1 and 2 of a set-id Linux program | Untrusted — the unprivileged caller chooses them, and can start the program with one closed (`2>&-`), so that its first open takes the number and its diagnostics are written into that file with its privileges. Since 6.7.22 the start-up code of every Linux executable (x86_64, aarch64 and, from 6.8.1, riscv64; x86_64's cyrld-linked ones too) opens `/dev/null` on a closed one when the kernel sets `AT_SECURE`, before any program code, and exits 127 when it cannot. What an OPEN std fd points at stays the caller's choice, as under libc. The Mach-O start-up has no such check, and macOS was not verified with a real set-id exec. |
| Linked `libssl.so.3` / `libcrypto.so.3` (**opt-in** legacy backend) | System-trusted — the host's OpenSSL. **Default builds use the in-tree native stack** (`lib/tls_native.cyr` + sigil crypto/x509) and load no libssl, so OpenSSL CVEs do not apply. They apply transitively only to a program that loads it: one built with `-D CYRIUS_TLS_LIBSSL` (a libssl-only build), a default build that selects it at run time with `tls_set_backend(TLS_BACKEND_LIBSSL)`, or one that calls `tls_dlsym` (which loads libssl whatever the backend). |

## Attack Surface

Where an attacker's input or files reach Cyrius code. The ids are the ledger's.

| Attacker | What they reach | What holds it |
|------|------|------------|
| **A network peer or a host on the path: TLS** | The handshake and record parsers, chain, hostname, EKU and client-certificate checks of both backends | The chain is checked against the OS trust store and the leaf is bound to the host by default, on both backends; records are capped at the protocol's 2^14 bytes; the work one certificate message can cost has a limit (`CYRIUS-2026-0052`); a deadline can be set on every connection (`tls_set_deadline`) |
| **A network peer: plain sockets, HTTP, WebSocket, sandhi** | Lengths and counts the peer chooses, allocations made from them, waits, a write to a connection that was reset | A length from the wire is checked before it is used (a WebSocket frame: 1 MB on a server, 16 MB on a client); the send and receive timeouts and the `http_get` deadline end a wait; a reset peer gives `-EPIPE` and no signal (`CYRIUS-2026-0021`, `-0025`) |
| **A host that forges DNS answers** | The resolvers | Each query has a random id, and an answer has to carry it and the question that was asked (`CYRIUS-2026-0062`); the resolver does not authenticate DNS, so a program that needs to know its peer uses TLS |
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
| No memory safety | Buffer overflows in user programs possible | Partial, opt-in: the **bounds-checked mode** (6.7.8 — `--bounds`, `CYRIUS_BOUNDS=1`, `[build] bounds = true` or a `#bounds` line) checks typed-array subscripts against their N, slice reads and writes, and a negative `*T` subscript, exiting 134 on a violation; raw `load*` / `store*` and `*p` stay unchecked, and `@unsafe { }` turns the checks off. A slice index is checked in every build (`slice bounds violation`, exit 134). No ownership / borrow checker is on the roadmap. |
| No stack canaries (**accepted — the no-stack-canary hardening item, v6.3.21**) | Stack smashing on a thread stack is caught, not silent | **Accept-with-rationale:** canaries are not emitted. A `PROT_NONE` guard page below every thread stack (**the thread guard-page hardening item, v6.2.44**) turns a stack overflow into a loud SIGSEGV — the same detect-and-crash outcome a canary gives. **W^X** code/data separation (v6.3.12) makes injected stack data non-executable (blocks ROP/JOP payloads), and opt-in **PIE/ASLR** (v6.1.6) removes address predictability. For a bare-metal-first sovereign systems language, this multi-layer defense is preferred to per-call canary overhead. Revisit if a consumer profiles a real canary-shaped gap (e.g. a non-thread stack without a guard page). |
| PIE/ASLR is opt-in | Non-PIE binaries have a predictable layout | **PIE codegen shipped v6.1.6** — `--pie` / `CYRIUS_PIE=1` emits `ET_DYN` so the loader applies ASLR (x86_64, aarch64 and, from 6.8.1, riscv64 userland). Default output is still non-PIE `ET_EXEC`; pass `--pie` for ASLR. |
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
**Default (since v6.1.21, no flag):** the sovereign native stack `lib/tls_native.cyr` — TLS 1.2 +
1.3, client and server, auth via ECDSA P-256/P-384 + RSA (PSS / PKCS#1 v1.5) + Ed25519,
AES-128/256-GCM + ChaCha20-Poly1305, EMS, ALPN, client certificates, OS trust-store +
intermediate-chain verification and the leaf bound to the host name — no OpenSSL, crypto/x509
in-tree (sigil). Live-Cloudflare- + OpenSSL-interop-proven. **Opt-in:** the legacy libssl
bridge (`-D CYRIUS_TLS_LIBSSL`, or `tls_set_backend(TLS_BACKEND_LIBSSL)` at run time) brokers
TLS 1.2/1.3 through OpenSSL's `libssl.so.3`, bootstrapped through fdlopen for a correct pthread
TCB layout (an in-tree `dynlib_open` deadlocked `SSL_CTX_new` on its first futex); it runs on
the main thread only and refuses a call from any other. Capabilities are surfaced through
`tls_available()` and the `tls_supports_*()` probes: sandhi (`lib/sandhi.cyr`) fails a TLS open
when `tls_available()` is 0 and sends no early data when `tls_supports_early_data()` is 0.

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

## Design Principles

- Zero external language dependencies — no crates.io supply chain
- Self-hosting verification after every compiler change
- Byte-exact reproducibility — same source always produces same binary
- Fixed heap layout is documented and auditable
- A hardening pass, P(-1), before new work on a release
- Every change is tested when it is made, and `scripts/release-gate.sh` is green before every tag
