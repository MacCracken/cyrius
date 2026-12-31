#!/bin/sh
# agnos_peer_fake_kernel.sh — v6.6.7. RUNS agnos-target code against a scripted fake kernel
# and asserts on the exact registers each peer wrapper hands the kernel.
#
# ⛔ WHY RUN IT. Every defect this gate pins is in an ARGUMENT, and every one compiles clean:
#   - a4 (r10) left undefined on a short syscall — read#5/write#1 block or not by call history;
#   - a spawn length above 0xFFFF bleeding into #43's flag bits (a silent SPAWN_F_ARGV/CLEANFD);
#   - an exec_redirect src of 0x100+ becoming #62's ADD/CLEAR op;
#   - CH_ENDOW(-1), which since agnos 1.57.6 means DISARM and returns 0 — "the child gets fd 0".
# A source grep sees the call, not the value; a disassembly sees the value only when it is a
# literal. tests/fixtures/agnos_sctrace.cyr runs the agnos ELF under PTRACE_SYSEMU (nothing it
# asks for executes), logs `sc <nr> <a1> <a2> <a3> <a4>` per syscall and answers from a table,
# so the assertions read what the kernel would have been given. The probe reports its own
# results through an unused number (`syscall(999, tag, value)`), which the tracer logs too.
# CHANGELOG [6.6.7]
# 6.6.17: axis 5 the BSD socket verbs (sys_socket / bind / listen / connect / accept4) this peer
# lacked, axis 6 their arity against the Linux-common wrappers, axis 7 the agnos build of the CLI
# (cbt/cyrius.cyr), which stopped at ~110 arity errors. Measured on the 4a37046b peer: axis 5's
# probes do not build (5 undefined fns), axis 6 reads 0 for all five, axis 7 does not compile.
# 6.7.11: axis 9 a negative fd is not socket slot 7 (on the 6.7.10 peer sys_write(-1) loops on
# #48 until the tracer's call limit and every later row reads empty: 7 FAIL); axis 10
# console_mode#110 + SIGWINCH (mutants measured RED: the wrapper's set / clear swapped -> 3 FAIL;
# its answer dropped -> 1 FAIL; 6.7.22's CM_NOSERIAL rows: the swap -> 7 FAIL, the bit as 8 -> 4
# FAIL); axis 11 fd_kind#111 (the filing's raw one-liner, which asks the
# kernel about a tagged socket fd -> 5 FAIL; _agnos_is_sock_fd back to a bit test -> sys_fd_kind(-1)
# and AGNOS_SOCK_TAG + 8 never reach #111: 2 FAIL in this axis); axis 12 sock_send_dl#109's raw
# wrapper (its a4 dropped -> both ceilings read 0, the zero a short call's r10 gets — i.e. "no
# ceiling": 2 FAIL).
# 6.7.12: axis 13 lib/net.cyr's agnos arms and the adapter's slot helpers refuse an fd that is not
# a tagged socket fd before any table write or kernel call
# (issues/archived/2026-10-13-agnos-net-arms-take-any-fd-for-a-socket-slot.md). Mutants measured: on the
# 6.7.11 lib/ -> 8 FAIL (every arm Ok but sock_accept's Err(1) after its #57s; six #56, three #57,
# six #47; slots 7 and 1 re-stashed to ports 9000 / 9002); _agnos_listen_start's guard alone
# removed -> 2 FAIL (the direct calls issue three #56 and answer 0); net_connect_nb's guard alone
# removed -> 2 FAIL (three #47, the answer 0). The host-observable guards are agnos_negative_fd_not_socket.sh's
# built-in M4-M10.
# 6.7.16: axis 14 the agnos build of the cx compiler (CYRIUS_TARGET_AGNOS=1 src/main_cx.cyr), run
# WHOLE under the tracer's cli mode — its mmap#27 done for real, stdin fed from the tracer's, its
# fd-1 output copied to fd 3. C1: it compiles a program (exit 0, no Linux mmap#9 / munmap#11 —
# agnos's mkdir / mount), and the .cyx equals the Linux cycc_cx's and runs to 7 under cxvm. C2: a
# refused preprocessor buffer is named (exit 1). Mutants measured: the open's preprocessor (its
# raw Linux mmap#9, unchecked) -> `sc 9 0 25165824 3 34`, then signal 11 — every agnos compile
# died (C1 and C2 FAIL); the agnos arm alone removed -> C1 exit 1 after one #9 (refused by name).
# C0: the agnos build carries agnos's syscall numbers in the driver's own enum. Mutant measured: the
# Linux enum alone (the open's) -> 4 "duplicate symbol 'SYS_*' redefined with conflicting value"
# warnings (SYS_EXIT, SYS_READ, SYS_CLOSE, SYS_OPEN), each with a note that the wrong call would be
# made — on a build whose calls the stdlib's redefinition made right (C0 FAIL).
# C5: READFILE's opens (the path, the overlay, the store slot, `#@incdir`) are one helper with an
# agnos arm. Mutant measured: the open's READFILE (Linux openat's shape on agnos) -> `sc 7 -100
# <ptr> 0 0`, the include refused ("cannot open"), exit 1 (C5 FAIL).
# C6: _read_env's macOS init-stack arm serves agnos too (envp after argv's NULL, through r15).
# Mutant measured: the macOS-only guard restored (the open's env.cyr: no agnos arm, every name
# answers 0) -> CYRIUS_POISON=1 compiles the unset program, 22 22 (C6 FAIL).
# C8: the pin-drift check (6.7.12's D5, every host) runs on agnos: a drifted pin warns, CYRIUS_STRICT_PIN
# fails it, CYRIUS_NO_WARN_PIN_DRIFT silences it. Mutant measured: no agnos arm in _init_cyrius_lib ->
# no warning, exit 0 under every knob (C8 FAIL); the Linux-shaped open kept -> `sc 7 -100 …`, no
# warning (C8 FAIL); the x86 read#0 kept -> agnos exit#0 with the fd as its code: every run in a
# directory holding a cyrius.cyml exits 4 (C1 C2 C4 C6 C8 FAIL). 6.7.16 review.
# C9: _read_env's envp walk stops after 256 entries on agnos (lib/args_agnos.cyr's bound). Mutant
# measured: the bound removed -> the knob after 300 entries is read (11; C9 FAIL). 6.7.16 review.
# C7 (6.7.20): src/main.cyr built for agnos IS the native agnos cycc
# (issues/archived/2026-12-10-agnos-native-cycc-asks-brk-for-its-arena.md): its arena is mmap#27 and it reads
# its command line off the init stack, so each flag gives the Linux cycc's answer and bytes. Mutants
# measured: main.cyr + util.cyr at 6.7.19 (the arena asked brk#12; _cmdline_read answered 0) ->
# C7a-C7i FAIL (9); the arena asking 12 again -> C7b-C7g FAIL (6); _cmdline_read's agnos arm answering
# 0 -> C7a (it compiled stdin and wrote an ELF), C7c-C7g, C7i, C7j FAIL (8); the copy's bound
# removed, or at 2097152 -> C7g FAIL (a 2097152-byte line read). main.cyr's Linux enum alone (6.7.16)
# -> 4 duplicate-symbol warnings (C7). C7j: driver_input.cyr's agnos arm removed (the openat shape
# again) -> FAIL, each `<flag> <file>` exit 1 "cannot open"; stdin and the missing file still pass.
# C7k / C10 (6.7.20): the agnos drivers' alloc_init check removed -> signal 11 (C7k, C10 FAIL).
# C7l (6.7.20): the agnos self-host fixpoint. Mutant measured: the arena asking 12 again -> exit 1 (C7l
# FAIL, beside C7b-C7g).
# C7m (6.7.20): runtime.cyr _emit_sym_dump's agnos arm removed (the openat shape again) -> FAIL, the
# CYRIUS_SYMS open logged as `sc 7 -100 <ptr> 577 420` and no dump written.
# C3 / C4: the agnos cycc_cx reads its flags off the init stack — `--version` prints the version
# and exits 0 with no open#7; `--syntax-only` lets an unresolved name compile. Mutant measured: the
# /proc/self/cmdline arm restored (main_cx.cyr's agnos `_cx_cmdline_flags()`, _cmdline_read with
# no agnos return) -> its first syscall is `sc 7 -100 …` (Linux openat's shape sent to agnos
# open), no version is written and stdin is compiled; `--syntax-only` is ignored (C3, C4 FAIL).
# C11 (6.7.21's a44): the agnos cycc_cx refuses the output knobs from its OWN environment and argv (the
# CYRIUS_TARGET_AGNOS=1 that built it is the host cycc's): exit 1, the one line, before its arena. Mutant
# measured: main_cx.cyr's `_cx_output_knob_refused` call deleted (the 6.7.20 shape) -> each run exit 0,
# seven mmap#27, a 104 B .cyx (C11 FAIL). fork_flag_parity.sh's cxfmt rows hold the Linux and PE builds.
# 6.7.22: axis 17 power_source#114 and the once-per-process kernel probe on its sign
# (issues/archived/2026-11-08-agnos-sys-power-source-114-peer.md). Mutants measured: the peer's
# answer not cached -> 2 FAIL (four #114 for two asks); the probe's `>= 0` as `< 0` -> 2 FAIL, as
# `> 0x1101` -> 1 FAIL; sys_power_source masked to its state byte -> 2 FAIL.
# 6.7.22: axis 18 chan_op#97's CH_WINSZ_SET / CH_WINSZ_GET wrappers
# (issues/archived/2026-11-04-agnos-chan-winsz-ops-peer.md). Mutants measured: the two
# range checks removed -> 1 FAIL (eight #97, each a size run into its neighbour); cols and rows
# swapped in the word -> 2 FAIL; sys_chan_winsz as the 3-argument raw call -> 1 FAIL (selector 3);
# sys_chan_winsz_px asking for the grid -> 1 FAIL.
# 6.7.22: axis 19 chdir#112 / getcwd#113
# (issues/archived/2026-11-08-agnos-sys-chdir-getcwd-112-113-peer.md). Mutants measured: the
# -38 stub back -> 3 FAIL; the raw 1-argument call -> 3 FAIL (length = the path's address); no kernel
# probe -> 2 FAIL (an old kernel's -1 for -38); the length counting the NUL -> 3 FAIL; the NULL guard
# gone -> 1 FAIL (a fault), and N13 of agnos_null_path_efault.sh.
# 6.7.22: axis 20 the link test by lstat#102, and RdRec
# (issues/archived/2026-11-08-agnos-readlink-readdir-lseek-wrapper-docs.md). Mutants measured:
# is_symlink's 8-byte readlink back -> 3 FAIL (0 for the link on k1717); _io_is_link_under's -> 1 FAIL
# (k1717); no readlink fallback -> 2 FAIL (k1652); stat#33, which follows the link, for lstat -> 6 FAIL.
# 6.7.22: axis 21 fsync#115 and the create mode (AO_MODE)
# (issues/archived/2026-11-08-agnos-sys-fsync-115-peer.md). Mutants measured: #115 retried
# through sync#12 on its -1 -> 4 FAIL (a failed flush reads as done); every fsync as sync#12 -> 6 FAIL;
# file_open dropping the mode -> 5 FAIL, not cutting it to 07777 -> 1 FAIL; _io_tmp_mode at the constant
# 0644 -> 1 FAIL (a 0600 file replaced at 0644); sys_open_mode's range check gone -> 2 FAIL.
# 6.7.22 (a12): F2, a replace whose flush fails. Re-runnable
# (`cyrius run programs/dev/mutate.cyr tests/gates/platform/agnos_peer_fake_kernel.sh`):
# mutant: flush_dropped lib/io.cyr file_write_atomic "if (fr < 0) {" => "if (fr < 0 - 9999) {" -> "F2 the filed repro"
# 6.7.22: axis 22 epoll's timed wait and SET, and the one-fd wait async_await_readable_ms parks on
# (issues/archived/2026-11-04-agnos-epoll-timeout-epollout-tcp-ids-peer.md). Mutants measured: the
# EPW_TIMED bit dropped -> 12 FAIL; the timed form sent to an older kernel -> 3 FAIL; the readiness stash
# not asked first -> 2 FAIL (the wait sleeps through a conn and a byte already taken); EP_TCP dropped from
# a socket's target -> 10 FAIL; an instance per wait -> 1 FAIL, the pid not compared -> 1 FAIL (a forked
# child waits on its parent's list); the watch not deleted -> 5 FAIL, the clear after a refused delete
# gone -> 1 FAIL; -EINTR ending the wait -> 1 FAIL, the whole bound waited again after it -> 1 FAIL;
# sys_close not forgetting the instance's fd -> 1 FAIL (-9 on the closed fd, no second #19).
# 6.7.22: axis 23 fd_wait_ready, sys_sock_connect_dl and net_connect_nb's timeout
# (issues/archived/2026-11-08-agnos-fd-wait-ready-and-sock-connect-deadline.md). Mutants measured:
# fd_wait_ready's -38 stub back -> 13 FAIL; -9 for -38 on an older kernel -> 11 FAIL; the 0..31 range
# not checked -> 1 FAIL (EP_TCP | 3 waits on conn 3); the INT_MAX clamp gone -> 1 FAIL; SC_TIMED dropped
# -> 5 FAIL; the connect given #47's own deadline -> 3 FAIL (a timeout reads as a refusal); EPOLLERR /
# EPOLLHUP not read -> 1 FAIL (a refusal is "connected"); a failed connect's conn not closed -> 4 FAIL,
# its slot left bound -> 2 FAIL; http arming the socket's timeout on -38 alone -> 1 FAIL. The connect
# on a connected fd (it took a second conn and lost the first, a leak): either arm's check removed
# -> 2 FAIL. net_connect_nb with no epoll instance: its #47 fallback gone -> 3 FAIL (the connect is
# refused); its clock test gone -> 1 FAIL; its 0 not made 1 ms -> 1 FAIL. The stash asked for a write
# wait too -> 1 FAIL; sys_sock_connect_dl not clearing the peeked byte -> 1 FAIL, nor the accept mark -> 1 FAIL.
# 6.7.23: axis 24 lib/chrono_tz.cyr (issues/archived/2026-11-03-chrono-has-no-local-time.md): agnos has no
# zone database, so a POSIX string in TZ, else UTC. Re-runnable, as axis 25's below:
# mutant: tz_open_any lib/chrono_tz.cyr _ctz_stat_ok "if ((load32(&st + STAT_MODE) & 0xF000) != 0x8000) { return 0; }" => "" -> "nothing is opened, and it is UTC"
# mutant: tz_env_unread lib/chrono_tz.cyr tz_load_a "getenv(\"TZ\")" => "0" -> "TZ a string: EDT"
# 6.7.23: axis 25 boot_kernel#116 (issues/archived/2026-12-11-agnos-sys-boot-kernel-116-peer.md). Re-runnable
# (`cyrius run programs/dev/mutate.cyr tests/gates/platform/agnos_peer_fake_kernel.sh`):
# mutant: bootk_zeros lib/syscalls_x86_64_agnos.cyr sys_boot_kernel "op, fd, 0, 0)" => "op, fd)" -> "is one #116(1, 9, 0, 0) after a 7-argument call"
# 6.8.1: axis 26 a pipe end and the keys (issues/archived/2026-12-21-agnos-epoll-keys-pipes-and-append-opens.md).
# Re-runnable, as axis 25's above:
# mutant: keys_value lib/syscalls_x86_64_agnos.cyr - "var EP_KEYS = 0x20000;" => "var EP_KEYS = 0x10007;" -> "EP_KEYS is a target of #20 op 3"
# mutant: hangup_is_no_answer lib/syscalls_x86_64_agnos.cyr fd_wait_ready "if (m > 0) { return 1; }" => "if (m == EPOLLIN || m == EPOLLOUT) { return 1; }" -> "no writer left: 1"
# mutant: watch_kept lib/syscalls_x86_64_agnos.cyr _agnos_fd_wait "    if (sys_epoll_set(ep, tg, 0) != 0) { sys_epoll_ctl(ep, 2, 0); }" => "" -> "an empty pipe: SET"
# 6.8.1: axis 27 file_append_locked by kernel (the same issue):
# mutant: append_bit_dropped lib/io.cyr file_append_locked "O_WRONLY | O_CREAT | O_APPEND" => "O_WRONLY | O_CREAT" -> "agnos 1.58.0 appends the record itself"
# mutant: older_kernel_not_sought lib/io.cyr file_append_locked "if (_agnos_threads() == 0) {" => "if (_agnos_threads() == 2) {" -> "an older kernel is sought to the end"
# mutant: end_of_a_stale_open lib/io.cyr _io_append_seek "if (xlseek(fd, 0, 2) >= 0) { w = file_open(path, O_WRONLY, 0); }" => "xlseek(fd, 0, 2);" -> "an older kernel is sought to the end"
# mutant: fat_file_replaced lib/io.cyr _io_append_seek "k = file_read(rd, &old, 4096);" => "k = 0;" -> "writes back what it has first"
# mutant: fat_file_overrun lib/io.cyr _io_append_seek "if (k + len > 4096) { k = 0 - 27; }" => "" -> "an append past the 4096 bytes"
# mutant: fat_file_cut_by_nothing lib/io.cyr _io_append_seek "            if (len <= 0) { file_close(rd); return len; }\n" => "" -> "an append of 0 bytes to it"
# mutant: close_answer_dropped lib/io.cyr _io_close_written "if (n >= 0 && c < 0) { return c; }" => "" -> "file_write_all and file_write_all_r answer it too"
# mutant: append_negative_length lib/io.cyr _io_append_seek "if (len < 0) { return 0 - 22; }" => "" -> "an append of a negative length is -22"
# mutant: append_close_dropped lib/io.cyr file_append_locked "return _io_close_written(fd, n);" => "file_close(fd);\n    return n;" -> "a close that fails is the answer"
# 6.8.7: axis 28 env_block, the whole environment the kernel staged, where it answered 0
# (issues/archived/2026-12-24-kriya-env-block-is-empty-on-agnos-and-linux-has-no-renameat2.md). On 6.8.6's lib/ three of
# its four rows are red: with no variable at all 0 was the right answer. Re-runnable:
# mutant: env_block_of_argv lib/io.cyr _env_load "return _env_load_vec(ab + 8 + (load64(ab) + 1) * 8);" => "return _env_load_vec(ab + 8);" -> "the length with each NUL"
# mutant: env_block_kept_over_a_reset lib/io.cyr _env_load "if (_env_resets != _io_keep_resets())" => "if (_env_resets != _env_resets)" -> "after alloc_reset() and an alloc that takes its memory"
# 6.7.20: axis 16 the agnos wrappers with no route answer -38 (6.7.20's a5): sys_fstat / sys_access
# run under the fake kernel, and a census of the peer's constant-negative stubs.
set -u
unset CYRIUS_POISON   # 6.7.22: this measures the normal build under `CYRIUS_POISON=1 sh scripts/check.sh` too
R=$(cd "$(dirname "$0")/../../.." && pwd)
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: agnos_peer_fake_kernel: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$R" || exit 2
CC=${CYCC:-"$R/build/cycc"}
case $CC in /*) ;; *) CC="$R/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL agnos_peer_fake_kernel: no build/cycc"; exit 1; }
fails=0
skips=0   # a row this host cannot run: 77 at the end, not a pass (6.7.22)
check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1"
    else echo "  FAIL: $1 — expected [$2], got [$3]"; fails=$((fails + 1)); fi
}

"$CC" < tests/fixtures/agnos_sctrace.cyr > "$T/sct" 2>"$T/sct.err" && chmod +x "$T/sct" || {
    echo "FAIL agnos_peer_fake_kernel: the fake-kernel tracer did not build"; head -3 "$T/sct.err"; exit 1; }
# The tracer itself must work before any assertion means anything: a 1-syscall agnos program
# must log exactly its write and its exit.
printf 'include "lib/syscalls.cyr"\nsys_write(1, "x", 1);\nsys_exit(7);\n' > "$T/h.cyr"
CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/h.cyr" > "$T/h.bin" 2>/dev/null && chmod +x "$T/h.bin"
"$T/sct" "$T/h.bin" plain > "$T/h.log" 2>&1 || true
check "the fake kernel traces a trivial agnos program (write, then exit 7)" "1 0 7" \
    "$(awk '$1 == "sc" && $2 == 1 { w++ } $1 == "sc" && $2 == 0 { e++ } $1 == "exit" { c = $2 } END { print w + 0, (e == 1 ? 0 : 9), c + 0 }' "$T/h.log")"
# 6.7.16: a tracer that dies takes its child with it (PTRACE_O_EXITKILL). Detached, the child ran on
# NATIVELY, every agnos number a different Linux call — this one writes "x" to its stderr for ever,
# which under the tracer is only logged. Mutant measured (the option not set): the child alive
# after the tracer's SIGKILL, its stderr growing (row FAIL; the gate kills it by its pid).
printf 'include "lib/syscalls.cyr"\nwhile (1 == 1) { sys_write(2, "x", 1); }\n' > "$T/k.cyr"
CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/k.cyr" > "$T/k.bin" 2>/dev/null && chmod +x "$T/k.bin"
"$T/sct" "$T/k.bin" plain > "$T/k.log" 2> "$T/k.err" &
tp=$!
i=0
# The log may not exist yet: grep then prints nothing, and an empty count ended the wait at once —
# no child to look for, this row red on a busy box. An empty count is 0. CHANGELOG [6.7.22]
klines() { kn=$(grep -c '^sc 1 ' "$T/k.log" 2>/dev/null || true); echo "${kn:-0}"; }
while [ "$(klines)" -lt 20 ] && [ $i -lt 200 ]; do sleep 0.05; i=$((i + 1)); done
kc=$(tr -d ' \n' < "/proc/$tp/task/$tp/children" 2>/dev/null || true)
# A kill / wait of a process that may be gone is `|| true`: the wait on a SIGKILLed job is 137,
# which ended the gate here under bash -eo pipefail with no verdict. CHANGELOG [6.7.19]
kill -9 "$tp" 2>/dev/null || true; wait "$tp" 2>/dev/null || true
live() { [ -n "$1" ] && ks=$(awk '{ print $3 }' "/proc/$1/stat" 2>/dev/null) && [ -n "$ks" ] && [ "$ks" != Z ]; }
i=0
while live "$kc" && [ $i -lt 40 ]; do sleep 0.05; i=$((i + 1)); done
kst=gone
if live "$kc"; then kst=running; kill -9 "$kc" 2>/dev/null || true; fi
check "a tracer killed mid-run takes its child with it (gone, nothing written natively)" "child gone 0" \
    "$([ -n "$kc" ] && echo child || echo no-child) $kst $(wc -c < "$T/k.err" | tr -d ' ')"

run() {  # $1 = probe body file, $2 = mode → $T/run.log
    printf 'include "lib/syscalls.cyr"\ninclude "lib/string.cyr"\n' > "$T/p.cyr"
    cat "$1" >> "$T/p.cyr"
    CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/p.cyr" > "$T/p.bin" 2>"$T/p.err" || {
        echo "  FAIL: the agnos probe did not build"; awk '/^error/ && n < 3 { print; n++ }' "$T/p.err"; fails=$((fails + 1)); return; }
    chmod +x "$T/p.bin"
    "$T/sct" "$T/p.bin" "$2" > "$T/run.log" 2>&1 || true
}
# mark <tag> → the value the probe reported with syscall(999, tag, value)
mark() { awk -v t="$1" '$1 == "sc" && $2 == 999 && $3 == t { print $4; exit }' "$T/run.log"; }
# after <tag> <nr> → "a1 a2 a3 a4" of the first syscall <nr> after marker <tag>
after() { awk -v t="$1" -v n="$2" '$1 == "sc" && $2 == 999 && $3 == t { on = 1; next } on && $1 == "sc" && $2 == n { print $3, $4, $5, $6; exit }' "$T/run.log"; }
# between <tag> <nr> → how many syscalls <nr> occur between marker <tag> and the next marker
between() { awk -v t="$1" -v n="$2" '$1 == "sc" && $2 == 999 { if (on) exit; if ($3 == t) { on = 1; next } } on && $1 == "sc" && $2 == n { c++ } END { print c + 0 }' "$T/run.log"; }

# ── axis 1 — a4 is DEFINED at runtime, even straight after a 7-arg call left r10 = 5 ─────────
echo "axis 1 — the kernel sees a4 = 0 on short syscalls (no r10 residue):"
cat > "$T/a1.cyr" <<'EOF'
fn f7(a, b, c, d, e, f, g): i64 { return a + g; }
var b[16];
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 1, 0);
println("p");
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 2, 0);
sys_read(0, &b, 1);
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 3, 0);
sys_write(1, "w", 1);
syscall(999, 4, 0);
sys_read_nb(0, &b, 1);
sys_exit(0);
EOF
run "$T/a1.cyr" plain
check "println's raw 3-arg write#1 carries a4 = 0" "0" "$(after 1 1 | awk '{ print $4 }')"
check "sys_read's read#5 carries a4 = 0 (blocking)" "0" "$(after 2 5 | awk '{ print $4 }')"
check "sys_write's write#1 carries a4 = 0 (blocking)" "0" "$(after 3 1 | awk '{ print $4 }')"
check "sys_read_nb's read#5 carries a4 = 1 (O_NONBLOCK)" "1" "$(after 4 5 | awk '{ print $4 }')"

# ── axis 2 — the 1.57.6 spawn / redirect / endow surface packs exactly what the kernel decodes
echo "axis 2 — spawn_path#43, exec_redirect#62 and CH_ENDOW#97 arguments (agnos 1.57.6):"
cat > "$T/a2.cyr" <<'EOF'
var blob = "/bin/x\0a b\0";
syscall(999, 10, 0);
sys_spawn_argv(blob, 11, 0, 0, SPAWN_F_CLEANFD);
syscall(999, 11, 0);
sys_spawn_argv(blob, 11, 0, 0, 0);
syscall(999, 12, 0);
sys_spawn_argv(blob, 0x20005, 0, 0, 0);
syscall(999, 13, 0);
sys_spawn_argv(blob, 11, 0, 0, SPAWN_F_ARGV);
syscall(999, 14, 0);
sys_spawn_path("/bin/x", 0x10005);
syscall(999, 15, 0);
sys_spawn_path("/bin/x", 6);
syscall(999, 16, 0);
sys_spawn_path_env("/bin/x", 0x30006, "K=V\0", 4);
syscall(999, 20, sys_exec_redirect(0x105, 3));
syscall(999, 21, 0);
sys_exec_redirect(1, 3);
syscall(999, 22, 0);
sys_exec_redirect_add(2, 1);
syscall(999, 23, sys_exec_redirect_add(0x101, 1));
syscall(999, 24, 0);
sys_exec_redirect_clear();
syscall(999, 30, sys_chan_endow(0 - 1));
syscall(999, 31, 0);
sys_chan_endow(3);
syscall(999, 32, 0);
sys_chan_endow_stdio(3);
syscall(999, 33, 0);
sys_chan_endow_disarm();
syscall(999, 34, 0);
syscall(999, 40, SPAWN_E_OTHER * 1000000 + SPAWN_E_NOPROC * 100000 + SPAWN_E_NOMEM * 10000 + SPAWN_E_NOENT * 1000 + SPAWN_E_NOEXEC * 100 + SPAWN_E_ARGS * 10 + SPAWN_E_LIMIT);
sys_exit(0);
EOF
run "$T/a2.cyr" plain
check "sys_spawn_argv(CLEANFD) packs len | ARGV | CLEANFD, env (0, 0)" "196619 0 0" "$(after 10 43 | cut -d' ' -f2-)"
check "sys_spawn_argv(0) packs len | ARGV" "65547" "$(after 11 43 | awk '{ print $2 }')"
check "an oversized argv len never reaches the flag bits (refused via bit 18)" "262144" "$(after 12 43 | awk '{ print $2 }')"
check "flags = SPAWN_F_ARGV is refused (only 0 / CLEANFD are callers' flags)" "262144" "$(after 13 43 | awk '{ print $2 }')"
check "sys_spawn_path(len 0x10005) is refused, not an ARGV spawn" "262144" "$(after 14 43 | awk '{ print $2 }')"
check "sys_spawn_path passes env (0, 0)" "6 0 0" "$(after 15 43 | cut -d' ' -f2-)"
check "sys_spawn_path_env(len 0x30006) is refused" "262144" "$(after 16 43 | awk '{ print $2 }')"
check "sys_exec_redirect(src 0x105) is refused before the kernel" "-1 0" "$(mark 20) $(between 16 62)"
check "sys_exec_redirect(1, 3) is op 0" "1 3" "$(after 21 62 | cut -d' ' -f1-2)"
check "sys_exec_redirect_add(2, 1) is REDIR_ADD | 2" "258 1" "$(after 22 62 | cut -d' ' -f1-2)"
check "sys_exec_redirect_add(src 0x101) is refused" "-1" "$(mark 23)"
check "sys_exec_redirect_clear is exactly (0x200, 0)" "512 0" "$(after 24 62 | cut -d' ' -f1-2)"
check "sys_chan_endow(-1) is refused (-CH_E_BADFD), never a silent disarm" "-5 0" "$(mark 30) $(between 24 97)"
check "sys_chan_endow(3) passes a4 = 0" "5 3 0 0" "$(after 31 97)"
check "sys_chan_endow_stdio(3) passes a4 = CH_ENDOW_STDIO" "5 3 0 1000" "$(after 32 97)"
check "sys_chan_endow_disarm is CH_ENDOW(-1)" "5 -1 0 0" "$(after 33 97)"
check "SPAWN_E_OTHER..SPAWN_E_LIMIT are 1..7 (kernel syscall.cyr:137-146)" "1234567" "$(mark 40)"

# ── axis 3 — the 1.57.7 wait / kill / limits / peer-address surface ──────────────────────────
echo "axis 3 — waitpid WAIT_BLOCK, KILL_TREE, spawn_limits, W* and getpeername (agnos 1.57.7):"
cat > "$T/a3.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
syscall(999, 50, sys_waitpid_block(0 - 1));
syscall(999, 51, sys_waitpid_block(255));
syscall(999, 52, 0);
sys_waitpid_block(3);
syscall(999, 53, 0);
sys_waitpid_any_block();
syscall(999, 54, 0);
sys_kill_tree(5, 9);
syscall(999, 55, sys_kill_tree(5, 0x109));
syscall(999, 56, 0);
sys_spawn_limits(512, 1000);
syscall(999, 57, WIFEXITED(265) * 1000 + WIFSIGNALED(265) * 100 + WTERMSIG(265));
syscall(999, 58, WIFEXITED(0x2A) * 1000 + WIFSIGNALED(0x2A) * 100 + WEXITSTATUS(0x12A));
syscall(999, 59, WIFSIGNALED(280) * 100 + WTERMSIG(280));
var fd_t, fd = tcp_socket();
sock_connect(fd, INADDR_LOOPBACK(), 8080);
var sa[16];
var alen[8];
store64(&alen, 16);
syscall(999, 60, 0);
syscall(999, 61, sys_getpeername(fd, &sa, &alen));
syscall(999, 62, load64(&sa));
syscall(999, 63, load64(&alen));
var sb[16];
store64(&sb, 0);
store64(&sb + 8, 0);
store64(&alen, 4);
sys_getpeername(fd, &sb, &alen);
syscall(999, 64, load64(&sb));
syscall(999, 65, sys_getsockname(fd, &sa, &alen));
syscall(999, 66, sys_getpeername(1, &sa, &alen));
syscall(999, 67, SIGXCPU * 1000 + FLOCK_E_TABLE_FULL * 100 + PROCLIST_ZOMBIE);
syscall(999, 68, sys_waitpid_block(256));
sys_waitpid_block(47);
sys_exit(0);
EOF
run "$T/a3.cyr" plain
check "sys_waitpid_block(-1) is refused — 0x100|-1 is the reaping wait-any POLL" "-1 0" "$(mark 50) $(between 50 4)"
check "sys_waitpid_block(255) is refused — it would become 0x1FF (any child)" "-1" "$(mark 51)"
check "sys_waitpid_block(3) is #4(0x103)" "259" "$(after 52 4 | awk '{ print $1 }')"
check "sys_waitpid_block(47) is #4(0x12F) — pids run to 47 since agnos 1.58.0" "303" "$(after 68 4 | awk '{ print $1 }')"
check "sys_waitpid_block(256) is refused — it would wait for pid 0" "-1 0" "$(mark 68) $(between 67 4)"
check "sys_waitpid_any_block is #4(0x1FF)" "511" "$(after 53 4 | awk '{ print $1 }')"
check "sys_kill_tree(5, 9) is #16(5, 0x109)" "5 265" "$(after 54 16 | cut -d' ' -f1-2)"
check "sys_kill_tree with a sig above 63 is refused" "-1" "$(mark 55)"
check "sys_spawn_limits(512, 1000) is #107(512, 1000)" "512 1000" "$(after 56 107 | cut -d' ' -f1-2)"
check "W*(265): not exited, signaled, sig 9 (SIGKILL)" "109" "$(mark 57)"
check "W*(0x2A): exited; WEXITSTATUS(0x12A) = 0x2A" "1042" "$(mark 58)"
check "W*(280): signaled by SIGXCPU (24)" "124" "$(mark 59)"
check "sys_getpeername asks #106 for the fd's conn and succeeds" "0 0" "$(after 60 106 | awk '{ print $1 }') $(mark 61)"
# 02 00 | 1f 90 | 7f 00 00 01 read as a little-endian u64
check "sys_getpeername writes sockaddr_in {AF_INET, 8080 BE, 127.0.0.1 BE}" "72058141916725250" "$(mark 62)"
check "sys_getpeername sets *addrlen = 16" "16" "$(mark 63)"
check "a 4-byte capacity gets 4 bytes, never 16 (POSIX truncation)" "2417950722" "$(mark 64)"
check "sys_getsockname on a client conn is -38 (agnos reports no local port)" "-38" "$(mark 65)"
check "sys_getpeername on a non-socket fd is -1" "-1" "$(mark 66)"
check "SIGXCPU = 24, FLOCK_E_TABLE_FULL = 2, PROCLIST_ZOMBIE = 7" "24207" "$(mark 67)"

# ── axis 4 — CYRIUS-2026-0008: the bind ADDRESS picks the #56 listen class ─────────────────────────────
echo "axis 4 — sock_bind's address becomes the #56 listen class (CYRIUS-2026-0008, agnos 1.57.7):"
cat > "$T/a4.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
var f1_t, f1 = tcp_socket();
syscall(999, 70, 0);
sock_bind(f1, INADDR_LOOPBACK(), 8080);
sock_listen(f1, 4);
var f2_t, f2 = tcp_socket();
syscall(999, 71, 0);
sock_bind(f2, INADDR_ANY(), 8081);
sock_listen(f2, 4);
var f3_t, f3 = tcp_socket();
syscall(999, 72, 0);
sock_bind(f3, 0x0F02000A, 8082);
sock_listen(f3, 4);
var f4_t, f4 = tcp_socket();
var b4_t, b4 = sock_bind(f4, 0x6302000A, 8083);
syscall(999, 73, is_err_result(b4_t) * 1000 + b4);
var b5_t, b5 = sock_bind(f4, INADDR_LOOPBACK(), 70000);
syscall(999, 74, is_err_result(b5_t) * 1000 + b5);
var sa[16];
var al[8];
store64(&al, 16);
syscall(999, 75, sys_getsockname(f1, &sa, &al));
syscall(999, 76, load64(&sa));
sys_close(f1);
var f5_t, f5 = tcp_socket();
syscall(999, 77, f5 - f1);
var l5_t, l5 = sock_listen(f5, 4);
syscall(999, 78, is_err_result(l5_t));
var f6_t, f6 = tcp_socket();
sock_bind(f6, INADDR_LOOPBACK(), 8084);
var l6_t, l6 = sock_listen(f6, 4);
syscall(999, 79, is_err_result(l6_t));
sys_exit(0);
EOF
run "$T/a4.cyr" plain
check "bind 127.0.0.1 → #56(8080 | SOCK_LISTEN_LOOPBACK): loopback only" "4294975376" "$(after 70 56 | awk '{ print $1 }')"
check "bind 0.0.0.0 → #56(8081): class 0 (ANY)" "8081" "$(after 71 56 | awk '{ print $1 }')"
check "bind this host's net_ip (10.0.2.15) → #56(8082): class 0" "8082" "$(after 72 56 | awk '{ print $1 }')"
check "bind an address this host lacks (10.0.2.99) → Err(99), never widened" "1099" "$(mark 73)"
check "bind port 70000 → Err(22) (it would bleed into the class bits)" "1022" "$(mark 74)"
check "getsockname on the loopback listener reports 127.0.0.1:8080" "0 72058141916725250" "$(mark 75) $(mark 76)"
check "a recycled slot (closed loopback listener) inherits no port and no class" "0 1" "$(mark 77) $(mark 78)"
run "$T/a4.cyr" oldnet
check "on a pre-1.57.7 kernel (flagged #56 → -1) a loopback server FAILS CLOSED" "1" "$(mark 79)"

# ── axis 5 — the BSD socket verbs (6.6.17): built on #47 / #56 / #57, declining what agnos lacks ──
# They were missing from the peer (a portable caller failed to LINK on agnos). Each one must drive
# the same kernel calls lib/net.cyr's agnos arms do, with the same address and class rules.
echo "axis 5 — sys_socket / sys_bind / sys_listen / sys_connect / sys_accept4 on the agnos adapter (6.6.17):"
cat > "$T/a5.cyr" <<'EOF'
include "lib/alloc.cyr"
fn sa_in(sa, ip0, ip1, ip2, ip3, port): i64 {
    store64(sa, 0);
    store64(sa + 8, 0);
    store16(sa, 2);
    store8(sa + 2, (port >> 8) & 0xFF);
    store8(sa + 3, port & 0xFF);
    store8(sa + 4, ip0);
    store8(sa + 5, ip1);
    store8(sa + 6, ip2);
    store8(sa + 7, ip3);
    return sa;
}
var sa[16];
var pa[16];
var al[8];
var l = sys_socket(2, 1, 0);
syscall(999, 80, (l & AGNOS_SOCK_TAG) / AGNOS_SOCK_TAG);
syscall(999, 81, sys_socket(2, 2, 0) * 1000000 + sys_socket(10, 1, 0) * 1000 + sys_socket(2, 1, 17));
syscall(999, 82, sys_socket(2, 0x801, 0) * 1000 + (sys_socket(2, 0x80001, 6) & AGNOS_SOCK_TAG) / AGNOS_SOCK_TAG);
syscall(999, 83, sys_listen(l, 4));
syscall(999, 84, sys_bind(1, sa_in(&sa, 127, 0, 0, 1, 8080), 16));
syscall(999, 85, sys_bind(l, sa_in(&sa, 127, 0, 0, 1, 8080), 8) * 1000 + sys_bind(l, sa_in(&sa, 127, 0, 0, 1, 0), 16));
store16(&sa, 10);
syscall(999, 86, sys_bind(l, &sa, 16));
syscall(999, 87, sys_bind(l, sa_in(&sa, 10, 0, 2, 99, 8080), 16));
syscall(999, 88, sys_bind(l, sa_in(&sa, 127, 0, 0, 1, 8080), 16));
syscall(999, 89, sys_listen(l, 4));
var g = sys_socket(2, 1, 0);
sys_bind(g, sa_in(&sa, 0, 0, 0, 0, 8081), 16);
syscall(999, 90, 0);
sys_listen(g, 4);
var c = sys_socket(2, 1, 0);
syscall(999, 91, sys_connect(c, sa_in(&sa, 127, 0, 0, 1, 8080), 16));
syscall(999, 92, sys_connect(c, sa_in(&sa, 127, 0, 0, 1, 8080), 16) * 1000 + sys_connect(l, sa_in(&sa, 127, 0, 0, 1, 8080), 16));
store64(&al, 16);
syscall(999, 98, 0);
var rn = sys_accept4(l, &pa, &al, 0x800);
syscall(999, 93, rn);
var a = sys_accept4(l, &pa, &al, 0);
syscall(999, 94, (a & AGNOS_SOCK_TAG) / AGNOS_SOCK_TAG);
syscall(999, 95, load64(&pa));
syscall(999, 96, load64(&al) * 1000 + sys_accept4(c, 0, 0, 0) * 0 - sys_accept4(1, 0, 0, 0));
syscall(999, 97, sys_accept4(c, 0, 0, 0));
sys_exit(0);
EOF
run "$T/a5.cyr" plain
check "sys_socket(AF_INET, SOCK_STREAM, 0) is a tagged socket fd" "1" "$(mark 80)"
check "UDP, AF_INET6 and protocol 17 decline -38 (no fd form on agnos)" "-38038038" "$(mark 81)"
check "SOCK_NONBLOCK declines -38; SOCK_CLOEXEC with IPPROTO_TCP is a socket" "-37999" "$(mark 82)"
check "sys_listen on an unbound socket is -22 (EINVAL)" "-22" "$(mark 83)"
check "sys_bind on a non-socket fd is -88 (ENOTSOCK)" "-88" "$(mark 84)"
check "a short sockaddr and port 0 are -22 each" "-22022" "$(mark 85)"
check "a non-AF_INET sockaddr is -97 (EAFNOSUPPORT)" "-97" "$(mark 86)"
check "an address this host lacks (10.0.2.99) is -99, never widened (CYRIUS-2026-0008)" "-99" "$(mark 87)"
check "sys_bind(127.0.0.1:8080) then sys_listen: #56(8080 | SOCK_LISTEN_LOOPBACK)" "0 0 4294975376" "$(mark 88) $(mark 89) $(after 88 56 | awk '{ print $1 }')"
check "sys_bind(0.0.0.0:8081) then sys_listen: #56(8081), class ANY" "8081" "$(after 90 56 | awk '{ print $1 }')"
check "sys_connect(127.0.0.1:8080) is #47(0x7F000001, 8080, 0) and answers 0" "0 2130706433 8080 0" "$(mark 91) $(after 90 47 | cut -d' ' -f1-3)"
check "connecting a connected or a listening socket is -106 (EISCONN)" "-106106" "$(mark 92)"
check "sys_accept4 with SOCK_NONBLOCK declines -38 before taking a connection" "-38 0" "$(mark 93) $(between 98 57)"
check "sys_accept4 is #57 on the listener's id and returns a tagged fd" "1 0" "$(mark 94) $(after 93 57 | awk '{ print $1 }')"
check "  and writes the peer (#106) as sockaddr_in {AF_INET, 8080 BE, 127.0.0.1 BE}" "72058141916725250" "$(mark 95)"
check "  with *addrlen = 16; accept on a non-socket fd is -88" "16088" "$(mark 96)"
check "sys_accept4 on a socket that is not listening is -22" "-22" "$(mark 97)"
cat > "$T/a5b.cyr" <<'EOF'
include "lib/alloc.cyr"
var sa[16];
store64(&sa, 0);
store64(&sa + 8, 0);
store16(&sa, 2);
store8(&sa + 2, 0x1F);
store8(&sa + 3, 0x90);
store8(&sa + 4, 127);
store8(&sa + 7, 1);
var l = sys_socket(2, 1, 0);
sys_bind(l, &sa, 16);
sys_listen(l, 4);
syscall(999, 100, sys_accept4(l, 0, 0, 0));
var c = sys_socket(2, 1, 0);
syscall(999, 101, sys_connect(c, &sa, 16));
var pa[16];
var al[8];
store64(&al, 0xFFFFFFFF);
syscall(999, 102, 0);
var e1 = sys_accept4(l, &pa, 0, 0);
var e2 = sys_accept4(l, &pa, &al, 0);
syscall(999, 103, e1 * 1000 + e2);
sys_exit(0);
EOF
run "$T/a5b.cyr" noacc
check "nothing pending (#57 -1) is -11 (EAGAIN), as on a non-blocking Linux listener" "-11" "$(mark 100)"
run "$T/a5b.cyr" plain
check "an address with no length is -14 (EFAULT), a negative length -22 — checked BEFORE #57 is issued" \
    "-14022 0" "$(mark 103) $(between 102 57)"
run "$T/a5b.cyr" noconn
check "a refused connect (#47 -1) is -111 (ECONNREFUSED)" "-111" "$(mark 101)"
run "$T/a5b.cyr" oldnet
check "a LOOPBACK listen on a pre-1.57.7 kernel is refused: sys_accept4 then reads -22 (not listening)" "-22" "$(mark 100)"

# ── axis 6 — the five verbs exist on the agnos peer at their Linux-common arity ──────────────
echo "axis 6 — the agnos peer defines the Linux-common BSD socket verbs at the same arity:"
for v in sys_socket sys_bind sys_listen sys_connect sys_accept4; do
    # awk reads each file where it lies (a `grep | head -1` stopped the gate under pipefail when
    # the verb was missing — the failing case). CHANGELOG [6.7.19]
    want=$(awk -v v="$v" 'index($0, "fn " v "(") == 1 { h = $0; sub(/\).*/, "", h); print split(h, a, ","); exit }' lib/syscalls_linux_common.cyr)
    got=$(awk -v v="$v" 'index($0, "fn " v "(") == 1 { h = $0; sub(/\).*/, "", h); print split(h, a, ","); exit }' lib/syscalls_x86_64_agnos.cyr)
    [ -n "$want" ] || want=0; [ -n "$got" ] || got=0
    check "$v: agnos arity = Linux-common arity" "$want" "$got"
