src/isa/maxwell: the Switch's GPU (GM20B) as its host sees it

Package `ISA.MAXWELL`. The CPU gives the GPU work through channels: it
writes GPFIFO entries, each the GPU address and the length of a segment of
a pushbuffer, and the GPU's host unit reads the segments' words: command
headers and their data, each a method call. A call below 0x40 is the
puller's own (bind a class to a subchannel, semaphores, syncpoints); the
others go to the engine bound to the call's subchannel. The GPU reads and
writes memory through its own address space. This is an ISA of its own,
as the RSX's methods (`src/isa/rsx`) and the PS4's PM4 packets
(`src/isa/pm4`) are, a guest of the Switch (`XSPE_GUESTS a64 sm53 mme
maxwell`). The shaders the engines run are SM53 (`src/isa/sm53`); the 3D
engine's macros run on the macro unit (`src/isa/mme`).

Nothing here is Horizon's: nvdrv (`src/sys/horizon/service/nvdrv.lisp`)
maps the address space, opens the channels and submits the jobs for the
program, as a program's own nvgpu calls would in lle mode. The syncpoints
and the channels are the GPU device's, here, and nvdrv keeps no syncpoint
state (the maintainer's answer to question 2 of PR #221).

| File | What |
|---|---|
| `package.lisp` | `ISA.MAXWELL` |
| `host.lisp` | GPFIFO entries, command headers and their modes, the classes, the puller's methods |
| `mmu.lisp` | the GPU's address space: 40 bits, 4 KiB pages, sorted runs of pages with a PTE kind; map, unmap (all, or one buffer's own pages), set the kind, translate |
| `syncpt.lisp` | the host1x syncpoints (256): their values and promised maxima; the channels' numbers (20 to 127), each the id of its syncpoint |
| `puller.lisp` | the channels' state, the job queue, the pushbuffer decoder, the puller's methods and waits, `maxwell-run` |
| `regs.lisp` | each engine's register file for each channel, the macro memory, the upload state: fixed arrays |
| `defmx.lisp` | `defmethod-mx` and `define-mx-unrun`: the method table at build time; `define-mx-dispatch`; the counts |
| `upload.lisp` | the inline-to-memory upload that the 3D, compute and I2M classes share |
| `m3d.lisp` | the 3D engine: the macro upload and calls, the shadow RAM, the constant buffer upload, SYNC_INFO |
| `compute.lisp` | compute, the I2M class and the 2D engine: their uploads and what they do not do yet |
| `dma.lisp` | the copy engine: pitch linear copies, the remap, the completion semaphore |
| `dispatch.lisp` | each class's dispatch, from the table; `maxwell-method` by the class's low byte |

## The channels

`(maxwell-channel-open)` opens a channel: the lowest free id from 20 to
127, which is also its syncpoint's id (NVIDIA's stream library has room
for 128 ids). `(maxwell-channel-close ch)` gives it back.
`(maxwell-submit-begin ch n incs wait-id wait-val)` and
`(maxwell-submit-entry e)` queue a job: N GPFIFO entries for channel CH, a
syncpoint fence it waits for first, and INCS increments of syncpoint CH
at its end. `(maxwell-run
now)` runs the queue, at once and in order:

* **One order per channel.** A job runs when no earlier job of its
  channel is queued and its channel does not wait. Jobs of other
  channels go past a channel that waits.
* **Waits.** A semaphore acquire (equal, or a wrapping greater or equal),
  a SYNCPOINTB wait and a job's fence park the channel, in the middle of
  a header's data words if they come there. A run looks again at each
  parked channel; a syncpoint increment (also one of a job's end, or of
  the system) runs the queue again. A wait that nothing ends goes on
  after 2 s of virtual time (`*mx-timeouts*`, said once), as ScarletNX's
  does.
* **Releases.** A semaphore release writes its payload (4 bytes), or 16
  bytes: the payload, 0, and the GPU's timestamp `*maxwell-ticks*`, which
  the system sets (nvdrv: the virtual time in ns times 384 / 625).
