# `CYRIUS_TARGET_EFI=1` accepts a ProcessPrng / ws2_32 / shell32 / dxgi syscall reroute at rc 0 — the image calls through an IAT slot that does not exist — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane rpe, wave 2; commits `57dbcb52d`: the filed repro gives the decided result and its regression rows pin it — the user's D14 (2026-12-13). CHANGELOG [6.7.20] § PE — `#pe_import` honours its DLL (D13), EFI refuses non-kernel32 reroutes (D14), the stubs answer -38 (D17))

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — met by the 6.7.20 backref lane (unit K1, PE-IMPTAB) and confirmed by its review, 2026-12-12.
Not caused by the lane: `_pe_register_import` (src/backend/pe/emit.cyr) refuses only a kernel32 import in EFI mode,
and its comment says a non-kernel32 import in EFI mode is "a different error class, not raised here".
**Placement:** 6.7.20 — repair release 2 (rpe lane, wave 2, unit R2; filed at the wave-1 integration, 2026-12-13) — never 7.x.
**Decision (user, 2026-12-13, at the wave-1 integration):** D14 — Refuse by name, as kernel32 reroutes already are.
**Discovered:** 2026-12-12, by the 6.7.20 backref lane; re-run at the lane's HEAD by its fix step.
**Severity:** Medium (P2). A silent miscompile: rc 0 and empty stderr, but the EFI application has no import directory
and its code calls through an IAT slot that is not there. UEFI firmware has none of these DLLs.
**Needed the user's decision** (answered above): refusing every DLL in EFI mode turns these rc-0 builds into errors (a change in what
compiles).

## Repro

```sh
printf 'var b[16];\nvar r = syscall(0xF01A, &b, 16);\nsyscall(60, 0);\n' > efi.cyr
CYRIUS_TARGET_EFI=1 build/cycc < efi.cyr > efi.efi; echo rc=$?     # rc=0, empty stderr
llvm-objdump -p efi.efi | grep -i 'subsystem\|Import Directory'
grep -a -o 'bcryptprimitives.dll\|ProcessPrng' efi.efi
```

```
Subsystem               0000000a	(EFI application)
Entry 1 0000000000000000 00000000 Import Directory [parts of .idata]
ProcessPrng
bcryptprimitives.dll
```

The subsystem is an EFI application and the Import Directory is 0 / 0. The strings `bcryptprimitives.dll` and
`ProcessPrng` are still in the image, and the reroute's call goes through an IAT slot that does not exist. Its
imp_idx is also `1 + _pe_pending_imp_count`, which assumes the ExitProcess entry at slot 0, but EFI mode never places
one.

The same rc 0 for each of the other non-kernel32 DLLs (each a one-line source plus `syscall(60, 0);`, under
`CYRIUS_TARGET_EFI=1`):

| source | rc | DLL string in the image |
|---|---|---|
| `var r = syscall(0xF012, 0, 0);` (CreateDXGIFactory1) | 0 | dxgi.dll |
| `var r = syscall(0xF010, 0, 0);` (CommandLineToArgvW) | 0 | shell32.dll |
| `var r = syscall(0xF01E, 0x202, 0);` (WSAStartup) | 0 | ws2_32.dll |
| `var r = syscall(0xF022, 2, 1, 0, 0, 0, 1);` (WSASocketW) | 0 | ws2_32.dll |

For comparison, a kernel32 reroute is refused by name today: `var r = syscall(1, 1, "hi", 2);` under
`CYRIUS_TARGET_EFI=1` gives `error: kernel32 import 'GetStdHandle' not available in EFI mode (CYRIUS_TARGET_EFI=1)`
and rc 1.

## Where

`_pe_register_import(S, idx_addr, name, dll_id)` in src/backend/pe/emit.cyr, the one point every auto-import goes
through. Its EFI guard is inside `if (dll_id == 0)`.

## Acceptance

If the user picks the refusal, every reroute in EFI mode is a compile error naming the import and its DLL, whatever the
DLL. Each repro above exits non-zero with that message, and a gate row covers one import per DLL id (0-4).