done

# ── axis 7 — the CLI builds for agnos (6.6.17): its refusal block, run under the fake kernel ─
echo "axis 7 — cbt/cyrius.cyr compiles for CYRIUS_TARGET_AGNOS=1 and its help path exits 0:"
if CYRIUS_TARGET_AGNOS=1 "$CC" < cbt/cyrius.cyr > "$T/cli.bin" 2>"$T/cli.err"; then
    chmod +x "$T/cli.bin"
    "$T/sct" "$T/cli.bin" plain > "$T/run.log" 2>&1 || true
    check "the agnos CLI (no verb) writes its help to fd 2 and exits 0" "1 0" \
        "$(awk '$1 == "sc" && $2 == 1 && $3 == 2 { w = 1 } $1 == "exit" { c = $2 } END { print w + 0, c + 0 }' "$T/run.log")"
else
    echo "  FAIL: cbt/cyrius.cyr does not compile for agnos:"; awk '/^error/ && n < 5 { print; n++ }' "$T/cli.err"; fails=$((fails + 1))
fi

# ── axis 8 — async_await_readable_ms over the readiness stash (6.6.19) ────────────────────────
# agnos has no non-consuming readiness probe, so the wait PRE-ACCEPTS a listener's conn and PEEKS
# a conn's first byte; the next accept / read must deliver what the probe took — exactly once,
# and with no further kernel call for it. Before 6.6.19 these probes did not build
# (async_await_readable_ms was undefined on agnos; async_await_readable was a no-op).
echo "axis 8 — async_await_readable_ms: the readiness stash (pre-accept, peek) is delivered, once (6.6.19):"
cat > "$T/a8.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
include "lib/async.cyr"
#ifndef NEVER
var l_t, l = tcp_socket();
sock_bind(l, INADDR_LOOPBACK(), 8080);
sock_listen(l, 4);
syscall(999, 110, 0);
syscall(999, 111, async_await_readable_ms(l, 0 - 1));
var a_t, a = sock_accept(l);
syscall(999, 112, is_err_result(a_t) * 100 + _agnos_fd_conn(a));
#endif
var l2_t, l2 = tcp_socket();
sock_bind(l2, INADDR_LOOPBACK(), 8081);
sock_listen(l2, 4);
syscall(999, 113, 0);
syscall(999, 114, async_await_readable_ms(l2, 50));
sys_exit(0);
EOF
run "$T/a8.cyr" acclate
check "a conn arriving during the wait: 1, after 4 #57s with a sleep_ms#41 between probes" "1 4 3" \
    "$(mark 111) $(between 110 57) $(between 110 41)"
