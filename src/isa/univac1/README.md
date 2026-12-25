# src/isa/univac1 — the UNIVAC I

The UNIVAC I of 1951, the decimal computer of Eckert and Mauchly, from Remington Rand's manuals:
[U1-M54] (the Manual of Operation, 1954) first, with [U1-M59] (Basic Programming, U1592 Rev. 1A) for the
rules, [U1-M53] (Programming for the UNIVAC Fac-tronic System, 1953) and the 1951 card [U1-CARD].

A word is 12 characters of 6 bits (2 zone bits, 4 excess-3 bits) and a check bit. Memory is 1000
words. The registers are rA, rX, rL and rF (one word each), rV (2), rY (10) and rI (60), with the
control counter CC and the control register CR. A word holds two instructions of 6 characters, and the
machine runs the left one, then the right one.

## Files

| File | What |
|------|------|
| `state.lisp` | the state, `rO`, console switches, Uniservo tape state, the stops, memory (one character for each byte), the printer hook |
| `word.lisp` | the character code, the decimal adder, the numbers of multiply and divide |
| `sys.lisp` | Supervisory Control console switches, keyboard/printer buffers, 10 Uniservo tape channels (`1n`..`8n`), parity/breakpoint/continue support |
| `sem.lisp` | the instructions: one `definsn` for each first character |
| `exec.lisp` | the decoder, the cycle of a pair, the overflow cycle, the run |
| `enc.lisp` | the host role: the run-time encoders, the times, the refused tiles |

## The table: by hand

No source gives the instructions as a table that a program can read. [U1-M54] gives them in prose
(PDF p60 to 63, p70, p73). The OCR of [U1-CARD] is not usable. So `sem.lisp` is written by hand,
and each rule cites its page. There are 43 instructions in [U1-M54]'s count. One `definsn` serves
each first character. Where the second digit selects the operation (`00m` and `0nm`, `10m` and
`1nm`, `30m` and `3nm`, `40m` and `4nm`, `50m` and `5nm`), the body reads it.

## System mode: Supervisory Control & Uniservos (`sys.lisp`)

`univac1-reset-sys` activates full Supervisory Control and Uniservo tape channel mode (`sys-mode = 1`, keeping legacy `sys-mode = 0` runs unchanged):

- **Supervisory Control console (`u1-set-console`, `univac1-continue`)**: breakpoint switches `0..9` (`Qnm`, `Tnm`) and comma breakpoint `,m` (`:breakpoint`), conditional transfer force/inhibit overrides (`Q`, `T`), Overflow Stop switch (`sw-ovf-stop`), 7-bit odd parity check-stop (`u1-check-word-parity`, `:check`), One-Operation single-step switch (`:one-op`), 16-word typewriter keyboard queue (`10m`, `u1-kbd-feed`), and printer capture ring (`50m`).
- **10 Uniservo tape channels (`1n`..`8n`)**: units `'1'..'9'` (indices 0..8) and `'-'` (unit 10, index 9), 60-word `rI`/`rO` buffers, 64 blocks × 720 chars per unit (`*u1-tape-store*` + `notinline` `u1-tape-get-char`/`u1-tape-put-char`), forward (`1n`, `3nm`) and reversed backward (`2n`, `4nm`) reads, high (`5nm`) and low (`7nm`) density writes, rewind (`6n`), rewind with interlock (`8n`, `u1-tape-clear-interlock`), and mount/BOT/EOT/interlock checks (`:tape-error`).

## Refused (legacy `sys-mode = 0`)

- The Uniservo tape instructions (`1n` to `8n` with n not 0, and `3nm`, `4nm`): the stop `:tape`. No
  tape unit is described.
- `10m`, the type-in from the Supervisory Control keyboard: the stop `:console`. No keyboard is
  described.
- The breakpoint switches of `Q`, `T` and `,`: they are off.

## Open choices

The commit body gives each one with options.

- Letters with unlike signs in an add: the smaller magnitude comes off the larger, a letter counted
  as 0. [U1-M53] has no example.
- `T` with -0 and +0: -0 is less here.
- `D` with |rL| not larger than |(m)|: the overflow, and the registers are as the steps left them.
- A sign character that is not real, beside a minus sign: it stays in the result.
- One character for each byte of core's memory.
- [U1-M54] Chart C's code (1954). The 1951 card has an older code for some characters. A model of
  the 1951 machine needs the card's table.

## As a host

- `enc.lisp` gives the run-time encoders (`univac1-enc/NAME`), from the same encodings. They refuse a
  field that is too wide. `tests/isa/univac1/prog.lisp` writes our program with them: the code is the
  same as the assembled words, and the run on the guest gives the same F(30).
- The times of [U1-M53]'s C-10 list are in `enc.lisp` (`univac1-insn-time`), in microseconds.
- Refused: the tiles, with the reason `:character-registers`. A tile is an instruction that writes one
  register of a value. The UNIVAC I's registers are words of 12 characters, and its bodies change them
  one character at a time. Core's tile vocabulary has no kind for such a word yet.
