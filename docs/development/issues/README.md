# Cyrius Issues — How to File

> ⭐ **This directory IS the backlog** (user, 2026-10-08: "issues that are backlogged should have issue/ filed, not
> sit in the roadmap"). Every backlogged bug, gap or stdlib ask is its own file here, with a repro and a
> `**Placement:**` line. `roadmap.md` names placements and links to these files; it never carries an item's text.
> ⚡ **A find that can be repaired faster than this file could be written is repaired when found instead** (user,
> 2026-10-09), in its own commit with a regression row; file only what cannot be done that fast.

Resolved issues move to [`archived/`](./archived/): search the files there, for its `README.md` indexes only those up to
6.7.13.

## What belongs here

- **Bugs that a consumer reports**: misleading errors, silent truncation, crashes, slowdowns found while a real project was
  built with Cyrius.
- **Recommendations for the stdlib**: "we keep writing this twelve-line loop again, should it be in `lib/*.cyr`?". A well-formed
  one: [`stdlib-math-recommendations-from-abaco.md`](./archived/stdlib-math-recommendations-from-abaco.md).
- **Gaps in the design**: something that consumer code works around, where the fix belongs in Cyrius.

## What does not belong here

- **Wishes with no workaround behind them.** An idea for the language goes on the watching list in
  [`roadmap-future.md`](../roadmap-future.md). The bar for an issue is that somebody works around it in real code now.
- **Questions of one line.**
- **Bugs of another tool** (GNU `ld`, `objdump`, the kernel, libc): file them there.
- **A security vulnerability**: report it as [SECURITY.md](../../../SECURITY.md) says, not in a public file.

## How to file

Create `docs/development/issues/<YYYY-MM-DD>-<short-slug>.md`, in kebab-case. Say which cyrius version you use, and name the
project if it is a specific one. Structure:

```markdown
# {title} — {short status}

**Status:** 🟡 **OPEN** — one line on why it is still open, and what was run, when and with which version.
**Placement:** the release or arc it is placed in, or "unplaced — 6.x-line backlog" — never 7.x.
**Discovered:** YYYY-MM-DD during {context}
**Severity:** Low / Medium / High / Critical
**Affects:** cycc {version range}

## Summary

One paragraph. What breaks, what the symptom looks like.

## Reproduction

Minimal source, shell commands, expected and actual output. If it needs another repository, name the commit.

## Root cause (if known)

File and function. A guess is welcome: say that it is one.

## Proposed fix

Can be "none — just surfacing".

## Consumer-side workaround (if any)

What you do until it is fixed, so that others can do the same.
```

A longer repro is a file of its own under [`repros/`](repros/).

## Severity guide

- **Critical** — silent corruption of data, a broken bootstrap, a compiler that no longer reproduces itself.
- **High** — a consumer's build fails and there is no workaround.
- **Medium** — it fails with a known workaround, or something is silently more than twice as slow.
- **Low** — misleading messages, documents that do not match, small annoyances.

## What happens to it

Each new issue is read and tried. It is then **placed** in a release or an arc, **placed with a change** (the reason is written into the
file), or **declined** with the reason. Only the user moves an unplaced issue into a release.

When the fix lands, the file gets `— RESOLVED` in its heading and a paragraph that names the version and the CHANGELOG entry, and
moves to [`archived/`](./archived/). Its name stays the same, so that links go on working.

## The two lines every file carries

Every file here and in [`../proposals/`](../proposals/) has a `**Status:**` line and a `**Placement:**` line under its heading.
From this directory, every row must begin with `1 1`:

```sh
for f in *.md ../proposals/*.md; do [ "$f" = README.md ] && continue
  echo "$(grep -c '^\*\*Status:\*\*' "$f") $(grep -c '^\*\*Placement:\*\*' "$f") $f"
done
```

- `**Status:**` says **what was run and when**: "run with 6.8.7, 2026-12-30: `X` still answers 2". A status that repeats the filing
  is worth nothing to the next reader.
- `**Placement:**` is the release or the arc, or plainly "unplaced". Every technical item lives in the 6.x line
  ([roadmap_6.md](../roadmap_6.md), the placement rule).

**Open by design is a real state.** A file that is the acceptance record of a placed arc stays here until the work has shipped.
To archive a file is to say that its work is done. Say in the Status line that it is open by design, so that nobody tidies it away.

## Checking the queue again

At every closeout, and before work on an item starts: **check each file against the live code, never against its own text.** What
goes stale:

- **It has shipped**, and the file still says that it is open. Or a part has, and the file reads as if none had.
- **The prose contradicts the header**: run the thing instead of reading either.
- **Counts and line numbers.** Write the command that gives a count into the file, and name a function rather than a line.

## Open queue

Regenerate from the files (title = first heading, group = `**Placement:**`); never hand-count. The
order of the releases is roadmap.md § *The line after 6.8.1* (the user, 2026-12-23 and 2026-12-27).

**6.8.8** (8)

- [`h = hz;` binds a handle to a handle of another struct, where a pointer to that struct is refused](2026-12-30-a-handle-takes-a-handle-of-another-struct.md)
- [`o = if (c) { &o2 } else { &o3 };` stores an address in the first field of `o`, where `o = &o2;` copies](2026-12-30-an-if-of-addresses-assigned-to-a-struct-stores-an-address.md)
- [Four places that still take what their twin refuses: a `Str` field, a handle from a destructure, a `: Str` call through `&f`, an operator's operand](2026-12-30-four-places-that-take-what-their-twin-refuses.md)
- [`none()?` crashes when every `return` of the fn is a variant without a field, and `?` on an `Option` is the wrong way round](2026-12-30-propagation-of-a-fn-that-returns-only-empty-variants-crashes.md)
- [`k = 0;` does not take a key out of memory: a callee has saved the register it was in](2026-12-30-setting-a-local-to-0-does-not-wipe-a-key-from-the-stack.md)
- [Small finds of the documentation sweep: wrong words in messages, checks that miss a case, stale comments](2026-12-30-small-finds-of-the-documentation-sweep.md)
- [`**(&pa)` with `pa: *S[2]` crashes: the address of an array of pointers has no type](2026-12-30-the-address-of-an-array-of-pointers-has-no-type.md)
- [`net_resolve_ipv4` asks no nameserver on AGNOS: no name but `localhost` and those in /etc/hosts resolves there](2026-12-31-net-resolve-ipv4-asks-no-nameserver-on-agnos.md)

**6.8.9** (1)

- [A program built from many libraries reaches the 24 MiB source limit, and nothing warns before it](2026-12-31-a-program-built-from-many-libraries-reaches-the-24-mib-source-limit.md)

**7.0.0** (2)

- [The seed (`bootstrap/asm`) truncates input at 131,072 B, overruns its 512-label table and its 65,536 B CODE buffer — all unchecked](2026-10-08-seed-asm-silent-caps-input-labels-code.md)
- [cybs names neither the construct it refused nor the file and line](2026-10-13-cybs-per-construct-refusal-and-file-line.md)

**Open by design — placed arcs, not bugs** (7)

- [A constant `if` condition is tested at run time and its dead arm is emitted (DEAD-10)](2026-10-08-constant-if-arms-not-folded.md)
- [cyrius's own `lib/` still spells its public constants as `var` — the public-constants-are-`const` migration (asked by the folds' W2 sweeps)](2026-10-08-lib-public-constants-const-migration.md)
- [`cyrius.cyml` has no named build profiles (`[build.PROFILE]`), and `[build] target` is held — warned, never read](2026-10-08-manifest-build-profiles-and-target-unread.md)
- [Native TLS capability limits: no RSA client/server keys, leaf-only Certificate, empty certificate_authorities, a client Certificate of 8 KiB at most (1.3), no libssl `tls_set_groups`, no X448 / secp521r1](2026-10-08-native-tls-capability-limits.md)
- [`cyrius fuzz --poison` has no guard pages: a read that jumps a whole redzone is invisible](2026-10-08-poison-guard-pages-unbuilt.md)
- [The TypeScript front end is measured against one project's files (secureyeoman's corpus), not the language — it needs true, in-tree language support](2026-10-19-typescript-support-measured-against-one-projects-files.md)
- [`CYRIUS_IR=3` is correct and saves under 1 % of the instructions: re-review the IR, and make optimized builds release grade](2026-12-28-ir3-is-correct-but-leaves-the-hot-loops-as-they-are.md)

**Unplaced** (1)

- [`cyrius package` compiles the entry without `[build] defines`, `strict`, `bounds`, `dce` or `fae`](2026-12-23-cyrius-package-compiles-without-the-build-keys.md)

## Pointers

- [`archived/`](./archived/) — resolved issues.
- [`../roadmap.md`](../roadmap.md) — the active minor's plan.
- [`../state.md`](../state.md) — the current state (version, sizes, what is in flight).
- [`CHANGELOG.md`](../../../CHANGELOG.md) — what each release shipped.