check "  the following sock_accept is Ok(conn 2) and issues NO #57 (the stash hands it over)" "2 0" \
    "$(mark 112) $(between 111 57)"
{ printf '#define NEVER 1\n'; cat "$T/a8.cyr"; } > "$T/a8n.cyr"
run "$T/a8n.cyr" accnever
n41=$(between 113 41); n57=$(between 113 57)
check "nothing arrives, ms = 50: 0 once the clock passes the deadline, sleeping between probes (#41 >= 1, #57 <= 12)" \
    "0 yes yes" "$(mark 114) $([ "$n41" -ge 1 ] && echo yes || echo no) $([ "$n57" -le 12 ] && echo yes || echo no)"
cat > "$T/a8c.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
include "lib/async.cyr"
var l_t, l = tcp_socket();
sock_bind(l, INADDR_LOOPBACK(), 8080);
sock_listen(l, 4);
async_await_readable_ms(l, 0 - 1);
syscall(999, 120, 0);
sys_close(l);
syscall(999, 121, 0);
sys_exit(0);
EOF
run "$T/a8c.cyr" acclate
check "closing a listener holding a pre-accepted conn closes that conn (#50 2), then the listener (#50 0)" "2 0" \
    "$(awk '$1 == "sc" && $2 == 999 { if (on) exit; if ($3 == 120) { on = 1; next } } on && $1 == "sc" && $2 == 50 { printf "%s%s", s, $3; s = " " }' "$T/run.log")"
cat > "$T/a8r.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
include "lib/async.cyr"
var c_t, c = tcp_socket();
sock_connect(c, INADDR_LOOPBACK(), 8080);
var buf[16];
store64(&buf, 0);
store64(&buf + 8, 0);
syscall(999, 140, 0);
syscall(999, 141, async_await_readable_ms(c, 0 - 1));
syscall(999, 142, 0);
#ifdef REUSE
sys_close(c);
var d_t, d = tcp_socket();
sock_connect(d, INADDR_LOOPBACK(), 8080);
syscall(999, 145, 0);
syscall(999, 146, sys_read(d, &buf, 8));
syscall(999, 147, load64(&buf));
#endif
#ifndef REUSE
#ifdef VIA_BLOCK
var n = _agnos_sock_recv_block(_agnos_fd_conn(c), &buf, 8, 1000000);
#endif
#ifndef VIA_BLOCK
var n = sys_read(c, &buf, 8);
#endif
syscall(999, 143, n);
syscall(999, 144, load64(&buf));
#endif
sys_exit(0);
EOF
run "$T/a8r.cyr" rcvlate
check "a byte arriving during the wait: 1, after 4 #49s" "1 4" "$(mark 141) $(between 140 49)"
check "  sys_read delivers the peeked byte FIRST, then ONE non-blocking #49 for the rest: 3 bytes 'PQQ'" \
    "3 5329232 1" "$(mark 143) $(mark 144) $(between 142 49)"
{ printf '#define VIA_BLOCK 1\n'; cat "$T/a8r.cyr"; } > "$T/a8b.cyr"
run "$T/a8b.cyr" rcvlate
check "  so does _agnos_sock_recv_block read by conn id (tls_native's _tn_agnos_read_full path)" \
    "3 5329232 1" "$(mark 143) $(mark 144) $(between 142 49)"
{ printf '#define REUSE 1\n'; cat "$T/a8r.cyr"; } > "$T/a8u.cyr"
run "$T/a8u.cyr" rcvlate
check "  and a conn closed with a byte still stashed takes it with it: the reused conn id reads 'QQ' only" \
    "2 20817" "$(mark 146) $(mark 147)"

# ── axis 9 — a negative fd is not socket slot 7 (6.7.11) ───────────────────────────────────────
# _agnos_is_sock_fd tested only `fd & AGNOS_SOCK_TAG`, which every negative i64 passes, so the -1
# of a failed open was slot 7: sys_write(-1) sent to slot 7's peer (#48), sys_close(-1) sent its
# FIN (#50) and answered 0. Slot 7 is LIVE here (eight sockets, the eighth connected), so a
# regression shows as a #48 / #49 / #50. The filed repro itself is agnos_negative_fd_not_socket.sh.
echo "axis 9 — a negative fd (a failed open's -1) is never taken for socket slot 7 (6.7.11):"
cat > "$T/a9.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
var s0_t, s0 = tcp_socket();
var s1_t, s1 = tcp_socket();
var s2_t, s2 = tcp_socket();
var s3_t, s3 = tcp_socket();
var s4_t, s4 = tcp_socket();
var s5_t, s5 = tcp_socket();
var s6_t, s6 = tcp_socket();
var s7_t, s7 = tcp_socket();
sock_connect(s7, INADDR_LOOPBACK(), 8080);
var b[8];
syscall(999, 150, s7 - AGNOS_SOCK_TAG);
sys_write(0 - 1, "abc", 3);
syscall(999, 151, 0);
sys_read(0 - 1, &b, 1);
syscall(999, 152, 0);
var rc = sys_close(0 - 1);
syscall(999, 153, rc);
syscall(999, 154, _agnos_fd_conn(s7) * 10 + _agnos_fd_conn(0 - 1));
syscall(999, 155, _agnos_is_sock_fd(AGNOS_SOCK_TAG + 8) * 1000 + _agnos_is_sock_fd(AGNOS_SOCK_TAG - 1) * 100 + _agnos_is_sock_fd(AGNOS_SOCK_TAG) * 10 + _agnos_is_sock_fd(AGNOS_SOCK_TAG + 7));
sys_write(AGNOS_SOCK_TAG + 8, "abc", 3);
syscall(999, 156, 0);
sys_write(s7, "abc", 3);
syscall(999, 157, 0);
sys_exit(0);
EOF
run "$T/a9.cyr" plain
check "the probe's eighth socket is slot 7 and is connected (conn 0)" "7" "$(mark 150)"
check "sys_write(-1) is write#1 with a1 = -1, a4 = 0, and no sock_send#48" "-1 0 0" \
    "$(after 150 1 | awk '{ print $1, $4 }') $(between 150 48)"
check "sys_read(-1) is read#5 with a1 = -1, and no sock_recv#49" "-1 0" "$(after 151 5 | awk '{ print $1 }') $(between 151 49)"
check "sys_close(-1) answers -1 and issues nothing: no sock_close#50, no close#6" "-1 0 0" \
    "$(mark 153) $(between 152 50) $(between 152 6)"
check "  slot 7 is still live after it (conn 0), and _agnos_fd_conn(-1) is -1" "-1" "$(mark 154)"
check "the socket range is exactly AGNOS_SOCK_TAG + 0..7: +8 no, -1 no, +0 yes, +7 yes" "11" "$(mark 155)"
check "sys_write(AGNOS_SOCK_TAG + 8) is a plain write#1 on that fd, no #48" "1073741832 0" \
    "$(after 155 1 | awk '{ print $1 }') $(between 155 48)"
check "  while sys_write on slot 7's own fd still sends on its conn: #48(0, …, 3)" "0 3" \
    "$(after 156 48 | awk '{ print $1, $3 }')"

# ── axis 10 — console_mode#110 and SIGWINCH (agnos 1.57.13; 6.7.11) ───────────────────────────
# The darshana mapping on agnos: tty_echo_off = (CM_NOECHO | CM_FLUSH, 0), tty_flush_input =
# (CM_FLUSH, 0), restore = (0, CM_NOECHO); (0, 0) is the query and the support probe.
echo "axis 10 — sys_console_mode hands #110 (set, clear) as given; CM_* and SIGWINCH match the contract:"
cat > "$T/a10.cyr" <<'EOF'
syscall(999, 160, sys_console_mode(CM_NOECHO | CM_FLUSH, 0));
syscall(999, 161, sys_console_mode(CM_FLUSH, 0));
syscall(999, 162, sys_console_mode(0, CM_NOECHO));
syscall(999, 163, sys_console_mode(0, 0));
syscall(999, 164, CM_NOECHO * 1000 + CM_FLUSH * 100 + SIGWINCH);
sys_exit(0);
EOF
run "$T/a10.cyr" plain
check "sys_console_mode(CM_NOECHO | CM_FLUSH, 0) is #110(3, 0), a4 = 0" "3 0 0" \
    "$(awk '$1 == "sc" && $2 == 110 { print $3, $4, $6; exit }' "$T/run.log")"
check "sys_console_mode(CM_FLUSH, 0) is #110(2, 0)" "2 0" "$(after 160 110 | cut -d' ' -f1-2)"
check "sys_console_mode(0, CM_NOECHO) is #110(0, 1) — echo back on" "0 1" "$(after 161 110 | cut -d' ' -f1-2)"
check "sys_console_mode(0, 0) is #110(0, 0) — the query / probe" "0 0" "$(after 162 110 | cut -d' ' -f1-2)"
check "  and the kernel's answer (the flags before the call) is returned as is: the fake's 1" "1" "$(mark 163)"
check "CM_NOECHO = 1, CM_FLUSH = 2, SIGWINCH = 28" "1228" "$(mark 164)"
# CM_NOSERIAL (agnos 1.57.18; 6.7.22, issues/archived/2026-11-08-agnos-sys-console-mode-110-peer.md):
# the bit travels in set / clear like the other two. N2 is the filed repro on a kernel that keeps
# the flags. What reaches COM1 only a live agnos kernel can show: not run (no agnos host).
cat > "$T/a10n.cyr" <<'EOF'
syscall(999, 165, sys_console_mode(CM_NOSERIAL, 0));
syscall(999, 166, sys_console_mode(0, CM_NOSERIAL));
var p = sys_console_mode(CM_NOSERIAL, 0);     # >= 0 on agnos 1.57.18+
sys_write(1, "hidden from COM1\n", 17);       # drawn on the console, absent from the serial log
var q = sys_console_mode(0, 0);               # q & CM_NOSERIAL == CM_NOSERIAL
sys_console_mode(0, CM_NOSERIAL);
sys_write(1, "back on COM1\n", 13);           # in the serial log again
syscall(999, 167, p * 100 + (q & CM_NOSERIAL) * 10 + sys_console_mode(0, 0));
sys_console_mode(CM_NOECHO, 0);
sys_console_mode(CM_NOSERIAL, 0);
syscall(999, 168, sys_console_mode(0, 0) * 10 + CM_NOSERIAL);
sys_exit(0);
EOF
run "$T/a10n.cyr" plain
check "N1 sys_console_mode(CM_NOSERIAL, 0) is #110(4, 0)" "4 0" \
    "$(awk '$1 == "sc" && $2 == 110 { print $3, $4; exit }' "$T/run.log")"
check "N1 sys_console_mode(0, CM_NOSERIAL) is #110(0, 4)" "0 4" "$(after 165 110 | cut -d' ' -f1-2)"
run "$T/a10n.cyr" k1718
check "N2 the filed repro on a 1.57.18 kernel: set >= 0, read back as CM_NOSERIAL, cleared" "40" "$(mark 167)"
check "N2 beside CM_NOECHO the answer is 5, and CM_NOSERIAL = 4" "54" "$(mark 168)"

# ── axis 11 — fd_kind#111 (agnos 1.57.13; 6.7.11) ─────────────────────────────────────────────
# The kernel answers -1 for this adapter's tagged socket fds (a userland handle, not a kernel fd),
# so sys_fd_kind answers them itself, with NO #111: FDK_SOCKET while the slot is open (reserved,
# connected or listening), -1 once it is free. The fake kernel's #111 answers like 1.57.13: -1
# for fd < 0 or >= 32, 1 (CONSOLE) for 0..2, 2 (FILE) otherwise.
echo "axis 11 — sys_fd_kind: real fds go to #111; tagged socket fds are answered by the adapter (6.7.11):"
cat > "$T/a11.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
syscall(999, 170, sys_fd_kind(5));
syscall(999, 171, sys_fd_kind(0));
syscall(999, 172, sys_fd_kind(0 - 1));
var c_t, c = tcp_socket();
syscall(999, 173, sys_fd_kind(c));
sock_connect(c, INADDR_LOOPBACK(), 8080);
syscall(999, 174, sys_fd_kind(c));
var l_t, l = tcp_socket();
sock_bind(l, INADDR_LOOPBACK(), 8080);
sock_listen(l, 4);
syscall(999, 175, sys_fd_kind(l));
sys_close(c);
syscall(999, 176, 0);
syscall(999, 177, sys_fd_kind(c));
syscall(999, 178, sys_fd_kind(AGNOS_SOCK_TAG + 8));
syscall(999, 179, FDK_CONSOLE * 1000000000 + FDK_FILE * 100000000 + FDK_DIR * 10000000 + FDK_PIPE * 1000000 + FDK_CHAN * 100000 + FDK_SOCKET * 10000 + FDK_SIGNALFD * 1000 + FDK_EPOLL * 100 + FDK_TIMERFD * 10 + FDK_DEVICE);
sys_exit(0);
EOF
run "$T/a11.cyr" plain
check "sys_fd_kind(5) is #111(5), a4 = 0, and returns the kernel's answer (FILE)" "5 0 2" \
    "$(awk '$1 == "sc" && $2 == 111 { print $3, $6; exit }' "$T/run.log") $(mark 170)"
check "sys_fd_kind(0) — the support probe — is #111(0): CONSOLE" "0 1" "$(after 170 111 | awk '{ print $1 }') $(mark 171)"
check "sys_fd_kind(-1) goes to the kernel (#111(-1) -> -1), never FDK_SOCKET" "-1 -1" \
    "$(after 171 111 | awk '{ print $1 }') $(mark 172)"
check "a reserved (unconnected) tagged socket fd is FDK_SOCKET" "6" "$(mark 173)"
check "a connected tagged socket fd is FDK_SOCKET" "6" "$(mark 174)"
check "a listening tagged socket fd is FDK_SOCKET" "6" "$(mark 175)"
check "  …and none of those three issued a #111" "0" "$(awk '$1 == "sc" && $2 == 999 && $3 == 172 { on = 1; next } $1 == "sc" && $2 == 999 && $3 == 176 { exit } on && $1 == "sc" && $2 == 111 { n++ } END { print n + 0 }' "$T/run.log")"
check "a closed tagged socket fd is -1, with no #111" "-1 0" "$(mark 177) $(between 176 111)"
check "AGNOS_SOCK_TAG + 8 is no tagged fd: it goes to the kernel (-1)" "1073741832 -1" \
    "$(after 177 111 | awk '{ print $1 }') $(mark 178)"
check "FDK_CONSOLE..FDK_DEVICE are 1..10" "1234567900" "$(mark 179)"

# ── axis 12 — sock_send_dl#109 (agnos 1.57.13; 6.7.11) ─────────────────────────────────────────
# The raw wrapper hands all four registers over as given — a4 (r10) IS the ceiling, so a wrapper
# that dropped it would hand every caller 0, #109's "no ceiling". The deadline loop that uses it is
# agnos_sock_send_deadline.sh.
echo "axis 12 — sys_sock_send_dl hands #109 (conn, buf, len, timeout_us) as given (6.7.11):"
cat > "$T/a12.cyr" <<'EOF'
fn f7(a, b, c, d, e, f, g): i64 { return a + g; }
var b[16];
syscall(999, 180, &b);
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 181, sys_sock_send_dl(2, &b, 7, 1500000));
syscall(999, 182, 0);
f7(1, 2, 3, 4, 5, 6, 5);
sys_sock_send_dl(3, &b, 16, 0 - 1);
syscall(999, 183, 0);
sys_sock_send_dl(3, &b, 0, 0);
sys_exit(0);
EOF
run "$T/a12.cyr" plain
check "sys_sock_send_dl(2, b, 7, 1500000) is #109(2, b, 7, 1500000)" "2 $(mark 180) 7 1500000" "$(after 180 109)"
check "  and returns the kernel's answer (here -1: the plain fake has no #109)" "-1" "$(mark 181)"
check "a negative ceiling (no wait) reaches a4 as -1, after a 7-arg call left r10 = 5" "3 16 -1" \
    "$(after 182 109 | awk '{ print $1, $3, $4 }')"
check "the probe shape (conn, buf, 0, 0) reaches the kernel as 0 / 0" "3 0 0" "$(after 183 109 | awk '{ print $1, $3, $4 }')"

