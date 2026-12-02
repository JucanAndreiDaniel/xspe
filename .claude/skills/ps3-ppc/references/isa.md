# Cell PPU integer ISA: forms, fields, semantics

The sources are the PowerPC books (PowerISA 2.02, Book I and II), the Cell BE handbook and `src/isa/ppc/*.lisp`.
This file numbers bits **MSB-0**, as the manuals do: bit 0 is the most significant bit of the 32-bit word. The
encoding strings of xspe also list the fields MSB first.

## Contents

1. Instruction forms and fields
2. Primary opcodes
3. Registers: CR, XER, SPRs
4. Fixed-point semantics: add, subtract, carry, compare, multiply, divide, logic
5. Rotates and shifts
6. Loads and stores
7. Branches
8. Reservations and memory order
9. System call, traps, the HLE trap
10. Extended mnemonics

## 1. Forms and fields

| Form | Layout (MSB first) | Instructions |
| --- | --- | --- |
| I | `OPCD:6 LI:24 AA LK` | `b` (18) |
| B | `OPCD BO:5 BI:5 BD:14 AA LK` | `bc` (16) |
| SC | `OPCD ... LEV:7 ... 1 .` | `sc` (17) |
| D | `OPCD RT/RS:5 RA:5 D/SI/UI:16` | `addi`, `lwz`, `stw`, `cmpi`, `ori` and others |
| DS | `OPCD RT:5 RA:5 DS:14 XO:2` | `ld`, `ldu`, `lwa` (58), `std`, `stdu` (62). The displacement is `DS‖00`. |
| X | `OPCD RT:5 RA:5 RB:5 XO:10 Rc` | most of opcode 31 |
| XL | `OPCD BT/BO:5 BA/BI:5 BB:5 XO:10 LK` | opcode 19: `bclr`, `bcctr`, CR logic, `isync`, `mcrf` |
| XFX | `OPCD RT:5 spr:10 XO:10 .` | `mfspr`, `mtspr`, `mftb` (the 10-bit SPR field has its two 5-bit halves in the opposite order), `mtcrf` and `mtocrf` (`FXM:8`) |
| XFL | `OPCD . FLM:8 . FRB:5 XO:10 Rc` | `mtfsf` |
| XS | `OPCD RS:5 RA:5 sh:5 XO:9 sh5 Rc` | `sradi` |
| XO | `OPCD RT:5 RA:5 RB:5 OE XO:9 Rc` | `add`, `subf`, `mullw`, `divw` and others |
| A | `OPCD FRT:5 FRA:5 FRB:5 FRC:5 XO:5 Rc` | FP arithmetic (59 single, 63 double), `fsel` |
| M | `OPCD RS:5 RA:5 RB/SH:5 MB:5 ME:5 Rc` | `rlwimi` (20), `rlwinm` (21), `rlwnm` (23) |
| MD | `OPCD RS:5 RA:5 sh:5 mb:6 XO:3 sh5 Rc` | `rldicl`, `rldicr`, `rldic`, `rldimi` (30) |
| MDS | `OPCD RS:5 RA:5 RB:5 mb:6 XO:4 Rc` | `rldcl`, `rldcr` (30) |
| VA | `OPCD VD:5 VA:5 VB:5 VC:5 XO:6` | `vmaddfp`, `vperm`, `vsel`, `vmsum*`, `vsldoi` (SHB in the place of VC) |
| VX | `OPCD VD:5 VA:5 VB:5 XO:11` | most VMX instructions (opcode 4) |
| VXR | `OPCD VD:5 VA:5 VB:5 Rc XO:10` | `vcmp*[.]`: Rc is bit 21, and CR6 gives the summary |

The 6-bit fields of MD and MDS:

- The shift is `sh5 ‖ sh0:4`. `sh5` is a separate bit near the end of the word.
- The field `mb` or `me` has its bits rotated: `mb5 ‖ mb0:4`. Thus its low bit is the most significant bit.
- In xspe, `md6` (`alu.lisp`) decodes the mask field. The `:asm` spec `(sh6 sh sh5)` (`asm.lisp`) splits the shift.

An error in one of the two breaks almost all 64-bit masks.

## 2. Primary opcodes (a selection)

