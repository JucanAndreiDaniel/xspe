# Intel iAPX 432 GDP (`ISA.I432`)

The iAPX 432 General Data Processor ([I432-GDP]): an object-based processor with bit-aligned instructions
of variable length. Each field of an instruction (Class, Format, References, Opcode) is a prefix code.
The operands are on the operand stack or in objects that access descriptors (ADs) select.

| File | What |
|------|------|
| `state.lisp` | the instruction pointer (a bit displacement), the operand stack, resolved direct ADs, capability/OTD/system-object state, faults |
| `mmu.lisp` | Access Descriptors (`AD`), 2-level OTD -> OT capability resolution, Storage & Refinement descriptors, system object types, rights checking, environment entry |
| `table.lisp` | the classes and formats as data, the prefix-code check, the decoder generator |
| `sem.lisp` | the data operators and the branches: each a row (class, opcode, kind) and its body |
| `exec.lisp` | the bit reader, the data and branch references, the operands (with system-mode rights checks), the step |
| `sys.lisp` | Context call/return, Port & Carrier message passing, Process dispatching, Fault Information Area & fault dispatch, Interprocessor Communication (`IPC`) dispatch, `i432-reset-sys`/`i432-step-sys`/`i432-run-sys` |
| `enc.lisp` | the host role: the assembler and the run-time bit writer, from the same tables |

## The tables: written by hand

The only source is a scan of [I432-GDP]. Its text layer is OCR, with errors in the codes ("w,~b , 01001",
"nrn1"). A generator would need the scan and an OCR at build time. The tables are in Lisp, and each is
checked at transpile time: no code is the beginning of another, as [I432-GDP] 7-2 says.

Chapter 11's Opcode Encoding Summary and chapter 10's operator pages differ for some codes:

| Operator | Chapter 11 | Chapter 10 | Used |
|----------|-----------|-----------|------|
| DEC O | 1100 1110 | 1100 0110 | chapter 10: chapter 11's code is also CVT O I's |
| NEG I | 1100 1101 | 1100 0101 | chapter 10: chapter 11's code is also NEG SR's |
| ZRO SI | 0000 000 | 0000 000 | ZRO SO's 0000 0000: "000" is the beginning of four codes of class 0000 |
| CVT O I, CVT I O | 1100 1110 both | ID 88 both | one operator |

## Described

- The bit stream, the classes (47), the formats (Table 7-1, with stk1 and stk2), the scalar data reference
  with a direct access selector, the branch references (relative and absolute).
- The character, short-ordinal, short-integer, ordinal and integer operators of chapter 10: moves, zero,
  one, save, the logic, the bit fields (with the wrap-around of 8-4), significant bit, the arithmetic with
  its overflow and divide faults, the comparisons, MIR, the conversions between them.
- BR, BR T, BR F, BR I, and the breakpoint.

## Refused

Each refused part is a fault, `+exc-refused+`, with the reason in `gdp-fault`.

| Name | What | `gdp-fault` | Why |
|------|------|-------------|-----|
| `:object-table` | the object table, the object descriptors, the rights | (state) | The state holds each direct AD resolved: its data part's base and length. |
| `:indirect-reference` | the record item, static and dynamic array modes, the indirect access selection | 0x100 + mode, 0x200 + selection mode | The scan does not show their indirect reference encodings clearly. |
| `:real` | the short real, real and temporary real operators | 0x1000 + class | The 80-bit temporary real and its rounding modes are not described yet. |
| `:object-model` | the object operators (ADs, types, refinements, contexts, ports, processes, processors, interconnect, IDX O) | 0x1000 + class | They need the object table, the contexts and the processes. |

## Choices

- The bits of a byte are read from bit 0, the bytes from the lower address *(unverified)*.
- The operand stack grows toward the higher addresses, each operand at least 2 bytes *(unverified)*.
- TRUE is stored as 1: [I432-GDP] 7-1 makes the upper 7 bits "don't care".

## As a host

- `enc.lisp` gives the assembler (`i432-assemble`) and the run-time writer (`i432-emit`, `i432-put-bits`)
  from the same tables. `tests/isa/i432/prog.lisp` writes our program with the writer: the bits are the
  assembler's, and the run gives the same F(30).
- Refused: the tiles, with the reason `:bit-stream`. A tile is a fixed-width instruction that writes one
  register. The 432 has no register of a value, and its instructions have a variable length in bits.
- No cost model: [I432-GDP] gives no cycle counts.
