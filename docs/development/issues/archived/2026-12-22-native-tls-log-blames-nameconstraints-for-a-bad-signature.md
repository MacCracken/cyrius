# With sigil's log on, native TLS reports a bad signature as "a name is outside a CA's nameConstraints" when both are wrong — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane tls, commit `221bc187a`. The log names the bad signature, and the names are not compared a second time for it. Rows: tests/tcyr/crossos/tls_native_refusal_log.tcyr). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-22 on 6.8.0 (`0a08e05ed`, sigil 3.14.10), x86_64 Linux: one row added to
`tls_native_refusal_log.tcyr` fails. The same with the unreleased sigil 3.16.0 in `lib/`.
**Placement:** 6.8.1 — tls lane, wave 1, unit T5 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22 during sigil's 3.16.0 release check
**Severity:** Low — a misleading log message. The refusal and its error code are right, and the log is off by default.
**Affects:** `lib/tls_native_hs12.cyr` (`_tn_why_link`) 6.7.23 – 6.8.0. Shown for a client; a server that verifies client
certificates calls the same function (read).

## Summary

`_x509_verify_link` checks the signature first and the CA's nameConstraints only if it verifies. When it refuses, `_tn_why_link`
works out the reason, and asks about the constraints only. So a certificate whose signature does not verify, and whose names
are also outside the CA's constraints, is logged as `a name is outside a CA's nameConstraints`. A reader concludes that the
constrained CA issued a certificate it may not issue; in fact it did not sign it. sigil's own `x509_verify_chain` names the
signature for the same chain.

The check it repeats is also outside the search's budget. That was the reason for looking here, and it is **not** a problem
worth a fix of its own: the repeated work can never exceed the budget once more (measured below). The fix for the reason
removes it as well.

## Reproduction

From a cyrius checkout with `build/cycc`; it writes only in a temporary copy.

```sh
T=$(mktemp -d); git archive HEAD lib tests/tcyr/crossos | tar x -C "$T"; mkdir "$T/build"; cp build/cycc "$T/build/"; cd "$T"
D=tests/tcyr/crossos

# 1. The reason. _rl_bad is the test's leaf with its signature altered, _rl_int_nc its issuer with permitted;DNS:good.test.
awk '/test_group\("the limits of one search/ {
  print "    _rl(_rl_chain(_rl_root, _rl_bad, _rl_int_nc, 0), no, SK_WARN,"
  print "      \"tls_native server certificate: a signature of its chain does not verify: rl.test\", \"bad <- int_nc\");"
  print "    println(&_rl_tx);" } { print }' $D/tls_native_refusal_log.tcyr > reason.tcyr
./build/cycc < reason.tcyr > reason && chmod +x reason && CYRIUS_TEST_ENV=1 ./reason | grep -E "^tls_native|FAIL|passed"

# 2. The cost. 16 copies of bud_h (513 units) over a leaf with 127 names, which it refuses at the last one.
sed '/^_nc_all();/,$d' $D/tls_native_name_constraints.tcyr > cost.tcyr
cat >> cost.tcyr <<'PROBE'
fn best(what, leaf): i64 {
    var inters = _bud_list(_bud_h, 16, 0, 0);
    var us: i64[2]; us[0] = 1 << 60; us[1] = 1 << 60;
    var k = 0;
    while (k < 20) {
        var on = k & 1;
        if (on == 1) { sigil_observability_enable(); } else { sigil_observability_disable(); }
        var t = clock_now_ns();
        _bud_search(_nc_root, leaf, inters, &_bud_spent);
        t = (clock_now_ns() - t) / 1000;
        if (t < us[on]) { us[on] = t; }
        k = k + 1;
    }
    print(what, strlen(what)); print(" leaf: units charged ", 21); print_num(_bud_spent[1]);
    print(", us with the log off ", 22); print_num(us[0]); print(", on ", 5); print_num(us[1]); println("");
    return 0;
}
alloc_init(); _nc_fixtures(); _bud_fixtures();
best("signed", _bud_many);
var n = load64(_bud_many + 8); var der = alloc(n); memcpy(der, load64(_bud_many), n);
store8(der + n - 1, load8(der + n - 1) ^ 1);
var forged = x509_cert_alloc(); x509_parse(der, n, forged);
best("forged", forged);
syscall(60, 0);
PROBE
./build/cycc < cost.tcyr > cost && chmod +x cost && CYRIUS_TEST_ENV=1 ./cost 2>/dev/null
```

Got (the compiler's note about unreachable functions left out; the times vary with the load):

```
  FAIL:   ...with its reason (strings differ)
