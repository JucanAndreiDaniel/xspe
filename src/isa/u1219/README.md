# The UNIVAC 1219 (`ISA.U1219`)

The UNIVAC 1219 (Sperry Rand, 1960s): an 18-bit one's complement computer with a 36-bit accumulator A
(AU, the upper half, and AL), an index register B in memory, and up to 65536 words of core. The source
is [PX3943] (the *Programming Study Guide*, PX 3943-0-1, 1967), with [PX5010] (the 1219B *Technical
Description*) where [PX3943] is not clear. [U1219-SE] (an emulator of the museum's machine, MIT) gives
the teletype and is the oracle of the tests. `docs/refs.md` gives the versions.

One model, `u1219` (`model/u1219.lisp`), its own ISA on the state `u1219`. Guest and host are roles.

## Files

| File | What it holds |
| --- | --- |
| `package.lisp` | `ISA.U1219` and its exports |
| `model.lisp`, `model/u1219.lisp` | the model family and the one model (`:words 40960`, the museum's memory; `:channels 16`) |
| `state.lisp` | the state: AL, AU, the view A, ICR, SR, the designators `des`, P, the stop and skip keys, the time `us`, the interrupts waiting, the channels, the console's switches, the teletype; `defregs`, `defcontrol`, `defmem`, `defexceptions` |
| `ops.lisp` | the table of codes, shapes and times; `defu12`; the one's complement adder; the operand addresses |
| `sys.lisp` | Executive/Worker privilege modes, memory boundary protection & relocation, NDRO bootstrap protection (`00500..00537`), 1218/1219B/490 ESI/ESA/Dual-channel modes |
| `io.lisp` | the I/O section: the channels' buffers, a device's requests, the intercomputer link, the real-time clock, the teletype on channel 0 |
| `sem.lisp` | each instruction, with its table of [PX3943] |
| `exec.lisp` | the executor, the decoder, the time of an instruction, the interrupt scan, the step and the run |
| `asm.lisp` | a compile-time assembler and the loaders |
| `enc.lisp` | the host role: a run-time encoder for each instruction, and the emitter |
| `cost.lisp` | the cost of an instruction: its time in microseconds |

## The interface

- `(u1219-step cpu)`: one step: an interrupt's entrance instruction, a step of a wait (WTFI), or the
  instruction at P; then the I/O section. `(u1219-run cpu max)` -> the steps run, until a STOP stops the
  computer, an exception, or `max` steps.
- `(u1219-start cpu p)`: P, the computer running. `(u1219-set-keys cpu stop skip)`: the console's keys
  (bits 4-0).
- `(u1219-us cpu)`: the time in microseconds, the sum of the times of the instructions run (the oracle's
  count, `exec.lisp`).
- `(u1219-stop cpu)`: `+stop-run+` (0) or `+stop-key+` (1); `(u1219-stopped cpu)`: the keys of the STOP.
- `(u1219-exc cpu)`: `+exc-refused+`: the reason in `u1219-refused`, the word in `u1219-bad` ("Refused",
  below). An instruction that is refused leaves P at it and its time is not counted.
- `(u1219-word cpu a)`, `(u1219-set-word cpu a v)`: word `a`. The memory is the core's `defmem`, word `a` at
  byte `4(mbase + a)`, little endian. `mbase` (a slot, 0 by default) keeps the memories of two computers
  in one run apart: `(make-u1219 :mbase #x10000)`.
- `(u1219-set-console cpu autorec rtcdisc syncdisc icmask icbit)`: the console's AUTO RECOVERY, RTC DISC
  and EXT SYNC DISC switches, the channels with the intercomputer switch on, the RTC bit wired to the
  resume circuit (10 by default).
- A device (`io.lisp`): `(u1219-out-request cpu k)`, `(u1219-ef-request cpu k)` -> the word (bit 19: the
  buffer's last) or `+io-none+`; `(u1219-input cpu k w)`, `(u1219-ext-interrupt cpu k code)` -> 1
  acknowledged or 0; `(u1219-sync cpu)`. The hooks `u1219-devices` (after each step) and
  `u1219-dev-forced` (OUTOV, EXFOV) are `notinline`: a machine defines them again for its devices.
- The intercomputer link: `(u1219-ic-word cpu k)`, `(u1219-ic-resume cpu k)`, and `(u1219-ic-link a ka b
  kb)`, the cable from A's channel KA to B's channel KB (one word, -> 1 when it moved).
- `(u1219-assemble program origin)` -> the image, `((address . word) ...)`, and the labels (`asm.lisp`).
  `(u1219-load cpu image)` writes it now; `(u1219-load-image cpu form)` is the run-time loader.
- `(u1219-enc/NAME field)` -> the word, or `+enc-refused+`; `(u1219-emit cpu a word)` (`enc.lisp`).
- The teletype: `(u1219-tty-out cpu c)` prints one character (`host-write-char`; a machine or a test
  defines it again, it is `notinline`); `(u1219-tty-type cpu c)` types a key; `(u1219-tape-feed cpu f)`
  puts a frame of paper tape in the reader.

## The semantics

- The adder is subtractive ([PX5010] "Arithmetic"): `a + b` is `a - not b`, with the end-around borrow. So
  `-0 + -0` and `-0 - +0` give -0, and no other sum gives -0 ([PX3943] Table 1.2-9). The overflow is two
  operands of one sign and a result of the other *(unverified: [PX3943] does not define it)*.
- ADDA and SUBA do not make the end-around borrow from AU: it goes to the borrow designator, A is left
  uncorrected (the NOTE of Table 1.2-9). +0 + +0 gives +1 ([PX5010] "Programming considerations" 10).
- An address is 16 bits. `y = u_P` is P's bits 15-12 and u; `y = u_SR` is SR4, SR2-0 and u when SR3 is
  set, else `u_P` (1.2-4b). The B forms add B by the adder, the low 16 bits kept *(unverified for a
  negative B: the manual's one example has B positive)*. B is the word at the address in the ICR, 010 for
  ICR 0.
- The comparison designator: set by CMAL, CMALB, CMSK, CMSKB; kept through a string of jumps 60 to 67;
  cleared by every other instruction (1.2-4d.4c). With it set, the jumps read equal and less-than.
- The 36-bit word (Y + 1, Y) of ADDA, SUBA: the upper half at Y + 1. Y should be even. For an odd Y this
  model reads Y and Y + 1 *(model-choice)*.
- DIVA: an overflow (a quotient past 17 bits, or a divisor of +0 or -0) sets the overflow designator and
  AL to 0 ([PX5010] 26). AU is kept *(model-choice: neither manual says)*. The remainder has the sign of
  the dividend, a zero remainder too. The quotient is complemented when the signs differ, a zero quotient
  too *(unverified)*.
- MULAL: the product of the magnitudes, complemented when the signs differ (a product of 0 gives -0).
- ADDALK does not set the overflow designator: its entry does not say so *(unverified)*.
- A right shift past the width gives the sign in every bit. A left shift is circular (k mod the width).
- SF: the manual's example 2 (600000 000000, k = 3) prints 400000 000000 after one shift. A circular
  shift gives 400000 000001, as here.
- A compare is algebraic: -0 equals +0 *(unverified)*.
- STOP and SKP: k's bit 5 stops or skips always; bits 4-0 select the keys.

## The time

[PX3943] Table 1.2-2, in microseconds. ADDALK takes 2: Table 1.2-2 prints 4, its own entry (Table 1.2-9)
and [PX5010] give 2. A shift by k takes 2 for k = 0, else 4 + 2 (k / 4): the footnote of Table 1.2-11
("2 microseconds for every 4 shifts after shifting has been initiated"), read as [U1219-SE] reads it. SF
takes 4, and 2 for each 4 shifts that it makes. The I/O buffers move their words with no time.

## The interrupts (`exec.lisp`)

[PX3943] 1.6b and 1.6c, [PX5010] "Interrupts and Assigned Interrupt Addresses". Before each instruction
the interrupt scan takes the first interrupt that waits, unless the interrupt lockout or the comparison
designator is set:

| Interrupt | Entrance | Requested by |
| --- | --- | --- |
| the fault | 0 (0500 with AUTO RECOVERY) | an illegal code: 00, 01, 77, 50:00, 50:77, and the codes "Not Used" |
| the intercomputer time-out | 011 | no resume in two changes of the wired RTC bit from 0 to 1 |
| the RTC monitor | 012 | (015) = (014) after RTC (50:14); the monitor then disabled |
| the RTC overflow | 013 | (015) from 777777 to 0; not with RTC DISC |
| the synchronizing interrupt | 016 | `u1219-sync`; not with EXT SYNC DISC |
| a channel's external interrupt | 0100 + 2k (0300 + 2(k - 8)); the code at the next address | `u1219-ext-interrupt`; held by the external interrupt lockout |
| a channel's output (or external function) monitor | 0140 + 2k (0340 + 2(k - 8)) | the end of a buffer with the monitor bit |
| a channel's input monitor | 0160 + 2k (0360 + 2(k - 8)) | the same |

The channels' interrupts come in the order of the table, the highest channel first. Taking an interrupt
sets the interrupt lockout and runs the entrance instruction with P unchanged: RJP, IRJP and IRJPB there
store P, not P + 1; any other instruction there goes on to the program's P (RIL there ignores the
interrupt). SIL and RIL set and clear the interrupt lockout, SXL and EXL the external interrupt lockout;
IJPEI clears the interrupt lockout. WTFI stops the computer until an interrupt.

The real-time clock (015) counts 1024 times a second of the state's time, from its start, by a binary add
of 1. The count is checked after each step.

## The I/O section (`io.lisp`)

16 channels, each with an input, an output and an external function buffer ([PX3943] 1.5e, 1.6;
[PX5010] "Input/Output"). IN, OUT and EXF put (P + 1), the terminal address word (TAC), and (P + 2), the
current address word, in control memory (input at 060 + 2k, output and external functions at 040 + 2k;
0260 and 0240 + 2(k - 8) for channels 8 to 15) and set the buffer active; the next instruction is at
P + 3. Output and the external functions share their words, and one cancels the other (1.5e.3). SIN,
SOUT, SEXF set a buffer active with the words that are there; INSTP, OUTSTP, EXFSTP end it, with no
monitor interrupt; SKPIIN, SKPOIN, SKPFIN skip when it is not active.

A word moves when the device requests it. The I/O sequence (1.6e.2a): the current address is compared
with the TAC, and when they are equal the buffer ends; the current address goes up (or down, with bit 17
of the current word) and is written back; the word moves at the old address. So the word at the
terminal address moves too. At the end: bit 16 of the current word (the monitor) requests the channel's
monitor interrupt, and bit 17 of the TAC (the continuous data mode) loads the channel's CDM words (020 +
2k, 0220 + 2(k - 8)) as the new control words, the buffer still active (1.6d.5). A channel with no device
makes no request: its buffers stay active. The words move in no time.

OUTOV and EXFOV move one word of the buffer, active or not, to the channel's lines (`u1219-dev-forced`,
or the output register of an intercomputer channel). On an intercomputer channel they wait, P kept,
while the group waits for a resume.

The intercomputer mode (1.6d.6, Figure 1.6-4): the console's switch puts a channel in it. Its output and
external function words go to the output register, which holds each until the other computer
acknowledges it. The resume designator is one for each group of four channels (one chassis: 0 2 4 6,
1 3 5 7, 8 10 12 14, 9 11 13 15; [PX5010] 50 20). While it is clear, no output or external function on
the group moves. SKPNR k skips when the resume designator of k's group is clear; SRSM k sets it and drops
the words that the group holds. `u1219-ic-link` is the cable: the sender's word is the receiver's input
(its acknowledge the sender's resume), the sender's external function the receiver's external interrupt.

The teletype is on channel 0, as [U1219-SE] `io.rs` describes it. The function words: 9 and 11 put it in
output, 25 in keyboard input, 105 in paper tape input. An output word prints its low 7 bits: 10 and 13,
32 to 95 as they are (94 and 95, the teletype's up and left arrows, as ASCII `^` and `_`), 96 to 123 less
32, the rest nothing. The teletype takes every output and function word at once. In keyboard input a key
typed goes, upper case, to the input buffer, one key after each instruction, and is printed back. In
paper tape input each frame (6 bits) is one input word, one after each instruction ([U1219-SE] `io.rs`
and `tape.rs`).

## Choices that the manuals do not make

- The interrupt sequence takes no time of its own: the step counts the entrance instruction's time.
- The P that the fault's RJP stores is the address after the illegal code.
- A fault waits while the interrupt lockout is set, as every interrupt does (1.6c.3: the scan "is not
  effective when an interrupt lock-out exists").
- After an entrance instruction that skips, the next instruction is at P + 1 of the program.
- The order of the channels' interrupts: by their kind, then the highest channel ([PX5010] gives "highest
  channel number order" for the three kinds together). The special interrupts in [PX3943]'s order;
  [PX5010] puts the synchronizing interrupt before the RTC overflow.
- WTFI: each step of the wait is 2 microseconds of the clock.
- The clock counts from the start of the state's time; each count takes no time (on the machine it robs
  a memory cycle).
- The intercomputer time-out: the RTC bit wired to the resume circuit is 10 by default (one to two
  seconds: the console's RESUME FAULT); "reaches that bit" is read as the bit going from 0 to 1.
- The resume designators are set at the start. SRSM drops the words that its group holds.
- OUTOV and EXFOV with equal control words: the word moves and the buffer ends, as the I/O sequence does.
- An external interrupt that waits is not acknowledged: the device holds the next one.
- 16 channels; the paper tape reader gives one frame for each input word.
- The entrances of channels 8 to 15: 0300, 0340 and 0360 + 2(k - 8), from Table 1.5-2 and [PX5010] ("add
  200"). The footnotes of [PX3943] 1.6b.2b give the same addresses from other bases: 260 + 2k, 320 + 2k
  and 340 + 2k, with k the channel's own number (010 to 017), are 0300 to 0336, 0340 to 0356 and 0360 to 0376.
- IN's control words at 060 + 2k ([PX5010] 50 11, Table 1.5-1); Table 1.2-14 prints 61 + 2k for both.
- The I/O words move in no time (as [U1219-SE]).

## Refused

Each refusal sets `+exc-refused+` and names the reason:

| Instruction | Reason |
| --- | --- |
| any I/O instruction with k at or past the model's `:channels` (16) | `+refused-channel+` |
| an external function word that the teletype does not know (not 9, 11, 25, 105), when the teletype takes it | `+refused-function+` (P is then after the EXF) |

## System mode: Executive/Worker & memory protection (`sys.lisp`)

`u1219-reset-sys` activates full system mode (`sys-mode = 1`, keeping legacy `sys-mode = 0` runs unchanged):

- **Executive / Worker modes**: Executive (`exec-mode = 0`) has full access. Worker (`exec-mode = 1`, entered via `u1219-enter-worker` or armed `IJPEI`) traps on privileged I/O and control instructions (`SIL`, `RIL`, `SXL`, `EXL`, `WTFI`, `RTC`, `STOP`, `IJPEI`, and all channel I/O instructions), setting `fault-cause = +fault-priv+`, entering Executive mode, and asserting `+int-prot+` to the Fault entrance (`0` or `0500` with `AUTO RECOVERY`).
- **Memory protection & NDRO**: `u1219-set-prot` configures Worker lower/upper memory bounds `[prot-lo..prot-hi]`, base relocation (`reloc-base`), control-memory write protection (`00011..00377`), and NDRO bootstrap ROM write protection (`00500..00537`, [PX3943] 1.1d). Out-of-bounds or NDRO write attempts raise `+int-prot+` (`+fault-prot+` / `+fault-ndro+`) and trap to Executive mode.
- **Extended 1218/1219B/490 channel modes**: `u1219-set-chan-mode`, `u1219-chan-status`, `u1219-chan-reset`, `u1219-esi-transfer` (Externally Specified Index, [PX3943] 1.6d.3), and `u1219-esa-transfer` (Externally Specified Address, [PX3943] 1.6d.4).

## Not described

- The dual channel, ESI and ESA modes (1.6d.2 to 1.6d.4): console switches that this model does not
  have, so every channel is single and 18 bits. No instruction is refused for them.
- The 1218 buffer modes of the 1219B ([PX5010] "Buffer Modes") and its control words of the external
  functions apart from output: this is the 1219 of [PX3943].
- The NDRO bootstrap memory (0500 to 0537) is not read-only here, and holds no program.
- The time that an I/O word or a clock count robs from the program.

## Checked against the oracle

The program of `tests/isa/u1219/prog.lisp` (180 words) was run on [U1219-SE]'s emulator (its fork, the
`emulator` binary, `--stop 0 --stop 2`) as `DATA` words. The oracle first runs the museum's loader from its
memory image: the program's time is the total less the time at its first instruction. Result: the 180
words are the same, the time is the same (1596 microseconds), the teletype prints the same `S=5050`. This
is a manual check, not a ctest: the oracle needs the image, which stays out of git.

## Where the oracle and the manual differ

This description follows the manual. Each case was run on both (a probe of the same words):

| Instruction | The manual, and here | The oracle |
| --- | --- | --- |
| STRICR with ICR 0 | stores 10 ([PX5010] 6), (y) 777777 gives 777710 | stores 0: 777700 |
| STRSR | clears the SR: a second STRSR stores 0 | clears only SR3: a second STRSR stores 21 (SR was 31) |
| a compare, then two jumps 60 to 67 | the second jump reads the designator too (1.2-4d.4c) | the second reads AL: after CMAL 5 : 5 and JPALNZ, JPALZ jumps here, not there |
| JPALP, JPAUP after an equal compare | jumps: not less-than | no jump: it reads a greater-than stage |
| RSHAU 22 of 400000 | 777777: the sign in every bit | 000000 |
| DIVA -4 / 2 | remainder -0 (777777): the sign of the dividend | remainder +0 |
| DIVA overflow (A = 2^18, divisor 1) | AL 0 ([PX5010] 26), AU kept (1) | AL 777777, AU 1 |
| STOP 40 | stops: "Stop unconditionally" | goes on: only the keys stop |
| a shift by 0 | 2 microseconds | 4 |
| SF | 4, and 2 for each 4 shifts made | not run ("Unknown instruction") |
| ADDALK's time | 2 | 2 (the same; Table 1.2-2 prints 4) |
| ↑ and ← (94, 95) | the ASCII `^` and `_` (one byte for `host-write-char`) | UTF-8 arrows |

These differences are from the oracle's code (`emulator.rs`, `io.rs`), for the parts that it has; not run:

| Part | Here (the manual) | The oracle |
| --- | --- | --- |
| an illegal code | the fault interrupt | stops with an error (no parse) |
| the real-time clock | counts from the start, a binary add on (015); the monitor and the overflow interrupts | counts only after RTC (50:14), from then; writes its own count over (015); no interrupt |
| IN in paper tape input | the buffer, one frame each step | one frame at the IN, at the current address |
| EXF | each word of the buffer | only the word at the current address |
| the channel k of IN, OUT, EXF | its own buffers and device | every channel is the teletype |
| the CDM and monitor bits | read | not read |

The oracle runs none of CMALB, CMSK, CMSKB, IJPEI, SF, SKP, SKPNBO, SKPOV, SKPNOV, SKPODD, SKPEVN,
SKPNR, SIN, SOUT, SEXF, INSTP, OUTSTP, EXFSTP, SRSM, WTFI, OUTOV, EXFOV, RIL, EXL, SIL, SXL: it logs
"Unknown instruction" and goes on. Those are checked only against the manual (`tests/isa/u1219/sem.lisp`).

## The museum's memory image

[U1219-SE]'s `data/MEMORY.0` is the memory of the museum's machine: firmware. It is not in git, and no
test reads it.