```text
2 tdi, 3 twi, 4 VMX, 7 mulli, 8 subfic, 10 cmpli, 11 cmpi, 12 addic, 13 addic., 14 addi, 15 addis,
16 bc, 17 sc, 18 b, 19 XL group, 20 rlwimi, 21 rlwinm, 23 rlwnm, 24 ori, 25 oris, 26 xori,
27 xoris, 28 andi., 29 andis., 30 rld*, 31 X/XO group, 32 lwz, 33 lwzu, 34 lbz, 35 lbzu, 36 stw,
37 stwu, 38 stb, 39 stbu, 40 lhz, 41 lhzu, 42 lha, 43 lhau, 44 sth, 45 sthu, 46 lmw, 47 stmw,
48 lfs, 49 lfsu, 50 lfd, 51 lfdu, 52 stfs, 53 stfsu, 54 stfd, 55 stfdu, 58 ld/ldu/lwa,
59 FP single, 62 std/stdu, 63 FP double
```

Opcode **1** is not PowerPC. xspe uses it for HLE thunks (`hletrap`, a 26-bit index). Opcode 0 is illegal. Games
sometimes run memory that contains zeros, so expect `+exc-illegal+`.

## 3. Registers

- **CR**: 32 bits. Field n is at MSB-0 bits 4n to 4n+3: LT, GT, EQ, SO.
  - The integer record forms set `CR0`.
  - The FP record forms set `CR1`: they copy FX FEX VX OX from FPSCR.
  - `vcmp*.` sets `CR6`: bit 0 means "all true", bit 2 means "all false".
  - `mtcrf FXM` writes the selected fields. `mtocrf` and `mfocrf` (one field, with the `one` bit set) are the forms
    that the Cell prefers. Compilers use `mfcr` much to make boolean values.
- **XER** (64-bit, SPR 1): SO (MSB-0 bit 32), OV (33), CA (34), and the string byte count (57 to 63). `mtspr XER`
  keeps only those bits (xspe: `logand v #xE000007F`).
- **SPRs** that user code uses: XER 1, LR 8, CTR 9, VRSAVE 256, and TB 268 and TBU 269 (read only). Only privileged code
  or rare code uses the others (PIR, `HID*`, CTRL, MSR through `mfmsr`). For an unknown SPR, xspe raises `:privileged`
  (`+exc-spr+`), so the caller sees it.
- **VRSAVE** is only a convention that tells which VRs are live. It has no architectural effect.

## 4. Fixed-point semantics

- `add`, `addi`, `addis`: plain 64-bit sums. `addi`, `addis` and the `lwz` family read `RA = 0` as the value 0
  (`reg0`), not as r0.
- `subf rt, ra, rb` is `rb − ra` = `~ra + rb + 1`. The CA of `subfc`, `subfic`, `subfe`, `subfme` and `subfze` is
  the carry of that sum: **1 means no borrow**.
- `addc`, `adde`, `addme`, `addze`, `addic`: CA is the unsigned carry from bit 0 (64-bit). `adde` adds CA. OV
  (with OE) is the signed overflow of the 64-bit sum.
- **Compare.** `cmp` and `cmpi` do a signed compare, and `cmpl` and `cmpli` do an unsigned compare. With `L` = 0, they compare the low
  32 bits (with sign extension or zero extension). With `L` = 1, they compare 64 bits (`cmpw` against `cmpd`). The
  CR field gets LT, GT and EQ, and SO from XER.
- **Multiply.**
  - `mulld` gives the low 64 bits. `mulhd` and `mulhdu` give the high 64 bits of the 128-bit product.
  - `mullw` gives the 64-bit product of the low words with sign extension. It keeps the full 64-bit result.
  - `mulhw` and `mulhwu` put the high word of the 64-bit product in the low word. Book I does not define the high
    half of RT. On the `cell` model, xspe gives the sign extension or the zero extension (`[PS3AUTO]`).
  - `mulli` multiplies 64 bits by a 16-bit immediate with sign extension.
  - `mullwo` sets OV when the product does not fit in 32 bits signed.
- **Divide.** `divd`, `divdu`, `divw` and `divwu` give the quotient, truncated toward zero. With OE, division by 0
  and `INT_MIN / −1` set OV. Book I does not define RT in these cases, or the high word of RT for the word forms.
  On the `cell` model, xspe gives what a PS3 gives (`cell-choice`, `[PS3AUTO]`):
  - division by zero gives 0
  - the overflow of `divd` gives 0
  - the high word of `divw` and `divwu` is 0.

  The overflow of `divw` stays `(undefined 64)` on all models.
