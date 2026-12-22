# `pam_unix_authenticate` passes `nullok`: an account with an empty password field authenticates — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane base, wave 1; BS-1, commit `5a4302f4e`, with the review fix `804c7ee99`. `pam_unix_authenticate` and `pam_unix_authenticate_r` run the helper as `unix_chkpwd <user> nonull`: the filed repro, `grep -n 'nullok' lib/pam.cyr`, finds `nullok` in comments only, and the one mode argument passed is `nonull`. The planned change is in, as the user placed it on 2026-10-22: an account whose `/etc/shadow` field is empty, whose `/etc/passwd` field is empty, or whose stored hash is the hash of the empty string (`$6$` and yescrypt, measured) answers PAM_AUTH_FAIL / `Err(PamAuthFail)` to the empty password, where it answered PAM_AUTH_OK; a set password still authenticates. The agent default a1 (not the user's): no opt-in API for passwordless accounts. Linux only; no other target's bytes change. Rows: tests/tcyr/crossos/pam_fail_closed.tcyr (a stand-in helper records its arguments and wants `2 <user> nonull`: RED before on x86_64, qemu-aarch64 and pi), the new tests/gates/platform/pam_refuses_empty_password.sh (the real unix_chkpwd in a private user + mount namespace with a literal passwd and shadow, 28 rows, a named SKIP where `unshare -Urm` is refused, as on pi), and the mutants `nullok_back` (the gate's header) and `pam_nullok_back` (tests/data/mutants/pam.txt), both killed. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — kept as is in 6.7.18 by the user's decision; the refusal is planned.
**Placement:** 6.8.0 — the PAM default (the user, 2026-10-22: "keep nullok but plan it refuse empty as a part of 2.8.0
work", then "6.8.0 sorry"; base lane, wave 1, unit A1, placed at the 6.8.0 open, 2026-12-20) — never 7.x.
**Discovered:** 2026-10-22, the 6.7.18 security audit (`docs/audit/2026-10-22-security-audit.md`, the auth-secrets
surface; hardening, no ledger id).
**Severity:** Low (hardening) — a policy default, not a bypass: unix_chkpwd's `nullok` is what interactive PAM stacks
commonly pass.
**Affects:** `lib/pam.cyr` (`pam_unix_authenticate`) as of 6.7.17.

## Summary

`pam_unix_authenticate` runs unix_chkpwd(8) with the mode argument hard-coded to `nullok`, so an account whose shadow
password field is empty authenticates with an empty password. A program that uses cyrius's PAM helper to gate access
cannot ask for `nonull`.

## Reproduction

```sh
grep -n 'nullok' lib/pam.cyr        # the mode argument passed to unix_chkpwd
```

## The planned change

Pass `nonull`: an account with no password never authenticates through `pam_unix_authenticate` (a behaviour change —
the user decided it belongs to 6.8.0, not 6.7.18). A row: an account with an empty password field is refused;
a set password still authenticates.