# ── axis 13 — the agnos net arms take only a tagged socket fd (6.7.12) ─────────────────────────
# sock_bind / sock_listen / sock_accept / sock_connect / net_connect_nb on -1 (slot 7 by `fd & 7`),
# on fd 1 and on AGNOS_SOCK_TAG + 9 (both slot 1). Slots 1 and 7 are LIVE LISTENERS here (bound,
# #56 issued), so an arm that indexed by `fd & 7` would re-issue #56 on their stash, #57 on their
# listen id, or #47 and plant the conn in their slot. Each arm answers Err(9) (EBADF) for -1 and
# Err(88) (ENOTSOCK) for the other two — net_connect_nb _NET_CONN_NB_ERR (-1) — with no #56 / #57
# / #47 at all; the helpers called directly (_agnos_listen_start, the one no arm reaches past its
# own guard) answer -1, and slots 1 and 7 keep their ports and listen ids.
echo "axis 13 — the agnos net arms refuse a non-socket fd before any table or kernel access (6.7.12):"
cat > "$T/a13.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
var s0_t, s0 = tcp_socket();
var s1_t, s1 = tcp_socket();
var s2_t, s2 = tcp_socket();
var s3_t, s3 = tcp_socket();
var s4_t, s4 = tcp_socket();
var s5_t, s5 = tcp_socket();
var s6_t, s6 = tcp_socket();
var s7_t, s7 = tcp_socket();
sock_bind(s1, INADDR_LOOPBACK(), 8081);
sock_listen(s1, 4);
sock_bind(s7, INADDR_LOOPBACK(), 8087);
sock_listen(s7, 4);
var TG9 = AGNOS_SOCK_TAG + 9;
syscall(999, 190, (s1 - AGNOS_SOCK_TAG) * 10 + (s7 - AGNOS_SOCK_TAG));
var b1_t, b1 = sock_bind(0 - 1, INADDR_ANY(), 9000);
var b2_t, b2 = sock_bind(1, INADDR_ANY(), 9001);
var b3_t, b3 = sock_bind(TG9, INADDR_ANY(), 9002);
syscall(999, 191, err_code_of(b1_t, b1) * 10000 + err_code_of(b2_t, b2) * 100 + err_code_of(b3_t, b3));
var l1_t, l1 = sock_listen(0 - 1, 4);
var l2_t, l2 = sock_listen(1, 4);
var l3_t, l3 = sock_listen(TG9, 4);
syscall(999, 192, err_code_of(l1_t, l1) * 10000 + err_code_of(l2_t, l2) * 100 + err_code_of(l3_t, l3));
var a1_t, a1 = sock_accept(0 - 1);
var a2_t, a2 = sock_accept(1);
var a3_t, a3 = sock_accept(TG9);
syscall(999, 193, err_code_of(a1_t, a1) * 10000 + err_code_of(a2_t, a2) * 100 + err_code_of(a3_t, a3));
var c1_t, c1 = sock_connect(0 - 1, INADDR_LOOPBACK(), 8080);
var c2_t, c2 = sock_connect(1, INADDR_LOOPBACK(), 8080);
var c3_t, c3 = sock_connect(TG9, INADDR_LOOPBACK(), 8080);
syscall(999, 194, err_code_of(c1_t, c1) * 10000 + err_code_of(c2_t, c2) * 100 + err_code_of(c3_t, c3));
syscall(999, 195, net_connect_nb(0 - 1, INADDR_LOOPBACK(), 8080, 100) * 100 + net_connect_nb(1, INADDR_LOOPBACK(), 8080, 100) * 10 + net_connect_nb(TG9, INADDR_LOOPBACK(), 8080, 100));
syscall(999, 196, _agnos_listen_start(0 - 1) * 100 + _agnos_listen_start(1) * 10 + _agnos_listen_start(TG9));
syscall(999, 197, load64(&_agnos_listen_port + 7 * 8) * 100000 + load64(&_agnos_listen_port + 8));
syscall(999, 198, load64(&_agnos_listen_tbl + 7 * 8) * 10 + load64(&_agnos_listen_tbl + 8));
syscall(999, 199, 0);
sys_exit(0);
EOF
run "$T/a13.cyr" plain
check "the probe's listeners are slots 1 and 7" "17" "$(mark 190)"
check "sock_bind(-1 / 1 / AGNOS_SOCK_TAG + 9) is Err(9) / Err(88) / Err(88)" "98888" "$(mark 191)"
check "sock_listen(-1 / 1 / +9) is Err(9) / Err(88) / Err(88)" "98888" "$(mark 192)"
check "sock_accept(-1 / 1 / +9) is Err(9) / Err(88) / Err(88)" "98888" "$(mark 193)"
check "sock_connect(-1 / 1 / +9) is Err(9) / Err(88) / Err(88)" "98888" "$(mark 194)"
check "net_connect_nb(-1 / 1 / +9) is _NET_CONN_NB_ERR each (-1 -1 -1 -> -111)" "-111" "$(mark 195)"
check "_agnos_listen_start(-1 / 1 / +9) is -1 each" "-111" "$(mark 196)"
check "  and none of them issued a sock_listen#56, sock_accept#57 or sock_connect#47" "0 0 0" \
    "$(awk '$1 == "sc" && $2 == 999 && $3 == 190 { on = 1; next } $1 == "sc" && $2 == 999 && $3 == 199 { exit } on && $1 == "sc" && $2 == 56 { a++ } on && $1 == "sc" && $2 == 57 { b++ } on && $1 == "sc" && $2 == 47 { c++ } END { print a + 0, b + 0, c + 0 }' "$T/run.log")"
check "slots 7 and 1 keep their ports (8087, 8081) and listen ids (id 0, stored +1)" "808708081 11" "$(mark 197) $(mark 198)"

# ── axis 14 — the agnos build of the cx compiler, run whole (6.7.16) ──────────────────────────
# The tracer's cli mode: write#1 accepted and logged as `txt <fd> <bytes>`, an agnos-shaped open#7
# served read-only from the host, stdin fed from the tracer's own, mmap#27 done for real (the arena
# and heap exist), the child's fd-1 output copied to the tracer's fd 3, the tracer's environment
# handed down — so every run is under `env -i` (only what a row sets).
echo "axis 14 — the agnos cycc_cx compiles under the fake kernel (6.7.16):"
cxok=1
CYRIUS_TARGET_AGNOS=1 "$CC" < src/main_cx.cyr > "$T/cxag" 2> "$T/cxag.err" && chmod +x "$T/cxag" || {
    echo "  FAIL: the agnos cycc_cx did not build"; awk '/^error/ && n < 3 { print; n++ }' "$T/cxag.err"; fails=$((fails + 1)); cxok=0; }
"$CC" < src/main_cx.cyr > "$T/cxl" 2> "$T/cxl.err" && chmod +x "$T/cxl" \
    && "$CC" < programs/cxvm.cyr > "$T/cxvm" 2> "$T/cxvm.err" && chmod +x "$T/cxvm" || {
    echo "  FAIL: the Linux cycc_cx / cxvm did not build"; fails=$((fails + 1)); cxok=0; }
if [ "$cxok" = 1 ]; then
    check "C0 the agnos cycc_cx builds without a warning (its SYS_* are agnos's own)" "0" \
        "$(grep -c '^warning' "$T/cxag.err" || true)"
    printf 'var x = 7;\nsyscall(60, x);\n' > "$T/c7.cyr"
    env -i "$T/sct" "$T/cxag" cli < "$T/c7.cyr" > "$T/c1.log" 3> "$T/c1.cyx" 2>&1 || true
    env -i "$T/cxl" < "$T/c7.cyr" > "$T/c1l.cyx" 2> /dev/null
    vm=x; [ -s "$T/c1.cyx" ] && { vm=0; "$T/cxvm" < "$T/c1.cyx" > /dev/null 2>&1 || vm=$?; }
    same=no; [ -s "$T/c1.cyx" ] && cmp -s "$T/c1.cyx" "$T/c1l.cyx" && same=yes
    check "C1 it compiles \`var x = 7; syscall(60, x);\`: exit 0, no #9 / #11, the Linux cycc_cx's .cyx, 7 under cxvm" \
        "exit 0 | 0 | yes | 7" \
        "$(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c1.log") | $(awk '$1 == "sc" && ($2 == 9 || $2 == 11) { c++ } END { print c + 0 }' "$T/c1.log") | $same | $vm"
    env -i "$T/sct" "$T/cxag" clipp < "$T/c7.cyr" > "$T/c2.log" 2>&1 || true
    check "C2 a refused preprocessor buffer (mmap#27 of 24 MiB answers 0) is named: exit 1" \
        "txt 2 error: cannot map the preprocessor's 24 MiB source buffer| / exit 1" \
        "$(awk '$1 == "txt" && $2 == 2 { print; exit }' "$T/c2.log") / $(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c2.log")"
    # C10: the heap's first chunk refused (every 2 MiB mmap#27 answers 0; the 246 MiB arena is mapped
    # first) is named: lib/alloc_agnos.cyr's alloc_init answers 0 there, and the first vec_new faulted.
    env -i "$T/sct" "$T/cxag" clicl < "$T/c7.cyr" > "$T/c10.log" 2>&1 || true
    check "C10 a refused first heap chunk (mmap#27 of 2 MiB answers 0) is named, not a fault: exit 1" \
        "txt 2 error: cannot map the compiler's heap (agnos mmap refused it)| / exit 1" \
        "$(awk '$1 == "txt" && $2 == 2 { print; exit }' "$T/c10.log") / $(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c10.log")"
    # The flags come off the init stack (the tracer hands the child its arguments): agnos has no
    # /proc/self/cmdline. issues/archived/2026-10-19-cx-agnos-arm-reads-flags-from-proc-agnos-lacks.md
    env -i "$T/sct" "$T/cxag" cli --version < /dev/null > "$T/c3.log" 2>&1 || true
    check "C3 \`cycc_cx --version\` writes the version to fd 1 and exits 0, opening nothing" \
        "txt 1 $("$CC" --version | tr '\n' '|') / exit 0 / 0 open#7" \
        "$(awk '$1 == "txt" { print; exit }' "$T/c3.log") / $(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c3.log") / $(awk '$1 == "sc" && $2 == 7 { c++ } END { print c + 0 }' "$T/c3.log") open#7"
    printf 'var x = nope;\n' > "$T/c4.cyr"
    env -i "$T/sct" "$T/cxag" cli --syntax-only < "$T/c4.cyr" > "$T/c4.log" 3> /dev/null 2>&1 || true
    env -i "$T/sct" "$T/cxag" cli < "$T/c4.cyr" > "$T/c4n.log" 3> /dev/null 2>&1 || true
    check "C4 \`--syntax-only\` is seen: an unresolved name compiles (exit 0); without it, exit 1 naming it" \
        "exit 0 / exit 1 undefined variable 'nope'" \
        "$(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c4.log") / $(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c4n.log") $(awk '$1 == "txt" && $2 == 2 { sub(/^txt 2 /, ""); printf "%s", $0 }' "$T/c4n.log" | grep -o "undefined variable 'nope'")"
    # An include is opened in agnos's shape, open#7(name, namelen, flags) — the tracer serves it
    # from the host, relative to its own directory (here $T/inc).
    mkdir -p "$T/inc"
    printf 'fn seven(): i64 { return 7; }\n' > "$T/inc/inc7.cyr"
    printf 'include "inc7.cyr"\nsyscall(60, seven());\n' > "$T/inc/m.cyr"
    (cd "$T/inc" && env -i "$T/sct" "$T/cxag" cli < m.cyr > "$T/c5.log" 3> "$T/c5.cyx" 2>&1) || true
    vm=x; [ -s "$T/c5.cyx" ] && { vm=0; "$T/cxvm" < "$T/c5.cyx" > /dev/null 2>&1 || vm=$?; }
    # The include's open is the one naming 8 bytes ("inc7.cyr"): the pin-drift check's probe of
    # cyrius.cyml (11 bytes, absent here) comes first since 6.7.16. A Linux openat-shaped open
    # (`sc 7 -100 <ptr> 0 0`) names no length at all.
    check "C5 an include opens as agnos's open#7(name, namelen, 0): exit 0, the .cyx runs to 7" \
        "sc 7 8 0 | exit 0 | 7" \
        "$(awk '$1 == "sc" && $2 == 7 && $4 == 8 { print $1, $2, $4, $5; exit }' "$T/c5.log") | $(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c5.log") | $vm"
    # Its environment comes off the init stack too (the cli child gets the tracer's): CYRIUS_POISON
    # predefines the CYRIUS_POISON macro, so the program's #ifdef arm is taken (11), or not (22).
    printf '#ifdef CYRIUS_POISON\nsyscall(60, 11);\n#endif\nsyscall(60, 22);\n' > "$T/c6.cyr"
    env -i "$T/sct" "$T/cxag" cli < "$T/c6.cyr" > "$T/c6.log" 3> "$T/c6.cyx" 2>&1 || true
    env -i CYRIUS_POISON=1 "$T/sct" "$T/cxag" cli < "$T/c6.cyr" > "$T/c6p.log" 3> "$T/c6p.cyx" 2>&1 || true
    v0=x; [ -s "$T/c6.cyx" ] && { v0=0; "$T/cxvm" < "$T/c6.cyx" > /dev/null 2>&1 || v0=$?; }
    v1=x; [ -s "$T/c6p.cyx" ] && { v1=0; "$T/cxvm" < "$T/c6p.cyx" > /dev/null 2>&1 || v1=$?; }
    check "C6 it reads its environment: unset -> 22, CYRIUS_POISON=1 -> 11 (the knob's predefine)" "22 11" "$v0 $v1"
    # C9: the envp walk is bounded at 256 entries on agnos, as lib/args_agnos.cyr's reader — it runs
    # for every CYRIUS_* read, and an unterminated envp was walked until it faulted. The knob after
    # 300 other entries reads as unset (22), with no fault; after 200, it is seen (11).
    f300=$(i=0; while [ "$i" -lt 300 ]; do printf 'CYF%d=x ' "$i"; i=$((i + 1)); done)
    f200=$(i=0; while [ "$i" -lt 200 ]; do printf 'CYF%d=x ' "$i"; i=$((i + 1)); done)
    # shellcheck disable=SC2086
    env -i $f300 CYRIUS_POISON=1 "$T/sct" "$T/cxag" cli < "$T/c6.cyr" > "$T/c9.log" 3> "$T/c9.cyx" 2>&1 || true
    # shellcheck disable=SC2086
    env -i $f200 CYRIUS_POISON=1 "$T/sct" "$T/cxag" cli < "$T/c6.cyr" > "$T/c9b.log" 3> "$T/c9b.cyx" 2>&1 || true
    v2=x; [ -s "$T/c9.cyx" ] && { v2=0; "$T/cxvm" < "$T/c9.cyx" > /dev/null 2>&1 || v2=$?; }
    v3=x; [ -s "$T/c9b.cyx" ] && { v3=0; "$T/cxvm" < "$T/c9b.cyx" > /dev/null 2>&1 || v3=$?; }
    check "C9 the envp walk stops at 256 entries: the knob after 300 others unset (22, exit 0), after 200 seen (11)" \
        "22 exit 0 | 11" \
        "$v2 $(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c9.log") | $v3"
    # C8: the pin-drift check runs on agnos too — 6.7.12's D5 makes it the pin contract on every
    # host, and the agnos cycc_cx had no arm, so CYRIUS_STRICT_PIN / CYRIUS_NO_WARN_PIN_DRIFT were
    # dead there. A cyrius.cyml pinning 0.0.1 in the directory: the warning on fd 2 and exit 0; with
    # CYRIUS_STRICT_PIN=1 exit 1 naming the drift; with CYRIUS_NO_WARN_PIN_DRIFT=1 silent, exit 0.
    mkdir -p "$T/pin"
    printf '[package]\nname = "p"\ncyrius = "0.0.1"\n' > "$T/pin/cyrius.cyml"
    (cd "$T/pin" && env -i "$T/sct" "$T/cxag" cli < "$T/c7.cyr" > "$T/c8.log" 3> /dev/null 2>&1) || true
    (cd "$T/pin" && env -i CYRIUS_STRICT_PIN=1 "$T/sct" "$T/cxag" cli < "$T/c7.cyr" > "$T/c8s.log" 3> /dev/null 2>&1) || true
    (cd "$T/pin" && env -i CYRIUS_NO_WARN_PIN_DRIFT=1 "$T/sct" "$T/cxag" cli < "$T/c7.cyr" > "$T/c8n.log" 3> /dev/null 2>&1) || true
    pdv=$("$CC" --version | sed 's/^cycc //')
    check "C8 a drifted cyrius.cyml pin on agnos: warned (exit 0); CYRIUS_STRICT_PIN=1 -> exit 1 naming it; CYRIUS_NO_WARN_PIN_DRIFT=1 -> silent" \
        "warning: cyrius.cyml pins 0.0.1 but cycc is $pdv / exit 0 | error: cyrius.cyml pins 0.0.1 but cycc is $pdv / exit 1 | 0 / exit 0" \
        "$(awk '$1 == "txt" && $2 == 2 { sub(/^txt 2 /, ""); printf "%s", $0 }' "$T/c8.log" | grep -o "^warning: cyrius.cyml pins 0.0.1 but cycc is [^ ]*") / $(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c8.log") | $(awk '$1 == "txt" && $2 == 2 { sub(/^txt 2 /, ""); printf "%s", $0 }' "$T/c8s.log" | grep -o "^error: cyrius.cyml pins 0.0.1 but cycc is [^ ]*") / $(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c8s.log") | $(grep -c 'pins 0.0.1' "$T/c8n.log" || true) / $(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c8n.log")"
    # C11 (6.7.21's a44): the output knobs are read from the RUNNING compiler's environment — CYRIUS_TARGET_AGNOS=1
    # chose how this cycc_cx was built (the host cycc's), and the built one, run with it, refuses it as every cx
    # build does: exit 1, the one line on fd 2, no .cyx on fd 3, before the arena (no mmap#27). `=0` names nothing:
    # the Linux cycc_cx's .cyx. It read none of them and wrote its plain .cyx, exit 0.
    c11=""
    for kv in CYRIUS_TARGET_AGNOS=1 CYRIUS_TARGET_WIN=1 CYRIUS_MACHO_ARM=1 CYRIUS_PIE=1 CYRIUS_KERNEL=1 --pie; do
        case $kv in
            --pie) env -i "$T/sct" "$T/cxag" cli --pie < "$T/c7.cyr" > "$T/c11.log" 3> "$T/c11.cyx" 2>&1 || true ;;
            *) env -i "$kv" "$T/sct" "$T/cxag" cli < "$T/c7.cyr" > "$T/c11.log" 3> "$T/c11.cyx" 2>&1 || true ;;
        esac
        c11="$c11$(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c11.log") $(awk '$1 == "sc" && $2 == 27 { c++ } END { print c + 0 }' "$T/c11.log")#27 $(wc -c < "$T/c11.cyx" | tr -d ' ')B $(awk '$1 == "txt" && $2 == 2 { sub(/^txt 2 /, ""); printf "%s", $0 }' "$T/c11.log" | tr '\n' '|')"
    done
    cxt=" requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_cx."
    cxp=" select two emit targets (PIE names an ELF output, and a .cyx is none); set one"
    check "C11 the agnos cycc_cx refuses CYRIUS_TARGET_AGNOS=1 / _WIN=1 / CYRIUS_MACHO_ARM=1 / CYRIUS_PIE=1 / CYRIUS_KERNEL=1 / --pie from its own environment and argv (6.7.21's a44): exit 1, no mmap#27, no .cyx, the line" \
        "exit 1 0#27 0B error: CYRIUS_TARGET_AGNOS=1$cxt|exit 1 0#27 0B error: CYRIUS_TARGET_WIN=1$cxt|exit 1 0#27 0B error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend. Use ./build/cycc_aarch64, not ./build/cycc_cx.|exit 1 0#27 0B error: the cx bytecode output and CYRIUS_PIE=1$cxp|exit 1 0#27 0B error: \`kernel;\` is not supported by the cx bytecode backend (a .cyx is a cxvm program; there is no kernel image or shared object to emit)|exit 1 0#27 0B error: the cx bytecode output and --pie$cxp|" \
        "$c11"
    env -i CYRIUS_TARGET_AGNOS=0 CYRIUS_PIE=0 CYRIUS_KERNEL=0 "$T/sct" "$T/cxag" cli < "$T/c7.cyr" > "$T/c11z.log" 3> "$T/c11z.cyx" 2>&1 || true
    same=no; [ -s "$T/c11z.cyx" ] && cmp -s "$T/c11z.cyx" "$T/c1l.cyx" && same=yes
    check "C11 the knobs =0 name nothing: exit 0, the Linux cycc_cx's .cyx" "exit 0 | yes" \
        "$(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/c11z.log") | $same"
