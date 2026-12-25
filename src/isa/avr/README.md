# Atmel/Microchip AVR (`src/isa/avr`)

Package `ISA.AVR`: the 8-bit AVR RISC architecture ([AVRISAM]), with encodings generated from GNU binutils 2.44's `include/opcode/avr.h` ([BINUTILS]) by `tools/isagen/avr.lisp`.

## Coverage

All 97 canonical instruction encodings generated from `include/opcode/avr.h` have full semantics (100% coverage):

* **Models** (`XSPE_AVR_MODEL`, default `avrxmegau`):
  * `avrxmegau`: 93 instructions — complete AVR + XMEGA core (22-bit PC, `EIND`, `ELPM`, `SPM Z+`, `MUL`/`FMUL`, `MOVW`, `DES`, atomic RMW `XCH`/`LAS`/`LAC`/`LAT`). Decodes all 63,982 defined 16-bit opcode words with zero overlaps and leaves all 1,554 undefined words raising `:illegal`.
  * `avr5`: 83 instructions — classic enhanced 16-bit PC core (e.g. ATmega328P: `MUL`/`FMUL`, `MOVW`, `JMP`/`CALL`, `LPMX`, `SPM`, `BREAK`).
  * `avrtiny`: 69 instructions — AVRrc reduced core (16-bit `LDS`/`STS` in `0x40..0xBF`, `q=0` Y/Z indirect load/store, non-memory-mapped registers).
* **State (`state.lisp`)**: 32 GPRs (`r0..r31`, pairs `X`/`Y`/`Z`), `SREG` (`I T H S V N Z C`), 16-bit `SP`, `RAMPD`/`RAMPX`/`RAMPY`/`RAMPZ`, `EIND`, word-addressed `PC`/`NPC`, and Harvard memory layout (flash at `#x000000`, data space at `#x800000`).
* **DES (`des.lisp`)**: genuine FIPS 46-3 single-round DES (`DES K`, `K = 0..15`, `SREG.H` encrypt/decrypt) [FIPS46].

## Regenerating encodings

Configure with `-DXSPE_REGEN=ON` and run:

```sh
cmake --build build --target avr-regen
ctest --test-dir build -R avr_regen
```

## Files

* `package.lisp`, `state.lisp`, `defavr.lisp`: package, state struct, `defregs`/`defcontrol`/`defmem`/`defexceptions`, `defavrenc`/`defavr`.
* `sys.lisp`, `exc.lisp`: overridable Flash/SRAM/EEPROM/I/O/extended-I/O hooks, full I/O register space (`SREG`, `SPL`/`SPH`, `RAMP*`, `EIND`, `MCUCR` with `IVCE`/`IVSEL`, `SMCR`, `SPMCSR`, `EECR`/`EEDR`/`EEAR`), self-programming `SPM`, `SLEEP`, priority-ordered interrupt vector table with 1-instruction `SEI`/`RETI` delay, and `avr-reset`/`avr-sys-start`.
* `model/{avrxmegau,avr5,avrtiny}.lisp`: AVR core model definitions.
* `gen/opcodes.lisp`: generated encoding table (`tools/isagen/avr.lisp`).
* `alu.lisp`, `mem.lisp`, `flow.lisp`, `des.lisp`: instruction semantics.
* `exec.lisp`, `enc.lisp`, `asm.lisp`, `cost.lisp`: executor/decoder/run loop, run-time encoders, compile-time assembler with standard aliases, generic CPU cost model.
