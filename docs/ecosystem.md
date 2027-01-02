# Ecosystem

The [twelve larger libraries](#the-twelve-libraries) that are part of the standard library, and the
[projects](#projects-written-in-cyrius) that are known to be written in Cyrius.

## The twelve libraries

Each of these has a repository of its own, `https://github.com/MacCracken/<name>`, with its documentation and its tests.
A Cyrius release carries a copy of it in `lib/`, byte for byte as the library released it. That is what the documents call
a *fold*.

- **Use one** with a single line, `include "lib/<name>.cyr"`. The file includes what it needs itself. A program has one of
  them only when it, or a module that it includes, asks for it.
- **What a version changed** is in the library's own CHANGELOG. What a project meets when it moves to a new Cyrius is in
  the [migration notes](development/ecosystem-migration.md).
- **A mistake in one is a mistake in the standard library.** It is mended in the library's repository, released there, and
  copied again. A change to the copy in `lib/` would be lost the next time.

| Lib | First in Cyrius; this version in (commit, date, its own Cyrius) | Source tag | What it is |
|-----|-----------|------------|--------|
| `lib/sandhi.cyr` | 5.7.0; 6.8.9 (`8711072`, 2027-01-01, pin 6.8.8) | sandhi 1.15.0 | HTTP and services: a client for HTTP/1.1 and HTTP/2 with a connection pool and a cookie jar, a server for HTTP/1.1, JSON-RPC, service discovery, and a policy for TLS. |
| `lib/vani.cyr` | 5.8.0; 6.8.9 (`2306a8b`, 2027-01-01, pin 6.8.8) | vani 1.3.7 | Audio: playback, capture and the mixer, straight to ALSA on Linux, and on AGNOS. On Windows every open is refused. |
| `lib/vani-pipewire.cyr` | 6.8.9; 6.8.9 (`2306a8b`, 2027-01-01, pin 6.8.8) | vani-pipewire 1.3.7 | vani's second file: playing through the desktop's sound server, PipeWire or PulseAudio, on Linux. It needs nothing of the first. |
| `lib/sakshi.cyr` | 5.8.65; 6.8.9 (`5069aa2`, 2027-01-01, pin 6.8.8) | sakshi 2.7.5 | Logs and traces: levels, spans with their times, output to stderr, a file, a ring in memory or a Chrome trace, and over UDP on Linux. |
| `lib/patra.cyr` | 5.8.65; 6.8.9 (`f1341b1`, 2027-01-01, pin 6.8.8) | patra 1.17.10 | A database in one file, with a part of SQL, indexes and transactions, and JSON Lines files. |
| `lib/sigil.cyr` | 5.8.65; 6.8.9 (`1ff7b33`, 2027-01-01, pin 6.8.8) | sigil 3.16.5 | Cryptography and trust: hashes, encryption, Ed25519, ECDSA, RSA and ML-DSA signatures, key exchange, X.509 and CMS, signing for UEFI Secure Boot. The library's TLS and the release signatures use it. |
| `lib/yukti.cyr` | 5.8.65; 6.8.9 (`e69f7d1`, 2027-01-01, pin 6.8.8) | yukti 2.5.5 | The hardware in a Linux machine: disks, optical drives, USB, GPUs and sound cards, mounting and ejecting, and news of what is plugged in. |
| `lib/sankoch.cyr` | 5.8.65; 6.8.9 (`9d315bc`, 2027-01-01, pin 6.8.8) | sankoch 2.10.8 | Compression: DEFLATE, zlib, gzip, zstd, LZ4, Brotli, bzip2, xz, and tar and zip archives. |
| `lib/niyama.cyr` | 5.9.0; 6.8.9 (`49a329c`, 2027-01-01, pin 6.8.8) | niyama 1.3.1 | Regular expressions, five engines: `bre` (as `grep` and `sed`), `re2` (linear time, for patterns you do not trust), `pcre`, `fuzzy` and `vim`. |
| `lib/mabda.cyr` | 6.0.45; 6.8.8 (`238ebf3`, 2026-12-30, pin 6.8.7) | mabda 4.5.8 | GPU: drawing and compute, through wgpu-native, and without it on AMD and NVIDIA cards under Linux. |
| `lib/bayan.cyr` | 6.1.25; 6.8.9 (`f0374da`, 2027-01-01, pin 6.8.8) | bayan 1.11.12 | Data formats and large numbers: JSON, TOML, CYML, YAML, CSV, base64, Markdown, time zones, 128-bit and 256-bit integers. |
| `lib/bayan-pdf.cyr` | 6.7.22; 6.8.9 (`f0374da`, 2027-01-01, pin 6.8.8) | bayan-pdf 1.11.12 | bayan's second file: writing and reading PDF, text extraction, page layout, TrueType fonts. It needs nothing of the first. |
| `lib/ganita.cyr` | 6.1.26; 6.8.9 (`8274800`, 2027-01-01, pin 6.8.8) | ganita 1.6.2 | Mathematics: matrices, solvers and decompositions, elementary functions, most of them in a correctly rounded form too, exact sums, and steps in two and three f64s for a formula that is rounded once. |
| `lib/yantra.cyr` | 6.2.26; 6.8.9 (`4dcb86b`, 2027-01-01, pin 6.8.8) | yantra 1.3.7 | Tests of user interfaces: browsers over WebDriver and Chrome's protocol, phones over Appium. |

`fold_table_matches_vendored.sh` fails when a version here is not the one in `lib/`, and other gates take the list of the
twelve from this table: every row begins with the file's name, and the third column is the name and the version.

**Good to know**

- Every one of them compiles for Linux (x86_64, aarch64, riscv64), macOS, Windows and AGNOS. As bytecode (`--target=cx`) sandhi,
  sigil and yantra are refused.
- ⚠ sandhi: a connection owns its memory. Do not use it, or what it gave you, after `sandhi_conn_close`.
- ⚠ sandhi: a client that reads its answer slowly holds a server's thread for as long as it likes, until you set
  `sandhi_server_options_answer_ms`.
- ⚠ patra: a thread that has used it calls `patra_thread_release()` last. Without that about 37 KB stay behind for every
  thread that ends.
- ⚠ sigil: a time of 0 or less is refused wherever a date is checked. `X509_TIME_UNCHECKED` asks for no check.

**For whoever changes `lib/`.** Two of them read private names of the allocator. sankoch walks the scope stack of
`lib/alloc_scope.cyr`; yantra sets that file's `_alloc_scope` aside and uses `_arena_spare_list`, `_arena_spare_give`,
`_alloc_lock_acquire` and `_alloc_lock_release` of `lib/alloc.cyr`. `tests/tcyr/crossos/sankoch_outlives_an_alloc_scope.tcyr`
turns red when sankoch and the stack no longer fit together. yantra's tag holds no bundle: its file is what `cyrius distlib`
makes at the tag.

`cyrius.cyml` has no `[deps.*]` entry: cyrius itself takes no library from git.

## Projects written in Cyrius

This list follows the maintainer's word alone. Nobody opens these repositories to check it, and what each one does is in its own
documents. Whoever moves a project to a new Cyrius finds what changed in the
[migration notes](development/ecosystem-migration.md).

| State | Projects |
|--------|-------|
| Ported | agnostik, agnosys, ai-hwaccel, argonaut, ark, avatara, bhava, bote, bsp, cyrius-doom, hadara, hisab, hoosh, itihas, kavach, kybernet, libro, majra, nous, shravan, tarang |
| Can start | vidya's MCP server, which waited for bote |
| Later | cyim, when the server side of AGNOS is done |