fi
# ── axis 14, C7 — src/main.cyr built for agnos: the native agnos cycc (6.7.20) ──────────────────
# issues/archived/2026-12-10-agnos-native-cycc-asks-brk-for-its-arena.md. Its arena was brk — agnos's 12 is
# sync(), which answers 0 — so every run stopped at "cannot map the 246 MiB compiler arena (brk
# refused it…)", exit 1; it is mmap#27 now, as main_cx.cyr's. And _cmdline_read answered 0 on agnos
# (no /proc), so every flag was ignored; it copies argv off the init stack now, and each flag gives
# the Linux cycc's answer and output. Run under the cli mode, from $T/m7 (its include and its
# cyrius.cyml probe are served from there); the Linux cycc ($CC) is the reference.
echo "axis 14, C7 — src/main.cyr built for agnos compiles under the fake kernel (6.7.20):"
if CYRIUS_TARGET_AGNOS=1 "$CC" < src/main.cyr > "$T/mag" 2> "$T/mag.err"; then
    chmod +x "$T/mag"
    x7() { awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$1"; }
    e7() { awk '$1 == "txt" && $2 == 2 { sub(/^txt 2 /, ""); printf "%s", $0 }' "$1"; }
    ag7() { _l=$1; _o=$2; shift 2; (cd "$T/m7" && env -i "$T/sct" "$T/mag" "$@" > "$T/$_l" 3> "$_o" 2>&1) || true; }
    li7() { (cd "$T/m7" && env -i "$CC" "$@" 2> /dev/null); }
    mkdir -p "$T/m7"
    printf 'var x = 7;\nsyscall(60, x);\n' > "$T/m7/c7.cyr"
    printf 'var x = nope;\n' > "$T/m7/c4.cyr"
    printf 'fn f(): i64 { return g(); }\nsyscall(60, f());\n' > "$T/m7/undef.cyr"
    printf 'pub fn dup(): i64 { return 1; }\n' > "$T/m7/a.cyr"
    printf 'include "a.cyr"\npub fn dup(): i64 { return 2; }\nsyscall(60, dup());\n' > "$T/m7/dup.cyr"
    check "C7 main.cyr for agnos builds without a warning (no SYS_BRK there: its 12 is sync)" "0" \
        "$(grep -c '^warning' "$T/mag.err" || true)"
    ag7 c7a.log /dev/null cli --version < /dev/null
    check "C7a \`cycc --version\` writes the version to fd 1 and exits 0, opening nothing; its first call copies argv (mmap#27, 2 MiB)" \
        "txt 1 $("$CC" --version | tr '\n' '|') / exit 0 / 0 open#7 / sc 27 2097152" \
        "$(awk '$1 == "txt" { print; exit }' "$T/c7a.log") / $(x7 "$T/c7a.log") / $(awk '$1 == "sc" && $2 == 7 { c++ } END { print c + 0 }' "$T/c7a.log") open#7 / $(awk '$1 == "sc" { print $1, $2, $3; exit }' "$T/c7a.log")"
    ag7 c7b.log "$T/c7b.out" cli < "$T/m7/c7.cyr"
    li7 < "$T/m7/c7.cyr" > "$T/c7bl.out"
    vm=x; [ -s "$T/c7b.out" ] && { chmod +x "$T/c7b.out"; vm=0; "$T/c7b.out" || vm=$?; }
    same=no; [ -s "$T/c7b.out" ] && cmp -s "$T/c7b.out" "$T/c7bl.out" && same=yes
    check "C7b it compiles \`var x = 7; syscall(60, x);\`: exit 0, no #9 / #11 / #12, the Linux cycc's bytes, runs to 7" \
        "exit 0 | 0 | yes | 7" \
        "$(x7 "$T/c7b.log") | $(awk '$1 == "sc" && ($2 == 9 || $2 == 11 || $2 == 12) { c++ } END { print c + 0 }' "$T/c7b.log") | $same | $vm"
    ag7 c7c.log /dev/null cli --syntax-only < "$T/m7/c4.cyr"
    ag7 c7cn.log /dev/null cli < "$T/m7/c4.cyr"
    check "C7c \`--syntax-only\` is seen: an unresolved name compiles (exit 0); without it, exit 1 naming it" \
        "exit 0 / exit 1 undefined variable 'nope'" \
        "$(x7 "$T/c7c.log") / $(x7 "$T/c7cn.log") $(e7 "$T/c7cn.log" | grep -o "undefined variable 'nope'")"
    ag7 c7d.log "$T/c7d.out" cli --allow-undef < "$T/m7/undef.cyr"
    li7 --allow-undef < "$T/m7/undef.cyr" > "$T/c7dl.out"
    ag7 c7dn.log /dev/null cli < "$T/m7/undef.cyr"
    same=no; [ -s "$T/c7d.out" ] && cmp -s "$T/c7d.out" "$T/c7dl.out" && same=yes
    check "C7d \`--allow-undef\` is seen: a reachable undefined fn builds (exit 0, the Linux cycc's bytes); without it, exit 1 refusing" \
        "exit 0 yes / exit 1 1" \
        "$(x7 "$T/c7d.log") $same / $(x7 "$T/c7dn.log") $(e7 "$T/c7dn.log" | grep -c 'pass --allow-undef to downgrade')"
    ag7 c7e.log /dev/null cli --strict < "$T/m7/dup.cyr"
    ag7 c7en.log "$T/c7en.out" cli < "$T/m7/dup.cyr"
    li7 < "$T/m7/dup.cyr" > "$T/c7enl.out"
    same=no; [ -s "$T/c7en.out" ] && cmp -s "$T/c7en.out" "$T/c7enl.out" && same=yes
    check "C7e \`--strict\` is seen: one public fn in two files is refused (exit 1); without it, exit 0 and the Linux cycc's bytes" \
        "exit 1 1 / exit 0 yes" \
        "$(x7 "$T/c7e.log") $(e7 "$T/c7e.log" | grep -c 'under --strict two files may not define one public fn') / $(x7 "$T/c7en.log") $same"
    ag7 c7f.log "$T/c7f.out" cli --pie < "$T/m7/c7.cyr"
    li7 --pie < "$T/m7/c7.cyr" > "$T/c7fl.out"
    same=no; [ -s "$T/c7f.out" ] && cmp -s "$T/c7f.out" "$T/c7fl.out" && same=yes
    check "C7f \`--pie\` is seen: exit 0, the Linux cycc's --pie bytes (e_type ET_DYN)" \
        "exit 0 yes 3" \
        "$(x7 "$T/c7f.log") $same $(od -An -tu2 -j16 -N2 "$T/c7f.out" 2> /dev/null | tr -d ' ')"
    # C7j: the TypeScript modes, from stdin and with their input named after the flag. The named file
    # opens in agnos's shape, open#7(name, namelen, flags) (READFILE's _rf_open): the openat shape
    # (`sc 7 -100 <ptr> 0 0`) named no file there, so every `<flag> <file>` was "cannot open".
    printf 'let x: number = 1;\nfunction f(a: number): number { return a + 1; }\n' > "$T/m7/t.ts"
    tsr=""
    for fl in --lex-ts --parse-ts --emit-js; do
        ag7 c7j.log "$T/c7j.out" cli "$fl" t.ts < /dev/null
        lrc=0; li7 "$fl" t.ts < /dev/null > "$T/c7jl.out" || lrc=$?
        same=no; cmp -s "$T/c7j.out" "$T/c7jl.out" && same=yes
        tsr="$tsr$fl $(x7 "$T/c7j.log") $same ($lrc); "
    done
    ag7 c7js.log "$T/c7js.out" cli --emit-js < "$T/m7/t.ts"
    li7 --emit-js < "$T/m7/t.ts" > "$T/c7jsl.out"
    same=no; [ -s "$T/c7js.out" ] && cmp -s "$T/c7js.out" "$T/c7jsl.out" && same=yes
    ag7 c7jm.log /dev/null cli --parse-ts nofile.ts < /dev/null
    check "C7j --lex-ts / --parse-ts / --emit-js <file> and --emit-js < stdin give the Linux cycc's exit and bytes; a missing file is named" \
        "--lex-ts exit 0 yes (0); --parse-ts exit 0 yes (0); --emit-js exit 0 yes (0); | stdin exit 0 yes | error: cannot open 'nofile.ts'| / exit 1" \
        "$tsr| stdin $(x7 "$T/c7js.log") $same | $(e7 "$T/c7jm.log") / $(x7 "$T/c7jm.log")"
    # C7g: the copy keeps the /proc reader's bound — a line of 2097151 bytes (argv[0] and every NUL
    # counted) is read, one of 2097152 is refused by name. A line that long needs a stack rlimit
    # past 8 MiB (Linux caps argv at a quarter of it), so the run raises it in its own subshell.
    A7=$(head -c 131000 /dev/zero | tr '\0' a)
    big7() {   # big7 <log> <bytes>: run `cli <args>` on a command line of exactly <bytes> bytes
        _bl=$1
        _lp=$(printf '%s' "$T/mag" | wc -c)
        _rest=$(($2 - _lp - 2))
        _n=$((_rest / 131001))
        _tl=$(head -c $((_rest - _n * 131001)) /dev/zero | tr '\0' b)
        set --
        _i=0; while [ "$_i" -lt "$_n" ]; do set -- "$@" "$A7"; _i=$((_i + 1)); done
        (ulimit -s 65536 && cd "$T/m7" && env -i "$T/sct" "$T/mag" cli "$@" "$_tl" < c7.cyr > "$T/$_bl" 3> /dev/null 2>&1) || true
    }
    if (ulimit -s 65536) 2> /dev/null; then
        big7 c7g1.log 2097151
        big7 c7g2.log 2097152
        check "C7g a command line of 2097151 bytes is read (exit 0); one of 2097152 is refused by name (exit 1)" \
            "exit 0 / error: the command line is longer than 2097151 bytes (agnos's argv is copied whole off its init stack; a cut copy is never scanned)| / exit 1" \
            "$(x7 "$T/c7g1.log") / $(e7 "$T/c7g2.log") / $(x7 "$T/c7g2.log")"
    else
        echo "  SKIP (named): C7g — this shell cannot raise its stack rlimit to 64 MiB (hard limit $(ulimit -Hs)), so no 2 MiB command line can be passed"; skips=$((skips + 1))
    fi
    # C7h / C7i: a refused mapping is named, never a fault — the arena (the mode's 246 MiB mmap#27
    # answers 0) and the command-line copy (its 2 MiB mmap#27, the first call, answers 0).
    ag7 c7h.log /dev/null cliar < "$T/m7/c7.cyr"
    check "C7h a refused arena (mmap#27 of 246 MiB answers 0) is named: exit 1" \
        "error: cannot map the 246 MiB compiler arena (agnos mmap refused it)| / exit 1" \
        "$(e7 "$T/c7h.log") / $(x7 "$T/c7h.log")"
    ag7 c7i.log /dev/null clicl --version < /dev/null
    check "C7i a refused command-line copy (mmap#27 of 2 MiB answers 0) is named: exit 1" \
        "error: cannot map 2 MiB to copy the command line (agnos's argv is copied whole off its init stack; a cut copy is never scanned)| / exit 1" \
        "$(e7 "$T/c7i.log") / $(x7 "$T/c7i.log")"
    # C7l: the whole compiler on agnos — the agnos cycc, run with CYRIUS_TARGET_AGNOS=1, compiles
    # src/main.cyr (its ~100 includes opened through agnos's open#7, served from the tree) to its own
    # bytes, the ones the Linux cycc builds for agnos: the agnos self-host fixpoint. (~10 s: the
    # tracer copies every source byte into the child.) 6.8.8: with CYRIUS_FZ=1 (agnos_written_fns.sh) $T/mag is the
    # compiler that the pass wrote, and what it writes itself, without the switch, is the plain one.
    self="$T/mag"
    if [ "${CYRIUS_FZ:-0}" != 0 ]; then self="$T/magp"; CYRIUS_FZ=0 CYRIUS_TARGET_AGNOS=1 "$CC" < src/main.cyr > "$self" 2> /dev/null || true; fi
    (env -i CYRIUS_TARGET_AGNOS=1 "$T/sct" "$T/mag" cli < src/main.cyr > "$T/c7l.log" 3> "$T/c7l.out" 2>&1) || true
    same=no; [ -s "$T/c7l.out" ] && cmp -s "$T/c7l.out" "$self" && same=yes
    check "C7l the agnos cycc compiles src/main.cyr for agnos to its own bytes (the agnos self-host fixpoint)" \
        "exit 0 yes" "$(x7 "$T/c7l.log") $same"
    # C7k: with no argument nothing is copied, so the first 2 MiB mmap#27 is the heap's first chunk
    # (lib/alloc_agnos.cyr's alloc_init answers 0 for it; the driver refuses that by name).
    ag7 c7k.log /dev/null clicl < "$T/m7/c7.cyr"
    check "C7k a refused first heap chunk (mmap#27 of 2 MiB answers 0) is named, not a fault: exit 1" \
        "error: cannot map the compiler's heap (agnos mmap refused it)| / exit 1" \
        "$(e7 "$T/c7k.log") / $(x7 "$T/c7k.log")"
    # C7m: the CYRIUS_SYMS dump opens its file in agnos's open#7(name, namelen, flags) shape, flags
    # AO_WRONLY | AO_CREAT | AO_TRUNC = 0x301 (769): the openat shape (`sc 7 -100 <ptr> 577 420`)
    # named no file there, so no dump was written and nothing said so. The tracer opens a name
    # read-only, so syms.txt is made first; its write#1s on the fd it answers are logged (`txt <fd>`),
    # and they spell the Linux cycc's dump of the same program, byte for byte.
    printf 'fn seven(): i64 { return 7; }\nfn eight(): i64 { return 8; }\nsyscall(60, seven() + eight());\n' > "$T/m7/syms.cyr"
    : > "$T/m7/syms.txt"
    (cd "$T/m7" && env -i CYRIUS_SYMS=syms.txt "$T/sct" "$T/mag" cli < syms.cyr > "$T/c7m.log" 3> /dev/null 2>&1) || true
    (cd "$T/m7" && env -i CYRIUS_SYMS="$T/c7ml.syms" "$CC" < syms.cyr > /dev/null 2>&1) || true
    mfd=$(awk '$1 == "sc" && $2 == 7 && $4 == 8 && $5 == 769 { on = 1; next } on && $1 == "sc" && $2 == 1 && $3 >= 3 { print $3; exit }' "$T/c7m.log")
    mdump=$(awk -v f="${mfd:-x}" '$1 == "txt" && $2 == f { sub(/^txt [0-9]+ /, ""); printf "%s", $0 }' "$T/c7m.log")
    mwant=$(tr '\n' '|' < "$T/c7ml.syms" 2> /dev/null)
    same=no; [ -n "$mwant" ] && [ "$mdump" = "$mwant" ] && same=yes
    check "C7m CYRIUS_SYMS=syms.txt opens the dump as open#7(name, 8, 0x301), never in openat's shape, and writes the Linux cycc's dump; exit 0" \
        "1 / 0 / yes / exit 0" \
        "$(awk '$1 == "sc" && $2 == 7 && $4 == 8 && $5 == 769 { c++ } END { print c + 0 }' "$T/c7m.log") / $(awk '$1 == "sc" && $2 == 7 && $3 == -100 { c++ } END { print c + 0 }' "$T/c7m.log") / $same / $(x7 "$T/c7m.log")"
else
    echo "  FAIL: src/main.cyr did not build for agnos"; grep -E '^error' "$T/mag.err" | head -3; fails=$((fails + 1))
fi

# ── axis 15 — a regex search after alloc_reset() writes only its own program on agnos (6.7.19) ──
# The matcher's memo came from alloc(), so a reset reissued it and every later search wrote its
# thread lists into the program's memory. 6.7.19 took it again after a reset
# (lib/alloc_agnos.cyr's `_agnos_heap_resets`); since 6.7.22 there is no memo: the buffers are in
# the compiled program, and a match takes no memory. R1:
# the agnos build of tests/tcyr/crossos/regex_survives_alloc_reset.tcyr, run whole under the cli
# mode (its mmap#27 done for real), passes every row and exits 0. Mutants measured: lib/regex.cyr at
# 9bbe2b32f -> 14 passed, 2 failed (R2 / R3: planted words changed), exit 2 (R1 FAIL).
echo "axis 15 — a regex search after alloc_reset() writes only its own program on agnos (6.7.19, 6.7.22):"
rsrc=tests/tcyr/crossos/regex_survives_alloc_reset.tcyr
rn=$(grep -cE '^[[:space:]]*assert(_[a-z]+)?\(' "$rsrc")
if [ "$rn" -lt 17 ]; then
    echo "  FAIL: only $rn assertions in $rsrc (floor 17)"; fails=$((fails + 1))
elif CYRIUS_TARGET_AGNOS=1 "$CC" < "$rsrc" > "$T/rsr" 2> "$T/rsr.err"; then
    chmod +x "$T/rsr"
    env -i "$T/sct" "$T/rsr" cli > "$T/rsr.log" 3> "$T/rsr.out" 2>&1
    check "R1 regex_survives_alloc_reset.tcyr on agnos: every row passes, exit 0" \
        "$rn passed, 0 failed ($rn total) / exit 0" \
        "$(tail -1 "$T/rsr.out") / $(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/rsr.log")"
else
    echo "  FAIL: $rsrc did not build for agnos"; grep -E '^error' "$T/rsr.err" | head -3; fails=$((fails + 1))
fi

# ── axis 16 — the agnos wrappers with no route decline with -38 (6.7.20's a5) ──────────────────
# agnos has no fstat-by-fd number and no access(2). Through 6.7.19 `sys_fstat` and `sys_access`
# answered -1 — EPERM, "not permitted" — while the same peer's other wrappers with no route
# (sys_fstatat, sys_ioctl, sys_ppoll, the mount API, the xattr family …) answered -38 and the guide
# said -38 on agnos. S1: the filed repro verbatim, and its sys_access shape, run under the fake
# kernel to exit 38 with no kernel call before the exit. S2: the agnos build of
# tests/tcyr/crossos/agnos_unrouted_stubs_answer_enosys.tcyr, run whole under the cli mode, passes
# every row. S3: every peer fn whose whole body is one `return 0 - N;` answers N = 38 (a floor of
# 40 such stubs keeps the census from reading an empty match as green), so a new stub cannot copy a
# -1 neighbour. Mutants measured: the 6.7.19 peer (both stubs at -1) -> S1 both exit 1, S2 3 passed /
# 6 failed (each "got -1, expected -38"), S3 names sys_fstat and sys_access (S1 S1b S2 S3 FAIL);
# sys_chdir alone at -1 -> S3 names it.
echo "axis 16 — the agnos wrappers with no route decline with -38 (6.7.20's a5):"
printf 'include "lib/syscalls.cyr"\nvar st[256];\nvar r = sys_fstat(0, &st);\nsyscall(SYS_EXIT, 0 - r);\n' > "$T/s1.cyr"
printf 'include "lib/syscalls.cyr"\nvar r = sys_access("/nonexistent", 0);\nsyscall(SYS_EXIT, 0 - r);\n' > "$T/s1b.cyr"
for s in s1 s1b; do
    sl=S1; sw=sys_fstat
    [ "$s" = s1b ] && sl=S1b && sw=sys_access
    if CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/$s.cyr" > "$T/$s.bin" 2> "$T/$s.err"; then
        chmod +x "$T/$s.bin"
        "$T/sct" "$T/$s.bin" plain > "$T/$s.log" 2>&1 || true
        check "$sl the filed repro ($sw) exits 38, with no kernel call before its exit" \
            "exit 38 / 0" \
            "$(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/$s.log") / $(awk '$1 == "sc" && $2 != 0 { c++ } END { print c + 0 }' "$T/$s.log")"
    else
        echo "  FAIL: the $sl repro did not build for agnos"; grep -E '^error' "$T/$s.err" | head -3; fails=$((fails + 1))
    fi
done
usrc=tests/tcyr/crossos/agnos_unrouted_stubs_answer_enosys.tcyr
un=$(awk '/^#ifdef CYRIUS_TARGET_AGNOS/ { on = 1; next } on && /^#endif/ { exit } on && /^assert(_[a-z]+)?\(/ { c++ } END { print c + 0 }' "$usrc")
if [ "$un" -lt 9 ]; then
    echo "  FAIL: only $un agnos assertions in $usrc (floor 9)"; fails=$((fails + 1))
elif CYRIUS_TARGET_AGNOS=1 "$CC" < "$usrc" > "$T/uns" 2> "$T/uns.err"; then
    chmod +x "$T/uns"
    env -i "$T/sct" "$T/uns" cli > "$T/uns.log" 3> "$T/uns.out" 2>&1
    check "S2 agnos_unrouted_stubs_answer_enosys.tcyr on agnos: every row passes, exit 0" \
        "$un passed, 0 failed ($un total) / exit 0" \
        "$(tail -1 "$T/uns.out") / $(awk '$1 == "exit" { print "exit", $2 } $1 == "signal" { print "signal", $2 }' "$T/uns.log")"
else
    echo "  FAIL: $usrc did not build for agnos"; grep -E '^error' "$T/uns.err" | head -3; fails=$((fails + 1))
