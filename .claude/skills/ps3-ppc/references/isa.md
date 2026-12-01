# Cell PPU integer ISA: forms, fields, semantics

From the PowerPC books (PowerISA 2.02, Book I/II), the Cell BE handbook and the project's
`src/isa/ppc/*.lisp`. Bits are numbered **MSB-0** here, as the manuals do (bit 0 = most
significant of the 32-bit word); xspe's encoding strings list fields MSB first too.

## Contents

1. Instruction forms and fields
2. Primary opcodes
3. Registers: CR, XER, SPRs
4. Fixed-point semantics: add/sub/carry, compares, multiply/divide, logic
5. Rotates and shifts
6. Loads and stores
7. Branches
8. Reservations and memory ordering
9. System call, traps, the HLE trap
10. Common extended mnemonics

## 1. Forms and fields

| Form | Layout (MSB first) | Used by |
|---|---|---|
| I | `OPCD:6 LI:24 AA LK` | `b` (18) |
| B | `OPCD BO:5 BI:5 BD:14 AA LK` | `bc` (16) |
| SC | `OPCD ... LEV:7 ... 1 .` | `sc` (17) |
| D | `OPCD RT/RS:5 RA:5 D/SI/UI:16` | `addi`, `lwz`, `stw`, `cmpi`, `ori`, ... |
| DS | `OPCD RT:5 RA:5 DS:14 XO:2` | `ld`/`ldu`/`lwa` (58), `std`/`stdu` (62); displacement = DS‖00 |
| X | `OPCD RT:5 RA:5 RB:5 XO:10 Rc` | most of opcode 31 |
| XL | `OPCD BT/BO:5 BA/BI:5 BB:5 XO:10 LK` | opcode 19: `bclr`, `bcctr`, CR logical, `isync`, `mcrf` |
| XFX | `OPCD RT:5 spr:10 XO:10 .` | `mfspr`/`mtspr`/`mftb` (the 10-bit SPR field has its 5-bit halves swapped), `mtcrf`/`mtocrf` (FXM:8) |
| XFL | `OPCD . FLM:8 . FRB:5 XO:10 Rc` | `mtfsf` |
| XS | `OPCD RS:5 RA:5 sh:5 XO:9 sh5 Rc` | `sradi` |
| XO | `OPCD RT:5 RA:5 RB:5 OE XO:9 Rc` | `add`, `subf`, `mullw`, `divw`, ... |
| A | `OPCD FRT:5 FRA:5 FRB:5 FRC:5 XO:5 Rc` | FP arithmetic (59 single, 63 double), `fsel` |
| M | `OPCD RS:5 RA:5 RB/SH:5 MB:5 ME:5 Rc` | `rlwimi` (20), `rlwinm` (21), `rlwnm` (23) |
| MD | `OPCD RS:5 RA:5 sh:5 mb:6 XO:3 sh5 Rc` | `rldicl`/`rldicr`/`rldic`/`rldimi` (30) |
| MDS | `OPCD RS:5 RA:5 RB:5 mb:6 XO:4 Rc` | `rldcl`/`rldcr` (30) |
| VA | `OPCD VD:5 VA:5 VB:5 VC:5 XO:6` | `vmaddfp`, `vperm`, `vsel`, `vmsum*`, `vsldoi` (SHB in VC's place) |
| VX | `OPCD VD:5 VA:5 VB:5 XO:11` | most VMX (opcode 4) |
| VXR | `OPCD VD:5 VA:5 VB:5 Rc XO:10` | `vcmp*[.]`: Rc is bit 21, CR6 summarises |

MD/MDS 6-bit fields: the shift is `sh5 ‖ sh0:4` (`sh5` is a separate bit near the end of
the word); the mask begin/end `mb`/`me` field is stored rotated, `mb5 ‖ mb0:4`, i.e. its
low bit is the most significant (xspe: `md6`, `sh6`). Getting either wrong breaks
almost every 64-bit mask.

## 2. Primary opcodes (selection)

`2 tdi`, `3 twi`, `4 VMX`, `7 mulli`, `8 subfic`, `10 cmpli`, `11 cmpi`, `12 addic`,
`13 addic.`, `14 addi`, `15 addis`, `16 bc`, `17 sc`, `18 b`, `19 XL group`, `20 rlwimi`,
`21 rlwinm`, `23 rlwnm`, `24 ori`, `25 oris`, `26 xori`, `27 xoris`, `28 andi.`, `29 andis.`,
`30 rld*`, `31 X/XO group`, `32 lwz`, `33 lwzu`, `34 lbz`, `35 lbzu`, `36 stw`, `37 stwu`,
`38 stb`, `39 stbu`, `40 lhz`, `41 lhzu`, `42 lha`, `43 lhau`, `44 sth`, `45 sthu`,
`46 lmw`, `47 stmw`, `48 lfs`, `49 lfsu`, `50 lfd`, `51 lfdu`, `52 stfs`, `53 stfsu`,
`54 stfd`, `55 stfdu`, `58 ld/ldu/lwa`, `59 FP single`, `62 std/stdu`, `63 FP double`.
Opcode **1** is not PowerPC: xspe uses it for HLE thunks (`hletrap`, 26-bit index).
Opcode 0 is illegal (games sometimes execute zeroed memory: expect `+exc-illegal+`).

## 3. Registers

* **CR**: 32 bits, field n at MSB-0 bits 4n..4n+3: LT, GT, EQ, SO. CR0 is set by integer
  record forms, CR1 by FP record forms (FX FEX VX OX copied from FPSCR), CR6 by
  `vcmp*.` (bit 0: all true, bit 2: all false). `mtcrf FXM` writes the selected fields;
  `mtocrf`/`mfocrf` (one field, `one` bit set) are the Cell-preferred forms. Compilers use
  `mfcr` heavily for boolean materialisation.
* **XER** (64-bit SPR 1): SO (MSB-0 bit 32), OV (33), CA (34), string byte count (57..63).
  `mtspr XER` keeps those bits only (xspe: `logand v #xE000007F`).
* **SPRs** user code touches: XER 1, LR 8, CTR 9, VRSAVE 256, TB 268 / TBU 269 (read).
  Others (PIR, HID*, CTRL, MSR via `mfmsr`) are privileged or rare; xspe raises
  `+exc-spr+` for unknown SPRs so the caller sees it.
* **VRSAVE** is only a convention for which VRs are live; it has no architectural effect.

## 4. Fixed-point semantics

* `add`, `addi`, `addis`: plain 64-bit sums. `addi`/`addis`/`lwz`-family treat `RA = 0` as
  the value 0 (`gpr0`), not r0.
* `subf rt, ra, rb` = `rb − ra` = `~ra + rb + 1`. CA of `subfc`/`subfic`/`subfe`/
  `subfme`/`subfze` is the carry of that sum: **1 means no borrow**.
* `addc/adde/addme/addze/addic`: CA = unsigned carry out of bit 0 (64-bit). `adde`
  adds CA. OV (with OE) = signed overflow of the 64-bit sum.
* Compare: `cmp`/`cmpi` signed, `cmpl`/`cmpli` unsigned; `L` = 0 compares the low 32 bits
  (sign- or zero-extended), `L` = 1 compares 64 bits (`cmpw` vs `cmpd`). The CR field gets
  LT/GT/EQ plus SO from XER.
* Multiply: `mulld` low 64 bits; `mulhd`/`mulhdu` high 64 of the 128-bit product;
  `mullw` = 64-bit product of the sign-extended low words (the full 64-bit result is kept);
  `mulhw`/`mulhwu`: high word of the 64-bit product in the low word, the high half of RT
  undefined (xspe: sign/zero extension); `mulli` 64-bit × sign-extended 16-bit.
  `mullwo` overflows when the product does not fit 32 bits signed.
* Divide: `divd`/`divdu`/`divw`/`divwu`: quotient truncated toward zero; division by 0 and
  `INT_MIN / −1` leave RT undefined (xspe: 0) and set OV with OE. For word forms the
  high word of RT is undefined (xspe zero-extends/sign-extends as written in alu.lisp;
  check before relying on it).
* Logical: `and andc or orc xor nand nor eqv`, immediates `andi. andis. ori oris xori
  xoris` (`andi.`/`andis.` always set CR0). `extsb/extsh/extsw`, `cntlzw/cntlzd`.
  `ori 0,0,0` is the canonical `nop`.

## 5. Rotates and shifts

* `MASK(mb, me)` (64-bit, MSB-0): ones from bit `mb` to bit `me` inclusive; if `mb > me`
  the ones wrap: bits `mb..63` and `0..me`.
* `rlwinm ra, rs, sh, mb, me`: `ROTL32(rs[32:63], sh) & MASK(mb+32, me+32)`, where
  `ROTL32(x, n)` rotates the 64-bit value `x‖x` (the low word in both halves). With
  `mb ≤ me` the result fits the low word; with `mb > me` the mask covers the high word
  too, which then contains a copy of the rotated word. Implementations that compute a
  32-bit rotate and zero-extend get this wrong. xspe: `rotl32x`, `ppc-mask`.
* `rlwnm`: same with the count from `rb[59:63]`. `rlwimi`: insert, `ra = (r & m) | (ra & ~m)`.
* `rldicl ra, rs, sh, mb`: `ROTL64(rs, sh) & MASK(mb, 63)`; `rldicr`: `MASK(0, me)`;
  `rldic`: `MASK(mb, 63 − sh)`; `rldimi`: insert under `MASK(mb, 63 − sh)`; `rldcl/rldcr`:
  count from `rb[58:63]`.
* `slw`/`srw`: count = `rb[58:63]` (6 bits); a count ≥ 32 gives 0; results zero-extended
  (the high word of RA is cleared). `sraw`/`srawi`: arithmetic on the low word, result
  sign-extended to 64 bits; count ≥ 32 → all sign bits; **CA = 1 iff the source word is
  negative and any 1-bit was shifted out**.
* `sld`/`srd`: count = `rb[57:63]` (7 bits); ≥ 64 gives 0. `srad`/`sradi` like `sraw` in
  64 bits (`sradi` 6-bit split `sh`).

## 6. Loads and stores

* Widths 8/16/32/64; `lha`/`lwa` sign-extend; update forms (`u`) write the EA back to RA
  (RA = 0 or RA = RT is an invalid form); indexed forms (`x`) use `RA|0 + RB`.
* Byte-reversed `lhbrx`, `lwbrx`, `ldbrx`, `sthbrx`, `stwbrx`, `stdbrx`: games and
  libraries use them for little-endian file formats.
* `lmw`/`stmw` (32-bit words, RT..r31), `lswi`/`lswx`/`stswi`/`stswx` (strings, count from
  the instruction or XER); slow on real hardware but they occur in older code.
* `dcbz` zeroes the **128-byte** line containing the EA (code that assumes 32-byte lines
  on other PowerPCs does not apply here). `dcbt`, `dcbtst`, `dcbf`, `dcbst`, `icbi`,
  `dst*`, `dss` are hints with no architectural effect for a single coherent view;
  `icbi` matters for a recompiler (self-modifying code, see recomp.md).
* Effective addresses are computed in 64 bits; xspe's `mem-read`/`mem-write` take them
  modulo 2^32 (the PS3 process address space).
* FP: `lfs` converts single → double exactly; `stfs` converts double → single **without
  rounding** for in-range values (bit selection per Book I; denormal results are
  denormalised); `stfiwx` stores the low word of an FPR raw; `lfd`/`stfd` move 64 bits.

## 7. Branches

* `b target` / `ba` / `bl` / `bla`: LI sign-extended, shifted left by 2; AA = absolute; LK
  writes LR = address + 4.
* `bc BO, BI, target`. BO bits (MSB-0 within the 5-bit field):
  * BO[0] = 1: ignore the condition; else branch only if `CR[BI] == BO[1]`;
  * BO[2] = 1: do not touch CTR; else decrement CTR and branch only if
    `(CTR != 0) xor BO[3]`;
  * BO[4] (and BO[0]/[2] in some encodings) are prediction hints ("at" bits).
  Common: `0b10100` always, `0b01100` branch if true, `0b00100` branch if false,
  `0b10000` `bdnz`.
* `bclr` (blr) jumps to `LR & ~3`, `bcctr` (bctr) to `CTR & ~3`; `bcctr` with BO[2] = 0
  (decrementing) is invalid. For `bclrl`, the target is read *before* LR is overwritten.
* Calls through function pointers go through OPDs (`{entry, toc}` pairs, 8 bytes, 32-bit
  fields): load entry into CTR, set r2 from the OPD, `bctrl`.

## 8. Reservations and memory ordering

* `lwarx`/`ldarx` load and set a reservation on the 128-byte granule; `stwcx.`/`stdcx.`
  store only if the reservation is still held, clear it either way, and set CR0 to
  `0 0 success SO`. Any store to the granule by another PPU thread, an SPU (`putllc`,
  `putlluc`, DMA), or the RSX clears it. A reservation is also lost on context switch
  (exceptions), which is why a lone `stwcx.` without `lwarx` fails.
* xspe keeps address + loaded value and lets the store succeed if the granule
  matches and memory still holds the value. That accepts ABA changes; a multithreaded
  scheduler or SPU atomics may need a real reservation (version counter per granule).
* Barriers: `sync` (`hwsync`, L=0) orders everything; `lwsync` (L=1) orders all pairs
  except store → load; `eieio` orders stores to cacheable memory among themselves and
  I/O accesses; `isync` discards prefetched instructions (after `stwcx.`/`bne` loops it
  forms an acquire barrier). Typical lock: `lwarx; cmpw; bne; stwcx.; bne-; isync` to
  take, `lwsync; stw` to release. On x86-64 (TSO), map `sync` to `MFENCE` (or a locked
  op) and the others to compiler barriers only.

## 9. System call, traps, HLE trap

* `sc` (LEV = 0): LV2 system call; r11 = number, r3..r10 arguments, result r3
  (see the ps3-kernel skill). xspe: `(lv2-syscall cpu)`.
* `tw`/`twi`/`td`/`tdi TO, ra, b`: trap if any selected condition holds (TO bits: <, >, =,
  <u, >u). `tw 31,0,0` (`trap`) is an unconditional breakpoint/assert used by debug
  builds and some games' abort paths; xspe raises `+exc-trap+`.
* Opcode 1 (`hletrap`): the HLE thunk word `0x04000000 | k` followed by `blr` (see the
  ps3-kernel skill).

## 10. Extended mnemonics

The xspe assembler (`src/isa/ppc/asm.lisp`, `def-ppu-alias`) knows: `nop` (`ori 0,0,0`),
`li`/`lis` (`addi`/`addis` with RA = 0), `subi` (negated `addi`), `sub` (`subf` with the
operands swapped), `mr` (`or ra,rs,rs`), `not` (`nor`), `slwi srwi clrlwi rotlwi`
(`rlwinm`), `sldi srdi clrldi rotldi` (`rldicr`/`rldicl`), `mtlr mflr mtctr mfctr mtxer
mfxer` (`mtspr`/`mfspr`), `mfcr`/`mtcrf` (the `mfocrf`/`mtocrf` encodings with the
`one` bit clear), `blr blrl bctr bctrl bdnz bdz`, `cmpwi cmpw cmplwi cmplw cmpdi cmpd
cmpldi cmpld` (optional CR field first), `blt bgt beq bso bge ble bne bns` and their `lr`
forms (optional CR field), and `mftb rt [tbr]`. Anything else (`extlwi`, `crset`,
`bdnzf`, ...) must be written as the base instruction or added as an alias there.
