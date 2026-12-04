src/isa/maxwell: the Switch's GPU (GM20B) as its host sees it

Package `ISA.MAXWELL`. The CPU gives the GPU work through channels: it
writes GPFIFO entries, each the GPU address and the length of a segment of
a pushbuffer, and the GPU's host unit reads the segments' words: command
headers and their data, each a method call. A call below 0x40 is the
puller's own (bind a class to a subchannel, semaphores, syncpoints); the
others go to the engine bound to the call's subchannel. The GPU reads and
writes memory through its own address space. This is an ISA of its own,
as the RSX's methods (`src/isa/rsx`) and the PS4's PM4 packets
(`src/isa/pm4`) are, a guest of the Switch (`XSPE_GUESTS a64 sm53
maxwell`). The shaders the engines run are SM53 (`src/isa/sm53`).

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
  sub class method value last)`. No engine is described yet: this
  file's definition counts the calls (`*mx-unrun*`) and names each
  class once. Step 8 of the Switch port describes the engines; a test
  defines it again to record the calls.
* **Syncpoints** (`syncpt.lisp`): `maxwell-syncpt-read`,
  `maxwell-syncpt-max`, `maxwell-syncpt-reached-p`, `maxwell-syncpt-incr`
  (also the CPU's, through nvdrv, which then runs the queue) and
  `maxwell-syncpt-promise` (a fence's value).

## Not done yet

* The engines: 3D (`0xB197`), compute (`0xB1C0`), inline to memory
  (`0xA140`), 2D (`0x902D`), copy (`0xB0B5`), and the macro unit (MME).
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
  and values `maxwell_puller` repeats.
* The field widths ScarletNX takes from NVIDIA's host class header
  (`cla16f.h`, as `pushbuffer.h` says): the method's 12 bits, the
  syncpoint's 12.

## Tests (`tests/isa/maxwell`)

| Test | What |
|---|---|
| `maxwell_puller` | gpu_park.c's cases: a release on one channel ends an acquire on another, an equal acquire the CPU's write ends, an acquire already met, a job's fence, a syncpoint wait in the middle of a batch; then SYNCPOINTB increments, a job's increments, a 16-byte release, the 2 s timeout, each header mode, a channel closed with a job queued, and the address space's map, own unmap and kinds |
