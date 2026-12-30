# Cyrius Future Work — beyond the current minor

**Scope** — the **watching list of the 6.x line**: known work with no place in a release, taken into a v6.x minor when a need is
filed or the user pulls it forward. Everything technical here is 6.x work, never 7.x (the rule is in
[roadmap_6.md](roadmap_6.md)); what belongs to v7.0.0 is at the bottom. A row whose work has shipped is deleted: the CHANGELOG is
the record.

[roadmap.md](roadmap.md) has the active minor, [roadmap_6.md](roadmap_6.md) the work placed after it.

---

## Unpinned language and platform refinements

Check a row against the code again before taking it up.

| Feature | Effort | Status / notes |
|---|---|---|
| **Hardware 128-bit division** | Medium | `/` and `%` on `u128` are refused by the compiler, and `bayan_u128_divmod` does the work. For a divisor below 2^64 it is fast on x86_64 (two `div`), on aarch64 (four `udiv`) and on riscv64 (`divu` and `remu`, since bayan 1.11.11), each as machine code in an `asm { }` block; cx takes the bit-by-bit loop of 128 rounds, and so does every target for a larger divisor. |
| **Reading a variadic tail** (`va_arg`, by-value structs in it) | Medium | `fn f(n, ...)` compiles and is called with more arguments on every target; nothing in the language reads them. Little code asks for it: an array of arguments does the same. |
| **Incremental compilation** | High | Worth a look when cycc needs about 2 s to compile itself. It takes 294 ms on anshan at 6.8.7. |
| **`#phf` — a compile-time perfect-hash table** | Medium | Option 3 of [the const-eval proposal](proposals/archived/2026-07-05-const-eval-comptime.md), whose other half shipped as `const fn`: a lookup without collisions, made from a checked-in set of keys. Only if a need is filed that `const fn` and a generated `.cyr` file do not cover. |
| **`tantu` — the async runtime as its own repo** | Medium | The name is reserved. No minor is set. |
| **Auto-vectorization of scalar SOA loops** | High | SIMD by hand (`lib/simd.cyr`, the `f64v*` / `f32v*` types) covers today's needs. |
| **Named build profiles + `[build] target` read** | Medium | `[build.PROFILE]` with a way to select one, and `[build] target` read instead of warned about ([issue](issues/2026-10-08-manifest-build-profiles-and-target-unread.md), open by design). Two of its questions change what an existing manifest builds, so they are the user's. |
| **Poison guard pages** | Medium | Blocks that end at a closed page, so that `--poison` catches a read that jumps a whole redzone ([issue](issues/2026-10-08-poison-guard-pages-unbuilt.md), open by design). It needs each target's page size (16 KiB on Apple arm64), a way to close a page on Windows, and on agnos, where `cyr_mprotect` answers -38, a run that says "unguarded". |
| **X448 / secp521r1 key exchange** | Medium | Item 6 of [the native-TLS issue](issues/2026-10-08-native-tls-capability-limits.md): it waits for constant-time implementations in sigil's source. |
| **Wider vectors on aarch64 and riscv64** | Medium | An `f32v8` runs as two 128-bit NEON halves on aarch64, and lane by lane on riscv64, whose vector extension cyrius does not use. Both are correct. SVE and RVV are unplanned. |

## Speculative type-system work

- **Polymorphism beyond monomorphization** — higher-kinded types, GATs, or whatever the next generic ceiling needs.
- **Effect tracking beyond `@unsafe`** — `@io`, `@alloc`, `@panic` only if a real enforcement need emerges.

---

## ~v7.0 — public release ("Cyrius ONE") — FULL-PUBLIC IS AN OPEN QUESTION

Sovereign and usable is the committed direction; a *full public* release (the book, and an installer aimed at strangers) is
**not decided** (user, 2026-06-11), and v6.x grows much more before any v7.0.0 bump. What is worth doing whatever the answer,
the licence question (LEGAL-01) among it, is in [roadmap_6.md](roadmap_6.md) § *Usability / adoption readiness*. If a public
release is decided, the book, written from vidya and the project's own documents, waits until the language no longer gains large
new parts.

**The book is online, a part of the website, with an edition for each minor** (the user, 2026-12-30: "if we make the book online as apart of
the website, it can carry the minors like professional projects do and everyone wins with pro docs"). A reader picks the version that they
use, 7.0, 7.1, and each page says since when a thing is there. What follows for whoever builds it: an edition is made from the tag of its
release and does not change afterwards but for its mistakes, and every example in it is compiled by a gate, as
`guide_examples_compile.sh` does for the guide today. The website is on a site of its own by then ([its sources](../webpage/README.md)).

## v7.0 commitments (invariants, not items)

- **No binary is renamed at v7.0.0.** The renames of v6.0.0 (`cc5` → `cycc`, `cyrc` → `cybs`) were the last ones.
- **The slot of the prior major's compiler** (`build/cc5`, the last v5.x one, holds it today) goes to the last v6.x `cycc` at
  v7.0.0. That is the same name, so the slot retires.
- **v7.0.0 starts a new CHANGELOG** (the user, 2026-12-29). Until then `CHANGELOG.md` holds the whole of v6, 6.0.0 on. At
  v7.0.0 its entries move to `docs/development/archive/`, as those before 6.0.0 did
  ([CHANGELOG-v1-5.md](archive/CHANGELOG-v1-5.md)), and its *Earlier releases* section names both files.
- **A seed rotation, if one is needed, is part of v7.0.0** (the user, 2026-12-27): [roadmap_6.md](roadmap_6.md) § *A seed
  rotation*.
- **What may still change after v7.0.0** (the user's leaning, 2026-12-30; the exact rule is written with the book). By v7.0.0 it is clear what the
  language is and where it goes, "sans bug repairs which is baked in". A repair that stops a program which only worked by luck is a
  repair, and may come in a minor: "working by luck is not working correctly IMO; so we may be more liberal with minors in that case".

## How items move from here into a cycle

An item gets a place when a need is filed (`docs/development/issues/`) or the user pulls it forward. Then it is added to
roadmap.md (or roadmap_6.md) and deleted here. A placed item comes back here when the check at its release's open shows that it is
not ready.
