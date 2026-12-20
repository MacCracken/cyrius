# `lib/syscalls_x86_64_agnos.cyr` has no `sys_boot_kernel`#116 peer — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane tz, wave 1; TZ-2, commit `607ea0a98`: `SYS_BOOT_KERNEL` = 116, `enum BootKernelOp`, `enum BootKernelState`, `enum BootKernelErr` and `sys_boot_kernel(op, fd)` are in `lib/syscalls_x86_64_agnos.cyr` as asked, with a3 and a4 passed as zeros and no operation that confirms a kernel. The filed repro, with the one-line `exit` it needs, did not compile; it exits 0 on the fake 1.57.20 kernel and 1, its own "before 1.57.20", on the fake 1.57.18 one. No user decision was needed; the names are the filing's (a6, an agent default). The filing's `agnos_abi_doc_parity` row has no gate to go in: cyrius removed that gate on 2026-10-19, and the comparison with the kernel is agnos's own CI's. cyrius has no agnos host, so the rows run against the scripted fake kernel; a kernel written to the boot partition and read back, the trial boot, the fallback, a real refusal and an older kernel's real -1 were not run. Rows: tests/gates/platform/agnos_peer_fake_kernel.sh axis 25 (12 rows, with the mutant `bootk_zeros`) and two in tests/gates/platform/syscall_wrapper_pass.sh axis 5. CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — filed by agnos (2026-12-11). agnos has assigned and built the number in its 1.57.20 cut, where
it is reviewed and gated (`scripts/smoke/esp-trial-smoke.sh`). Do not mint it here before agnos's `1.57.20` tag.
**Placement:** 6.7.23 — the agnos syscall peers (tz lane, wave 1, unit Z2; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Where:** `lib/syscalls_x86_64_agnos.cyr`. The `SysNrAgnos` constant in number order after `#112`–`#115` (filed
2026-11-08, still open), or beside `SYS_REBOOT = 13` (:74) — cyrius's call. The three enums beside `FdKind` (:197).
`sys_boot_kernel()` beside `sys_reboot()` (:1302).
**Filed:** 2026-12-11, by agnos. agnos minted and built the number; cyrius owns the peer.
**Affects:** cyrius **6.7.18** (agnos's pin). `#116` exists from agnos **1.57.20**.
**Severity:** **Low as a defect.** `ark` is the consumer: it has to call `#116` to install a kernel package on agnos, and
until a wrapper exists it can only do that with a raw `syscall(116, …)`. `ark` 1.5.4 does not call it yet.

## The ask

```
SYS_BOOT_KERNEL = 116;   # boot_kernel(op, fd) → op 0: a state word (≥ 0) · op 1: 0 / -1..-8 (agnos 1.57.20)

enum BootKernelOp { BKO_STATE = 0;  BKO_INSTALL = 1; }
enum BootKernelState {          # bits of the BKO_STATE word
    BKS_TRIAL = 1;  BKS_FALLBACK = 2;  BKS_CONFIRMED = 4;  BKS_INSTALLED = 8;  BKS_CAPABLE = 16;
}
enum BootKernelErr {            # BKO_INSTALL answers the NEGATIVE of one of these
    BKE_ARG = 1;  BKE_IMAGE = 2;  BKE_ESP = 3;  BKE_TRIAL = 4;  BKE_SPACE = 5;  BKE_IO = 6;  BKE_BUSY = 7;  BKE_LOADER = 8;
}
fn sys_boot_kernel(op, fd): i64 { return syscall(SYS_BOOT_KERNEL, op, fd, 0, 0); }
```

The `BKE_*` names are the kernel's own (`agnos/kernel/core/esp.cyr`). The other names are suggestions.

## The contract (agnos `docs/development/agnos-userland-abi.md` § 3.2 row 116 — authoritative)

**Op 1 installs the kernel in the open regular file `fd`** (ext2 or ZFS) on the boot partition the running kernel was
started from. The file is read from its start whatever the fd's position, and the position is kept. The next boot tries
that kernel once; it becomes the default only if it comes up, otherwise the boot after it is the previous kernel again.
The call returns after the kernel has been written, read back and compared. A second install replaces the first.

| Answer | Name | Meaning |
|---|---|---|
| 0 | — | installed; it is tried at the next boot |
| -1 | `BKE_ARG` | no such operation, or `fd` is no open regular file. **Every op on a kernel before 1.57.20** |
| -2 | `BKE_IMAGE` | the file is not a kernel gnoboot would load |
| -3 | `BKE_ESP` | no boot partition holds the running kernel (it was started from another disk) |
| -4 | `BKE_TRIAL` | this boot is itself an unconfirmed trial |
| -5 | `BKE_SPACE` | the boot partition has no room |
| -6 | `BKE_IO` | a read, a write or the comparison failed |
| -7 | `BKE_BUSY` | another install is running, or there is no memory |
| -8 | `BKE_LOADER` | the gnoboot that started this boot does no trials (0.9.0 or older): update gnoboot first |

**Op 0 is a word of bits and never negative**; `fd` is ignored.

| Bit | Name | Set when |
|---|---|---|
| 1 | `BKS_TRIAL` | this kernel is on trial and not confirmed yet |
| 2 | `BKS_FALLBACK` | the previous kernel is running, because the default one was missing or damaged |
| 4 | `BKS_CONFIRMED` | this kernel was on trial and was confirmed in this boot |
| 8 | `BKS_INSTALLED` | a new kernel was installed in this boot |
| 16 | `BKS_CAPABLE` | this gnoboot tries new kernels; when it is clear, op 1 is -8 |

**Callers test bits**, never the whole word: an ordinary boot under gnoboot 0.10.0 answers 16.

**Probe:** `sys_boot_kernel(BKO_STATE, 0) < 0` means a kernel before 1.57.20 (an unknown number answers -1).

**There is no operation to confirm a kernel, on purpose.** The kernel confirms itself when the system has come up. Please
do not add a wrapper or an op name that suggests otherwise.

**a3 / a4 are unused today.** Pass them as explicit zeros: a shorter `syscall` leaves stale registers (the agnos `#100`
rule).

## Reproduction

On agnos 1.57.20 under gnoboot 0.10.0, ordinary boot:

```
var st = sys_boot_kernel(BKO_STATE, 0);
if (st < 0) { exit(1); }                                        # -1 only before 1.57.20
if ((st & BKS_CAPABLE) == 0) { exit(2); }                       # gnoboot 0.9.0 or older
if (sys_boot_kernel(BKO_INSTALL, 0 - 1) != 0 - BKE_ARG) { exit(3); }   # no such fd
if (sys_boot_kernel(2, 0) != 0 - BKE_ARG) { exit(4); }          # no such operation
exit(0);
```

None of these calls writes anything. agnos's ring-3 exerciser is `tests/bootk/bootk.cyr` (raw `#116`);
`scripts/smoke/esp-trial-smoke.sh` boots it through installs, trials, refusals and power cuts in QEMU.

Rows for `agnos_peer_fake_kernel.sh`: `SYS_BOOT_KERNEL == 116`, and `sys_boot_kernel` passes `(op, fd, 0, 0)`.

## Consumer-side workaround

`syscall(116, op, fd, 0, 0)` under `#ifdef CYRIUS_TARGET_AGNOS`. There is no Linux equivalent to map it to.

## Compatibility

Nothing existing changes: one constant, three enums, one function. `agnos_abi_doc_parity` gains row 116.

The agnos syscall ABI gate (`agnos/scripts/check/syscall-abi-check.sh`) is red by design, kernel 116 against cyrius 111,
until this peer and the three filed on 2026-11-08 land and agnos re-pins.

## Related

- `archived/2026-11-08-agnos-sys-chdir-getcwd-112-113-peer.md`, `archived/2026-11-08-agnos-sys-power-source-114-peer.md`,
  `archived/2026-11-08-agnos-sys-fsync-115-peer.md` — the other open numbers; one pass can carry all five.
- agnos `docs/architecture/boot-partition-and-trial-kernels.md` (the design) and
  `docs/development/issues/archived/2026-12-10-the-boot-partition-is-read-only-so-ark-cannot-install-a-kernel.md`.
- gnoboot `docs/standards/handoff-protocol.md` § 9 — the loader's half.