* **Engines.** Each call above the puller's goes to `(maxwell-method ch
  sub class method value last)` (`dispatch.lisp`), and from it to the
  engine of the class's low byte (below). A test may define it again to
  record the calls.
* **Syncpoints** (`syncpt.lisp`): `maxwell-syncpt-read`,
  `maxwell-syncpt-max`, `maxwell-syncpt-reached-p`, `maxwell-syncpt-incr`
  (also the CPU's, through nvdrv, which then runs the queue, and the 3D
  engine's SYNC_INFO) and `maxwell-syncpt-promise` (a fence's value).

## The engines

The layout is fixed at build time: each of the 128 channels has its own
register file for each engine (3D and compute 0x1000 registers, 2D
0x400, copy 0x200, I2M 0x80), the 3D engine's shadow copy below 0xE00,
0x2000 words of macro code and 0x80 macro starts, and 0x1FFF parameters
for the macro that runs. Nothing is made at run time. A method writes its
register, then runs what `defmethod-mx` gives for it, or is counted
(`*mx-unrun*`) and named once if `define-mx-unrun` lists it. A method past
an engine's registers is dropped (`*mx-past*`); a method to a subchannel
with no known class is counted (`*mx-noclass*`).

* **3D** (`0xB197`): the macro upload (0x45 to 0x48) and the calls of
  0xE00 and up (even: the start and the first parameter; odd: one more
  parameter), each run to its end on the macro unit when the call's last
  word comes. A macro's sends go back into the 3D engine, past the
  shadow RAM. The shadow RAM (0x49: track, replay, passthrough), firmware
  call 4, the constant buffer upload (0x8E4 to 0x8F3, at 0x8E1 to 0x8E3),
  the inline-to-memory upload (0x60 to 0x6D), SYNC_INFO (0xB2, bit 20
  increments the syncpoint).
* **Compute** (`0xB1C0`) and the **I2M class** (`0xA140`): the upload.
* **Copy** (`0xB0B5`): LAUNCH_DMA (0xC0) copies one line or many between
  pitch linear operands, with signed pitches and the remap (components,
  two constants, a component kept), then writes its semaphore. The copy
  goes element by element, backward when the destination is above the
  source.
* **Uploads** write each data word to memory when it comes, with no
  buffer, at the line and the column it fills.

## Not done yet

* 3D: the draws, the clears, the reports, the defaults of a reset (the
  methods are counted). A macro that would wait for a method that parks
  (none parks yet) runs to its end.
* Compute: LAUNCH (0xAF) and the report semaphore (0x6C3).
* 2D: the blit (0x237).
* Block linear operands of the copy engine and of the uploads, and a 1D
  copy between pitch and block linear PTE kinds (counted, nothing
  written).
* The semaphore operations ACQ_AND and REDUCTION (counted in
  `*mx-skipped*`, said once), as in ScarletNX.
* The prefetch of an entry's words at the submission: each word is read
  when the stream gets to it, as if each entry had SYNC.
* A real page table: the runs translate as the GM20B's PDEs and PTEs
  would, with no big pages and no sparse mappings of their own (nvdrv
  keeps those).

## Sources

* [SCARLETNX] `src/nx/gpu/pushbuffer.h` and `gpu.c` (the decoder, the
  puller's methods, the waits, the jobs), `src/nx/hle/services/nvdrv.c`
  and `nvdrv.h` (the address space's runs), ported from Eden's
  `src/video_core/dma_pusher.cpp`, `engines/puller.cpp` and
  `memory_manager.h` (GPL-2.0-or-later); `tests/gpu_park.c`, whose cases
  and values `maxwell_puller` repeats. The engines: `maxwell/engines.c`,
  `maxwell3d.c`, `mme.c`, `compute.c`, `fermi2d.c`, `dma.c` and their
  `*_regs.h`, `tests/support/dma_ref.c` (ported from Eden's
  `src/video_core/engines/`, GPL-2.0-or-later). `maxwell_engines`
  compares with a program that runs these files on the same words.
* The field widths ScarletNX takes from NVIDIA's host class header
  (`cla16f.h`, as `pushbuffer.h` says): the method's 12 bits, the
  syncpoint's 12.

## Tests (`tests/isa/maxwell`)

| Test | What |
|---|---|
| `maxwell_engines` | the macro upload, 9 macros (the ALU, the carry, the bitfields, branches, delay slots, exits, sends to macro methods, a word that is no instruction), the three call modes, the shadow RAM, the three uploads, six copies, both releases and SYNC_INFO: the lines that ScarletNX's own engines print for the same words; then the timestamp, and what is not done (counted) |
| `maxwell_puller` | gpu_park.c's cases: a release on one channel ends an acquire on another, an equal acquire the CPU's write ends, an acquire already met, a job's fence, a syncpoint wait in the middle of a batch; then SYNCPOINTB increments, a job's increments, a 16-byte release, the 2 s timeout, each header mode, a channel closed with a job queued, and the address space's map, own unmap and kinds |
