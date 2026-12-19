# `_net_conf_scan` / `_net_is_localhost` are private, the nameserver scan is IPv4-only, and there is no IPv6 text parser — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane tls, TL-9, commit `d5f0090a6`, its comments completed by TL-18r, `3c66abaf0`. `lib/net.cyr` has public names for all of it: `net_is_localhost`; `net_hosts_ipv4` / `net_hosts_ipv6` and `net_nameserver_ipv4` / `net_nameserver_ipv6` by file path; `net_parse_ipv6(text, out16)`; `net_if_index(name)`; and `sockaddr_in6_scoped`, `net_connect_nb6_scoped` and `sock_sendto6_scoped`, so a nameserver `fe80::1%eth0` can be dialled. An interface is found by NAME on Linux and macOS only; Windows and agnos answer -1 for a name, and a decimal zone works everywhere. `_net_is_localhost` and `_net_conf_scan` answer as before until a sandhi release has moved. No decision was needed. TL-11, commit `3cb9196c4`, uses the new reader: `net_resolve_ipv4` asks the first IPv6 nameserver when resolv.conf lists no IPv4 one. Rows: tests/tcyr/crossos/net_resolver_helpers.tcyr, 4,000 generated texts against sandhi's own parser among them; six mutants RED. CHANGELOG [6.7.22])

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `_net_is_localhost` (lib/net.cyr:1268) and `_net_conf_scan` (:1326) are still private, no `net_parse_ipv6` exists, and `_net_sa6_fill` (:180) leaves `sin6_scope_id` 0.
**Placement:** 6.7.22 — native TLS and the resolver (picked at the open, 2026-12-18; wave 1, lane tls, unit T2) — never 7.x.
**Discovered:** 2026-12-07, by sandhi 1.14.1's P(-1) audit.
**Severity:** Low. A consumer depends on private names, or copies them.
**Affects:** cyrius ≤ 6.7.18 (`lib/net.cyr`); sandhi as vendored in `lib/sandhi.cyr`.

## Summary

sandhi 1.14.1 answers `localhost`, `*.localhost` and `/etc/hosts` IPv4 entries without DNS, and reads the first IPv4
nameserver of `/etc/resolv.conf`, by calling the stdlib's **private** `_net_is_localhost` and `_net_conf_scan` rather
than copying them. A private name can change without notice.

- `_net_conf_scan` yields IPv4 nameservers only. So that a resolv.conf listing only IPv6 nameservers (an IPv6-only
  network's RDNSS, a container's IPv6 DNS) is still used, sandhi carries its own pass over the same file for
  `nameserver <IPv6>` and queries that nameserver over UDP/IPv6.
- lib/net.cyr has no IPv6 text-form parser, so sandhi carries one for IPv6 literal URLs.
- A scoped link-local nameserver (`fe80::1%eth0`) is refused: `_net_sa6_fill` carries no `sin6_scope_id`.

## Reproduction

```sh
grep -n '^fn _net_is_localhost\|^fn _net_conf_scan\|^fn net_parse_ipv6' lib/net.cyr   # two private fns, no parser
grep -n 'scope_id' lib/net.cyr                                                         # stays 0 (memset)
```

## Proposed fix

- Public, stable names for the two scanners, with an IPv6 (or both-family) mode for the nameserver scan.
- `net_parse_ipv6(text, out16)`.
- For link-local nameservers, a scope-carrying `sockaddr_in6` builder and `if_nametoindex`.

sandhi then drops its parser, its IPv6 scan and the private calls.

## Consumer-side workaround

sandhi calls the private functions (src/net/resolve.cyr) and carries `_sandhi_net_parse_ipv6` and
`_sandhi_resolve_nameserver6_in` / `_sandhi_resolve_ns6_line` (src/net/resolve.cyr). sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 2.
