# Three folds wait for ever where the clock cannot be read — RESOLVED

> ✅ **RESOLVED in v6.8.4** (the user's D10 for sigil's keys). The waits of sandhi 1.14.13, sigil 3.16.2 and yantra 1.3.5 end where the clock cannot be read, and ganita 1.5.3's `mat_print` answers a failed write; the four are vendored byte-identical. The program below answers -11 after 305 ms. Rows: `waits_on_a_refused_clock.tcyr`. Not covered: a peer that keeps sending (agent default a11). CHANGELOG [6.8.4])

**Status:** ✅ **RESOLVED in v6.8.4** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-24 on x86_64 Linux, with 6.8.2's `lib/` and with 6.8.3's.
**Placement:** 6.8.4 — the next fold wave: sandhi, sigil and yantra, each in its own source and release — never 7.x.
**Discovered:** 2026-12-24, unit S3 of the stdlib review's S1 and its review.
**Severity:** Low. It needs a host that refuses `clock_gettime` (a seccomp filter that does not list it); there a deadline never ends a wait.
**Affects:** `lib/sandhi.cyr` 1.14.12, `lib/sigil.cyr` 3.16.1, `lib/yantra.cyr` 1.3.4, on Linux.

## Summary

Where the kernel refuses `clock_gettime`, a loop that waits until `clock_now_ms()` passes a deadline never sees it pass. Until 6.8.3 the
read answered what the stack held, so whether such a loop ended was luck of the build; since 6.8.3 it is 0, "this host's clock cannot be
read", and the loop never ends. The bounded waits of `lib/` proper take the end of the kernel's own timed wait as the deadline there
(CHANGELOG [6.8.3]). The folds have loops of their own:

| fold | wait | run |
|---|---|---|
| sandhi | `sandhi_conn_recv_all_deadline` (public) | never ends |
| sandhi | `_sandhi_server_wait_request`: one silent client holds the server's read | never ends |
| sigil | `_agnosys_run_checked_st` (its `_agnosys_reap`) | never ends |
| sigil | `_agnosys_run_capture_st` (its drain loop) | never ends |
| yantra | the `_cdp` reply, `_yantra_wait_until`, `_web_wait_ready` | read, not run |

Beside it, for the same fold wave (read, not run):
- sigil's `key_version_new` stores a refused clock's 0 as `valid_from`.
- ganita's `mat_print` drops the answer of its writes and says 0; the stdlib's own print helpers answer a failed write since 6.8.3.
- sandhi's `sandhi_server_run_async` makes a new runtime after every epoch and stops with `SANDHI_SERVER_FAIL_ALLOC` when that is 0. Since 6.8.3 `async_new_in`
  answers 0 when the process has no fd left; it answered a runtime that could not wait, and the server went on, one connection at a time. With every fd taken at that
  moment the server now stops. Wait a little and ask again there, and stop only when the arena is what refused.

## Reproduction

```cyrius
include "lib/sandhi.cyr"
fn ins(p, i, code, jt, jf, k) {
    store16(p + i * 8, code); store8(p + i * 8 + 2, jt); store8(p + i * 8 + 3, jf); store32(p + i * 8 + 4, k);
    return 0;
}
fn main(): i64 {
    alloc_init();
    var prog[32];                                    # clock_gettime (228 on x86-64) answers -1 from here on
    ins(&prog, 0, 0x20, 0, 0, 0);
    ins(&prog, 1, 0x15, 0, 1, 228);
    ins(&prog, 2, 0x06, 0, 0, 0x00050001);
    ins(&prog, 3, 0x06, 0, 0, 0x7FFF0000);
    var fp[16];
    store64(&fp, 4);
    store64(&fp + 8, &prog);
    sys_prctl(38, 1, 0, 0, 0);
    if (sys_seccomp(1, 0, &fp) != 0) { return 77; }
    var sv[8];                                       # a peer that never says anything
    if (syscall(53, 1, 1, 0, &sv) != 0) { return 78; }
    var conn = alloc(128);
    memset(conn, 0, 128);
    store64(conn + SANDHI_CONN_OFF_FD, load32(&sv));
    var buf[64];
    println(sandhi_conn_recv_all_deadline(conn, &buf, 32, 300));     # -11 after 300 ms
    return 0;
}
var r = main();
sys_exit(r);
```