fi
# "name N" for every peer fn whose whole body (comments and blank lines aside) is `return 0 - N;`.
awk '
function flush() {
    if (name != "" && nstmt == 1 && stmt ~ /^return 0 *- *[0-9]+;$/) {
        v = stmt; sub(/^return 0 *- */, "", v); sub(/;$/, "", v); print name, v
    }
    name = ""; nstmt = 0; stmt = ""; infn = 0
}
/^fn [A-Za-z_0-9]+\(/ {
    flush(); name = $2; sub(/\(.*/, "", name)
    line = $0; sub(/^[^{]*\{/, "", line); sub(/#.*/, "", line)
    if (line ~ /\}[[:space:]]*$/) {
        sub(/\}[[:space:]]*$/, "", line); gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
        if (line != "") { nstmt = 1; stmt = line }
        flush(); next
    }
    infn = 1; next
}
infn && /^\}/ { flush(); next }
infn { line = $0; sub(/#.*/, "", line); gsub(/^[[:space:]]+|[[:space:]]+$/, "", line); if (line != "") { nstmt++; stmt = line } }
' lib/syscalls_x86_64_agnos.cyr > "$T/stubs.txt"
s38=$(awk '$2 == 38 { c++ } END { print c + 0 }' "$T/stubs.txt")
sbad=$(awk '$2 != 38 { printf "%s%s=-%s", s, $1, $2; s = " " }' "$T/stubs.txt")
check "S3 every constant-negative agnos stub answers -38 (floor 40; $s38 found)" \
    "ok" "$([ "$s38" -ge 40 ] && [ -z "$sbad" ] && echo ok || echo "${sbad:-only $s38 stubs at -38}")"

# ── axis 17 — power_source#114 and the once-per-process kernel probe (agnos 1.57.18; 6.7.22) ─────
# The word comes back whole (the state is its low byte, the flags ride above it), and the peer's
# question "is this 1.57.18 or later?" is one #114 however often it is asked. Only a live agnos
# kernel answers a real machine's word: not run (no agnos host).
echo "axis 17 — sys_power_source is #114 and its word comes back whole; its sign is the kernel probe, asked once (6.7.22):"
cat > "$T/a17.cyr" <<'EOF'
fn f7(a, b, c, d, e, f, g): i64 { return a + g; }
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 200, 0);
syscall(999, 201, sys_power_source());
syscall(999, 202, syscall(114));
syscall(999, 203, 0);
var k1 = _agnos_has_1718();
var k2 = _agnos_has_1718();
syscall(999, 204, k1 * 10 + k2);
syscall(999, 205, PSRC_MAINS * 10 + PSRC_BATTERY + PSRC_UNKNOWN);
syscall(999, 206, PSRC_F_TABLES | PSRC_F_BATTERY | PSRC_F_PRESENT | PSRC_F_AC | PSRC_F_INFERRED | PSRC_F_MALFORMED);
syscall(999, 207, PSRC_F_TABLES | PSRC_F_INFERRED | PSRC_MAINS);
sys_exit(0);
EOF
run "$T/a17.cyr" k1718
check "sys_power_source() is one #114 with a4 = 0 and returns the kernel's word whole (0x1101)" "1 0 4353" \
    "$(between 200 114) $(after 200 114 | awk '{ print $4 }') $(mark 201)"
check "  a raw syscall(114) answers the same word (the filed repro)" "4353" "$(mark 202)"
check "a 1.57.18 kernel is one, and two asks issue ONE #114" "11 1" "$(mark 204) $(between 203 114)"
check "PSRC_MAINS = 1, PSRC_BATTERY = 2, PSRC_UNKNOWN = 0" "12" "$(mark 205)"
check "the six PSRC_F_* bits are 0x100 - 0x2000; TABLES | INFERRED | MAINS is 0x1101" "16128 4353" "$(mark 206) $(mark 207)"
run "$T/a17.cyr" plain
check "a kernel before 1.57.18: sys_power_source() is -1, and the probe says no, also asked once" "-1 0 1" \
    "$(mark 201) $(mark 204) $(between 203 114)"

# ── axis 18 — a terminal channel's window size, #97's WINSZ ops (agnos 1.57.17; 6.7.22) ─────────
# Each call runs straight after a 7-argument call, which leaves rdx = 3 and r10 = 5: the selector (a3)
# and a4 must be the wrapper's own. A field that does not fit its 16 bits is refused before the kernel. The stored size, the SIGWINCH and the
# -1 for an end that is no terminal only a live agnos kernel can show: not run (no agnos host).
echo "axis 18 — sys_chan_winsz_set packs (xpix, ypix, cols, rows); sys_chan_winsz / _px select with a3 (6.7.22):"
cat > "$T/a18.cyr" <<'EOF'
fn f7(a, b, c, d, e, f, g): i64 { return a + g; }
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 210, 0);
sys_chan_winsz_set(3, 80, 24, 0, 0);
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 211, 0);
sys_chan_winsz_set(3, 80, 24, 640, 480);
syscall(999, 212, (640 << 48) | (480 << 32) | (80 << 16) | 24);
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 213, 0);
sys_chan_winsz(7);
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 214, 0);
sys_chan_winsz_px(7);
syscall(999, 215, 0);
sys_chan_winsz_set(3, 65535, 65535, 65535, 65535);
syscall(999, 216, 0);
var bad = 0;
if (sys_chan_winsz_set(3, 65536, 24, 0, 0) != 0 - 6) { bad = bad + 1; }
if (sys_chan_winsz_set(3, 80, 65536, 0, 0) != 0 - 6) { bad = bad + 10; }
if (sys_chan_winsz_set(3, 80, 24, 65536, 0) != 0 - 6) { bad = bad + 100; }
if (sys_chan_winsz_set(3, 80, 24, 0, 65536) != 0 - 6) { bad = bad + 1000; }
if (sys_chan_winsz_set(3, 0 - 1, 24, 0, 0) != 0 - 6) { bad = bad + 10000; }
if (sys_chan_winsz_set(3, 80, 0 - 1, 0, 0) != 0 - 6) { bad = bad + 100000; }
if (sys_chan_winsz_set(3, 80, 24, 0 - 1, 0) != 0 - 6) { bad = bad + 1000000; }
if (sys_chan_winsz_set(3, 80, 24, 0, 0 - 1) != 0 - 6) { bad = bad + 10000000; }
syscall(999, 217, bad);
sys_exit(0);
EOF
run "$T/a18.cyr" plain
check "sys_chan_winsz_set(3, 80, 24, 0, 0) is #97(6, 3, 5242904, 0)" "6 3 5242904 0" "$(after 210 97)"
check "with pixels the word is (xpix << 48) | (ypix << 32) | (cols << 16) | rows" "6 3 $(mark 212) 0" "$(after 211 97)"
check "  which is 180146046684364824 for 640x480 and 80x24" "180146046684364824" "$(mark 212)"
check "sys_chan_winsz(7) is #97(7, 7, 0, 0): the grid" "7 7 0 0" "$(after 213 97)"
check "sys_chan_winsz_px(7) is #97(7, 7, 1, 0): the pixels" "7 7 1 0" "$(after 214 97)"
check "the largest size, 65535 in all four fields, reaches the kernel whole" "6 3 -1 0" "$(after 215 97)"
check "any of the four fields at 65536 or -1 answers -6 (-CH_E_ARG), with no #97" "0 0" "$(mark 217) $(between 216 97)"

# ── axis 19 — chdir#112 and getcwd#113 (agnos 1.57.18; 6.7.22) ───────────────────────────────────
# D1 is the filed repro: its body as filed, with the one line it needs and the stdlib does not have
# (`exit`). Its exit 0 here is the fake kernel's answers; on the live kernel it is not run (no agnos
# host), nor is what the working directory does to a later relative path.
echo "axis 19 — sys_chdir passes the path and its length, sys_getcwd (buf, size); -38 on a kernel without them (6.7.22):"
cat > "$T/a19.cyr" <<'EOF'
fn f7(a, b, c, d, e, f, g): i64 { return a + g; }
var b[512];
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 220, "/etc");
syscall(999, 221, sys_chdir("/etc"));
syscall(999, 222, &b);
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 223, sys_getcwd(&b, 4096));
syscall(999, 224, load64(&b));
syscall(999, 225, sys_getcwd(&b, 4));
syscall(999, 226, sys_chdir(""));
syscall(999, 227, SYS_CHDIR * 1000 + SYS_GETCWD);
syscall(999, 228, sys_chdir(0));
syscall(999, 229, sys_fchdir(3));
sys_exit(0);
EOF
run "$T/a19.cyr" k1718
check "sys_chdir(\"/etc\") is #112(path, 4, 0, 0) after a 7-argument call, and answers 0" "$(mark 220) 4 0 0 / 0" "$(after 220 112) / $(mark 221)"
check "sys_getcwd(b, 4096) is #113(b, 4096, 0, 0): 4, and \"/etc\" with its NUL in b" "$(mark 222) 4096 0 0 / 4 1668572463" \
    "$(after 222 113) / $(mark 223) $(mark 224)"
check "a size below the length and its NUL is the kernel's -1" "-1" "$(mark 225)"
check "an empty path goes to the kernel with length 0, whose -1 comes back" "0 -1" "$(after 225 112 | awk '{ print $2 }') $(mark 226)"
check "SYS_CHDIR = 112, SYS_GETCWD = 113" "112113" "$(mark 227)"
check "sys_chdir(0) is -14 (EFAULT) with no #112; sys_fchdir still declines -38" "-14 0 -38" "$(mark 228) $(between 227 112) $(mark 229)"
check "the kernel probe is asked once for all of them" "1" "$(awk '$1 == "sc" && $2 == 114 { c++ } END { print c + 0 }' "$T/run.log")"
run "$T/a19.cyr" plain
check "a kernel before 1.57.18: both answer -38, with no #112 and no #113" "-38 -38 0" \
    "$(mark 221) $(mark 223) $(awk '$1 == "sc" && ($2 == 112 || $2 == 113) { c++ } END { print c + 0 }' "$T/run.log")"
cat > "$T/a19r.cyr" <<'EOF'
fn exit(code): i64 { return sys_exit(code); }
var b[512];
if (sys_chdir("/etc") != 0) { exit(1); }               # 0 on 1.57.18 (-38 today)
var n = sys_getcwd(&b, 4096);
if (n != 4) { exit(2); }                                # "/etc", NUL at b[4]
if (sys_getcwd(&b, 4) != 0 - 1) { exit(3); }            # cap < L + 1: -1, nothing written
var fd = syscall(7, "hostname", 8, 0, 0);              # open#7, relative: /etc/hostname, not /hostname
if (sys_chdir("/etc/hostname") != 0 - 1) { exit(4); }   # a file: refused, cwd unchanged
exit(0);
EOF
run "$T/a19r.cyr" k1718
check "D1 the filed repro exits 0 on a 1.57.18 kernel" "exit 0" "$(awk '$1 == "exit" { print $1, $2 }' "$T/run.log")"
run "$T/a19r.cyr" plain
check "D1   and 1 (its own \"no chdir\") on an older one" "exit 1" "$(awk '$1 == "exit" { print $1, $2 }' "$T/run.log")"

# ── axis 20 — is this name a link? asked of lstat#102 (6.7.22) ──────────────────────────────────
# lib/fs.cyr's is_symlink and lib/io.cyr's _io_is_link_under asked readlink#70 with an 8-byte buffer,
# which agnos refused for a longer target through 1.57.17: the link read as a plain name. The fake
# kernel's link names a 100-byte target, as the filing's /sl does. The filing's own repro reads a
# real link and a real listing: not run (no agnos host).
echo "axis 20 — is_symlink and the write containment see a link with a long target on every kernel (6.7.22):"
cat > "$T/a20.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/io.cyr"
include "lib/fs.cyr"
syscall(999, 230, 0);
syscall(999, 231, is_symlink(str_from("/t/l")));
syscall(999, 232, is_symlink(str_from("/t/f")) * 100 + is_symlink(str_from("/t/d")) * 10 + is_symlink(str_from("/t/x")));
syscall(999, 233, _io_is_link_under("/t", "l", 1) * 100 + _io_is_link_under("/t", "d", 1) * 10 + _io_is_link_under("/t", "x", 1));
var lb[8];
syscall(999, 234, sys_readlink("/t/l", 4, &lb, 8));
syscall(999, 235, RD_NAME_MAX * 1000000 + RD_REC_SZ * 1000 + RD_CUT * 10 + RD_DIR);
sys_exit(0);
EOF
for km in k1718 k1717 k1652; do
    run "$T/a20.cyr" "$km"
    want="1 0"
    [ "$km" = k1652 ] && want="1 1"       # no lstat: readlink is the fallback
    check "$km: is_symlink(a link) is 1, from lstat#102 (readlink#70 only where lstat is refused)" "1 $want" \
        "$(mark 231) $(between 230 102) $(between 230 70)"
    check "$km:   and 0 for a file, a directory and a missing name" "0" "$(mark 232)"
    check "$km: _io_is_link_under agrees: a link, not a directory, not a missing name" "100" "$(mark 233)"
done
run "$T/a20.cyr" k1717
check "a 1.57.17 kernel refuses the 8-byte readlink of that link (what the link test asked before)" "-1" "$(mark 234)"
check "RD_NAME_MAX = 62, RD_REC_SZ = 64, RD_CUT = 2, RD_DIR = 1" "62064021" "$(mark 235)"

# ── axis 21 — fsync#115, and a create's mode in open#7's a3 (agnos 1.57.18; 6.7.22) ─────────────
# Through 6.7.21 every fsync was sync#12, the whole system, and file_open dropped its mode: a 0600
# create made a 0644 file. F1 is the filed repro as filed, with the one-line `assert` it names. A
# real file's st_mode and what survives a crash only a live agnos kernel can show: not run (no agnos
# host).
echo "axis 21 — sys_fsync / sys_fdatasync / xfsync are #115 of one fd; file_open's create mode reaches the kernel (6.7.22):"
cat > "$T/a21.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/io.cyr"
syscall(999, 240, 0);
syscall(999, 241, sys_fsync(5));
syscall(999, 242, sys_fdatasync(6));
syscall(999, 243, xfsync(7));
syscall(999, 244, xfsync(9) * 10 + sys_fsync(1));
syscall(999, 245, 0);
file_open("/t/n", O_WRONLY | O_CREAT | O_EXCL, 0x180);
syscall(999, 246, 0);
file_open("/t/f", O_RDWR, 0x180);
syscall(999, 247, 0);
file_open("/t/f", O_WRONLY | O_CREAT, 0x81A4);
syscall(999, 248, 0);
syscall(999, 249, sys_open_mode("/t/o", 4, AO_WRONLY | AO_CREAT, 0x1000) * 10 + sys_open_mode("/t/o", 4, AO_WRONLY | AO_CREAT, 0 - 1));
syscall(999, 250, 0);
syscall(999, 251, file_write_atomic("/t/s", "abc", 3));
syscall(999, 252, 0);
syscall(999, 253, file_write_atomic("/t/q", "abc", 3));
syscall(999, 254, 0);
xopen("/t/p", O_WRONLY | O_CREAT);
syscall(999, 255, AO_MODE * 100 + AO_MODE_SHIFT);
sys_exit(0);
EOF
# mode3 <tag>: the create mode and the low flag bits of the first open#7 after <tag>
mode3() { after "$1" 7 | awk '{ m = int($3 / 4294967296); print m, $3 - m * 4294967296 }'; }
run "$T/a21.cyr" k1718
check "sys_fsync(5), sys_fdatasync(6) and xfsync(7) are #115 of that fd, and answer 0" "5 6 7 / 0 0 0" \
    "$(awk '$1 == "sc" && $2 == 115 && n < 3 { printf "%s%s", s, $3; s = " "; n++ }' "$T/run.log") / $(mark 241) $(mark 242) $(mark 243)"
check "a failed flush (fd 9) and an fd that is no file come back as -1: never retried, never 0" "-11" "$(mark 244)"
check "  with no sync#12 at all, and one #114 for the five" "0 1" \
    "$(awk '$1 == "sc" && $2 == 12 { c++ } END { print c + 0 }' "$T/run.log") $(awk '$1 == "sc" && $2 == 114 { c++ } END { print c + 0 }' "$T/run.log")"
check "file_open(O_WRONLY|O_CREAT|O_EXCL, 0600) is #7 with a3 = AO_WRONLY|AO_CREAT|AO_EXCL|AO_MODE | 0600 << 32" "1649267466497" \
    "$(after 245 7 | awk '{ print $3 }')"
check "without O_CREAT the mode stays out of a3" "2" "$(after 246 7 | awk '{ print $3 }')"
check "a mode with file-type bits (0x81A4) reaches the kernel as 0644, as Linux's open(2) reads it" "420 16641" "$(mode3 247)"
check "sys_open_mode refuses 010000 and -1 itself: -1, with no #7" "-11 0" "$(mark 249) $(between 248 7)"
check "file_write_atomic over a 0600 file creates its temp at 0600 (CYRIUS-2026-0047's shape)" "0 384" "$(mark 251) $(mode3 250 | cut -d' ' -f1)"
check "  and over a missing name at 0644" "0 420" "$(mark 253) $(mode3 252 | cut -d' ' -f1)"
check "  and flushes that one file: one #115, no #12" "1 0" "$(between 250 115) $(between 250 12)"
check "xopen's create is 0644" "420" "$(mode3 254 | cut -d' ' -f1)"
check "AO_MODE = 0x4000, AO_MODE_SHIFT = 32" "1638432" "$(mark 255)"
run "$T/a21.cyr" k1717
check "a kernel before 1.57.18: each fsync is sync#12, answering 0, with no #115 and one #114" "0 0 0 / 5 0 1" \
    "$(mark 241) $(mark 242) $(mark 243) / $(awk '$1 == "sc" && $2 == 999 && $3 == 245 { exit } $1 == "sc" && $2 == 12 { c++ } END { print c + 0 }' "$T/run.log") $(awk '$1 == "sc" && $2 == 115 { c++ } END { print c + 0 }' "$T/run.log") $(awk '$1 == "sc" && $2 == 114 { c++ } END { print c + 0 }' "$T/run.log")"
cat > "$T/a21r.cyr" <<'EOF'
var bad = 0;
var nth = 0;
fn assert(c): i64 { if (c == 0) { bad = bad | (1 << nth); } nth = nth + 1; return 0; }
var fd = sys_open_mode("/t.txt", 6, 0x2101, 0x180);      # AO_WRONLY|AO_CREAT|AO_EXCL, 0600
var st[6];
sys_stat("/t.txt", 6, &st);
assert((load64(&st) & 0xFFF) == 0x180);                   # 0600 — 0644 (0x1A4) on agnos < 1.57.18 or on today's peer
sys_write(fd, "x", 1);
assert(sys_fsync(fd) == 0);                               # #115 — today's peer issues sync#12 (the whole system)
assert(sys_fsync(1) == 0 - 1);                            # the console: -1 — today's sync#12 answers 0
assert(sys_open_mode("/u.txt", 6, 0x2101, 0x1000) == 0 - 1);   # 010000: refused, and /u.txt not created
assert(sys_stat("/u.txt", 6, &st) == 0 - 1);
syscall(999, 260, nth * 100 + bad);
sys_exit(0);
EOF
run "$T/a21r.cyr" k1718
check "F1 the filed repro: all five asserts hold on a 1.57.18 kernel" "500" "$(mark 260)"
run "$T/a21r.cyr" k1717
check "F1   on an older one the first and third do not, as it says (0644; the console's sync answers 0)" "505" "$(mark 260)"

# patra's jsonl_append promises that an fd with nothing to sync is no failure: the console's -1 is not
# one, a file's failed flush (fd 9) is. Holds from the patra release that asks the fd's kind.
cat > "$T/a21p.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/patra.cyr"
alloc_init();
syscall(999, 261, jsonl_append(1, "{}", 2));
syscall(999, 262, jsonl_append(5, "{}", 2));
syscall(999, 263, jsonl_append(9, "{}", 2));
sys_exit(0);
EOF
run "$T/a21p.cyr" k1718
check "patra's jsonl_append: the console 0, a file 0, a file whose flush fails PATRA_ERR_IO (1)" "0 0 1" \
    "$(mark 261) $(mark 262) $(mark 263)"

# A replace whose flush FAILS keeps the old file (6.7.22's a12; the user, 2026-12-18): F2 is the filed
# repro, its tracer the filing's own one-line edit, so fd 5, the fd open#7 hands out, fails its flush.
# file_write_atomic dropped that -1, renamed the temp over the good file (#31) and answered 0.
sed 's/if (a1 < 3 || a1 > 31 || a1 == 9) { return 0 - 1; }/if (a1 < 3 || a1 > 31 || a1 == 9 || a1 == 5) { return 0 - 1; }/' \
    tests/fixtures/agnos_sctrace.cyr > "$T/sct5.cyr"
check "the filing's edit of the tracer changes one line" "1" "$(diff tests/fixtures/agnos_sctrace.cyr "$T/sct5.cyr" | grep -c '^>')"
"$CC" < "$T/sct5.cyr" > "$T/sct5" 2> "$T/sct5.err" && chmod +x "$T/sct5" || { echo "  FAIL: the failing-flush tracer did not build"; fails=$((fails + 1)); }
cat > "$T/a21f.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/io.cyr"
alloc_init();
syscall(999, 1, file_write_atomic("/t/s", "abc", 3));
sys_exit(0);
EOF
# fseq: the flush, close, unlink, rename and the answer, in the order the probe made them
fseq() { awk '$1 == "sc" && ($2 == 115 || $2 == 12 || $2 == 6 || $2 == 30 || $2 == 31) { printf "%s%s", s, $2; s = " " } $1 == "sc" && $2 == 999 && $3 == 1 { print " / " $4; exit }' "$T/run.log"; }
run "$T/a21f.cyr" k1718
check "file_write_atomic, the flush answers 0: flush, close, rename, and 0" "115 6 31 / 0" "$(fseq)"
"$T/sct5" "$T/p.bin" k1718 > "$T/run.log" 2>&1 || true
check "F2 the filed repro: the flush fails: close, unlink, no rename, and the flush's -1" "115 6 30 / -1" "$(fseq)"
"$T/sct5" "$T/p.bin" k1717 > "$T/run.log" 2>&1 || true
check "  a kernel before 1.57.18 has only sync#12, which answers 0: the rename is made" "12 6 31 / 0" "$(fseq)"

# ── axis 22 — epoll's timed wait, SET, and the one-fd wait on it (agnos 1.57.17 / 1.57.18; 6.7.22) ──
# The tracer's ep* modes model the watch and its clock, so a row reads both the registers and how
# long the wait took. Only a live agnos kernel can show a real wait of 200 ms and a byte off the wire
# ending it: not run (no agnos host).
echo "axis 22 — sys_epoll_set / sys_epoll_wait, and async_await_readable_ms parked on them (6.7.22):"
cat > "$T/a22.cyr" <<'EOF'
fn f7(a, b, c, d, e, f, g): i64 { return a + g; }
var buf[64];
syscall(999, 270, &buf);
var ep = sys_epoll_create();
var t = sys_uptime_us();
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 271, sys_epoll_wait(ep, &buf, 4, 200));
syscall(999, 272, sys_uptime_us() - t);
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 273, sys_epoll_wait(ep, &buf, 4, 0));
syscall(47, 1, 1, 0);
syscall(999, 274, 0);
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 275, sys_epoll_set(ep, EP_TCP | 3, EPOLLOUT));
syscall(999, 276, sys_epoll_wait(ep, &buf, 4 | EPW_TIMED, 0 - 1));
syscall(999, 277, load32(&buf) * 1000000 + load64(&buf + 4));
syscall(999, 278, sys_epoll_wait(ep, &buf, 0, 5) * 10 + sys_epoll_wait(ep, &buf, 0 - 1, 5));
syscall(999, 279, sys_epoll_set(ep, EP_TCP | 3, 0) * 10 + sys_epoll_set(ep, 3, EPOLLIN));
syscall(999, 280, EPOLL_CTL_SET * 100000000 + EPOLLRDHUP * 10000 + EPOLLHUP * 100 + EPOLLERR * 10 + EPOLLOUT + EPOLLIN);
sys_exit(0);
EOF
run "$T/a22.cyr" epsim
check "sys_epoll_wait(ep, buf, 4, 200) is one #21(ep, buf, 4 | 1 << 32, 200), answering 0 after 200 ms with no sleep" \
    "10 $(mark 270) 4294967300 200 / 0 200000 1 0" "$(after 270 21) / $(mark 271) $(mark 272) $(between 270 21) $(between 270 41)"
check "a timeout of 0 and one of -1 reach a4 as given; a max that carries the flag already is the same max" \
    "10 $(mark 270) 4294967300 0 / 10 $(mark 270) 4294967300 -1" "$(after 272 21) / $(after 275 21)"
