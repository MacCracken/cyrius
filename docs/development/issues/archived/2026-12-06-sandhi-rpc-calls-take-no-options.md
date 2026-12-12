# sandhi: the RPC / WebDriver calls take no request options (no timeout, cap, pool; no DELETE with options) — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (sandhi 1.14.8, `519d0c3` / `34c992c`, vendored byte-identical by the refold lane, commit ff6bc1895): `sandhi_http_put_opts(_a)` and `sandhi_http_delete_opts(_a)` are new, and every `sandhi_wd_*` / `sandhi_ap_*` verb takes its endpoint's registered options (`sandhi_rpc_set_default_options`: timeout, reply cap, pool) — a call can be bounded in time and its reply cap raised, DELETE included. CHANGELOG [6.7.19]

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — measured on cyrius 6.7.18 (sandhi 1.13.7, x86_64 Linux), 2026-12-06.
**Placement:** unpinned — 6.x-line backlog.
**Discovered:** 2026-12-06, by yantra 1.2.1's P(-1) audit (findings A07, A08, A09, A74).
**Severity:** Medium. A WebDriver / Appium client built on `sandhi_wd_*` / `sandhi_rpc_call` cannot bound
a call in time. A stalled driver blocks the test for ever. The client also cannot raise the 256 KiB reply
cap, so a large page source fails, or reuse a connection. And every call allocates a fresh 256 KiB receive
buffer from the default heap. yantra has worked around it (below), except for DELETE.
**Affects:** sandhi 1.13.7 (cyrius ≤ 6.7.18).

## Summary

- `sandhi_rpc_call(_a)` → `_sandhi_rpc_http_send_a` builds options only to carry an endpoint's registered TLS
  policy. Connect, read and total timeouts, `max_response_bytes` and `pool` are never set, so the HTTP
  layer runs with no deadline (`read_ms` 0 → no `SO_RCVTIMEO`, blocking connect) and the default 256 KiB
  cap. Every `sandhi_wd_*` / `sandhi_ap_*` verb goes through it.
- The receive buffer is `alloc_via(a, cap + 1)` per request. With `default_alloc()` (what every non-`_a`
  `sandhi_wd_*` uses) that is 256 KiB of the never-freed heap per call: ~800 KB per WebDriver click. On
  Windows the heap is 16 MB, after which every allocation is its own `VirtualAlloc`.
- There is `sandhi_http_get_opts(_a)` and `sandhi_http_post_opts(_a)`, but no DELETE (or PUT) with options.
  So a W3C `DELETE /session/{id}` cannot be bounded at all.
- Even on the `_a` paths, some per-connection state comes from the default heap. yantra measures ~0.5–5 KB
  per call left behind with everything else in a reset arena. `sandhi_json_build_a` also takes its bytes
  from the default heap.

## Reproduction

Start an endpoint that accepts the connection and never answers. For example, a Python listener that calls
`accept()` and then sleeps. `sandhi_wd_get_url("http://127.0.0.1:9988", "s")` does not return: in a run on
2026-12-06 it was still blocked when `timeout 8` killed it (exit 124).

On the allocation side, yantra's benchmark measured ~266 KB of default heap per WebDriver eval and ~808 KB
per actionable click on 1.2.0, against a live chromedriver.

## Proposed fix

- An endpoint-keyed default-options registry, like the TLS-policy one
  (`sandhi_rpc_set_default_options(base_url, opts)`), consulted by `_sandhi_rpc_http_send_a`; and/or `_opts`
  variants of `sandhi_rpc_call` and the `sandhi_wd_*` verbs.
- `sandhi_http_delete_opts(_a)` / `sandhi_http_put_opts(_a)`.
- Size the receive buffer to the response (`Content-Length`, or grow), not to the cap.
- Route the remaining per-connection allocations through the caller's allocator.

## Consumer-side workaround

yantra 1.2.1 (`src/protocol/webdriver.cyr`) builds its W3C requests itself on `sandhi_http_get_opts_a` /
`sandhi_http_post_opts_a`. Each request gets explicit options: connect 15 s; 60 s, or 330 s for page loads;
256 KiB, or 16 MiB for source and scripts; the endpoint's pin. It runs in a per-session arena that is reset
per call, and yantra parses the replies with bayan. The session DELETE still goes through
`sandhi_wd_delete_session` (for the registered pin), unbounded. yantra CHANGELOG [1.2.1].
