# Windows: `getenv` reads a variable that is set and empty as unset — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (lane wenv, commit `8be4dcfe2`; moved onto the W call unchanged by `5d98e0263`; documented by review fix `af5c5cc2a`. No decision of its own: getenv's contract (0 = not set) and this filing's Linux column, the spec). The filed repro now prints Linux's column under wine: `GE_EMPTY` `1 0`, `GE_4095` `1 4095`, `GE_4096` `1 4096`, `GE_UNSET` `0 -1` (re-run at the integration head `639deaace`). Its 0xF015 size query still answers 1 / 4096 / 4097 / 0, since the reroute stays for programs that call it. lib/io.cyr's `_getenv_win`, getenv's Windows arm, asks the size first: 0 only for a name that is not set, 1 for a set and empty one. It then reads into a buffer of that size, so the fixed 4,096-byte buffer and the cap ai-hwaccel reported go with it. A value that grew between the two calls is asked for again, and one emptied or removed between them is sized once more (four rounds at most). That closes the race the filing's sketch left open. Since 6.7.19's a13 (`5d98e0263`) the same sizing runs on GetEnvironmentVariableW (0xF050), and the value comes back as UTF-8. getenv's header and the guide say a set and empty variable answers `""` on every target, and that a value is read whole. Real Windows was run (cass). Rows: tests/tcyr/crossos/env_value_round_trip.tcyr, a self-spawning test: an empty value, 4,095-, 4,096- and 20,000-byte values and an unset name through exec_env, exec_env_str, async_spawn_process and async_run_process, plus U, an unset name in-process. Under wine the old arm failed the empty, 4,096- and 20,000-byte values (child exit 31), and the new one passes them. The final file is 49 / 49 on x86_64, pi, ecb and ach, and 68 / 68 under wine and on cass. CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09 (x86_64 Linux; PE under wine 11.23; aarch64 under
qemu-user). Real Windows (cass) was not run.
**Placement:** Unplaced — filed by bhava for triage.
**Discovered:** 2026-12-08, by bhava's Rust → Cyrius port, probe P8 (bhava `scripts/probes/p8_targets.cyr`, rows
P8-02.05–.10, pinned on wine 11.23 in `scripts/probes/p8_targets.expected-win`; `docs/development/port-parity.md`
§14.3).
**Severity:** Low. A program that treats an empty value differently from an unset name, as Linux lets it, takes the
unset branch on Windows. Nothing faults, and no value is cut.
**Affects:** `getenv` (`lib/io.cyr`) in PE executables (`cyrius build --win`), cyrius 6.7.18. Linux answers as POSIX
does on x86_64 and aarch64. macOS was not run.

## Summary

On Windows, `getenv(name)` answers 0, the "not set" answer, for a variable that is set to the empty string. Linux
answers a pointer to an empty string, so a caller can tell an empty value from an unset name on Linux and cannot on
Windows. The PE branch calls GetEnvironmentVariableA (reroute 0xF015) into a 4,096-byte buffer and answers 0 when the
call returns 0. For a set and empty variable the call returns 0 too, because it counts the characters it wrote without
the NUL.

The same branch also answers 0 for any value of 4,096 bytes or more. ai-hwaccel reports that cap in its own pending
draft, `docs/development/issues/2026-10-29-cyrius-pe-getenv-4096-cap.md` in the ai-hwaccel repository (found in its
2.5.5 audit; not filed here). One change fixes both: ask GetEnvironmentVariableA for the size first. That query also
tells an empty value from an unset name, as measured below.

## Reproduction

`repros/2026-12-09-pe-getenv-reads-an-empty-value-as-unset.sh` builds one probe for x86_64 Linux and for PE in
`build/<its name>/` under the current directory. It runs both with `GE_EMPTY` set and empty, `GE_4095` and `GE_4096`
set to 4,095 and 4,096 `x`s, and `GE_UNSET` unset. Each line prints getenv's [found, length]. The PE build also prints
`syscall(0xF015, name, buf, 0)`, the size GetEnvironmentVariableA asks for. Output on cyrius 6.7.18 and wine 11.23,
2026-12-09:

| Variable | Linux getenv | PE getenv | PE size query |
|---|---|---|---|
| `GE_EMPTY`, set and empty | `1 0` | `0 -1` | 1 |
| `GE_4095`, 4,095 bytes | `1 4095` | `1 4095` | 4096 |
| `GE_4096`, 4,096 bytes | `1 4096` | `0 -1` | 4097 |
| `GE_UNSET`, not set | `0 -1` | `0 -1` | 0 |

The aarch64 build under qemu-user prints the Linux column. The size query answers the same with a null buffer
(`syscall(0xF015, name, 0, 0)`). It is 1 for the empty value (its NUL) and 0 only for the unset name. bhava's P8 pins
the same answers on wine 11.23 in every gate, together with two values of 20,000 bytes that PE's getenv reads as unset
and Linux reads whole (P8-02.09–.10); the size query answers 20001 for each (P8-02.08).

## Root cause

`lib/io.cyr:1800–1808`, the comment above `getenv`'s `CYRIUS_TARGET_WIN` branch and the branch's first lines:

```cyrius
# GetEnvironmentVariableA(name, buf, size) returns the character count written, excluding
# the NUL, or 0 when the variable does not exist — so 0 is an honest miss, not an error.
#ifdef CYRIUS_TARGET_WIN
alloc_init();
var wbuf = alloc(4096);
if (wbuf == 0) { return 0; }
var wn = syscall(0xF015, name, wbuf, 4096);
if (wn <= 0) { return 0; }
if (wn >= 4096) { return 0; }        # truncated: refuse rather than hand back a cut value
```

The comment's "0 when the variable does not exist" misses the other case: the count written is 0 for an empty value
too. So `wn <= 0` folds the empty value into the miss.

## Proposed fix

Ask the size first. It is 0 only for a name that is not set, and it is exact, so it replaces the fixed buffer (and
ai-hwaccel's cap with it) and the 4 KiB each call keeps today:

```cyrius
#ifdef CYRIUS_TARGET_WIN
alloc_init();
var need = syscall(0xF015, name, 0, 0);        # the size it asks for, NUL included; 0: not set
while (need > 0) {
    var wbuf = alloc(need);
    if (wbuf == 0) { return 0; }
    var wn = syscall(0xF015, name, wbuf, need);
    if (wn < need) {                            # 0 for an empty value
        store8(wbuf + wn, 0);
        return wbuf;
    }
    need = wn;                                  # it grew between the calls: the new size
}
return 0;
#endif
```

This sketch was compiled with cyrius 6.7.18 and run under wine 11.23 as a function of its own. It answered `1 0`,
`1 4095`, `1 4096`, `1 20000` and `0 -1` for an empty value, values of 4,095, 4,096 and 20,000 bytes, and an unset name,
which is Linux's column. A variable removed between its two calls reads as empty. A second size query when `wn` is 0
and `need` is more than 1 would close that.

## Consumer-side workaround

A caller that must tell an empty value from an unset name on Windows asks the size itself: `syscall(0xF015, name, 0, 0)`
is 1 for a set and empty variable and 0 for an unset one. ai-hwaccel's stand-in for the cap (`_cmd_getenv_win`,
`src/detect/command.cyr`) reads a long value through a buffer of the size the call asks for; it answers 0 for an empty
value, as getenv does. bhava has no stand-in: its port records that the grammar of its log filter, `BHAVA_LOG`, must
allow for PE's reading (bhava `docs/development/port-parity.md` §14.3; its logging lands at its M1a).
