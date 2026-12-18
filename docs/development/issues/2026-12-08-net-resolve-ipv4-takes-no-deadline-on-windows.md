# `net_resolve_ipv4` takes no deadline on Windows, so a caller's time budget cannot cover DNS — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `net_resolve_ipv4(host)` (lib/net.cyr:1530) takes no time argument, and its Windows steps (:1550) are `getaddrinfo`.
**Placement:** 6.7.22 — native TLS and the resolver (picked at the open, 2026-12-18; wave 1, lane tls, unit T2) — never 7.x.
**Discovered:** 2026-12-07, by sandhi 1.14.1's P(-1) audit (finding S4-25).
**Severity:** Low. A request's whole-request deadline does not bound its DNS lookup on Windows.
**Affects:** cyrius ≤ 6.7.18 on Windows (`lib/net.cyr`); sandhi's client as vendored in `lib/sandhi.cyr`.

## Summary

On Windows `net_resolve_ipv4` is the system resolver (`getaddrinfo`), which takes no timeout. sandhi checks a
request's `total_ms` before the lookup but cannot bound the lookup itself, so on Windows `total_ms` does not cover
DNS. On Linux and macOS sandhi resolves with its own UDP exchange, bounded by the deadline since sandhi 1.14.0.

## Reproduction

```sh
grep -n '^fn net_resolve_ipv4' lib/net.cyr     # fn net_resolve_ipv4(host): no deadline parameter
sed -n 1550,1560p lib/net.cyr                   # the Windows steps: getaddrinfo, the system resolver
```

On Windows, with a configured nameserver that does not answer, `net_resolve_ipv4("name.example")` returns when the
system resolver gives up, on its own schedule; nothing the caller passes shortens it.

## Root cause

lib/net.cyr:1530 / :1550 — the Windows arm calls `getaddrinfo`, which has no timeout parameter.

## Proposed fix

A lookup with a deadline on Windows: `GetAddrInfoExW` with its timeout, or the stdlib's own UDP exchange there too,
behind something like `net_resolve_ipv4_ms(host, ms)`. sandhi then passes its deadline through.

## Consumer-side workaround

None possible from outside. sandhi checks the deadline before the lookup and documents the gap on
`_sandhi_client_resolve_dl_a` (src/http/client.cyr) and `_sandhi_resolve_ipv4_query_tmo_a` (src/net/resolve.cyr).
sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 1.
