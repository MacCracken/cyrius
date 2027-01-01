# `net_resolve_ipv4` asks no nameserver on AGNOS: no name but `localhost` and those in /etc/hosts resolves there — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.8** (commits 9d7a5e6f7, 62eef6721, c81df2464; rows 36260cf44): the kernel's nameserver is asked over #51 to #54,
then the first IPv4 one of /etc/resolv.conf, never 127.0.0.1, under the same clock and with the same checks of the answer as elsewhere, and the sender is
compared. `async_resolve` gives a task there. Gate agnos_name_lookup.sh, 41 rows, against the fake kernel. ⚠ The filed program was NOT run on an agnos: the
first boot has to look at one thing first, whether udp_recv#53 writes the sender's address in the kernel's form (10.0.2.3 = 0x0A000203) and its port as a
plain number. If it does not, every answer is dropped and a name is -1 after 4 s. CHANGELOG [6.8.8].
Was: 🟡 **OPEN**
**Placement:** 6.8.8 (the user, 2026-12-31: "Yes, in 6.8.8", so that sandhi 1.15.0, which pins it, can use it). Read against 6.8.7's source the same day: the claims hold.
**Discovered:** 2026-12-31, by voyager (a web browser in Cyrius), whose requests through sandhi all failed on AGNOS.
**Severity:** High for programs on AGNOS that name a host, none elsewhere.
**Affects:** 6.7.24 and 6.8.7. Read in the code of both (`udp_socket`, `lib/net.cyr:736` in 6.8.7); what was run on AGNOS is
sandhi's copy of the same steps, from 6.7.24, on agnos 1.59.1 in QEMU.

## Summary

The comment over `net_resolve_ipv4` says it: "agnos has no BSD UDP socket, so there only the first three steps can succeed".
There was no ticket for it. The kernel has what is missing, in its own calls:

- `udp_bind` / `udp_send` / `udp_recv` / `udp_unbind`, #51 to #54, which `lib/syscalls_x86_64_agnos.cyr` wraps as `sys_udp_*`;
- `net_config`#61, whose field 3 is the nameserver out of the DHCP lease (`sys_net_config(3)`). ⚠ AGNOS has no
  `/etc/resolv.conf`, so the file step finds none, and 127.0.0.1 is no answer there.

sandhi's lookup is a copy of the same steps over the same `udp_socket()`, and fails for the same reason. It is filed there as
well: `sandhi/docs/development/issues/2026-12-31-voyager-no-host-is-found-by-name-on-agnos.md`. Solved here, sandhi could call it.

## Reproduction

`cyrius build --agnos`, on an agnos with a network card (QEMU: `-netdev user,id=u -device virtio-net-pci,netdev=u`):

```
fn main() {
    alloc_init();
    print_num(net_resolve_ipv4("example.com"));      # -1 by the code; on Linux an address
    return 0;
}
var r = main();
sys_exit_group(r);
```

In the same boot `whirl https://example.com` fetches the page: it finds the address with taar.

## Asked

On AGNOS, the DNS step over `sys_udp_*`, to the kernel's nameserver first and one in /etc/resolv.conf second, under the same clock
(`net_resolve_ipv4_ms`) and with the same checks of the answer as on the other systems.

taar has all of it for AGNOS, and whirl, dig and yo run on it: `_taar_plat_dns_server`, `_taar_plat_udp_*` and `_taar_resolv_choose`
(`taar/src/dns.cyr`). ⚠ Its addresses are in the other byte order: 10.0.2.3 is 0x0A000203 in taar and 0x0302000A here.

## Workaround

`sandhi_client_set_resolver` with taar's `taar_resolve_ipv4` (voyager, `src/fetch.cyr`, `vf_lookup`).
