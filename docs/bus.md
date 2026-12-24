# The bus: a machine's memory map under an ISA

## Index

* [The layer](#the-layer)
* [DEFBUS: an ISA's bus](#defbus-an-isas-bus)
* [Each ISA's bus](#each-isas-bus)
* [DEFBUSMAP: a machine's map](#defbusmap-a-machines-map)
* [The window inline](#the-window-inline)
* [The MMIO mechanism](#the-mmio-mechanism)
* [Measurements](#measurements)
* [Not done](#not-done)

## The layer

An ISA whose machines have devices in the address space has a build switch, `XSPE_<ISA>_BUS`
(`cmake/switch.cmake`: `mips-bus`, `a32-bus`, `i386-bus`, ...), which the machine's `machine.cmake`
sets. With it on, the ISA's files load `src/isa/<isa>/bus.lisp`. Core's `mem` and `set-mem` in the
instructions then reach the machine's bus functions instead of the flat memory. With it off, the
accesses are the flat memory's, inline, and pay nothing for the bus. The Z80 and the GBSM83 always
load their bus, as each of their machines has devices on it.

`src/core/bus.lisp` holds the layer's forms, and its header is the reference. `src/core/mem.lisp`
holds the expansion of an access through a bus (`bus-access-form`).

## DEFBUS: an ISA's bus

Each `src/isa/<isa>/bus.lisp` is one `defbus` form and the rest of the ISA's interface to its
machine:

```lisp
(defbus PREFIX STATE &key order addr-width sizes fetch peek lanes pairs
                          addr-mask space args addr-arg defmem bus)
```

It defines `PREFIX-readN` and `PREFIX-writeN` (N in `sizes`), and `PREFIX-fetchF` and `PREFIX-peekP`
when `fetch` and `peek` are given, with the flat memory as their bodies, so an ISA's tests print the
same with the bus as without it. They are declared notinline: the machine defines them again, and
ctil and ECL call the machine's definitions. `defbus` also declares the ISA's memory again with the
bus (`defmem :bus`), and keeps its flat path in the memory's plist (`:busflat`) for the machine's
map and for the inline window.

| Key | What it says |
|---|---|
| `:order` | the byte order: a keyword or a model form |
| `:addr-width` | the address's width, as `defmem`'s |
| `:fetch F` | an instruction fetch, the F-bit read until the machine tells them apart |
| `:peek P` | a read of the flat memory with no bus cycle and no effect (a decoder's look-ahead) |
| `:lanes (:sizes (8 16) :shift M)` | the writes of those sizes take the CPU's data lines, a 32-bit word |
| `:pairs (N)` | an N-bit access is two N/2-bit accesses through the bus, the low half at A in a little-endian order |
| `:addr-mask M` | the flat memory at `(logand a M)` |
| `:space BITS` | the core's wide space at A's low BITS bits |
| `:args ((x type) ...)` | parameters after the address that the flat memory does not read |
| `:addr-arg NAME` | the address parameter's name (default `a`) |
| `:defmem nil` | no `defmem`: the ISA's memory calls the bus itself |
| `:bus` | `defmem`'s `:bus` value, when it is not PREFIX (a model form) |

## Each ISA's bus

Every `src/isa/*/bus.lisp` is on `defbus`. Each port kept the C that ctil lowers for the bus
functions byte for byte (a lowering of each function, before and after, compared), except the
parameters' C names of MIPS and Hexagon (below).

| ISA | `defbus` | What is special | Its own functions beside |
|---|---|---|---|
| `a32` | `arm-bus`, `:le`, 8 to 64 | nothing: loads, stores and the step's fetch through `mem` | none |
| `a64` | `a64-bus`, `:le`, 8 to 64, `:space 39`, `:args ((ns u1))`, `:addr-arg pa`, `:defmem nil` | physical accesses after translation (`mmu.lisp`), with the Security attribute NS; aligned (mmu.lisp splits an unaligned one into bytes); the a57 model only (`when-a64-has (:mmu)`) | `a64-excl-global`, the global exclusive monitor |
| `gbsm83` | `gbsm83-bus`, `:le`, 8, `:addr-mask #xFFFF` | one byte an M-cycle, in the hardware's order; always loaded | `gbsm83-bus-idle`, `gbsm83-irq-pending`, `gbsm83-irq-ack`, `gbsm83-stop` |
| `hexagon` | `hex-bus`, `:le`, 8 to 64 | physical addresses after the TLB; a packet's words read from memory, not the bus (no device holds code) | none |
| `i386` | `i386-bus`, `:le`, 8 to 128, `:pairs (128)` | the 128-bit accesses (SSE, FXSAVE) two 64-bit ones, low first: a machine defines 8 to 64 only | none |
| `m6502` | `m6502-bus`, `:le`, 8, 24-bit addresses, `:peek 8` | every bus cycle a call, dummy cycles included; the step's look-ahead a peek | `m6502-bus-idle` |
| `m68k` | `m68k-bus`, `:be`, 8 to 32, `:peek 16` | a 32-bit access is two bus cycles on the 68000, which a machine splits itself; the decoder's look-ahead a peek | `m68k-bus-iack`, the interrupt acknowledge cycle |
| `mips` | `mips-bus`, the model's order, 8 to 128, `:fetch 32`, `:lanes` | SB's and SH's data lines; the VR4300's bus through its data cache (`:bus`, a model form) | none |
| `ppc` | `ppc-bus`, the model's order, 8 to 64, `:fetch 32`, the model's GPR width | effective addresses: the machine translates (the 750's BATs), the fetch through the IBATs | none |
| `z80` | `z80-bus`, `:le`, 8, `:addr-mask #xFFFF` | always loaded | `z80-io-read8`, `z80-io-write8`, the I/O ports |

`defbus` names its parameters in the ISA's package, as the hand-written functions did. MIPS and
Hexagon had moved to `defbus` with the parameters in core's package; their C parameter names are
the ISA's again (`p_mips__a` for `p_core__a`). Nothing else of their C changed.

## DEFBUSMAP: a machine's map

A machine's bus is one table, memory and devices in it (`src/core/busmap.lisp`, whose header is the reference; the
PS1's `src/sys/ps1/bus.lisp` is one with mirrors, bus errors, byte lanes and a cost for each region):

```lisp
(defbusmap PREFIX (:bits 16 :sizes (8 16) :order :le :open #xFF)
  (boot  #x0000 #x100   :rom +boot+ :when *boot-on*)       ; the first line that answers
  (cart  #x0000 #x8000  :rom +cart+ :from (* #x4000 *bank*) :wraps *cart-size*)
  (ram   #xC000 #x4000  :ram +ram+ :mirror #x2000)
  (latch (:decode #xE001 #x8000) :value *latch* :access :wo)
  (video #x8800 #x10    :read video-read :write video-write :width 8))
```

It makes `PREFIX-READn`, `PREFIX-WRITEn` and, where asked, `PREFIX-PEEKn`, a test for ROM and the place of a byte in memory.
A line is memory, a register kept in a place, or a device. Its other words say when it is there (`:when`, `:window` for one
that a register moves), how wide it is (`:width`, `:part`, `:lane`), and what comes before and after an access. An access
over the end of a line is split as the hardware does it, or not, by `:aligned`. `:for` names the CPU buses that reach the
map, with what comes with each of their accesses (the cycles, a chip that sees them all). `:fetch` makes the instruction's
fetch, with its own bus error, and `:flat` the question of an HLE: where in the guest memory does this address lie. A CPU
that drives its whole register on the data lines at a narrow store (the MIPS's `SB` and `SH`) gives a device those 32 lines
(`LINES`, `:part :lines`), and memory the lanes of the access. A bus whose writes come as a word and a mask of the bits
written has `:lanes t`, as its devices do. Lines that two processors share stand in one map, and each processor's has a
line `:map` for it. An engine that reaches some of a bus's chips takes their lines from the bus's table by name
(`(:lines MAP NAME ...)`) and has its own answer elsewhere; `:there` makes the question whether a line answers. An address that
an MMU changes first goes through `:translate` of the CPU's entry in `:for`. Where two CPUs have one core, and so one set of bus
functions, a map with a line for each (`:when` it runs) goes on to the map of each. A `:read` or `:write` that decides with IF
or COND is refused: a decision about the address is a line, one about the state a `:when`, one about the device is the
device's own.

A device's registers are declared the same way, once each, with `DEFDEVICE` and `DEFDEVREG` (`src/core/devreg.lisp`): storage,
reset, the bits that are kept, write-1-to-clear, what a read or a write does. The table's line calls the reader and the
writer that they make.

`tools/ci/access-sweep.py` compares a table or a device with the code that it replaces, over addresses, sizes and states, in
the evaluator. It says that both answer the same. That the machine builds with it is `tools/ci/check-machines.py`'s to say.
`git grep '(defbusmap'` lists the maps. What is by hand yet has a line that says so ([landing.md](landing.md#written-by-hand)).

With `:state STATE` among the options the map is for a CPU whose accesses compare the devices' window in place (below). Its
lines are `(NAME BASE SIZE :read FN :write FN [:share S])`, `(FN offset bytes)` and `(FN offset bytes value)`, and
`(NAME BASE SIZE :ram t)`: the flat memory under its own address, with no device call (the DSPs' VTCM, 2 MiB at `09c00000h`
between the fast L2VIC and the other devices). An address of no line is that memory too, or the option `:default`'s.

## The window inline

A kit is built for one machine, so its map is a constant of the build. ctil lowers a function after
every file of the build is loaded, and expands the function's macros then ([ctil.md](ctil.md)). So
an ISA's `mem` and `set-mem`, written before the machine's files, expand with the machine's
`defbusmap` known. Through a bus whose map is known, an access is:

```lisp
(let ((a (wrap 32 A)))
  (if (< (wrap 32 (- a LO)) SPAN)      ; the window of all the devices
      (PREFIX-readN a)                ; the bus function: the devices' decode
      (mem-read N a ORDER)))          ; RAM: the flat memory, no call
```

A RAM of the map inside the window adds a nested check inside the window's true branch
(`bus-window-dispatch` in `src/core/mem.lisp`):

```lisp
(if (< (wrap 32 (- a LO)) SPAN)
    (if (< (wrap 32 (- a RAM-LO)) RAM-SPAN)
        (mem-read N a ORDER)
        (PREFIX-readN a))
    (mem-read N a ORDER))
```

so an access below or above the window pays one short-circuit compare (avoiding C-compiler
branchless speculation of the RAM hole compare), and an access to the in-window RAM (the VTCM)
pays two compares and no call. Whether an access site keeps only the window check inline and calls
the bus function (`:window`) or inlines the whole device dispatch (`:inline`) is chosen per map by
`bus-decode-strategy` (`src/core/bus.lisp`) under the build's CPU cost model (`*cost-cpu*`, else
`generic-cpu`), pricing both strategies with `bus-decode-cost` in cost units per million accesses:

* a map of one device always chooses `:inline` (its range is the window, so inlining adds zero
  compares or frontend uops while avoiding the bus-function call);
* a larger map compares the bus-function call/return and window re-check savings across the
  devices' `:share` against the frontend uop-cache/decode footprint of the extra inline clauses at
  every access site (from the host model's `:alu`, `:branch`/`:br`, `:load`, `:store`,
  `:macro-fusion`, `:taken-branch-penalty`, `:uop-cache-size`/`:rob`, and `:load-use-latency`).
  Rare-MMIO maps such as the DSPs' (`share = 20` per million, 5 devices) choose `:window`;
  device-heavy maps choose `:inline`, and maps near the threshold follow the host core's frontend
  capacity.

The result is the call's, as the bus function compares the same window first. An expansion before
the map is known is the call. ECL compiles each file as it loads, so the ECL oracle runs the calls,
with the same results. A map without `:state` is not compared in place: its accesses stay calls.

## The MMIO mechanism

How a device access reaches the device is chosen per guest and host pair at build time
(`bus-mmio-mechanism`): a call (above), or a host fault on a device page mapped with no access, the
handler decoding the faulting host instruction. No host can take the fault yet, so every pair uses
the call. The header of `src/core/bus.lisp` lists what a host needs for the fault.

## Measurements

The build machine: an i5-9400, FreeBSD 15.1, clang 19, 2026-12-09.

| What | Cost |
|---|---|
| a host fault's round trip (a load from a `PROT_NONE` page, a `SIGSEGV` handler that sets the register and steps the pc) | 1135 ns |
| a call of a bus function that compares the window and returns, over a flat load | 0.9 ns |

The cDSP interpreter (`kit.cdsp.v68.lle --deterministic`, 4 million iterations of a loop of 2 loads and
2 stores in 3 packets, `~/.cache/hexagon/bench`), the user time, the least of 5 runs:

| Kit | User time | Over no bus |
|---|---|---|
| no bus (`XSPE_HEXAGON_BUS` off) | 2.80 s | |
| the map, each access a call of the bus function (main before the window inline) | 2.91 s | 3.9%, about 7 ns an access |
| the map, the window inline | 2.80 s | 0 |

The three kits are of one tree (main at "isa/hexagon: HVX's IEEE floating point", with and without this change). With the window
inline, the bus costs nothing measurable on RAM: the compare is in the noise of the interpreter's
packet (233 ns).

On a later main (with the VTCM in the map, here as RAM, `:ram`), the same loop gave no bus 2.81 to
2.83 s, the window inline with the VTCM's compare 2.88 to 2.89 s (2%), and the window alone with
the VTCM's accesses through the call 2.86 s. Profiling the cDSP write handler (`v68_commit`) and
load handlers (`l2_loadri_io`) on a 4-million-iteration loop of 2 loads and 2 stores in 3 packets
above the window (Ryzen 9 9950X3D, Linux, Clang and GCC 16.2.1 `-O2 -march=native`) identified
three mechanisms behind the remaining delta:

1. **Branchless VTCM speculation under Clang (fixed here in `bus-window-dispatch`):** the earlier
   `(and in-window (not in-vtcm))` form lowered to a short-circuit boolean diamond that Clang's
   `SimplifyCFG` flattened into `setb` + `andl` + `cmpl` + `sete` + `orb` + `je`, executing the
   VTCM compare unconditionally even for addresses above the window (9 instructions per access
   instead of 3). Replacing it with nested `if`s restores the 3-instruction `lea`/`cmp`/`ja` fast
   path and removes 96,000,118 instructions across 16 million accesses (6.00 instructions per access:
   31.162 B to 31.066 B instructions; interleaved min of 5 runs on Clang: 1.0214 s no-bus,
   1.0245 s old bus, 1.0237 s nested `if`, +0.23%).
2. **`hex-store-now` macro expansion (`src/isa/hexagon/macros.lisp`, follow-up):** `hex-load`
   expands `hex-store-now` (8 `set-mem` sites) into every Hexagon load handler as well as
   `v68_commit`, yielding 2,499 `hex_bus_write` sites and +71,371 lines (+3 MiB) of generated C.
   On GCC 16.2.1 that unit growth pushes `v68_check_int` and `v68_execute` out of `run_thread`'s
   inline budget (1.8072 s no-bus vs 1.9491 s bus, +7.85%, +276 M instructions).
3. **`notinline` not lowered to C `noinline` (`tools/btil/src/lower.c`, follow-up):** `static`
   `hex_bus_write8/16/64` carry no C `noinline` attribute, so Clang inlines their 5-device decode
   into `v68_commit` (+30.7% code size: 3,820 to 4,991 bytes) and load handlers (`l2_loadri_io`
   +79.6%: 663 to 1,191 bytes), adding callee-saved register spills and `vzeroupper` around the
   `hex_bus_write32` call.

No recompiler uses a map yet ("Not done"), so no recompiled path was measured.

## Not done

* No recompiler reads a machine's `defbusmap`; the map's functions are calls to it. The MIPS recompiler
  (`src/rec/mips.lisp`, `src/isel/guest-mips.lisp`) reads a bus read as an effect, `(mips-bus-readN
  va)`. With a map, an access would be the window's `if` around the call, which the pair would need
  to read.
* No host takes a device access as a fault.