check "sys_epoll_set(ep, EP_TCP | 3, EPOLLOUT) is #20(ep, 3, 0x10003, 4)" "10 3 65539 4 / 0" "$(after 274 20) / $(mark 275)"
check "a ready watch answers 1, its record the mask (4) and the target (65539)" "1 4065539" "$(mark 276) $(mark 277)"
check "a max below 1 is -1, with no #21" "-11 0" "$(mark 278) $(between 277 21)"
check "events 0 deletes (#20(ep, 3, 0x10003, 0)); a target the kernel cannot watch is -1" "10 3 65539 0 / -1" \
    "$(after 278 20) / $(mark 279)"
check "SET = 3, IN = 1, OUT = 4, ERR = 8, HUP = 16, RDHUP = 0x2000" "381921685" "$(mark 280)"
run "$T/a22.cyr" epold
check "a kernel before 1.57.18 is polled with the caller's own max, sleeping in between: 0 at the timeout" \
    "10 $(mark 270) 4 0 / 0 200000 yes" \
    "$(after 270 21) / $(mark 271) $(mark 272) $([ "$(between 270 41)" -ge 2 ] && [ "$(between 270 41)" -le 12 ] && echo yes || echo no)"
check "  no #21 there carries bit 32; a timeout of 0 is one poll and no sleep; -1 waits for the record" "0 / 0 1 0 / 1 4065539" \
    "$(awk '$1 == "sc" && $2 == 21 && $5 > 4294967295 { c++ } END { print c + 0 }' "$T/run.log") / $(mark 273) $(between 272 21) $(between 272 41) / $(mark 276) $(mark 277)"
printf 'var buf[64];\nsyscall(999, 271, sys_epoll_wait(3, &buf, 4, 200));\nsys_exit(0);\n' > "$T/a22k.cyr"
run "$T/a22k.cyr" k1717
check "  and with no clock to read (#95 refused) the sleeps alone end it, 200 ms of them" "0 200" \
    "$(mark 271) $(awk '$1 == "sc" && $2 == 41 { s += $3 } END { print s + 0 }' "$T/run.log")"
printf 'include "lib/syscalls.cyr"\nvar b[16];\nsys_epoll_wait(3, &b, 1);\nsys_exit(0);\n' > "$T/a22n.cyr"
rc=0; CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/a22n.cyr" > "$T/a22n.bin" 2> "$T/a22n.err" || rc=$?
check "a 3-argument sys_epoll_wait is refused on agnos, naming the count" "1 1" \
    "$rc $(grep -c "'sys_epoll_wait' expects 4 arguments, got 3" "$T/a22n.err" || true)"
cat > "$T/a22a.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
include "lib/async.cyr"
var l_t, l = tcp_socket();
sock_bind(l, INADDR_LOOPBACK(), 8080);
sock_listen(l, 4);
syscall(999, 289, 0);
syscall(999, 290, async_await_readable_ms(l, 300));
syscall(999, 291, async_await_readable_ms(l, 0 - 1));
var a_t, a = sock_accept(l);
syscall(999, 292, _agnos_fd_conn(a));
syscall(999, 293, _agnos_fd_ready(l));
syscall(999, 294, async_await_readable_ms(l, 0 - 1));
var c_t, c = tcp_socket();
sock_connect(c, INADDR_LOOPBACK(), 8080);
syscall(999, 295, 0);
syscall(999, 296, async_await_readable_ms(c, 5000));
_agnos_fd_ready(c);
syscall(999, 297, 0);
syscall(999, 298, async_await_readable_ms(c, 0 - 1));
var b[8];
store64(&b, 0);
syscall(999, 299, sys_read(c, &b, 1) * 1000 + load8(&b));
var ch[16];
sys_chan_mint(&ch);
syscall(999, 300, async_await_readable_ms(load64(&ch), 300));
sys_chan_send(load64(&ch + 8), "x", 1);
syscall(999, 301, async_await_readable_ms(load64(&ch), 300));
syscall(999, 302, async_await_readable_ms(3, 300) * 10 + async_await_readable_ms(0 - 1, 300));
sys_fork();
syscall(999, 303, async_await_readable_ms(load64(&ch), 300));
syscall(999, 304, async_await_readable_ms(load64(&ch), 300));
sys_exit(0);
EOF
# watch <tag>: the #20 (op, target, events) and #21 (max, timeout) calls between marker <tag> and the next
watch() { awk -v t="$1" '$1 == "sc" && $2 == 999 { if (on) exit; if ($3 == t) { on = 1; next } } on && $1 == "sc" && $2 == 20 { printf "%s20 %s %s %s", s, $4, $5, $6; s = " / " } on && $1 == "sc" && $2 == 21 { printf "%s21 %s %s", s, $5, $6; s = " / " }' "$T/run.log"; }
run "$T/a22a.cyr" epsim
check "async_await_readable_ms on a listener is one wait in the kernel (SET, #21, delete): 0 after 300 ms, no sleep, no #57" \
    "20 3 65537 1 / 21 4294967297 300 / 20 3 65537 0; 0 0 0" "$(watch 289); $(mark 290) $(between 289 41) $(between 289 57)"
check "  with no limit it waits for the conn and takes nothing (no #57); sock_accept then gets it" \
    "20 3 65537 1 / 21 4294967297 -1 / 20 3 65537 0; 1 0 5" "$(watch 290); $(mark 291) $(between 290 57) $(mark 292)"
check "  a conn the probe took already is ready with no epoll call at all (a wait would sleep through it)" "1 1 0" \
    "$(mark 293) $(mark 294) $(watch 293 | wc -c | tr -d ' ')"
check "a conn: one wait, 1 when its byte is there, with no #49" "20 3 65539 1 / 21 4294967297 5000 / 20 3 65539 0; 1 0" \
    "$(watch 295); $(mark 296) $(between 295 49)"
check "  a byte the probe took already is ready with no epoll call, and the read delivers it ('P')" "1 0 1080" \
    "$(mark 298) $(watch 297 | wc -c | tr -d ' ') $(mark 299)"
check "a channel's end keeps the bound (0 after 300 ms; it answered 1 at once), and reads 1 once a record is there" \
    "20 3 6 1 / 21 4294967297 300 / 20 3 6 0; 0 1" "$(watch 299); $(mark 300) $(mark 301)"
check "a pipe (the kernel refuses its watch) and fd -1 answer 1 at once, as before: the read that follows waits" "11 20 3 3 1" \
    "$(mark 302) $(watch 301)"
check "one #19 for all of it; a forked child makes an instance of its own, once" "1 1 0" \
    "$(awk '$1 == "sc" && $2 == 999 && $3 == 302 { exit } $1 == "sc" && $2 == 19 { c++ } END { print c + 0 }' "$T/run.log") $(between 302 19) $(between 303 19)"
# 6.7.22 review: a daemon closes 3..31, the instance's fd among them, and the next wait needs a new one.
cat > "$T/a22d.cyr" <<'EOF'
var ch[16];
sys_chan_mint(&ch);
syscall(999, 305, fd_wait_ready(load64(&ch), 1, 300));
var i = 3;
while (i < 32) { sys_close(i); i = i + 1; }
syscall(999, 306, 0);
syscall(999, 307, fd_wait_ready(load64(&ch), 1, 300));
syscall(999, 308, 0);
syscall(999, 309, fd_wait_ready(load64(&ch), 1, 300));
sys_exit(0);
EOF
run "$T/a22d.cyr" epsim
check "a program that closes the instance's fd gets a new one on its next wait (one #19, fd 11), and keeps it" \
    "1 10 / 1 1 11 / 1 0 11" \
    "$(mark 305) $(awk '$1 == "sc" && $2 == 20 { print $3; exit }' "$T/run.log") / $(mark 307) $(between 306 19) $(after 306 20 | cut -d' ' -f1) / $(mark 309) $(between 308 19) $(after 308 20 | cut -d' ' -f1)"
run "$T/a22a.cyr" epintr
check "a signal (-4) does not end the wait: it goes on for the 200 ms left of 300" "300 200 / 0" \
    "$(awk '$1 == "sc" && $2 == 999 && $3 == 290 { exit } $1 == "sc" && $2 == 21 { printf "%s%s", s, $6; s = " " }' "$T/run.log") / $(mark 290)"
run "$T/a22a.cyr" epnone
check "with no epoll instance to have, the probe loop answers: 0, then the conn, pre-accepted and handed out" "0 1 5 0" \
    "$(mark 290) $(mark 291) $(mark 292) $(awk '$1 == "sc" && $2 == 21 { c++ } END { print c + 0 }' "$T/run.log")"
run "$T/a22a.cyr" epstale
check "a delete the kernel refuses is followed by the clear of every watch, #20(ep, 2, 0)" \
    "20 3 65537 1 / 21 4294967297 -1 / 20 3 65537 0 / 20 2 0 0" "$(watch 290)"

# ── axis 23 — fd_wait_ready, and a connect with a caller's deadline (agnos 1.57.18; 6.7.22) ──────
# W1 is the filed repro's channel half as calls: 0 after the 300 ms, 1 once a record is there, 1 for
# the write side. Its other half needs a host that sends and a listener whose backlog is full: only a
# live agnos kernel can show those (not run, no agnos host); the tracer's clock stands in for them.
echo "axis 23 — fd_wait_ready is one watch and one timed wait; net_connect_nb honours its timeout (6.7.22):"
cat > "$T/a23.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
var ch[16];
sys_chan_mint(&ch);
var fa = load64(&ch);
var t = sys_uptime_us();
syscall(999, 310, 0);
syscall(999, 311, fd_wait_ready(fa, 0, 300));
syscall(999, 312, sys_uptime_us() - t);
sys_chan_send(load64(&ch + 8), "x", 1);
syscall(999, 313, fd_wait_ready(fa, 0, 300) * 10 + fd_wait_ready(fa, 1, 0));
syscall(999, 314, fd_wait_ready(3, 0, 300));
var u_t, u = tcp_socket();
syscall(999, 315, 0);
var bad = 0;
if (fd_wait_ready(0 - 1, 0, 300) != 0 - 9) { bad = bad + 1; }
if (fd_wait_ready(32, 0, 300) != 0 - 9) { bad = bad + 10; }
if (fd_wait_ready(EP_TCP | 3, 0, 300) != 0 - 9) { bad = bad + 100; }
if (fd_wait_ready(AGNOS_SOCK_TAG + 9, 1, 300) != 0 - 9) { bad = bad + 1000; }
if (fd_wait_ready(u, 1, 0 - 1) != 0 - 9) { bad = bad + 10000; }
syscall(999, 316, bad);
var l_t, l = tcp_socket();
sock_bind(l, INADDR_LOOPBACK(), 8080);
sock_listen(l, 4);
syscall(999, 317, 0);
syscall(999, 318, fd_wait_ready(l, 0, 0 - 5));
_agnos_fd_ready(l);
syscall(999, 319, 0);
syscall(999, 320, fd_wait_ready(l, 0, 300));
var c_t, c = tcp_socket();
sock_connect(c, INADDR_LOOPBACK(), 8080);
syscall(999, 321, 0);
syscall(999, 322, fd_wait_ready(c, 0, 0x10000000000));
syscall(999, 323, fd_wait_ready(c, 1, 0));
sys_exit(0);
EOF
run "$T/a23.cyr" epsim
check "W1 a channel end: 0 after the 300 ms it was given, then 1 with a record there, and 1 for writing" "0 300000 11" \
    "$(mark 311) $(mark 312) $(mark 313)"
check "  each wait is #20 SET, one #21 with the deadline in a4, #20 SET with no events" "20 3 6 1 / 21 4294967297 300 / 20 3 6 0" "$(watch 310)"
check "an fd the kernel refuses to watch (a pipe) is -9, with no #21" "-9 20 3 3 1" "$(mark 314) $(watch 313)"
check "a negative fd, 32, a raw EP_TCP word, AGNOS_SOCK_TAG + 9 and an unconnected socket are -9 with no #20" "0 0" \
    "$(mark 316) $(between 315 20)"
check "a listener is target EP_TCP | its listen id, any negative timeout is -1" "20 3 65537 1 / 21 4294967297 -1 / 20 3 65537 0; 1" \
    "$(watch 317); $(mark 318)"
check "  and 1 with no kernel call when the probe holds a conn" "1 0" \
    "$(mark 320) $(awk '$1 == "sc" && $2 == 999 { if (on) exit; if ($3 == 319) { on = 1; next } } on && $1 == "sc" { c++ } END { print c + 0 }' "$T/run.log")"
check "a conn is EP_TCP | its conn id; a timeout above INT_MAX is INT_MAX; want_write asks for EPOLLOUT" \
    "20 3 65539 1 / 21 4294967297 2147483647 / 20 3 65539 0; 1; 20 3 65539 4 / 21 4294967297 0 / 20 3 65539 0; 1" \
    "$(watch 321); $(mark 322); $(watch 322); $(mark 323)"
# The readiness stash answers a READ wait alone, and a conn id #47 hands out again comes without the
# byte the probe stashed for it. Conn 3 has its byte 400 ms after the connect.
cat > "$T/a23s.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
var c_t, c = tcp_socket();
sock_connect(c, INADDR_LOOPBACK(), 8080);
sys_sleep_ms(500);
syscall(999, 324, _agnos_fd_ready(c) * 1000 + load64(&_agnos_peek + 24));
syscall(999, 325, fd_wait_ready(c, 1, 0));
syscall(999, 326, fd_wait_ready(c, 0, 0));
store64(&_agnos_accept_from + 24, 2);
syscall(999, 327, sys_sock_connect_dl(0x7F000001, 8080, 0, 700));
syscall(999, 328, load64(&_agnos_peek + 24) * 10 + load64(&_agnos_accept_from + 24));
sys_exit(0);
EOF
run "$T/a23s.cyr" epsim
check "a write wait on a conn with a byte stashed asks the kernel for EPOLLOUT; its read wait is 1 with no call" \
    "1336 / 20 3 65539 4 / 21 4294967297 0 / 20 3 65539 0 / 1 / 1 0" \
    "$(mark 324) / $(watch 324) / $(mark 325) / $(mark 326) $(watch 325 | wc -c | tr -d ' ')"
check "sys_sock_connect_dl answering conn 3 again drops that byte and the accept mark" "3 0" "$(mark 327) $(mark 328)"
printf 'include "lib/alloc.cyr"\ninclude "lib/tagged.cyr"\ninclude "lib/net.cyr"\nsyscall(999, 311, fd_wait_ready(6, 0, 300));\nsyscall(999, 312, fd_wait_ready(3, 0, 300) * 100 + fd_wait_ready(0 - 1, 0, 300));\nsys_exit(0);\n' > "$T/a23o.cyr"
run "$T/a23o.cyr" epintr
check "a signal during the wait is -4 (the caller looks at its clock and waits again)" "-4" "$(mark 311)"
run "$T/a23o.cyr" epnone
check "no epoll instance to be had is -12" "-12" "$(mark 311)"
for km in epold k1717 plain; do
    run "$T/a23o.cyr" "$km"
    check "$km, a kernel before 1.57.18: -38 for every fd, with no call but one #114" "-38 -3838 1 0" \
        "$(mark 311) $(mark 312) $(awk '$1 == "sc" && $2 == 114 { a++ } $1 == "sc" && $2 != 114 && $2 != 999 && $2 != 0 { b++ } END { print a + 0, b + 0 }' "$T/run.log")"
done
cat > "$T/a23c.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
var c_t, c = tcp_socket();
var t = sys_uptime_us();
syscall(999, 330, 0);
syscall(999, 331, net_connect_nb(c, INADDR_LOOPBACK(), 8080, 1500));
syscall(999, 332, sys_uptime_us() - t);
syscall(999, 333, _agnos_fd_conn(c) * 10 + load64(&_agnos_conn_tbl + (c & 7) * 8));
var d_t, d = tcp_socket();
syscall(999, 334, net_connect_nb(d, INADDR_LOOPBACK(), 8080, 0));
syscall(999, 335, net_connect_nb(d, INADDR_LOOPBACK(), 8080, 250));
sys_close(c);
syscall(999, 336, sys_sock_connect_dl(0x7F000001, 8080, 5000, 700));
syscall(999, 337, sys_sock_connect_dl(0x7F000001, 8080, 0 - 1, 0 - 1));
sys_exit(0);
EOF
closes() { awk -v t="$1" '$1 == "sc" && $2 == 999 { if (on) exit; if ($3 == t) { on = 1; next } } on && $1 == "sc" && $2 == 50 { printf "%s%s", s, $3; s = " " } END { if (s == "") printf "none" }' "$T/run.log"; }
run "$T/a23c.cyr" epsim
check "net_connect_nb: #47(ip, port, 1 << 32, 0) then one wait for EPOLLOUT; 0 after the 200 ms it took, conn 3 bound, no #50" \
    "2130706433 8080 4294967296 0 / 20 3 65539 4 / 21 4294967297 1500 / 20 3 65539 0 / 0 200000 34 none" \
    "$(after 330 47) / $(watch 330) / $(mark 331) $(mark 332) $(mark 333) $(closes 330)"
check "  timeout 0 is one look: -2, the conn closed; the same fd then connects" "-2 3 0" "$(mark 334) $(closes 333) $(mark 335)"
check "sys_sock_connect_dl is #47 with bit 32, the low 32 bits of src_port, and ms in a4" \
    "2130706433 8080 4294972296 700 / 2130706433 8080 8589934591 -1" "$(after 335 47) / $(after 336 47)"
run "$T/a23c.cyr" epblack
check "a blackholed address: _NET_CONN_NB_TIMEOUT (-2) at 1500 ms, its conn closed, the fd left unconnected" "-2 1500000 3 -11" \
    "$(mark 331) $(mark 332) $(closes 330) $(mark 333)"
run "$T/a23c.cyr" epref
check "a refusal: _NET_CONN_NB_ERR (-1) when it comes, 200 ms in, its conn closed, the fd left unconnected" "-1 200000 3 -11" \
    "$(mark 331) $(mark 332) $(closes 330) $(mark 333)"
run "$T/a23c.cyr" epintr
check "a signal does not end a connect: the wait goes on for the 1400 ms left" "1500 1400 / 0 none" \
    "$(awk '$1 == "sc" && $2 == 999 && $3 == 331 { exit } $1 == "sc" && $2 == 21 { printf "%s%s", s, $6; s = " " }' "$T/run.log") / $(mark 331) $(closes 330)"
# No fd left for the epoll instance: a tagged socket takes none of the 32, so the connect must work.
cat > "$T/a23n.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
var f_t, f = tcp_socket();
fn go(tag, ms): i64 {
    var t = sys_uptime_us();
    syscall(999, tag, 0);
    var r = net_connect_nb(f, INADDR_LOOPBACK(), 8080, ms);
    syscall(999, tag + 1, r);
    syscall(999, tag + 2, sys_uptime_us() - t);
    syscall(999, tag + 3, _agnos_fd_conn(f));
    sys_close(f);
    var n_t, n = tcp_socket();
    f = n;
    return 0;
}
go(360, 1500);
go(370, 0);
go(380, 100);
go(390, 0 - 1);
sys_exit(0);
EOF
nb() { echo "$(after "$1" 47) / $(mark $(($1 + 1))) $(mark $(($1 + 2))) $(mark $(($1 + 3))) $(closes "$1") $(between "$1" 21)"; }
run "$T/a23n.cyr" epnone
check "no epoll instance to be had: #47 takes timeout_ms as its own deadline and connects, with no #21 and no #50" \
    "2130706433 8080 4294967296 1500 / 0 200000 3 none 0" "$(nb 360)"
check "  a timeout_ms of 0 is one look of 1 ms and 100 ends at 100: -2, the fd left unconnected; -1 is the kernel's own limit" \
    "2130706433 8080 4294967296 1 / -2 1000 -1 none 0 | 2130706433 8080 4294967296 100 / -2 100000 -1 none 0 | 2130706433 8080 4294967296 -1 / 0 200000 3 none 0" \
    "$(nb 370) | $(nb 380) | $(nb 390)"
run "$T/a23n.cyr" epnoref
check "  a refusal there is _NET_CONN_NB_ERR (-1) when it comes, with a timeout and without" \
    "2130706433 8080 4294967296 1500 / -1 200000 -1 none 0 | 2130706433 8080 4294967296 -1 / -1 200000 -1 none 0" \
    "$(nb 360) | $(nb 390)"
run "$T/a23c.cyr" epold
check "a kernel before 1.57.18 keeps the blocking #47 with a3 = 0: 0 connected, no epoll" "2130706433 8080 0 0 / 0 34 0" \
    "$(after 330 47) / $(mark 331) $(mark 333) $(awk '$1 == "sc" && ($2 == 19 || $2 == 20 || $2 == 21) { c++ } END { print c + 0 }' "$T/run.log")"
cat > "$T/a23e.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
var c_t, c = tcp_socket();
sock_connect(c, INADDR_LOOPBACK(), 8080);
var l_t, l = tcp_socket();
sock_bind(l, INADDR_LOOPBACK(), 8081);
sock_listen(l, 4);
syscall(999, 350, 0);
var a_t, a = sock_connect(c, INADDR_LOOPBACK(), 8082);
var b_t, b = sock_connect(l, INADDR_LOOPBACK(), 8082);
syscall(999, 351, err_code_of(a_t, a) * 1000 + err_code_of(b_t, b));
syscall(999, 352, net_connect_nb(c, INADDR_LOOPBACK(), 8082, 500) * 10 + net_connect_nb(l, INADDR_LOOPBACK(), 8082, 500));
syscall(999, 353, _agnos_fd_conn(c) * 10 + _agnos_fd_listen(l));
sys_exit(0);
EOF
for km in epsim epold; do
    run "$T/a23e.cyr" "$km"
    check "$km: a connected and a listening fd refuse a connect (Err(106) EISCONN; -1 from net_connect_nb) with no #47, and keep their ids" \
        "106106 -11 31 0" "$(mark 351) $(mark 352) $(mark 353) $(awk '$1 == "sc" && $2 == 999 && $3 == 350 { on = 1 } on && $1 == "sc" && $2 == 47 { c++ } END { print c + 0 }' "$T/run.log")"
