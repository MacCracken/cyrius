# agnos 1.58.0: `fd_wait_ready` can wait on a pipe and on the keys, and `AO_APPEND` appends — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane agnos, commits `cf54bbf79` (pipe waits and `EP_KEYS`) and `02f3dc3a8` (`file_append_locked` opens with O_APPEND). All three asks. Rows: tests/gates/platform/agnos_peer_fake_kernel.sh, tests/tcyr/crossos/fd_wait_ready.tcyr and file_append_many_writers.tcyr). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — filed by agnos (2026-12-21). The kernel side is in agnos's 1.58.0 cut and gated there. No number is new.
**Placement:** 6.8.1 — agnos lane, wave 1, unit A2 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Where:** `lib/syscalls_x86_64_agnos.cyr` (`fd_wait_ready`, the epoll target constants), `lib/io.cyr` (`file_append_locked`).
**Affects:** cyrius **6.7.24** (agnos's pin).
**Severity:** **low.** Everything works today by polling and by seeking.

## The ask

1. **`fd_wait_ready` on a pipe end.** It answers -9 today. `epoll_ctl`#20 op 3 takes either end from 1.58.0: EPOLLIN when it holds bytes or has no writer
   left (EPOLLHUP with it), EPOLLOUT when a 512-byte write lands whole or it has no reader left (EPOLLERR with it).
2. **A name for the raw key ring:** `EP_KEYS = 0x20000`, an op-3 target like `EP_TCP`. EPOLLIN means `kbscan`#42 would return something. The console **fd** is
   still refused (-1), so `fd_wait_ready(0)` on the console keeps its -9: its line is assembled by the reader. A program that wants lines beside other
   events watches `EP_KEYS` and answers each event with the non-blocking `read`#5.
3. **`file_append_locked` can drop its seek** on a 1.58.0 kernel: a write to an fd opened with `AO_APPEND` (0x400) goes to the end of the file, for two
   writers too. An older kernel ignores the bit, so the seek has to stay until the pin moves or the kernel is asked.

**Probe for all three:** `syscall(120, 0, 0, 0, 0) >= 0` (`thread_self`#120, new in 1.58.0; -1 before it).

The contract is agnos `docs/development/agnos-userland-abi.md` rows 7, 20, 21 and 42.
