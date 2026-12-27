# Development Tools — Linux (x86_64 dev / verification host)

> One file **per environment** so moving env→env we install the proper tools
> up front instead of discovering a gap mid-debug. This is the **x86_64 Linux
> dev box** — the primary build + cross-emit + cross-host-verify machine.
> Siblings (to be added): `dev-tools-macos.md`, `dev-tools-windows.md`.
>
> Reference distro: **Arch Linux** (`pacman`). `apt` equivalents are listed for
> Ubuntu-based hosts (e.g. the `pi` aarch64 target host, the GitHub CI's Linux runners, which
> run `ubuntu-26.04`).

## Why this matters (the v6.0.45 lesson)

The cross-OS self-host gate cross-builds cycc for **every** target on this one
Linux box, then verifies. Two capabilities make platform bugs cheap to fix:

- **Run target binaries locally** — `qemu-user` runs the aarch64 and riscv64 ELF cycc and
  `wine` runs the Windows PE `cycc.exe` **here**, so a self-host miscompile
  (e.g. the shared `_TARGET_MACHO`-undefined bug) is reproduced + bisected in a
  ~30 s local loop instead of round-tripping to `pi`/`cass` every iteration.
- **Disassemble any target** — `llvm-objdump` reads x86-64 / aarch64 / riscv64 / PE /
  Mach-O, so a codegen bug can be read straight out of the emitted binary.

When these were missing, platform debugging stalled — install them first.

## One-shot install (Arch / pacman)

```sh
sudo pacman -S --needed \
  qemu-user qemu-system-x86 qemu-system-aarch64 qemu-system-riscv wine llvm binutils gcc clang gdb \
  lldb openssh python python-yaml tinyxxd file coreutils diffutils cpio parted mtools edk2-ovmf \
  openssl curl git tar gzip rustup
rustup default stable
```

Arch has no `xxd` package: `xxd` comes from `tinyxxd` (above) or from `vim`.

Ubuntu/Debian (`pi`, CI images):

```sh
sudo apt-get install -y \
  qemu-user qemu-system-x86 qemu-system-arm qemu-system-riscv wine llvm binutils gcc clang gdb lldb \
  openssh-client python3 python3-yaml xxd file coreutils diffutils cpio parted mtools ovmf openssl \
  curl git tar gzip rustup
rustup default stable
```

The gates read nothing beyond these packages and the cyrius checkout: since 6.7.16 no other
project's checkout, built or not (`release-gate.sh` step 4 also needs the five verification
hosts over `ssh`, and one driver row needs **outbound HTTPS to 1.1.1.1:443** — see *The network*
below). The table under *What the gates need* is the measurement behind both lines.

On Ubuntu 26.04 `qemu-user` ships the static binaries (named `qemu-aarch64`) and there is no
`qemu-user-static` package. On an older Ubuntu / Debian `qemu-user` still provides `qemu-aarch64`;
its `qemu-user-static` package names the binary `qemu-aarch64-static`, which this file's commands
do not call.

## Tools