- **Logic.** `and andc or orc xor nand nor eqv`, and the immediate forms `andi. andis. ori oris xori xoris`. `andi.`
  and `andis.` always set `CR0`. Also `extsb`, `extsh`, `extsw`, `cntlzw` and `cntlzd`. `ori 0,0,0` is the canonical
  `nop`.

## 5. Rotates and shifts

- `MASK(mb, me)` (64-bit, MSB-0) has ones from bit `mb` to bit `me`, these bits included. If `mb > me`, the ones
  wrap: bits `mb..63` and `0..me`. xspe: `ppc-mask`.
- `rlwinm ra, rs, sh, mb, me` is `ROTL32(rs[32:63], sh) & MASK(mb+32, me+32)`. `ROTL32(x, n)` rotates the 64-bit value
  `x‖x` (the low word in the two halves). xspe: `rotl32x`.
  - With `mb ≤ me`, the result fits in the low word.
  - With `mb > me`, the mask also covers the high word, which then holds a copy of the rotated word.
  - An implementation that does a 32-bit rotate and a zero extension gets this wrong.
- `rlwnm` is the same, with the count from `rb[59:63]`. `rlwimi` inserts: `ra = (r & m) | (ra & ~m)`.
- `rldicl ra, rs, sh, mb` is `ROTL64(rs, sh) & MASK(mb, 63)`. The masks of the others:
  - `rldicr`: `MASK(0, me)`
  - `rldic`: `MASK(mb, 63 − sh)`
  - `rldimi`: an insert under `MASK(mb, 63 − sh)`
  - `rldcl` and `rldcr`: the count comes from `rb[58:63]`.
- `slw` and `srw`: the count is `rb[58:63]` (6 bits). A count of 32 or more gives 0. The results have zero
  extension: the high word of RA becomes 0.
- `sraw` and `srawi` do an arithmetic shift of the low word and extend the sign of the result to 64 bits. A count of
  32 or more gives all sign bits. **CA = 1 only when the source word is negative and a 1 bit goes out.**
- `sld` and `srd`: the count is `rb[57:63]` (7 bits). A count of 64 or more gives 0. `srad` and `sradi` work as
  `sraw` in 64 bits (`sradi` has a split 6-bit `sh`).

## 6. Loads and stores

- The widths are 8, 16, 32 and 64 bits. `lha` and `lwa` extend the sign. The update forms (`u`) write the EA back
  to RA (RA = 0 or RA = RT is an invalid form). The indexed forms (`x`) use `RA|0 + RB`.
- The byte-reversed forms are `lhbrx`, `lwbrx`, `ldbrx`, `sthbrx`, `stwbrx` and `stdbrx`. Games and libraries use
  them for file formats that are little-endian.
- `lmw` and `stmw` move 32-bit words, from RT to r31. `lswi`, `lswx`, `stswi` and `stswx` move strings, with the
  count from the instruction or from XER. They are slow on real hardware, but older code contains them.
- `dcbz` sets to zero the **128-byte** line that contains the EA. Code for other PowerPCs with 32-byte lines does
  not apply here.
- `dcbt`, `dcbtst`, `dcbf`, `dcbst`, `icbi`, `dst*` and `dss` are hints. They have no architectural effect for one
  coherent view. `icbi` is important for a recompiler (code that changes itself, see `recomp.md`).
