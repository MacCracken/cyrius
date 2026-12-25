# The aarch64 Linux archive ships `src/main_aarch64.cyr`'s compiler; CI and the pi leg test `src/main_aarch64_native.cyr`'s as "the one that ships"

**Status:** 🟡 **OPEN**: the repair decides which compiler an ARM user has, so it waits for the user's answer.
**Placement:** unplaced — the user's to place; found by the 6.8.4 lane plat and filed at that release's close — never 7.x.
**Discovered:** 2026-12-25, by the review of the 6.8.4 lane plat; the repro was run again in the lane's fix step
**Severity:** Low
**Affects:** every release with an aarch64 Linux archive; measured on 6.8.3 (tree `172935d80`)

## Summary

`release.yml`'s step "Build native aarch64 compiler" builds `src/main_aarch64.cyr` twice, and the package step copies the
result as the archive's `bin/cycc`. `ci.yml` (job aarch64-native: "the SHIPPED native compiler", "the binary ARM users
actually run") and the pi leg of `scripts/cross-os-selfhost.sh` ("The fork ARM users actually install is
src/main_aarch64_native.cyr") say that the other source ships. CI's aarch64-native job self-hosts, runs the consumer flow
and runs the corpus with the native fork only. On pi the shipped source is self-hosted too (r1 == r2).

For a Linux program both write the same bytes. They differ in what else they take, and in what they say:

- the shipped one still has the Mach-O writer: with `CYRIUS_MACHO_ARM=1` it writes a Mach-O, exit 0. The native fork
  refuses by name.
- under `CYRIUS_TARGET_WIN=1` the shipped one names `./build/cycc` and `./build/cycc_aarch64`, paths that an ARM install
  does not have.
- `cyrius self`, `cyrius pulsar`, `cyrius soak` and `bootstrap/bootstrap.sh` name the native fork as this machine's
  compiler. On ARM the command that they print therefore writes other bytes than the installed `bin/cycc` has (measured
  on pi); on riscv64, Intel macOS and Windows the bytes are the same.

## Reproduction

On x86_64 Linux, in the tree, with `build/cycc_aarch64` built from it:

```sh
build/cycc_aarch64 < src/main_aarch64.cyr > ship
build/cycc_aarch64 < src/main_aarch64_native.cyr > nat
chmod +x ship nat; ls -l ship nat; cmp nat build/cycc-native-aarch64
echo 'var x = 42;' | CYRIUS_MACHO_ARM=1 qemu-aarch64 ./ship | od -An -tx1 -N4
echo 'var x = 42;' | CYRIUS_MACHO_ARM=1 qemu-aarch64 ./nat
echo 'var x = 42;' | CYRIUS_TARGET_WIN=1 qemu-aarch64 ./ship
```

Measured:

```
ship 3538432 bytes, nat 3538256 bytes; nat is build/cycc-native-aarch64
cf fa ed fe                       (ship: a Mach-O, exit 0)
error: CYRIUS_MACHO_ARM=1: this native aarch64-Linux cycc has no Mach-O emitter (...)            (nat: exit 1)
error: CYRIUS_TARGET_WIN=1 requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_aarch64.   (ship: exit 1)
```

Without either variable both compile `var x = 42;` to the same 65968 bytes.

## The question

Which source is the aarch64 Linux archive's `bin/cycc`?

1. `src/main_aarch64_native.cyr`. `release.yml` builds it in the second step, and the archive holds what CI and the pi
   leg test, and what the tracked `build/cycc-native-aarch64` is. An ARM user who sets `CYRIUS_MACHO_ARM=1` gets a refusal
   where a Mach-O was written.
2. `src/main_aarch64.cyr`, as today. Then CI's job and the pi leg build and test that one as the shipped one, their
   comments change, `_self_host_src()` (`cbt/build.cyr`) and `bootstrap/bootstrap.sh` name it for aarch64 Linux, and what
   the native fork is for has to be said.

## Acceptance

- One source is named in `release.yml`, `ci.yml`, the pi leg, `_self_host_src()` and `bootstrap/bootstrap.sh`.
  `tests/gates/toolchain/self_host_src_per_target.sh` compares the hosts' recipes and is the place for the row.
- On pi, the compiler that the command printed by `cyrius self` writes has the installed `bin/cycc`'s bytes.
