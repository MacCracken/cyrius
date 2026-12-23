# With sigil 3.16.0, two nameConstraints checks that sigil refuses to run use up the whole budget of a TLS path search — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane tls, commit `449cf6100`, with the refold. A check over sigil's limit, which compares no name, is charged nothing (agent default a5). The filed script connects in all eight rows. Rows: `test_budget_over_limit` in tests/tcyr/crossos/tls_native_name_constraints.tcyr and tests/gates/platform/tls_native_name_constraints_openssl.sh). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — nothing is broken in 6.8.0, which folds sigil 3.14.10. Measured 2026-12-22 on a copy of `0a08e05ed`
(6.8.0) with the unreleased sigil 3.16.0 bundle in `lib/`, x86_64 Linux. No existing test row notices it.
**Placement:** 6.8.1 — tls lane, wave 1, unit T1 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22 during sigil's 3.16.0 release check
**Severity:** Low — a valid chain is refused where 6.8.0 accepts it, but only when the peer lists two or three over-limit CAs
of the right name before the right one. It fails closed. The heaviest live public TLS CA sigil's survey found weighs
126 units a name, so its leaf would need 4,162 names to be over the limit (from sigil's source, read).
**Affects:** `lib/tls_native_hs12.cyr` since 6.7.19 (`_tn_nc_cost`), only together with sigil >= 3.16.0.

## Summary

The search for a certificate path has a budget of 2^20 units of nameConstraints work (`_TN_CHAIN_NC_MAX`). sigil has a limit
of its own for one check, `X509_NC_CHECK_MAX`, and refuses a check over it without comparing anything. `_tn_nc_cost` still
charges such a check, at the limit. Up to sigil 3.15.3 the limit is 2^16, so 16 of them fit. sigil 3.16.0 raises it to 2^19,
because 2^16 refused three real leaf certificates, and then two of them are the whole budget:

- After two over-limit candidates, a third candidate is tried only if it has no nameConstraints. One with a small constraint
  of its own (546 units below) is not: the search ends with `TLS_ERR_CERT_INVALID`.
- After three, nothing is tried any more.

The over-limit CA needs only the issuer's name, not its key: `_tn_chain_try` charges before it checks the signature
(`lib/tls_native_hs12.cyr:4138`). Heavy CAs of the same name with another key gave the same results in the three heavy rows
below, with both sigils. (OpenSSL 4.1.1's `verify` refuses those lists itself.)

With 6.8.0's own sigil the client still connects after 15 over-limit candidates, the most there is room for before the right
one: the parsers keep 16 intermediates. OpenSSL 4.1.1's `verify` accepts the chains of the reproduction.

A server that asks for client certificates runs the same search on the client's list (`lib/tls_native_hs13.cyr:2752`; read,
not run).

This is a bug and not a vulnerability: the total work stays bounded, and the one refused is the peer that sent the list.

For the same refold:
[2026-12-22-sigil-3-16-0-refuses-time-0-tls-time-unchecked-mode.md](2026-12-22-sigil-3-16-0-refuses-time-0-tls-time-unchecked-mode.md).
Where the budget comes from:
[2026-12-10-sigil-tls-path-builder-has-no-total-work-limit.md](archived/2026-12-10-sigil-tls-path-builder-has-no-total-work-limit.md).

## Reproduction

From a cyrius checkout; everything happens in a temporary copy. `$SIGIL` is a sigil checkout at 3.16.0 (not released yet: its
`dist/sigil.cyr` has `X509_NC_CHECK_MAX = 524288`). An `openssl s_server` sends up to four intermediates that share one name
and one key. The heavy ones hold 1,000 excluded subtrees, the leaf 271 names: 546,000 units a check. No constraint forbids
any of its names.

```sh
T=$(mktemp -d); git archive HEAD lib | tar x -C "$T"; cp build/cycc "$T/"; cd "$T"

cat > cli.cyr <<'CYR'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/net.cyr"
include "lib/args.cyr"
include "lib/chrono.cyr"
include "lib/tls.cyr"

fn main(): i64 {
    alloc_init();
    args_init();
    var pem = alloc(65536);
    var pl = file_read_all("root.pem", pem, 65536);
    var ct, fd = tcp_socket();
    var kt, kv = sock_connect(fd, INADDR_LOOPBACK(), atoi(argv(1)));
    if (is_err_result(kt) == 1) { return 1; }
    var c = tls_native_new_client("localhost", 9);
    if (tls_native_set_ca_bundle(c, pem, pl, 0) != TLS_OK) { return 2; }
    var rc = tls_native_connect(c, fd);
    var spent: i64[2];                       # the search again, on what the server sent, to read its spend
    _tn_chain_search(c, load64(c + TLS_CTX_OFF_SERVER_CERT), load64(c + TLS_CTX_OFF_SERVER_INTERS),
      clock_epoch_secs(), _TN_PURPOSE_SERVER, &spent);
    print("connect ", 8);           print_num(rc);
    print("  signatures ", 13);     print_num(spent[0]);
    print("  units ", 8);           print_num(spent[1]);
    print("\n", 1);
    return 0;
}
var r = main();
sys_exit(r);
CYR
./cycc < cli.cyr > cli.fold 2>/dev/null
cp "$SIGIL/dist/sigil.cyr" lib/sigil.cyr
./cycc < cli.cyr > cli.new 2>/dev/null; chmod +x cli.*

{ for s in plain small heavy; do
    printf '[%s]\nbasicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign\n' $s
    [ $s = small ] && echo 'nameConstraints=critical,excluded;DNS:bad.test'
    [ $s = heavy ] && echo 'nameConstraints=critical,@nc'
  done
  echo '[nc]';                                      for i in $(seq 1001 2000); do echo "excluded;DNS.$i=nn$i"; done
  printf '[leaf]\nsubjectAltName=@san\n[san]\nDNS.1=localhost\n'
  for i in $(seq 1001 1270); do echo "DNS.$i=w$i.good.test"; done
} > x.cnf
exec 3>&2 2>/dev/null
for k in root int leaf; do openssl ecparam -name prime256v1 -genkey -noout -out $k.key; done
openssl req -x509 -new -key root.key -subj /CN=root -days 2 -out root.pem
sign() {  # sign <file> <section> <CN> <key> <issuer cert> <issuer key>
  openssl req -new -key $4.key -subj /CN=$3 |
    openssl x509 -req -CA $5.pem -CAkey $6.key -days 2 -extfile x.cnf -extensions $2 -out $1.pem; }
for c in heavy1 heavy2 heavy3; do sign $c heavy int int root root; done     # one name and one key, all of them
sign plain plain int int root root
sign small small int int root root
sign leaf leaf leaf leaf plain int
exec 2>&3

row() {  # row <client> <the intermediates the server sends, in order>
  b=$1; shift; for c in "$@"; do cat $c.pem; done > chain.pem; : > ss.out
  openssl s_server -accept 127.0.0.1:0 -tls1_3 -cert leaf.pem -key leaf.key -cert_chain chain.pem \
    -naccept 1 -rev < /dev/null > ss.out 2>&1 & p=$!
  sleep 1; echo "$b [$*]: $(./cli.$b $(sed -n 's/^ACCEPT .*:\([0-9]*\)$/\1/p' ss.out))"
  kill $p 2>/dev/null; wait $p 2>/dev/null; }
for b in fold new; do
  row $b plain; row $b heavy1 heavy2 plain; row $b heavy1 heavy2 small; row $b heavy1 heavy2 heavy3 plain
done
```

The first word is the sigil in `lib/`: `fold` is 6.8.0's own, `new` is 3.16.0. sigil 3.15.3 gives the `fold` results too.

```
fold [plain]: connect 0  signatures 2  units 0
fold [heavy1 heavy2 plain]: connect 0  signatures 4  units 131072
fold [heavy1 heavy2 small]: connect 0  signatures 4  units 131618
fold [heavy1 heavy2 heavy3 plain]: connect 0  signatures 5  units 196608
new [plain]: connect 0  signatures 2  units 0
new [heavy1 heavy2 plain]: connect 0  signatures 4  units 1048576
new [heavy1 heavy2 small]: connect -6  signatures 2  units 1048576
new [heavy1 heavy2 heavy3 plain]: connect -6  signatures 2  units 1048576
```

Expected: `connect 0` in every row. The 156 rows of `tests/tcyr/crossos/tls_native_name_constraints.tcyr` and the 19 of
`tests/gates/platform/tls_native_name_constraints_openssl.sh` pass with 3.16.0, so the fix needs a row of its own.

## What a real heavy chain does

It is better off with 3.16.0. sigil's comment at the constant names the leaves that 2^16 refused: 275,831 units (Dell),
212,812 (Bavaria) and 110,975 (Deutsche Post DHL). By those numbers 3, 4 and 9 such checks fit in 2^20. Measured with a leaf
of 276,000 units, every CA above it carrying the same list:

| the server sends | sigil 3.15.3 | sigil 3.16.0 |
|---|---|---|
| one such CA | refused | connects, 276,000 units |
| two or three, one above the other | refused | connects, 556,000 and 840,000 units |
| four, one above the other | refused | refused: the fourth does not fit |
| an over-limit CA, then one such CA | refused | connects, 800,288 units |
| an over-limit CA, then two such CAs | refused | refused; connects if the over-limit check is free |

## Root cause

`lib/tls_native_hs12.cyr:3906`: `if (n > X509_NC_CHECK_MAX / u) { return X509_NC_CHECK_MAX; }`. The comment above it says
why: "sigil refuses it uncompared; it is charged as the largest check" (`:3899`). That was a small overcharge while the
largest check was a sixteenth of the budget. The comment at `:3872` expected a raise ("a later raise of sigil's per-check cap does not
raise the total"), but not that the charge for doing nothing would rise with it.

Such a check costs only the two walks that count subtrees and names, about 0.03 ms here for a leaf of 900 names, against
about 30 ms for a real check just under 2^19. sigil itself charges nothing for one: `_x509_nc_check` in 3.16.0 returns before
it adds to its own total, `X509_NC_TOTAL_MAX`, which is 2^20 as well (read, not measured).

## Proposed fix

Each tried on such a copy, none applied anywhere.

1. **Charge an over-limit check 0**: `return 0;` at `:3906`, and the comment at `:3900`. (1 would do as well; only 0 was
   run.) Every row of the reproduction connects, and so does the table's last one; the 156 test rows pass with 3.14.10 and
   with 3.16.0. The chain of four stays refused, which is real work over the total (sigil's own total is the same). It cannot
   be used to get free work: the check refuses its candidate, so there is at most one for each signature, and signatures have
   their own budget of 64.
2. **Raise `_TN_CHAIN_NC_MAX`** to 2^23, which is 16 checks at the new limit again. Every row above connects, the chain of
   four included, but a hostile peer can then cause eight times the comparing, and 4 of the 156 test rows need new values.
   `docs/stdlib-reference.md:2280` names the 2^20 too.

The slowest search found for each, with P-256 keys, all of it in one Certificate message that the client takes from
`s_server`. Fastest of 54 or more runs on a busy x86_64 machine, so read them as ratios:

| | signature work, units | time |
|---|---|---|
| 6.8.0 with sigil 3.15.3 | 64, 915,600 | 0.13 s |
| with 3.16.0, no change | 64, 915,600 | 0.14 s |
| 3.16.0 and remedy 1 | 64, 1,047,600 | 0.15 s |
| 3.16.0 and remedy 2 | 64, 7,333,200 | 0.47 s |

Text that becomes untrue with the refold, whichever remedy is taken:

- `lib/tls_native_hs12.cyr:3871`: "2^20 units is 16 checks at sigil's X509_NC_CHECK_MAX — what one depth's 16 candidates can
  spend". It is two. The "~0.11 s" beside it is the time for 2^20 units and stays about right (0.05 to 0.08 s here).
- `tests/tcyr/crossos/tls_native_name_constraints.tcyr:617`, the label "(16 checks at sigil's per-check cap)", and `:620` and
  the comment at `:481`, which call 65,536 sigil's cap.

## Consumer-side workaround

None is needed on 6.8.0. For a program that puts sigil 3.16.0 or later under cyrius 6.8.0 itself, the server decides: with
the right intermediate first in its list, or alone, the client connects (run with both the plain and the small one first).