tls_native server certificate: a name is outside a CA's nameConstraints: rl.test
207 passed, 1 failed (208 total)
signed leaf: units charged 1042416, us with the log off 71995, on 122048
forged leaf: units charged 1042416, us with the log off 23174, on 73751
```

Expected: `... a signature of its chain does not verify: rl.test`, and 208 passed. With sigil 3.16.0 the row fails the same
way, beside four failures that have another cause
([2026-12-22-sigil-3-16-0-refuses-time-0-tls-time-unchecked-mode.md](2026-12-22-sigil-3-16-0-refuses-time-0-tls-time-unchecked-mode.md)).

## Root cause

`_tn_chain_try` (`lib/tls_native_hs12.cyr:4139`) calls `_x509_verify_link`, which answers 0 for either cause, then
`_tn_why_link` (`:4166`), which runs `_x509_link_nc_ok` and never learns whether the signature had verified. The existing row
"the leaf's signature altered" uses a CA without constraints, so it does not see this.

A second case gives the same wrong words: a check over sigil's limit is refused without comparing a name. Measured with sigil
3.14.10: 6 units × 18,002 names (limit 65,536) is logged as `a name is outside a CA's nameConstraints` with 0 comparisons
made. sigil's public checks answer 0 for both, so the fix below does not change that.

## The cost, and why it is bounded

`_tn_chain_try` charges `_tn_link_nc_cost` before the link (`:4138`), whatever happens next. So for each refused link:

- the signature failed: the link compared nothing, and the check in `_tn_why_link` is the one already paid for;
- the constraints failed: it is one more check of the same cost;
- the check is over sigil's limit: charged as the limit, and refused uncompared both times;
- a self-issued CA child: charged 0, and `_x509_link_nc_ok` checks nothing (read, `lib/sigil.cyr:24426`).

With the log on, a search therefore does at most **twice** `_TN_CHAIN_NC_MAX` (2^20 units) of comparisons, whatever sigil's
limit for one check is. No signature is checked again.

Counted in a copy with a counter in `_x509_nc_match`, on chains built to be expensive. Each fits the 65,536 bytes the client
takes for a flight, and each is refused with the same code either way. The counts are the same with both versions of sigil.
CPU time is the lowest of at least 36 runs on a busy x86_64 machine, log off / on:

| Search | Units charged | Compared, log off / on | sigil 3.14.10 | sigil 3.16.0 |
|---|---|---|---|---|
| forged leaf, 162 names, 16 CAs of 400 units | 1,036,800 | 0 / 1,024,000 | 22 / 96 ms | 22 / 90 ms |
| the same leaf, signed | 1,036,800 | 1,024,000 / 2,048,000 | 98 / 170 ms | 81 / 155 ms |
| forged leaf, 16,384 names, 16 CAs of 4 units | 1,048,576 | 0 / 1,048,448 | 29 / 136 ms | 28 / 122 ms |
| the same leaf, signed | 1,048,576 | 1,048,448 / 2,096,896 | 131 / 229 ms | 116 / 233 ms |
| two cross-signed CAs, a cycle to the 64-signature limit | 921,438 | 921,214 / 1,842,428 | 224 / 352 ms | 230 / 350 ms |

The most the log added to one search was about 0.13 s, and the most expensive of these took 0.35 s with it. The limit of
2^19 for one check in sigil 3.16.0 (2^16 in 3.14.10) does not change the total.

The comment above `_tn_link_nc_cost` ("a child whose signature fails pays for a check it never reaches") is not true with the
log on.

## Proposed fix

Take the two halves of `_x509_verify_link` one after the other in `_tn_chain_try`, as sigil's `_x509_path_link_ok`
(`lib/sigil.cyr:25283`) does, and delete `_tn_why_link`:

```cyrius
    if (_x509_link_sig_ok(cur, ca) != 1) { return _sigil_why(why, "a signature of its chain does not verify"); }
    if (_x509_link_nc_ok(cur, ca) != 1) { return _sigil_why(why, "a name is outside a CA's nameConstraints"); }
```

The verdicts are the same, and nothing is checked twice. Tried in a copy, applied nowhere: the new row passes (208 / 208), and
`tls_native_refusal_log` 200, `tls_native_name_constraints` 156, `tls_native_client_auth` 671 and `tls_system_trust_store`
146 all pass (sigil 3.14.10). The comparisons with the log on fall to those with it off. With sigil 3.16.0 the new row passes
too.

`_x509_link_sig_ok` is one more private sigil name used here; 3.14.10 and 3.16.0 both have it. The mutant `log_nc_as_signature`
(`tests/data/mutants/tls_refusal_log.txt`) is anchored in `_tn_why_link` and has to move with the text.

## Consumer-side workaround

None needed for the verdict. When the log blames nameConstraints, check the certificate's signature before the CA's constraints.
sigil's `x509_verify_chain` on the same chain names the right cause if its log is on.