- The CPU calculates effective addresses in 64 bits (core's `ea`). In xspe, `mem` and `set-mem` take them modulo 2^32
  (the address space of a PS3 process), in the byte order of the model.
- FP:
  - `lfs` converts single to double exactly.
  - `stfs` converts double to single **with no rounding**. It selects the bits for values in the single range, as
    Book I says. It makes a denormal for a value below that range. For an exponent below 874, Book I does not define
    the result: xspe stores a zero of the same sign.
  - `stfiwx` stores the low word of an FPR, with no conversion.
  - `lfd` and `stfd` move 64 bits.

## 7. Branches

- `b target`, `ba`, `bl`, `bla`: the CPU extends the sign of LI and shifts it left by 2. AA means absolute. LK
  writes LR = the address + 4.
- `bc BO, BI, target`. The BO bits (MSB-0 in the 5-bit field):
  - BO[0] = 1: ignore the condition. Else branch only if `CR[BI] == BO[1]`.
  - BO[2] = 1: do not change CTR. Else decrease CTR, and branch only if `(CTR != 0) xor BO[3]`.
  - BO[4] (and BO[0] or BO[2] in some encodings) are hints for the prediction (the "at" bits).
  - Frequent values: `0b10100` always, `0b01100` branch if true, `0b00100` branch if false, `0b10000` `bdnz`.
- `bclr` (`blr`) goes to `LR & ~3`, and `bcctr` (`bctr`) goes to `CTR & ~3`. `bcctr` with BO[2] = 0 (decrease CTR) is
  invalid. For `bclrl`, the CPU reads the target *before* it writes LR.
- A call through a function pointer goes through an OPD. An OPD is an `{entry, toc}` pair of 8 bytes, with 32-bit
  fields. The code loads the entry into CTR, sets r2 from the OPD, and does `bctrl`.

## 8. Reservations and memory order

- `lwarx` and `ldarx` load and set a reservation on the 128-byte granule. `stwcx.` and `stdcx.` store only if the
  reservation still holds. They clear the reservation in all cases, and set `CR0` to `0 0 success SO`.
- A store to the granule clears the reservation. The store can come from another PPU thread, an SPU (`putllc`,
  `putlluc`, DMA) or the RSX. A context switch (an exception) also clears the reservation. For this reason, a
  `stwcx.` with no `lwarx` fails.
- xspe keeps the address and the loaded value. The store succeeds if the granule (the reservation size of the model)
  agrees and the memory still holds the value. This accepts ABA changes. Threads on more than one host thread, or the
  atomics of the SPU, can need a real reservation (a version counter for each granule).
- **Barriers.**
  - `sync` (`hwsync`, L=0) orders all accesses.
  - `lwsync` (L=1) orders all pairs except store then load.
  - `eieio` orders the stores to cacheable memory, and the I/O accesses.
  - `isync` discards the instructions that the CPU fetched before. After a `stwcx.`/`bne` loop, it makes an
    acquire barrier.
- A typical lock: `lwarx; cmpw; bne; stwcx.; bne-; isync` to take it, and `lwsync; stw` to release it. On x86-64
  (TSO), map `sync` to `MFENCE` (or a locked operation). Map the others to compiler barriers only.

## 9. System call, traps, HLE trap

- `sc` (LEV = 0) is an LV2 system call. The number is in r11, the arguments are in r3 to r10, and the result is in
  r3. The `ps3-kernel` skill gives more. xspe: `(lv2-syscall cpu)`.
- `tw`, `twi`, `td`, `tdi TO, ra, b` trap if a selected condition is true (the TO bits: <, >, =, <u, >u).
  `tw 31,0,0` (`trap`) is an unconditional breakpoint or assert. Debug builds and the abort paths of some games use
  it. xspe raises `:trap` (`+exc-trap+`).
- Opcode 1 (`hletrap`): the HLE thunk is the word `0x04000000 | k` and then `blr` (see the `ps3-kernel` skill).

## 10. Extended mnemonics

The xspe assembler (`src/isa/ppc/asm.lisp`, `def-ppu-alias`) knows these:

- `nop` (`ori 0,0,0`), `li` and `lis` (`addi` and `addis` with RA = 0), `subi` (`addi` with the negative value)
- `sub` (`subf` with the operands in the opposite order), `mr` (`or ra,rs,rs`), `not` (`nor`)
- `slwi srwi clrlwi rotlwi` (`rlwinm`), `sldi srdi clrldi rotldi` (`rldicr` and `rldicl`)
- `mtlr mflr mtctr mfctr mtxer mfxer` (`mtspr` and `mfspr`)
- `mfcr` and `mtcrf` (the encodings of `mfocrf` and `mtocrf` with the `one` bit clear)
- `blr blrl bctr bctrl bdnz bdz`
- `cmpwi cmpw cmplwi cmplw cmpdi cmpd cmpldi cmpld` (with an optional CR field first)
- `blt bgt beq bso bge ble bne bns` and their `lr` forms (with an optional CR field)
- `mftb rt [tbr]`.

For a different mnemonic (`extlwi`, `crset`, `bdnzf` and others), write the base instruction, or add an alias in
`asm.lisp`.