It prints -11 after 300 ms where the clock can be read (leave the `sys_seccomp` call out). With it, it never ends.

## Repair

The rule `_net_wait_ms` has since 6.8.3: after a timed wait with `clock_now_ns() == 0`, 0 is the end, and one that a signal interrupted goes on
for half its time, so signals that keep coming cannot hold it for ever. This patch, made against the vendored files, was run: all four waits end after
301 to 319 ms, sandhi's two after 101 ms while a signal comes every 20 ms, and as before where there is a clock; the 12 `.tcyr` that include
sandhi or sigil are green over it. It goes into each fold's own source with a row that fails without it, never into `lib/`. yantra's three
loops have no patch yet.

```diff
--- a/lib/sandhi.cyr
+++ b/lib/sandhi.cyr
@@ -3752,6 +3752,16 @@
                 # Quiet up to the deadline (0), or interrupted: check it again.
                 # A wait that fails otherwise (agnos -38) leaves the recv as it was.
                 var w = fd_wait_ready(sandhi_conn_fd(conn), 0, left);
+                if ((w == 0 || w == 0 - _SANDHI_EINTR) && clock_now_ms() == 0) {
+                    # No clock to read (cyrius 6.8.3): a wait that ran its whole time is the end, and one that a
+                    # signal ended goes on for half its time, so that signals that keep coming cannot hold it for
+                    # ever. (Never down to 0: that is "no deadline".)
+                    if (w == 0 || deadline_ms < 2) {
+                        store8(buf + have, 0);
+                        return 0 - _SANDHI_EAGAIN;
+                    }
+                    deadline_ms = deadline_ms / 2;
+                }
                 if (w == 0 || w == 0 - _SANDHI_EINTR) { continue; }
             }
             _sandhi_conn_tls_bound(conn, 0, deadline_ms);
@@ -23767,8 +23777,9 @@
         if (idle_ms > 0 && idle_ms < wait) { wait = idle_ms; }
         var r = fd_wait_ready(cfd, 0, wait);
         if (r == 1) { return true; }
-        if (r == 0 && wait < left) { return false; }
+        if (r == 0 && (wait < left || clock_now_ms() == 0)) { return false; }      # (0: cyrius 6.8.3, no clock to read)
         if (r < 0 && r != 0 - 4) { return true; }
+        if (r == 0 - 4 && clock_now_ms() == 0) { deadline_ms = deadline_ms / 2; }  # signals must not hold it for ever
     }
     return true;
 }
--- a/lib/sigil.cyr
+++ b/lib/sigil.cyr
@@ -785,11 +785,13 @@
     var st[8];
     store64(&st, 0);
     var reaped = 0;
-    while (clock_now_ms() <= deadline) {
+    var waited = 0;
+    while (clock_now_ms() <= deadline && waited <= deadline) {
         var r = sys_waitpid(pid, &st, WNOHANG);
         if (r > 0) { reaped = 1; break; }
         if (r < 0) { break; }
         sleep_ms(2);
+        if (clock_now_ms() == 0) { waited += 2; }    # no clock to read (cyrius 6.8.3): the sleeps are the clock
     }
     if (reaped == 0) {
         _agnosys_kill_tree(pid);
@@ -1042,6 +1044,7 @@
     var total = 0;
     var draining = 1;
     var timed_out = 0;
+    var waited = 0;
     var overflow = 0;
     var probe[8];
     while (draining == 1) {
@@ -1059,7 +1062,10 @@
                 else { total = total + n; }
             }
             elif (n == 0) { draining = 0; }              # EOF: child closed stdout
-            elif (n == 0 - EAGAIN) { sleep_ms(5); }      # nothing yet (EAGAIN: 11 Linux, 35 macOS)
+            elif (n == 0 - EAGAIN) {                     # nothing yet (EAGAIN: 11 Linux, 35 macOS)
+                sleep_ms(5);
+                if (clock_now_ms() == 0) { waited += 5; if (waited > deadline) { timed_out = 1; draining = 0; } }
+            }
             else { draining = 0; }                        # a real read error
         }
     }
```
