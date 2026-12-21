# distlib: a profile that calls only its base bundle's `[embed]` accessor is refused ("add it there"), while one that also uses a base type passes

**Status:** 🟡 **OPEN** — reproduced 2026-12-20 on the dist lane's review fixes (`l680-dist`, after `665dbd2b4`), x86_64 Linux (the only host distlib's verify runs on).
**Placement:** 6.8.0 — found by the 6.8.0 dist review; every find stays in this release, resolved by lane dist, unit K2 (agent default a10) — never 7.x.
**Discovered:** 2026-12-20, by the review of the dist lane's a9 bite (kana's filing, `issues/2026-12-20-distlib-checks-a-profile-without-its-base-bundle-from-kana.md`).
**Severity:** Low (a loud refusal whose advice, followed, carries the embed twice; no crash, no silent wrong value).
**Needs the user's decision:** changing it changes the verdict for a profile that COMPILES ALONE, which a9 (the agent default
for kana's filing) keeps exactly as 6.7.24's. The same holds for a profile that uses only base fns: it compiles alone (undefined fns
are downgraded), so it keeps the alone verify's unowned warning for those fns and a sidecar that may repeat the base's leaves.

## Reproduction

```sh
mkdir -p em/src em/data && cd em
printf 'abc\n' > data/d.bin
printf '[package]\nname = "em"\nversion = "0.1.0"\n\n[embed]\nD = "data/d.bin"\n\n[lib]\nmodules = ["src/core.cyr"]\nembed = ["D"]\n\n[lib.extra]\nmodules = ["src/extra.cyr"]\n' > cyrius.cyml
printf 'struct Pair { a; b; }\nfn pair_set(p: *Pair, a, b): i64 { p.a = a; p.b = b; return 0; }\n' > src/core.cyr
printf 'fn extra_len(): i64 { return D_len(); }\n' > src/extra.cyr
cyrius distlib --all; echo rc=$?
```

```
dist/em.cyr: 2 lines (v0.1.0)
error: distlib: dist/em-extra.cyr calls D_len(), the accessor of [embed] D, but cyrius.cyml [lib.extra] embed does not list D — a bundle carries only the embeds it names; add it there
  2 bundle(s) regenerated (base + profiles)
rc=1
```

A consumer listing `dist/em.cyr` then `dist/em-extra.cyr` has `D` / `D_len` from the base bundle. Following the advice
(`[lib.extra] embed = ["D"]`) builds, but the consumer then warns `duplicate fn 'D'` / `duplicate fn 'D_len'` and carries the embed
bytes twice. The same call passes once the profile also uses a base type (`fn extra_len(p: *Pair): i64 { return p.a + D_len(); }` —
gate row R7 of `tests/gates/toolchain/distlib_profile_on_base.sh`), because only a profile that fails alone is checked behind the base.

## Cause

`cmd_distlib` (cbt/commands/distlib/distlib.cyr) checks a profile behind `dist/<pkg>.cyr` only when its verify or self-check fails
alone (`_distlib_profile_on_base`, a9). `extra_len` compiles alone (`D_len` is an undefined fn, downgraded), so the alone verify's
names stand and `_distlib_embed_unlisted` refuses the accessor the profile does not carry, without asking whether the base carries it.

## Acceptance (once the user decides)

Either the refusal stands and its advice names the base (`[lib] embed` carries D: list dist/em.cyr before dist/em-extra.cyr, do not
list D under [lib.extra]), or a profile calling an accessor its base bundle carries passes as R7's does — and the same decision for a
profile that uses only base fns (its unowned warning and its sidecar's base leaves).