done
cat > "$T/a23w.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
include "lib/http.cyr"
include "lib/ws.cyr"
alloc_init();
var c_t, c = tcp_socket();
sock_connect(c, INADDR_LOOPBACK(), 8080);
var ok = 0;
if (_http_wait(c, 0, 150)) { ok = 1; }
syscall(999, 340, ok);
syscall(999, 341, load64(&_agnos_sock_rcvto_us + (c & 7) * 8));
var ws = alloc(64);
memset(ws, 0, 64);
store64(ws, c);
store64(ws + 8, WS_OPEN);
var op[8];
var ln[8];
var st[8];
ws_recv_frame_timeout(ws, 20, &op, &ln, &st);
syscall(999, 342, load64(&st) * 10 + ws_state(ws));
sys_exit(0);
EOF
run "$T/a23w.cyr" epsim
check "http's wait ends at its deadline (false, the socket's own timeout untouched); ws_recv_frame_timeout is WS_RECV_TIMEOUT, still OPEN" \
    "0 0 11" "$(mark 340) $(mark 341) $(mark 342)"
run "$T/a23w.cyr" epnone
check "  where the wait cannot be made (-12), http bounds the read by the socket's own timeout: 150 ms" "1 150000" "$(mark 340) $(mark 341)"
run "$T/a23w.cyr" epold
check "  and on a kernel before 1.57.18 (-38) too; the frame wait is WS_RECV_ERROR there" "1 150000 31" "$(mark 340) $(mark 341) $(mark 342)"

# ── axis 24 (6.7.23) — lib/chrono_tz.cyr: agnos has no zone database, so a POSIX string in TZ or UTC ──
# The envp is the child's own (cli mode). stat#33 answers 0 and fills nothing, so no path is a regular
# file: it is asked with its length and never opened.
echo "axis 24 — local time: a POSIX string in TZ, else UTC:"
cat > "$T/a24.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/chrono_tz.cyr"
alloc_init();
var tz = tz_load();
var o: i64[3];
var e = 7;
tz_offset_at(tz, 1751328000, &o);
syscall(999, 350, o[0]);
syscall(999, 351, o[1]);
syscall(999, 352, load8(o[2]) * 65536 + load8(o[2] + 1) * 256 + load8(o[2] + 2));
syscall(999, 353, tz_epoch_from_local(tz, 2025, 3, 9, 2, 30, 0, &e));
syscall(999, 354, e);
sys_exit(0);
EOF
if CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/a24.cyr" > "$T/a24.bin" 2> "$T/a24.err"; then
    chmod +x "$T/a24.bin"
    tzrun() { env -i "$1" "$T/sct" "$T/a24.bin" cli < /dev/null > "$T/run.log" 2> /dev/null 3> /dev/null || true; }
    tzsays() { echo "$(mark 350) $(mark 351) $(mark 352) $(mark 353) $(mark 354)"; }
    tzopens() { awk '$1 == "sc" && $2 == 7 { c++ } END { print c + 0 }' "$T/run.log"; }
    tzrun "TZ=EST5EDT,M3.2.0,M11.1.0"
    check "TZ a string: EDT (4539476) at -14400, and 02:30 on 2025-03-09 is the gap (-2, the out word kept)" \
        "-14400 1 4539476 -2 7" "$(tzsays)"
    tzrun "TZ=America/New_York"
    check "TZ a zone name: stat#33 is handed the path's length (36)" "36" \
        "$(awk '$1 == "sc" && $2 == 33 { print $4; exit }' "$T/run.log")"
    check "  nothing is opened, and it is UTC (5592131)" "0 0 0 5592131 0 1741487400" "$(tzopens) $(tzsays)"
    tzrun "PAD=1"
    check "TZ unset: /etc/localtime asked by its length (14), not opened, UTC" "14 0 0 0 5592131 0 1741487400" \
        "$(awk '$1 == "sc" && $2 == 33 { print $4; exit }' "$T/run.log") $(tzopens) $(tzsays)"
else
    echo "  FAIL: the agnos local-time probe did not build"; head -3 "$T/a24.err"; fails=$((fails + 1))
fi

# ── axis 25 — boot_kernel#116 (agnos 1.57.20; 6.7.23) ───────────────────────────────────────────
# Each call runs straight after a 7-argument call, which leaves rdx = 3 and r10 = 5: the kernel does not
# read a3 and a4 today, and the wrapper hands it zeros so a later use of them cannot meet residue. K1 is
# the filed repro as filed, with the one line it needs and the stdlib does not have (`exit`). What only a
# live agnos kernel can show is not run (no agnos host): the file written to the boot partition and read
# back, the trial boot, the fallback to the previous kernel, and a real refusal.
echo "axis 25 — sys_boot_kernel is #116(op, fd, 0, 0); its state word and its refusals come back whole (6.7.23):"
cat > "$T/a25.cyr" <<'EOF'
fn f7(a, b, c, d, e, f, g): i64 { return a + g; }
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 360, 0);
var st = sys_boot_kernel(BKO_STATE, 0);
syscall(999, 361, st);
f7(1, 2, 3, 4, 5, 6, 5);
syscall(999, 362, 0);
var r = sys_boot_kernel(BKO_INSTALL, 9);
syscall(999, 363, r);
var n = 0;
var fd = 12;
while (fd <= 18) { n = n * 10 - sys_boot_kernel(BKO_INSTALL, fd); fd = fd + 1; }
syscall(999, 364, n);
syscall(999, 365, sys_boot_kernel(BKO_STATE, 0 - 1));
syscall(999, 366, sys_boot_kernel(BKO_INSTALL, 5));
syscall(999, 367, sys_boot_kernel(BKO_STATE, 0));
syscall(999, 368, BKE_ARG * 10000000 + BKE_IMAGE * 1000000 + BKE_ESP * 100000 + BKE_TRIAL * 10000 + BKE_SPACE * 1000 + BKE_IO * 100 + BKE_BUSY * 10 + BKE_LOADER);
syscall(999, 369, BKS_TRIAL * 100000000 + BKS_FALLBACK * 1000000 + BKS_CONFIRMED * 10000 + BKS_INSTALLED * 100 + BKS_CAPABLE);
syscall(999, 370, SYS_BOOT_KERNEL * 100 + BKO_STATE * 10 + BKO_INSTALL);
sys_exit(0);
EOF
run "$T/a25.cyr" k1720
check "sys_boot_kernel(BKO_STATE, 0) is one #116(0, 0, 0, 0) after a 7-argument call, and answers 16" "1 0 0 0 0 / 16" \
    "$(between 360 116) $(after 360 116) / $(mark 361)"
check "sys_boot_kernel(BKO_INSTALL, 9) is one #116(1, 9, 0, 0) after a 7-argument call, and -1 comes back" "1 1 9 0 0 / -1" \
    "$(between 362 116) $(after 362 116) / $(mark 363)"
check "each other refusal of an install comes back as the kernel's: -2 to -8" "2345678" "$(mark 364)"
check "an install that worked is 0, and the state word then has BKS_INSTALLED: 16, 0, 24" "16 0 24" "$(mark 365) $(mark 366) $(mark 367)"
check "BKE_ARG, _IMAGE, _ESP, _TRIAL, _SPACE, _IO, _BUSY, _LOADER are 1 to 8" "12345678" "$(mark 368)"
check "BKS_TRIAL, _FALLBACK, _CONFIRMED, _INSTALLED, _CAPABLE are 1, 2, 4, 8, 16" "102040816" "$(mark 369)"
check "SYS_BOOT_KERNEL = 116, BKO_STATE = 0, BKO_INSTALL = 1" "11601" "$(mark 370)"
for km in plain k1718 rg; do
    run "$T/a25.cyr" "$km"
    check "$km, a kernel before 1.57.20: the state word and an install are both -1" "-1 -1 -1" "$(mark 361) $(mark 363) $(mark 366)"
done
cat > "$T/a25r.cyr" <<'EOF'
fn exit(code): i64 { return sys_exit(code); }
var st = sys_boot_kernel(BKO_STATE, 0);
if (st < 0) { exit(1); }                                        # -1 only before 1.57.20
if ((st & BKS_CAPABLE) == 0) { exit(2); }                       # gnoboot 0.9.0 or older
if (sys_boot_kernel(BKO_INSTALL, 0 - 1) != 0 - BKE_ARG) { exit(3); }   # no such fd
if (sys_boot_kernel(2, 0) != 0 - BKE_ARG) { exit(4); }          # no such operation
exit(0);
EOF
run "$T/a25r.cyr" k1720
check "K1 the filed repro exits 0 on a 1.57.20 kernel" "exit 0" "$(awk '$1 == "exit" { print $1, $2 }' "$T/run.log")"
run "$T/a25r.cyr" k1718
check "K1   and 1 (its own \"before 1.57.20\") on an older one" "exit 1" "$(awk '$1 == "exit" { print $1, $2 }' "$T/run.log")"

# ── axis 26 — a pipe end and the keys can be waited for (agnos 1.58.0; 6.8.1) ────────────────────
# The released 1.58.0 and 1.58.2 kernels ran the same shapes in qemu when this was written: the mask and
# the time of each pipe row, and a key press on a USB keyboard ending the wait on EP_KEYS. No agnos host
# runs in the release gate, so here the tracer's pipe and clock stand in for them.
echo "axis 26 — fd_wait_ready waits on a pipe end; EP_KEYS is the keys (6.8.1):"
cat > "$T/a26.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/async.cyr"
var p[16];
var b[64];
sys_pipe(&p);
var rd = load64(&p);
var wr = load64(&p + 8);
syscall(999, 380, 0);
syscall(999, 381, fd_wait_ready(rd, 0, 300));
syscall(999, 382, fd_wait_ready(wr, 1, 300) * 100 + _agnos_fd_wait(wr, 1, 300));
syscall(999, 383, async_await_readable_ms(rd, 300));
sys_write(wr, &b, 3569);
syscall(999, 384, fd_wait_ready(rd, 0, 300) * 100 + _agnos_fd_wait(rd, 0, 300));
syscall(999, 385, fd_wait_ready(wr, 1, 0));
sys_read(rd, &b, 1);
syscall(999, 386, fd_wait_ready(wr, 1, 0));
sys_read(rd, &b, 4080);
sys_close(wr);
syscall(999, 387, fd_wait_ready(rd, 0, 0 - 1) * 100 + _agnos_fd_wait(rd, 0, 0 - 1));
sys_exit(0);
EOF
cat > "$T/a26w.cyr" <<'EOF'
var p[16];
sys_pipe(&p);
sys_close(load64(&p));
syscall(999, 388, fd_wait_ready(load64(&p + 8), 1, 0 - 1) * 100 + _agnos_fd_wait(load64(&p + 8), 1, 0 - 1));
syscall(999, 389, 0);
syscall(999, 390, fd_wait_ready(0, 0, 300));
sys_exit(0);
EOF
cat > "$T/a26k.cyr" <<'EOF'
var b[16];
var ep = sys_epoll_create();
syscall(999, 391, 0);
syscall(999, 392, sys_epoll_set(ep, EP_KEYS, EPOLLIN));
syscall(999, 393, sys_epoll_wait(ep, &b, 1, 300));
syscall(999, 394, sys_epoll_wait(ep, &b, 1, 0 - 1));
syscall(999, 395, load32(&b) * 1000000 + load64(&b + 4));
syscall(999, 396, fd_wait_ready(EP_KEYS, 0, 300));
sys_exit(0);
EOF
run "$T/a26.cyr" ep158
check "an empty pipe: SET, one #21 with the deadline, the delete; 0 when it passes" \
    "20 3 3 1 / 21 4294967297 300 / 20 3 3 0; 0" "$(watch 380); $(mark 381)"
check "  its write end is ready at once (EPOLLOUT)" "104" "$(mark 382)"
check "  async_await_readable_ms keeps its bound there: one #21, and 0" "0 4294967297 300" \
    "$(mark 383) $(after 382 21 | cut -d' ' -f3-4)"
check "bytes in it: 1, the mask EPOLLIN" "101" "$(mark 384)"
check "the write end with 511 bytes free is not ready, with 512 it is (AGNOS_PIPE_BUF)" "0 1" "$(mark 385) $(mark 386)"
check "no writer left: 1, the mask EPOLLIN | EPOLLHUP" "117" "$(mark 387)"
run "$T/a26w.cyr" ep158
check "no reader left: the write end is 1, the mask EPOLLOUT | EPOLLERR" "112" "$(mark 388)"
check "the console's fd stays -9 on this kernel: its SET is refused, and there is no #21" "-9 20 3 0 1" "$(mark 390) $(watch 389)"
run "$T/a26k.cyr" ep158
check "EP_KEYS is a target of #20 op 3, 0x20000; no key within the 300 ms is 0" "10 3 131072 1 / 0 0" \
    "$(after 391 20) / $(mark 392) $(mark 393)"
check "  a key ends the wait, its record EPOLLIN and the target; it is no fd, so fd_wait_ready is -9" "1 1131072 -9" \
    "$(mark 394) $(mark 395) $(mark 396)"
run "$T/a26k.cyr" epsim
check "a kernel before 1.58.0 watches neither: EP_KEYS is -1 there" "-1" "$(mark 392)"
run "$T/a26.cyr" epsim
check "  and a pipe -9 for either end, 1 at once to async_await_readable_ms" "-9 1 -9 -9" \
    "$(mark 381) $(mark 383) $(mark 385) $(mark 386)"

# ── axis 27 — file_append_locked: AO_APPEND where the kernel honours it (agnos 1.58.0; 6.8.1) ─────
# Measured on the released kernels in qemu, 4 CPUs, four writers of 100 records each: four threads on
# 1.58.2 lost 126 of the 400 to the seek and lose none now. tests/tcyr/crossos/file_append_many_writers.tcyr
# is that program; here the calls are pinned, for no agnos host runs in the release gate.
echo "axis 27 — file_append_locked opens AO_APPEND, and seeks only on a kernel that ignores it (6.8.1):"
# files <tag>: the file calls between marker <tag> and the next: `open <flags>`, `read <fd>`, `lock <op>`,
# `seek <fd> <offset> <whence>`, `write <fd> <count>`, `close <fd>`.
files() { awk -v t="$1" '$1 == "sc" && $2 == 999 { if (on) exit; if ($3 == t) { on = 1; next } }
    !on || $1 != "sc" { next }
    $2 == 7 { printf "%sopen %d", s, $5 % 65536 } $2 == 5 { printf "%sread %s", s, $3 } $2 == 59 { printf "%slock %s", s, $4 }
    $2 == 58 { printf "%sseek %s %s %s", s, $3, $4, $5 } $2 == 1 { printf "%swrite %s %s", s, $3, $5 } $2 == 6 { printf "%sclose %s", s, $3 }
    $2 == 7 || $2 == 5 || $2 == 59 || $2 == 58 || $2 == 1 || $2 == 6 { s = " / " }' "$T/run.log"; }
cat > "$T/a27.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/io.cyr"
syscall(999, 400, 0);
syscall(999, 401, file_append_locked("/mnt/logf", "abcd", 4));
sys_exit(0);
EOF
run "$T/a27.cyr" k158
check "agnos 1.58.0 appends the record itself: AO_APPEND (0x400) in the open, a lock, one write, no seek" \
    "open 17665 / lock 2 / write 5 4 / lock 8 / close 5; 4" "$(files 400); $(mark 401)"
run "$T/a27.cyr" k1720
# Its SEEK_END is the size the file had at the open, so the fd it writes through is opened under the lock:
# of 400 records from four processes, 176 were lost on agnos 1.57.20 through the fd that waited.
check "an older kernel is sought to the end, through an fd opened under the lock" \
    "open 0 / seek 5 0 2 / close 5 / open 16641 / lock 2 / seek 5 0 2 / open 1 / seek 7 0 2 / write 7 4 / close 7 / lock 8 / close 5; 4" \
    "$(files 400); $(mark 401)"
# A FAT file does not seek there, and its write fd holds 4096 bytes that replace the file at the close.
cat > "$T/a27v.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/io.cyr"
var b[4096];
syscall(999, 402, 0);
syscall(999, 403, file_append_locked("/mnt/logv", "abcd", 4));
syscall(999, 404, file_append_locked("/mnt/logv", &b, 4094));
syscall(999, 405, file_append_locked("/mnt/logv", &b, 4093));
syscall(999, 409, file_append_locked("/mnt/logv", &b, 0));
syscall(999, 410, file_append_locked("/mnt/logv", &b, 0 - 1));
sys_exit(0);
EOF
run "$T/a27v.cyr" k1720
check "  a FAT file there does not seek: the append writes back what it has first" \
    "open 0 / seek 8 0 2 / read 8 / close 8 / open 16641 / lock 2 / write 8 3 / write 8 4 / lock 8 / close 8; 4" \
    "$(files 402); $(mark 403)"
check "  an append past the 4096 bytes such a file's fd holds is -27, and opens nothing for writing" \
    "open 0 / seek 8 0 2 / read 8 / close 8; -27 4093" "$(files 403); $(mark 404) $(mark 405)"
# A read that fills the 4096 is all there is, or the start of more: on agnos 1.57.20 an append of 0 bytes cut
# a 10000-byte FAT file to its first 4096, and answered 0.
check "  an append of 0 bytes to it is 0, and opens nothing for writing" "open 0 / seek 8 0 2 / close 8; 0" \
    "$(files 405); $(mark 409)"
check "  an append of a negative length is -22, as on every target, and opens nothing" "; -22" "$(files 409); $(mark 410)"
# agnos 1.58.0 stores a FAT file's bytes at the close, and can refuse them there. The tracer's always does.
cat > "$T/a27c.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/tagged.cyr"
include "lib/io.cyr"
syscall(999, 406, file_write_all("/mnt/logv", "abcd", 4));
var t, v = file_write_all_r("/mnt/logv", "abcd", 4);
syscall(999, 407, is_ok(t));
syscall(999, 408, file_write_all("/mnt/logf", "abcd", 4));
sys_exit(0);
EOF
run "$T/a27v.cyr" k158
check "  agnos 1.58.0 appends to a FAT file itself; a close that fails is the answer, not the length" \
    "open 17665 / lock 2 / write 8 4 / lock 8 / close 8; -1" "$(files 402); $(mark 403)"
run "$T/a27c.cyr" k158
check "  file_write_all and file_write_all_r answer it too; a close that works leaves the length" "-1 0 4" \
    "$(mark 406) $(mark 407) $(mark 408)"

# ── axis 28 — env_block is the environment the kernel staged behind argv (6.8.7) ─────────────────
echo "axis 28 — env_block is the block getenv reads, on agnos too:"
cat > "$T/a28.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/io.cyr"
# The entries in the n bytes at b, times 100, and 1 more for each whose value is getenv's, byte for byte.
fn walk(b, n): i64 {
    var k = 0;
    var m = 0;
    var i = 0;
    var nm[256];
    while (i < n) {
        var e = b + i;
        var q = 0;
        while (load8(e + q) != 61) { store8(&nm + q, load8(e + q)); q += 1; }
        store8(&nm + q, 0);
        var v = getenv(&nm);
        if (v != 0) { if (streq(v, e + q + 1) == 1) { m += 1; } }
        k += 1;
        i += strlen(e) + 1;
    }
    return k * 100 + m;
}
alloc_init();
var n = 7;
var b = env_block(&n);
syscall(999, 420, n);
syscall(999, 421, walk(b, n));
syscall(999, 422, env_block(0) == b);
alloc_reset();
var junk = alloc(4096);
memset(junk, 88, 4096);
n = 7;
var c = env_block(&n);
syscall(999, 423, n * 10000 + walk(c, n));
sys_exit(0);
EOF
# The filed program: a variable is there, so a block must be (exit 1 on 6.8.6).
cat > "$T/a28f.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/io.cyr"
fn main(): i64 {
    var n = 0;
    var b = env_block(&n);
    if (getenv("PATH") != 0) { if (b == 0) { return 1; } }   # agnos: 1. Linux: 0.
    return 0;
}
var r = main();
sys_exit_group(r);
EOF
runenv() {  # $1 = probe body file, then the whole environment of the program → $T/run.log
    pb=$1; shift
    printf 'include "lib/syscalls.cyr"\ninclude "lib/string.cyr"\n' > "$T/p.cyr"
    cat "$pb" >> "$T/p.cyr"
    CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/p.cyr" > "$T/p.bin" 2>"$T/p.err" || {
        echo "  FAIL: the agnos probe did not build"; awk '/^error/ && n < 3 { print; n++ }' "$T/p.err"; fails=$((fails + 1)); return; }
    chmod +x "$T/p.bin"
    env -i "$@" "$T/sct" "$T/p.bin" cli > "$T/run.log" 2>&1 < /dev/null || true
}
runenv "$T/a28.cyr" HOME=/ PWD=/tmp EMPTY= "TWO WORDS=a=b c"
check "four variables: the length with each NUL, and each value is getenv's" "39 404 1" "$(mark 420) $(mark 421) $(mark 422)"
check "  after alloc_reset() and an alloc that takes its memory: read again, and whole" "390404" "$(mark 423)"
runenv "$T/a28.cyr"
check "  no variable at all: 0, and a length of 0 stored" "0 0 1" "$(mark 420) $(mark 421) $(mark 422)"
runenv "$T/a28f.cyr" PATH=/bin
check "  the filed program: PATH is set, and env_block is not 0" "0" "$(awk '$1 == "exit" { print $2 }' "$T/run.log")"

echo ""
if [ "$fails" = "0" ]; then
    if [ "$skips" -gt 0 ]; then echo "SKIP: agnos_peer_fake_kernel — $skips leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
    echo "PASS: agnos_peer_fake_kernel — the agnos peer hands the kernel exactly the registers it decodes"
    exit 0
fi
echo "FAIL: agnos_peer_fake_kernel — $fails assertion(s) failed"
exit 1
