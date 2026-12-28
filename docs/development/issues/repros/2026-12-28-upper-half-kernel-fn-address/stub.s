// Turns the MMU on, maps physical 0 - 2 GiB at 0xFFFF000000000000, takes the lower half away, prints SCTLR_EL1.SA as it was at
// reset ("S1"), and enters the kernel at 0xFFFF000043000078. A fault prints ! ESR FAR sp and powers off.
.text
_start:
  // tables at 0x42010000 (L0) and 0x42011000 (L1); zero L0/L1/empty
  ldr x10, =0x42010000
  ldr x11, =0x42013000
1: str xzr, [x10], #8
  cmp x10, x11
  b.lo 1b
  ldr x10, =0x42010000
  ldr x12, =0x42011003
  str x12, [x10]
  ldr x10, =0x42011000
  ldr x12, =0x00000000000405      // block, AF, attr1 = device
  str x12, [x10]
  ldr x12, =0x40000701            // block, AF, SH inner, attr0 = normal
  str x12, [x10, #8]
  ldr x12, =0x00FF                // attr0 normal WB, attr1 device nGnRnE
  msr mair_el1, x12
  ldr x12, =0x5B5103510          // IPS 48bit(5<<32), TG1 4K(2<<30), SH1 3<<28, ORGN1 1<<26, IRGN1 1<<24, T1SZ 16<<16, TG0 0, SH0 3, ORGN0 IRGN0, T0SZ 16
  msr tcr_el1, x12
  ldr x12, =0x42010000
  msr ttbr0_el1, x12
  msr ttbr1_el1, x12
  adr x12, vec
  ldr x13, =0xFFFF000000000000
  add x12, x12, x13
  msr vbar_el1, x12
  mov x0, #3<<20
  msr cpacr_el1, x0
  isb
  mrs x20, sctlr_el1
  mov x21, x20
  orr x20, x20, #1
  msr sctlr_el1, x20
  isb
  adr x12, hi
  add x12, x12, x13
  br x12
hi:
  ldr x12, =0x42012000            // an empty table: the lower half is gone
  msr ttbr0_el1, x12
  isb
  tlbi vmalle1
  dsb sy
  isb
  // say the SA bit (3) of SCTLR as it was at reset
  ldr x9, =0xFFFF000009000000
  mov w8, #'S'
  str w8, [x9]
  ubfx x8, x21, #3, #1
  add w8, w8, #'0'
  str w8, [x9]
  mov w8, #' '
  str w8, [x9]
  ldr x12, =0xFFFF000043000078
  br x12
.balign 2048
vec:
.rept 16
.balign 128
  b fault
.endr
fault:
  ldr x9, =0xFFFF000009000000
  mov w8, #'!'
  str w8, [x9]
  mrs x7, esr_el1
  bl hex
  mrs x7, far_el1
  bl hex
  mov x7, sp
  bl hex
  mov x0, #8
  movk x0, #0x8400, lsl #16
  hvc #0
hex:
  mov w8, #' '
  str w8, [x9]
  mov x6, #60
2: lsr x5, x7, x6
  and x5, x5, #15
  cmp x5, #10
  add x4, x5, #'0'
  add x5, x5, #'a'-10
  csel x5, x4, x5, lo
  str w5, [x9]
  subs x6, x6, #4
  b.ge 2b
  ret
.ltorg