| Tool | Arch pkg | apt pkg | Why it's needed | Verify |
|------|----------|---------|-----------------|--------|
| `qemu-aarch64` | `qemu-user` | `qemu-user` | Run the **aarch64 ELF** cycc locally — reproduce/bisect the native-aarch64 self-host without SSHing to `pi`. ⚠ A test that runs ITSELF as a child (`argv(0)` or `/proc/self/exe`) runs under it only with an aarch64 `binfmt_misc` entry — `qemu-user-binfmt` (Arch, Debian / Ubuntu): without one the child's `execve` fails `ENOEXEC`, the spawn answers 127, and those rows read as false aarch64 defects (see *Local self-host repro*). ⚠ qemu-user implements no `process_vm_readv` / `process_vm_writev` (-38): `crossos/ns_rootfs_syscalls.tcyr` reads 14 passed / 5 failed under it and is green on `pi` (6.7.16's D75) | `qemu-aarch64 --version`; the entry: `ls /proc/sys/fs/binfmt_misc/qemu-aarch64` |
| `qemu-riscv64` | `qemu-user` | `qemu-user` | Run the **riscv64 ELF** output and `cycc_riscv64` built for riscv64 (6.8.1). See *riscv64* below: some tests fail under it and pass on the board, and a crash under it leaves a core file | `qemu-riscv64 --version` |
| `qemu-system-x86_64` | `qemu-system-x86` | `qemu-system-x86` | **`check.sh` gate** — `scripts/qemu-boot-gate.sh` really BOOTS the `kernel;` build and asserts it writes `AGNOS` to serial. **Absent → the gate exits 77, a SKIP: check.sh still exits 0** (`GREEN, with N gate(s) SKIPPED`), while `release-gate.sh` step 3 fails on it; CI sets `CYRIUS_REQUIRE_BOOT=1` to make it a hard FAIL | `qemu-system-x86_64 --version` |
| `qemu-system-riscv64` | `qemu-system-riscv` | `qemu-system-riscv` | Boot a **riscv64 kernel image** (6.8.4): `qemu-system-riscv64 -M virt -nographic -kernel <image>`, for the ELF of `--target=riscv64-bare-metal-elf` and for the flat file of `-bin`. The machine starts under OpenSBI, which comes in a package of its own that this one pulls in: `qemu-system-riscv-firmware` on Arch, `opensbi` on Ubuntu. Three `check.sh` gates boot with it; absent, or without the firmware → exit 77, as above. Ctrl-A X ends a machine that does not power off | `qemu-system-riscv64 --version`; `ls /usr/share/qemu/opensbi-riscv64-generic-fw_dynamic.bin` |
| `wine` | `wine` | `wine` | Run the **Windows PE** `cycc.exe` locally — reproduce/bisect the Windows self-host without SSHing to `cass` | `wine --version` |
| `llvm-objdump` | `llvm` | `llvm` | Disassemble **x86-64 / aarch64 / riscv64 / PE / Mach-O** — read codegen out of any emitted target binary (binutils' x86-64 `objdump` refuses riscv64: "can't disassemble for architecture UNKNOWN") | `llvm-objdump --version` |
| `llvm-mc` | `llvm` | `llvm` | Assemble one riscv64 instruction to its word: what the riscv64 gates compare the backend's words with (6.8.1; see *riscv64* below) | `llvm-mc --version` |
| `objdump` / `nm` | `binutils` | `binutils` | x86-64 ELF disasm (several check.sh gates read `objdump -d`) / quick header and symbol dumps | `objdump --version` |
| `gdb` | `gdb` | `gdb` | Debug the x86-64 Linux cycc + emitted ELF | `gdb --version` |
| `lldb` | `lldb` | `lldb` | Debug under wine / inspect Mach-O-shaped output | `lldb --version` |
| `ssh` / `scp` | `openssh` | `openssh-client` | **Authoritative** cross-host self-host verification on real hardware (`ecb`/`ach`/`pi`/`cass`/`rv`) — see `scripts/cross-os-selfhost.sh` | `ssh -V` |
| `python` + `pyyaml` | `python` `python-yaml` | `python3` `python3-yaml` | Validate `.github/workflows/*.yml` locally; CI parses PE headers with python, and some check.sh gates (`scripts/sign-efi-gate.sh` among them) run python helpers | `python3 -c "import yaml"` |
| `xxd` | `tinyxxd` (or `vim`) | `xxd` | Inspect Mach-O/PE magic; the macOS tarball builders read magic with it (`macos_tarball_ships_release_scripts.sh` axis 5 SKIPs without it) | `xxd -v` |
| `file` | `file` | `file` | Confirm emitted binary format (`Mach-O … arm64`, `PE32+`, `ELF … aarch64`) | `file --version` |
| `sha256sum` | `coreutils` | `coreutils` | Byte-identical self-host proof + release checksums | `sha256sum --version` |
| `tar` | `tar`* | `tar` | Bundle `src/ lib/ VERSION` for shipping to verification hosts | `tar --version` |
| `openssl` | `openssl` | `openssl` | **`check.sh` gate** — `scripts/sign-efi-gate.sh` uses it as the *independent oracle* (it is not used by the signer) that `cyrius sign-efi`'s Authenticode signature is one real UEFI firmware would accept. **Absent → `SKIP sign-efi-gate: openssl not available`, exit 77** (a SKIP, as above) | `openssl version` |
| `curl` | `curl` | `curl` | Release + install paths (`scripts/ci.sh`, `install.sh`, `release-lib.sh`) and **the only sanctioned way to reach the GitHub API** — `gh` is banned per CLAUDE.md | `curl --version` |

\* `tar`, `getent`, `cmp`, `printf` ship in the base system.

> ⚠ **A gate whose tool is missing SKIPs** (exit 77) — the `qemu-system-*` and `openssl` ones above, and the rows marked SKIP in
> *What the gates need* below. check.sh still exits 0, its summary `GREEN, with N gate(s) SKIPPED`
> listing them. That is the same green-checkmark-over-nothing shape the cross-OS principle exists
> to stop, and `release-gate.sh` refuses it: step 3 fails on any SKIP not named in
> `RG_SKIP_ALLOW`, which is EMPTY since 6.7.16. On a box that gates releases, every package in
> the install lines above is required, not optional.

## What the gates need (measured 6.7.16)

Measured over every file check.sh and the release gate run — `tests/gates/**/*.sh`,
`programs/checks/*.cyr`, `scripts/check.sh`, `scripts/release-gate.sh` and the `scripts/*.sh`
gates and legs they call (`qemu-boot-gate.sh`, `sign-efi-gate.sh`, `agnos-crossbuild-gate.sh`,
`cross-os-selfhost.sh`, …): each `command -v` probe, each hard-coded tool path and each tool
invoked in a non-comment line. Packages are Arch / apt; "base" ships in a minimal install.

SKIP in the last column is one rule since 6.8.2: the gate names each leg the missing tool left out, runs the rest, and
exits 77 (a red row in the rest is still exit 1). No gate ends in PASS over a leg it could not run:
`tests/gates/toolchain/check_driver_skip_is_not_pass.sh`, axes 11 - 13.

| Package (Arch / apt) | Tools | What runs them | Missing → |
|---|---|---|---|
| `qemu-user` | `qemu-aarch64` | ~110 gates (aarch64 builds run locally) | SKIP |
| `qemu-user` | `qemu-riscv64` | the `tests/gates/platform/riscv64_*.sh` gates that run a program, and the `rv64` row of the gates that read `tests/gates/drivers.inc` (6.8.1). 6.8.2: `qemu_corpus_runs.sh`; `cli_riscv64_target.sh` (`cyrius --riscv64`; it reads `/usr/bin/qemu-riscv64`, as the CLI does); the gates that run the riscv64 CLI: `win_cli_refuses_foreign_targets.sh` (rows R), `capacity_meters_host_fork.sh`, `emit_js_per_host_fork.sh`, `pulsar_is_x86_linux_host_verb.sh`; `ci_installs_the_release_tarball.sh` axis 10 (the installed CLI's riscv64 program). 6.8.4: `riscv64_tarball_installs.sh` axes 3 and 4 (the archive's programs, and its install) | SKIP; `qemu_corpus_runs.sh` and `cli_riscv64_target.sh` run nothing |
| `qemu-system-x86` | `qemu-system-x86_64` | `scripts/qemu-boot-gate.sh`, `tests/gates/codegen/dce_kernel_compaction_boots.sh`, the driver's EFI rows (`programs/checks/platform_efi.cyr`); the opt-in row 4 of `tests/gates/memory/alloc_first_chunk_small_board.sh` | SKIP (the two shell gates FAIL under `CYRIUS_REQUIRE_BOOT=1`) |
| `qemu-system-aarch64` / `qemu-system-arm` | `qemu-system-aarch64` | `tests/gates/platform/mem_chunks_bare_metal_aarch64.sh`, `tests/gates/platform/aarch64_kernel_fn_address.sh` (each boots a bare-metal aarch64 image) | SKIP |
| `qemu-system-riscv` | `qemu-system-riscv64`, OpenSBI | `scripts/qemu-boot-gate.sh` (`programs/boot_sbi.cyr` through the CLI, both files), `tests/gates/platform/riscv64_kernel_boots.sh`, `tests/gates/platform/mem_chunks_bare_metal_riscv64.sh` (6.8.4; CI's `bare-metal-boot` job runs the three) | SKIP; the shapes and headers are still checked. FAIL under `CYRIUS_REQUIRE_BOOT=1` |
| `wine` | `wine`, `winepath`, `wineserver` | ~100 gates (PE builds run locally) | SKIP |
| `llvm` | `llvm-objdump` | 9 gates (e.g. `ir_nop_harvest.sh`, `lazy_init_release_fence.sh`) | FAIL or SKIP, per gate |
| `llvm` | `llvm-mc` | `riscv64_identity.sh`, `riscv64_core.sh`, `riscv64_asm_arms.sh` (6.8.1) | SKIP; the last two run their other rows |
| `binutils` | `objdump`, `readelf`, `ld` | `objdump` in 25 gate files (disassembly checks, `agnos-crossbuild-gate.sh` among them), `readelf` in 11 (`object_hides_libc_names.sh`, `dyn_checked.sh`, …), `ld` in `dyn_checked.sh` | FAIL or SKIP, per gate |
| `gcc` | `gcc`, `cc` | `call_site_stack_alignment.sh`, `ffi_stack_protected_extern_c.sh` (gcc), `default_named_args_checked.sh`, `header_spellings_and_size.sh` (cc); `scripts/install.sh` builds the dlopen helper into check.sh's staged `CYRIUS_HOME`, which the driver's libssl `.tcyr` groups, its live TLS row and `tls_libssl_hostname_binding.sh`'s libssl legs read (`$CYRIUS_HOME/dlopen-helper`, else `$HOME/.cyrius/dlopen-helper`) | SKIP |
| `clang` | `clang` | `header_spellings_and_size.sh` (the aarch64 / Darwin / Win64 header rows) | SKIP |
| `rustup` (then `rustup default stable`) | `rustc` (on PATH or in `~/.cargo/bin`) | the five rustc oracles: `derive_debug_rustc_oracle.sh`, `f32_parse_rustc_oracle.sh`, `f64_rust_surface_oracle.sh`, `float_shortest_rustc_oracle.sh`, `float_text_rustc_oracle.sh`; `release-gate.sh` step 3c re-runs their mutants | SKIP |
| `parted`, `mtools`, `edk2-ovmf` / `ovmf` | `parted`, `mformat` / `mcopy` / `mmd`, `OVMF_CODE.4m.fd` + `OVMF_VARS.4m.fd` | the driver's EFI rows: boot an EFI image under qemu + OVMF | SKIP. ⚠ The rows read OVMF at Arch's path, `/usr/share/edk2-ovmf/x64/`; Ubuntu's `ovmf` installs elsewhere, so there they SKIP |
| `cpio` | `cpio` | `alloc_first_chunk_small_board.sh`'s OPT-IN row 4 (`CYRIUS_ALLOC_VM=1`: packs the initramfs it boots); the default run does not need it | FAIL when the row is asked for |
| `diffutils` (base on Ubuntu) | `diff`, `cmp` | ~330 byte-identity lines across the gates (the tarball gates probe for them and SKIP) | FAIL, or SKIP where probed |
| `python` / `python3` | `python3` | `sign-efi-gate.sh`, `simd_direct_form.sh`, `cycc_parser_fuzz.sh`, `recursion_depth_bounded.sh`, `deps_git_cache_verified.sh`, … | FAIL or SKIP, per gate |
| `openssl` | `openssl` | `sign-efi-gate.sh` (the independent Authenticode oracle), the TLS gates' `s_server` peers (`tls_first_use_thread_race.sh`, `tls_libssl_hostname_binding.sh`, …) | SKIP |
| `tinyxxd` or `vim` / `xxd` | `xxd` | `macos_tarball_ships_release_scripts.sh` (the macOS tarball builders read Mach-O magic with it) | SKIP |
| `file` | `file` | `aarch64_tarball_ships_release_bins.sh`; `ci_installs_the_release_tarball.sh` axis 11 (6.8.2: release.yml's Verify step reads every binary with it); the image row of `riscv64_core.sh` | SKIP |
| `git` | `git` | ~40 gates (deps / lock / local-mode rows, `cyriusly_setup_bootstrap_and_env.sh`), `removed_symbol_census.sh` (the last release tag) | FAIL or SKIP, per gate |
| `tar`, `gzip` | `tar`, `gzip` | the release-tarball gates (`ci_installs_the_release_tarball.sh`, `install_paths_ship_init_templates.sh`, `aarch64_tarball_ships_release_bins.sh`, `riscv64_tarball_installs.sh`) | SKIP |
| `openssh` / `openssh-client` | `ssh`, `scp` | `release-gate.sh` step 4 (`scripts/cross-os-selfhost.sh`: ecb, ach, cass, pi, rv) | step 4 RED |
| base (`coreutils`, `util-linux`, `findutils`, `procps`, `gawk`/`mawk`, `sed`, `grep`, `bash`) | `timeout`, `sha256sum`, `od`, `dd`, `truncate`, `mkfifo`, `stat`; `setsid`, `setarch`, `unshare`, `mount`; `find`, `xargs`; `ps`; `awk`; `sed`; `grep`; `bash` | everywhere (`bash` also runs the pipefail checks, `gates_verdict_under_pipefail.sh`) | FAIL |

`tests/gates/toolchain/deps_relock_refused.sh` also wants one installed cyrius older than 6.6.4 and SKIPs
without it: `cyriusly install 6.6.3`, then `cyriusly use <the current version> --global` (an install
switches the active version).

No gate reads another project's checkout (6.7.16 — `tests/gates/toolchain/gates_read_only_the_tree.sh`
refuses one), so nothing beyond these packages, the cyrius checkout and the network below is
needed.

### The network

One check-driver row leaves the box: **`TLS live`** (`_tls_live_gate`, `programs/checks/services.cyr`)
connects to `1.1.1.1:443` and completes a TLS round-trip through the libssl backend and the
dlopen helper (an HTTP/1.1 response from `one.one.one.one`). It probes the address first (3 s); when it is unreachable the row SKIPs
("1.1.1.1:443 unreachable (no network)"), and since `RG_SKIP_ALLOW` is empty that SKIP turns
`release-gate.sh` step 3 RED. **A box that gates releases needs outbound TCP to 1.1.1.1:443.**
`tests/tcyr/crypto/tls_native_realpeer.tcyr` dials the same address and, without it, skips its
live rows inside the test (exit 0: no SKIP reaches the verdict, and that leg is simply not run).
The TLS gates (`tls_libssl_hostname_binding.sh`, `tls_first_use_thread_race.sh`,
`tls_native_client_auth_openssl.sh`) run against a local OpenSSL `s_server` on loopback. (The
cross-OS leg's `ssh` to ecb / ach / cass / pi / rv is step 4's, above.)

The cyrius compiler itself is **bootstrapped**, not packaged: `sh bootstrap/bootstrap.sh` (seed asm → `cybs` → `cycc`). No crates.io, no toolchain package — that's the point.

## What each capability unlocks

- **Cross-emit all targets here** — each target has its OWN source fork, so the driver file
  changes with the target, not just the env var (`scripts/build-macos-*-tarball.sh` and
  `scripts/cross-os-selfhost.sh` are the authority on which pairs are correct):

  - aarch64 ELF — `cat src/main_aarch64.cyr | build/cycc > cc_a64 && chmod +x cc_a64` gives the
    x86-64 cross compiler that emits aarch64 ELF; `cat src/main_aarch64_native.cyr | ./cc_a64 > cycc_a64`
    gives the aarch64-hosted compiler, the one that ships (`build/cycc-native-aarch64`, and `bin/cycc` of the
    aarch64 Linux archive since 6.8.5). `src/main_aarch64.cyr` through `./cc_a64` runs on ARM too: it is the cross
    compiler's own source, and no ARM machine installs it
  - riscv64 ELF — `cat src/main_riscv64.cyr | build/cycc > cc_rv && chmod +x cc_rv` gives the
    x86-64 cross compiler that emits riscv64 ELF; the same source through `./cc_rv` gives the
    riscv64-hosted compiler (one driver for both, 6.8.1)
  - x86 Mach-O — `cat src/main_x86_macho.cyr | CYRIUS_MACHO=1 build/cycc`
  - arm64 Mach-O — **two steps**: `cc_a64` as above, then
    `cat src/main_aarch64_macho.cyr | CYRIUS_MACHO_ARM=1 ./cc_a64`
  - Windows PE — `cat src/main_win.cyr | build/cycc > cycc_win`, then `cat src/main_win.cyr | ./cycc_win > cycc.exe`
  - cx bytecode — `cat src/main_cx.cyr | build/cycc`

  All from the x86 seed. ⚠ **arm64 Mach-O is the one that is NOT a one-liner**:
  `CYRIUS_MACHO_ARM=1 build/cycc` is refused by `src/backend/x86/fixup.cyr` (*"requires the
  aarch64 backend. Use ./build/cycc_aarch64"*) — it exits **1 after writing 0 bytes**, so a `>`
  redirect leaves a plausible-looking empty file. The env var selects the Mach-O *container*;
  the arm64 *instructions* come from the aarch64 backend, which on an x86 box only exists once
  `main_aarch64.cyr` has been cross-emitted.
- **Local self-host repro:** `qemu-aarch64 ./cycc_a64 < src/main_aarch64_native.cyr` and `wine ./cycc.exe < src/main_win.cyr` (run from the repo root, with `cycc_a64` / `cycc.exe` from the lines above) reproduce the real-hardware self-host result locally: each output equals its compiler byte for byte.
  ⚠ **A `.tcyr` that spawns itself needs an aarch64 `binfmt_misc` entry to run under `qemu-aarch64`** on an x86_64 host. `qemu-user` emulates one process: the test's child `execve` of its own aarch64 ELF goes to the host kernel, which without the entry refuses it `ENOEXEC` (`qemu-aarch64 -strace` shows `errno=8 (Exec format error)`), so the spawn answers 127 and every row that reads the child fails — a false aarch64 defect. Measured 2026-10-19 on this box with no entry: `crossos/exec_capture_status.tcyr` 13 passed / 14 failed (rc 14) and `crossos/process_capture_closed_std_fds.tcyr` 7 / 37 (rc 37), both green on real `pi`. Install `qemu-user-binfmt` (Arch `extra`; Debian / Ubuntu) and check `ls /proc/sys/fs/binfmt_misc/qemu-aarch64`, or run those files with `sh scripts/qemu-corpus.sh aarch64 <file.tcyr>`, which needs no entry on the host (6.8.2; see *riscv64* below), or on `pi`. The self-spawning files (derive the list, never quote its count): `grep -rlE 'argv\(0\)|/proc/self/exe' tests/tcyr --include='*.tcyr'`. `programs/dev/xb.cyr` prints this note when it runs such a file with no entry. (6.7.16; a cyrius program since 6.7.17)
  ⚠ **qemu-user has no `process_vm_readv` / `process_vm_writev`.** Both answer -38 under `qemu-aarch64` (11.1.2), so `crossos/ns_rootfs_syscalls.tcyr` reads 14 passed / 5 failed (rc 5) there and 19 / 19 on real `pi`. The file does not excuse them on aarch64 — a -38 there is its own defect signature (a number routed to no call) — so read those five rows on `pi` (6.7.16's D75, the user, 2026-10-20; the file's header says the same). The other two local emulators name what they lack instead of failing: the x86_64 `cxvm` prints `not run: this host has no <call> route` for the calls it refuses (`ns_rootfs_syscalls.tcyr`: 4 passed, 0 failed, 14 not-run lines; `sysinfo_uname.tcyr`'s uname / sysinfo and `platform/sandbox_syscalls.tcyr`'s prctl too), and `bench_timer_floor.tcyr` names its no-op-versus-clock-read row there (an interpreted no-op costs ~2 µs against a ~3 µs clock read), and a PE build under `wine` prints `not run: this wine prefix has no system roots` per group that needs the system trust store, plus `not run: wine's crypt32 does not set certificate property <id>` per memory-store row (`crossos/tls_system_trust_store.tcyr` in a fresh prefix: 170 passed, 0 failed). Neither fires on real hardware (cass reads 301 / 301). (6.7.16)
- **Authoritative verify:** `sh scripts/cross-os-selfhost.sh <ecb|ach|pi|cass|rv> [tcyr-subdir]` self-hosts on the real host (qemu/wine are for fast iteration; **real hardware is the gate** — see CLAUDE.md "Cross-OS self-host is non-negotiable, on REAL hardware"). Arg 2 is a **subdirectory of `tests/tcyr`**, not a filename glob: the release gate passes `crossos` for every host (`scripts/release-gate.sh` step 4), and a directory that does not exist is a hard `LIBTEST_FAIL` (`scripts/cross-os-selfhost.sh`, the `no such directory tests/tcyr/$LIBTEST` check) instead of a glob that matches nothing and passes. `CYRIUS_CROSS_OS_FULL=1` runs the whole `tests/tcyr` corpus instead (it alone also starts the lib-test, 6.7.12), and the hosts in the script's `CO_FULL_HOSTS` run it by default (6.7.12, D8 — ecb, ach and pi; cass since 6.7.14, when its full run reached zero; rv since 6.8.2; `CYRIUS_CROSS_OS_FULL=0` forces the subset). Safe to run concurrently (a private `mktemp -d` locally, a per-run `~/_cyaud_<id>` remotely, `C:\cyrius-tests\_cyaud_<id>` on cass): the release gate starts the legs beside check.sh and waits for them at step 4 (`CYRIUS_GATE_SERIAL=1` walks them one at a time after it).

## riscv64

The x86_64 Linux release has `cycc_riscv64` since 6.8.2, and a program is `cyrius build --riscv64 prog.cyr prog`, or
`cyrius run --riscv64 prog.cyr`. A riscv64 machine has a release of its own since 6.8.4
([the guide](../guides/cyrius-guide.md#targeting-riscv64-linux); what works is in
[platform-status.md](../platform-status.md), the decisions in [ADR-008](../adr/008-riscv64-target.md)). For work on the
compiler itself, build it from the tree, at the repo root:

```sh
cat src/main_riscv64.cyr | build/cycc > build/cycc_riscv64 && chmod +x build/cycc_riscv64
build/cycc_riscv64 < prog.cyr > prog && chmod +x prog
ulimit -c 0; qemu-riscv64 ./prog
```

In a cyrius checkout that has a `build/cycc`, `cyrius build --riscv64` runs the `cycc_riscv64` in `build/`, not the
installed one: build it again after a change.

**Under qemu.**

- ⚠ **Set `ulimit -c 0` first.** qemu-user writes a core file into the working directory when the program it runs
  crashes: `qemu_<program>_<date>-<time>_<pid>.core`, as large as the memory the program had mapped: 8 MB for the
  smallest program, 1.9 GB for `cycc_riscv64` built for riscv64 (measured 2026-12-23).
- **The corpus: `sh scripts/qemu-corpus.sh riscv64 [<directory under tests/tcyr> | <file.tcyr> | <list file>]`** (6.8.2;
  `aarch64` too). It builds the cross compiler from the tree, compiles the files and runs them here, together with the
  riscv64 programs they start: the kernel refuses those without a `binfmt_misc` entry, and the script gives each of its
  jobs one of its own, with no root and nothing installed (Linux 6.7). Where the system refuses a user namespace, it uses
  the host's own entry (package `qemu-user-binfmt`), which is how CI's `riscv64` job runs the corpus. Measured 2026-12-24
  under qemu 11.2: 974 files run, 964 pass, 7 skip and 3 fail as listed, for riscv64 and for aarch64.
- ⚠ **When a test fails here, run it on the board before looking for a bug.** What qemu-user cannot do is the list in that
  script, with the reasons: those 3 (`ns_rootfs_syscalls`, `path_failure_errno`, `thread_detach`, in
  `tests/tcyr/crossos/`). A row can name an
  older qemu: under 10.2.1, Ubuntu 26.04's, `mount_api_wrappers` fails too, and on riscv64 `sync_mutex_contended` every
  time.
- A test that measures time can miss it when it is emulated beside others. A file marked `# corpus: serial` runs alone,
  after the rest. A file that fails is run once more, alone, and its failed rows are printed; when it passes then and its
  source reads a clock or sets a timeout, it is named (`ran again alone, and passed`) and the run is not red.
- A file may take 600 s there (`CYRIUS_LIBTEST_TIMEOUT` sets another limit), on the board 90. Before 11.2 qemu runs a
  riscv64 program with threads many times slower: `sankoch_concurrent_codecs` takes 6 s under 11.2 and 85 s under 11.1
  on anshan, 27 s on the board, and more than 90 s on CI's runner, where the old limit killed it.
- `qemu-riscv64 -strace -D <log>` writes every system call to a file, by riscv64's own names and with the children's. A
  child that could not start shows as `execve(…) = -1 errno=8`.

The self-host in two steps: `r0` is the compiler for riscv64 built here, `r1` is what it builds of itself. They are the
same bytes.
`tests/gates/platform/riscv64_selfhost_qemu.sh` holds it, on a CPU with RV64GC and nothing more too, and CI's
`riscv64` job runs it.

```sh
cat src/main_riscv64.cyr | build/cycc_riscv64 > r0 && chmod +x r0
qemu-riscv64 ./r0 < src/main_riscv64.cyr > r1 && [ -s r1 ] && cmp r0 r1
```

**The release archive** (6.8.4). `sh scripts/build-linux-riscv64-tarball.sh <directory>` writes
`cyrius-<version>-riscv64-linux.tar.gz` and its `.sha256` from the tree, as the release does. It runs no riscv64 program, so
it needs no emulator. On the machine, `CYRIUS_VERSION=<version> CYRIUS_INSTALL_TARBALL=<the archive> sh install.sh` installs
it. Without `CYRIUS_VERSION` the installer asks GitHub for the newest release and refuses an archive of another version. Give
that run a `HOME` of its own: the installer adds a `PATH` line to the shell's start-up files.
`tests/gates/toolchain/riscv64_tarball_installs.sh` does it under qemu.

**A kernel image** (6.8.4). `qemu-system-riscv64` starts the ELF and the flat file alike. Six lines of the program follow the
firmware's, and QEMU ends by itself:

```sh
cyrius build --target=riscv64-bare-metal-elf programs/boot_sbi.cyr boot_sbi.elf
cyrius build --target=riscv64-bare-metal-bin programs/boot_sbi.cyr boot_sbi.bin
qemu-system-riscv64 -M virt -nographic -kernel boot_sbi.elf
qemu-system-riscv64 -M virt -nographic -kernel boot_sbi.bin
```

A boot there does not show that an image makes no unaligned load: QEMU's riscv64 takes one without a trap. With `-smp 4` the
firmware starts the image on one core, another from run to run. Nobody has run an image on the board: its kernel has no
`kexec`, so only U-Boot can start one, typed at the serial console.

**An instruction's word.** `llvm-mc` gives the word a line of assembly has; name the extensions, or `mul` is refused:

```sh
echo 'mul a0, a0, a1' | llvm-mc -triple=riscv64 -mattr=+m,+a,+f,+d -show-encoding
```

`llvm-objdump -d` reads the emitted executables as they are. `sh tests/gates/platform/riscv64_core.sh --write` makes the
backend's table of words again; read its diff.

**The board, `ssh rv`.** An Orange Pi RV2: 8 SpacemiT X60 cores (RVA22 with the vector extension, which cyrius does not
use), 8 GB of memory, 4 KB pages. It runs Armbian with an Ubuntu 24.04 userland on Linux 6.18. gcc 13.3, binutils 2.42
(so `objdump -d` works there), python3 and curl are installed; git, `file`, gdb and xxd are not. Work in a directory of
your own under the home directory and remove it when done.

```sh
sh scripts/cross-os-selfhost.sh rv crossos
```

is its leg of the release gate (6.8.1). The compiler built here rebuilds itself on the board, twice, and the three files
must be the same bytes; then cxvm, the native CLI (`cyrius self` too) and the compiler's flags are checked. Since 6.8.4 the
release archive is built here, installed there and worked with (`INSTALL_FAIL: rv` when that fails). It runs the
whole corpus, as every host in the script's `CO_FULL_HOSTS` does (6.8.2): half an hour on the idle board (measured
2026-12-23).

## Verify your env

```sh
for t in qemu-aarch64 qemu-riscv64 qemu-system-x86_64 qemu-system-aarch64 qemu-system-riscv64 wine \
         llvm-objdump llvm-mc objdump nm readelf gcc cc clang gdb lldb ssh scp tar gzip xxd file sha256sum \
         diff cmp cpio parted mformat python3 openssl curl git; do
  command -v "$t" >/dev/null 2>&1 && echo "✅ $t" || echo "❌ $t  (install per table above)"
done
python3 -c "import yaml" 2>/dev/null && echo "✅ pyyaml" || echo "❌ pyyaml"
[ -f /usr/share/edk2-ovmf/x64/OVMF_CODE.4m.fd ] && echo "✅ OVMF (Arch path)" || echo "❌ OVMF at /usr/share/edk2-ovmf/x64/"
```

On anshan, the primary development machine, every line is a ✅ (2026-12-25: qemu 11.2.0, wine 11.23, llvm 23.1.7). What it does
not have: `qemu-user-binfmt`, which `scripts/qemu-corpus.sh` does without, and a program for a serial line, which a kernel
image on the board needs (`picocom`).

A `❌` on `qemu-aarch64`, `qemu-riscv64` or `wine` means platform self-host bugs can only be
reproduced by SSHing to `pi`/`rv`/`cass` — install them before any cross-target
codegen work. A `❌` on a `qemu-system-*` or on `openssl` is worse in kind: those
gates do not fail, they **SKIP**, so check.sh comes back `GREEN, with N gate(s)
SKIPPED` over untested kernel boot and untested EFI signing — and the release gate
then fails. The same holds for every row marked SKIP in *What the gates need*.
