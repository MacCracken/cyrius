# `#pe_import("user32.dll", "MessageBoxA")` imports MessageBoxA from kernel32.dll at rc 0 — the program cannot load on Windows — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane rpe, wave 2; commits `076114167`, `d1d9d90c0`, `cccc86df5`, `763292bbb`, `573514539`: the filed repro gives the decided result and its regression rows pin it — the user's D13 (2026-12-13). CHANGELOG [6.7.20] § PE — `#pe_import` honours its DLL (D13), EFI refuses non-kernel32 reroutes (D14), the stubs answer -38 (D17))

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — met by the 6.7.20 backref lane (unit K1, PE-IMPTAB) and confirmed by its review, 2026-12-12.
Not caused by the lane: the `#pe_import` handler has ignored its DLL argument since 5.4.6.
**Placement:** 6.7.20 — repair release 2 (rpe lane, wave 2, unit R1; filed at the wave-1 integration, 2026-12-13) — never 7.x.
**Decision (user, 2026-12-13, at the wave-1 integration):** D13 — Honour the DLL: each DLL named gets its own import descriptor.
**Discovered:** 2026-12-12, by the 6.7.20 backref lane; re-run at the lane's HEAD by its fix step.
**Severity:** Medium (P2). A silent miscompile: the compiler accepts the line at rc 0 with no diagnostic, and the PE it
writes names the import under the wrong DLL. Windows refuses to load the program (the loader cannot find
`MessageBoxA` in kernel32.dll).
**Needed the user's decision** (answered above): either fix changes what compiles or what a program does — honour the DLL (a DLL-name
table that `#pe_import` writes into, so `MessageBoxA` gets a user32.dll descriptor) or refuse a non-kernel32 DLL by
name at compile time.

## Repro

```sh
printf '#pe_import("user32.dll", "MessageBoxA")\nfn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n' > pi.cyr
CYRIUS_TARGET_WIN=1 build/cycc < pi.cyr > pi.exe; echo rc=$?     # rc=0, empty stderr
llvm-objdump -p pi.exe
```

```
The Import Tables:
  lookup 00002040 time 00000000 fwd 00000000 name 00002074 addr 00002000

    DLL Name: kernel32.dll
    Hint/Ord  Name
           0  ExitProcess
           0  MessageBoxA
```

There is one import descriptor, kernel32.dll, and MessageBoxA is listed under it. user32.dll does not appear.

## Where

`src/frontend/parse/stmt.cyr` (the `typ == 110` arm, about line 861): `# dll name (ignored for v5.4.6)`. The DLL string
token is skipped and only the symbol goes to `_pe_pending_imp_add`, which queues it with dll id 0 (kernel32). The
reroute path already supports five DLLs (`_pe_dll_name` in src/backend/pe/emit.cyr: kernel32, shell32, dxgi,
bcryptprimitives, ws2_32), and `_pe_layout` groups queued imports by dll id into one descriptor per DLL.

## Acceptance

The user picks one of the two answers:
- **Honour:** `#pe_import("<dll>", "<name>")` imports `<name>` from `<dll>`. Any DLL name (not only the five), so this
  needs a name table, not only `_pe_dll_name`'s ids. The repro's `llvm-objdump -p` shows a `user32.dll` descriptor
  with MessageBoxA, and a cass row calls an import from a DLL other than kernel32 through `#pe_import`.
- **Refuse:** a non-kernel32 DLL is a compile error naming the DLL and the symbol. The repro exits non-zero, and a gate
  row keeps `#pe_import("kernel32.dll", …)` building.

Both: the guide's `#pe_import` text says which answer applies.
