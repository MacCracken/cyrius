# `cyrius package` compiles the entry without `[build] defines`, `strict`, `bounds`, `dce` or `fae` — OPEN

**Status:** 🟡 **OPEN** — reproduced 2026-12-23 on x86_64 Linux at the 6.8.2 ship lane; not touched by it. `dce` and `fae` measured on 6.8.6's tree, 2026-12-28.
**Placement:** unplaced — the user's to place: `cyrius package` belongs to ark and is left alone for now (the user, 2026-10-15) — never 7.x.
**Discovered:** 2026-12-23, lane ship H2 (`cyrius package --riscv64`), confirmed by its review.
**Severity:** Medium — `cyrius package` writes another program than `cyrius build` from the same manifest, rc 0, with no word.
**Affects:** every host and target; the CLI since `[build] defines` / `bounds` are read.

## Summary

`cmd_package` (`cbt/deps/package.cyr`) calls `compile(entry, out)` and never resolves the `[build]` keys: `_cfg_resolve_build` and
`_cfg_apply_build` run for `cyrius build` alone (`cbt/cyrius.cyr`, the `build` verb). So the file it puts at `[build] output`, and
in the package, is the program with no defines and no bounds checks, and a unit that `strict = true` refuses is packaged.

## Reproduction

`cyrius.cyml` (each row adds its own key):

```toml
[package]
name = "m"
version = "0.1.0"

[build]
entry = "m.cyr"
output = "o"
defines = ["X"]
```

| key | `m.cyr` | `cyrius build`, `./o` | `cyrius package`, `./o` |
|---|---|---|---|
| `defines = ["X"]` | `#ifdef X` / `syscall(60, 31);` / `#endif` / `syscall(60, 30);` | 31 | **30** |
| `bounds = true` | `var a: i64[2];` / `fn f(i): i64 { return a[i]; }` / `var r = f(5);` / `syscall(60, 0);` | 134 (the bounds trap) | **0** |
| `strict = true` | two includes that each define `fn f` | refused, rc 1 | **packaged, rc 0**, a warning |

6.8.6 adds two keys that `cyrius build` reads and `package` does not. Both rows are the program of a new project (`cyrius init pk --bin`), x86_64:

| key | `cyrius build`, `build/pk` | `cyrius package`, over the same file |
|---|---|---|
| `dce`, true by default since 6.8.6 | 12,792 bytes | **100,248 bytes**, with its dead code |
| `fae = true`, `--agnos` | a FAE file, 17,132 bytes | **an ELF**, 116,768 bytes |

So since 6.8.6 the two verbs write different programs from a manifest with no key in it at all. `package` hands the compiler what the shell has:
`CYRIUS_DCE=1 cyrius package` writes the 12,792 bytes, and `CYRIUS_FAE=1 cyrius package --agnos` a FAE file with no name and no version in it.

The target has the same gap: `cyrius package --target=cx` and `--target=js` write a program for this host at `[build] output`, rc 0, with no word
(6.8.1 and 6.8.2; every other verb uses the target that is named, or refuses it, since 6.8.2). `--aarch64` and `--riscv64` are read.

## The decision it needs

The key table of `docs/guides/cyrius-guide.md` (its `[build]` rows) gives these keys to `cyrius build` alone. Applying them changes
what `package` compiles, and `strict` makes it refuse a project it packages today, so it is the user's.

1. `cyrius package` resolves and applies `[build]` as `cyrius build` does (`_cfg_resolve_build` / `_cfg_apply_build` before the
   compile), and the table's rows say so.
2. It stays as it is, and `package` says by name which declared keys it did not apply.

## Acceptance

Each row of the table gives the same program (or the same refusal) from both verbs, or, for 2, the named line. A named target is the one
packaged, or is refused by name. A gate row for each
key, and a mutant that drops the application.
