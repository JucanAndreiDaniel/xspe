# Running the emulator

The build makes one emulator binary, named after the C prefix (`build/kit`
with the default `XSPE_PREFIX`). It holds the machine the build selected
(`XSPE_MACHINE=ps3`), the recompiler for the CPU host (`XSPE_HOST=x86`) and
the presenter for the GPU host (`XSPE_GPU=vk`). All of it is lowered from the
description by ctil at build time.

## Building

```sh
cmake -S . -B build -G Ninja && cmake --build build --target kit
```

`cmake/kit.cmake` runs `ctil --emit build/kit.c -R unix,vulkan` over
`XSPE_LISP` (every area, then `src/run`), plus the machine's entry
(`XSPE_MAIN`: `src/sys/ps3/main.lisp`). It compiles the result with the
unix and vulkan resolutes, and with the sdl3 resolute when SDL 3 is
installed (`-DXSPE_WITH_SDL3=OFF` leaves it out). Lowering takes about 40 s
and the C compile another 20 s. Without Vulkan headers and a loader, the
binary is not built.

The media layer (`src/lib/media.lisp`, the resolute's `media.c`) decodes the
consoles' audio and pictures with FFmpeg 9.0.2, built from the source
`cpmfile.json` pins (`cmake/ffmpeg.cmake`) with only the decoders a
console's HLE uses: MP3 (the fixed-point one, the same samples on every
machine), ATRAC3, ATRAC3plus and JPEG, and libswscale for pixel formats; no `--enable-gpl` or `--enable-nonfree`, so
LGPL-2.1+. It needs a POSIX shell, make and NASM; configure and build take
about 20 s, and once built for a toolchain it is kept in `XSPE_DEPS_CACHE`
when that names a folder. `-DXSPE_WITH_FFMPEG=OFF` leaves it out: every
decoder then answers that the build has none.

A build is specific to the system that makes it (README, "Builds are
specific to the building system"): the C is compiled with
`XSPE_NATIVE_CFLAGS` (default `-march=native -mtune=native`), and the
Vulkan limits are build-time constants (`XSPE_VK_LIMITS=device|spec`,
`<build>/gen/vklimits.{lisp,h}`). In a `device` build the binary opens
the GPU the limits were taken from (`XSPE_VK_GPU`); `KIT_VK_DEVICE` still
overrides it. Copy a binary only to a system with the same CPU and GPU.

## Usage

```
kit [options] IMAGE
```

`IMAGE` is a disc image (`.iso`; `PS3_GAME/USRDIR/EBOOT.BIN` is booted), a
SELF, or a plain PPU ELF.

| Option | |
|---|---|
| `--headless` | render offscreen, no window (the default is a window when a display is there) |
| `--no-gpu` | no presenter at all: the RSX still runs its FIFO, nothing is drawn |
| `--frames N` | stop after N flips |
| `--insns N` | stop after N guest instructions |
| `--dump-frames DIR` | headless: write each flip as `DIR/frame-NNNNN.ppm` |
| `--dump-programs DIR` | write each RSX vertex/fragment program a draw uses, once (below) |
| `--interp` | interpret every instruction (no recompiler) |
| `--spu-interp` | interpret the SPUs' instructions, the PPU's recompiled (default: both recompiled) |
| `--spu-lockstep` | check every recompiled SPU block against the interpreter, every slot of its state (default: off; with `--interp` or `--spu-interp` it is refused, naming the one given) |
| `--deterministic` | virtual clock only, as fast as the host goes: the same run every time |
| `--log N` | 0 quiet, 1 boot and summary (default), 2 every import too, 3 thread events |
| `--quantum N` | instructions a thread runs before the next one gets the PPU (default 10000) |
| `--profile` | at the end: HLE function and syscall call counts, and where threads spend their slices |
| `--pad-script FILE` | pad 0 from a script (below, "Scripted input") |
| `--control` | wait for commands on stdin between runs (below, "Scripted input") |
| `--control-log FILE` | log the control mode's pad commands with their frames: a pad script |
| `--load-state FILE` | start from a save state (below, "Save states") |
| `--peek ADDR` | at the end: 64 guest words from ADDR, for a disassembler |
| `--flip-log` | a line per flip: `flip N wall_us W virtual_us V draws D clears C transfers T blits B ppu_us P spu_us S plat_us R`, the host's and the virtual microseconds, the RSX's counts since the previous flip, and the host's microseconds since then in PPU slices, SPU runs and the platform's turns (the RSX and the presenter) |
| `--watch ADDR[,LEN]` | log each write to LEN bytes (4 by default, 1 to 64) from ADDR: the bytes, the writer (a PPU thread, an SPU, the platform), the pc of its instruction or call, before and after; the PPU runs interpreted (recompiled blocks store straight to memory) |
| `--dkey KEY` | the disc key of an encrypted image: 32 hex digits, or a `.dkey` file |
| `--keys DIR` | where `<image name>.dkey` is looked for |
| `--fs-root DIR` | the root of the guest's file systems (`/dev_hdd0`, ...; default `./kit-fs`) |
| `--app-home DIR` | the guest's `/app_home` (default `FS-ROOT/app_home`) |
| `--tty FILE` | append the guest's TTY to FILE instead of stdout |
| `--help` | the list of options |

A number may be decimal or hex (`0x...`, `#x...`), and may carry a `k`, `M` or `G` suffix
(`--insns 500M`). The options are declared once in `src/sys/ps3/main.lisp`
with `define-options` (`src/run/cli.lisp`), which generates both the parser
and `--help`.

Examples:

```sh
# GTA San Andreas in a window (a gamepad or the keyboard is pad 0)
build/kit "/tank/ps3/Grand Theft Auto - San Andreas (Europe) (En,Fr,De,Es,It,Ru).iso"
# 300 frames offscreen, each written as a PPM
build/kit --headless --deterministic --frames 300 --dump-frames /tmp/frames game.iso
# a test program, its TTY in a file
build/kit --no-gpu --deterministic --tty tty.log test.ppu.self
```

The run ends at a limit, when the process exits, at a fault, at a deadlock
(every thread waits on something nothing will do), when the window is
closed (also while the program does not flip), or on SIGTERM or SIGINT
(`run: stopped by signal 15`). A run that does not get back to its loop
within 5 s of the signal ends anyway, and a second signal ends it at once.
It ends with a summary:

```
run: instructions 1164000000, threads 15, flips 300, draws 0, clears 0, transfers 0, blits 0, frames the CPU wrote 0
run: todo calls 0, unknown calls 0
run: virtual 11.64 s, real 9.39 s; fps emulated 25.76, real 31.94; 123 M instructions/s
run: blocks 69411, entered 153025937, native 356701, interpreted 365554, code cache full 0
```

The first line's counts come from the RSX, with or without a presenter:
*draws* and *clears* the 3D engine's, *transfers* the NV0039 copies, *blits*
the NV308A uploads and NV3089 scaled blits, and *frames the CPU wrote* the
flips that show a display buffer whose bytes changed since its previous flip
with no RSX write into it (a PPU thread's or an SPU's: a frame not drawn by
the RSX). Two lines follow when they apply: `run: first draw in frame N`
and `run: first flip showing more than one colour: N`.

Either SPU option is said at boot (`run: the SPUs interpreted, the PPU
recompiled (--spu-interp)`, `run: every recompiled SPU block checked
against the interpreter (--spu-lockstep)`). With SPUs running, a line
counts their blocks (`run: spu blocks N, found
by content N, new epochs N, entered N, instructions in them N, natively N`:
docs/rec.md,
"Code in a guest's own memory"); with `--spu-lockstep`, one says what the
check found (`run: spu lockstep: blocks checked N (N up to a call into
the machine), mismatches N, stale N`), each mismatch said as it happens
with its SPU and block (docs/rec.md, "The SPU").

*todo calls* counts calls of HLE functions and syscalls that have no body
yet, and *unknown calls* counts calls of imports or syscalls the HLE does
not know. Each is logged when called (`hle: TODO ...`, `hle: unknown NID
...`), and the program goes on with the HLE's default result. *fps
emulated* is flips per virtual second, *real* flips per host second. The
last line counts the recompiler's blocks and the static instructions it
translated natively or through interpreter calls, and the times its code
cache was full and dropped every block (each block is translated again
after that: a number that grows during a run means the cache is too small). The exit status is 0 for
a limit or an exit, 1 when the image did not boot, 2 for bad options, 3
for a fault or a deadlock, and 128 + the signal for SIGTERM or SIGINT.

## Time

The machine keeps time on a virtual clock (`src/sys/ps3/lv2/thread.lisp`).
It advances one microsecond per 100 guest instructions run, and jumps to
the next deadline (a sleep, a timeout, a timer, the next vblank) when no
thread is ready. Vblanks (at the video mode's rate: 59.94 Hz, 50 Hz at
576), the audio periods and the system times the game reads are all on it.

* **Paced** (the default): the virtual clock is not allowed to run more
  than 2 ms ahead of real time (`src/run/pace.lisp`). Each scheduler run
  stops at the pace limit (`*sched-until*`), and the loop sleeps until real
  time catches up. A machine fast enough for the game thus runs it at real
  speed: vblanks at the mode's rate in real time, an idle game sleeping. A slower one never
  waits; its clock falls behind, as a loaded console's would.
  Every machine's run (the shared run loop, `src/run/machine.lisp`) ends a
  paced run with a line that says whether it kept up: `run: paced, kept up
  with real time: virtual 5.01 s in real 4.99 s` when its virtual time was at
  least 98% of the real time it took, else `run: paced, fell behind real
  time: virtual 2.31 s in real 5.00 s, 0.46 of real speed`. The control mode
  (which waits for its commands in real time) has no such line.
* **`--deterministic`**: the virtual clock alone, as fast as the host goes.
  The same image and options give the same instructions, flips and frames
  every time; the tests use it. (The PPU's time base, `mftb`, is the host's
  in both modes.)

## Settings: options and environment variables

Options that configure the platform rather than the machine are *settings*.
`define-options` hands them to the platform with `host-arg-setting`, and
the unix resolute keeps them as environment variables named
`<PREFIX>_<NAME>`. Each can be set either way:

| Variable | Option | |
|---|---|---|
| `KIT_PRESENT_DUMP` | `--dump-frames` | the directory headless frames go to |
| `KIT_RSX_DUMP` | `--dump-programs` | the directory RSX programs go to |
| `KIT_DISC_KEY` | `--dkey` | the disc key (hex, or a `.dkey` file) |
| `KIT_KEYS_DIR` | `--keys` | where `<image name>.dkey` is looked for |
| `KIT_FS_ROOT` | `--fs-root` | the guest file systems' root (default `./kit-fs`) |
| `KIT_APP_HOME` | `--app-home` | `/app_home` |
| `KIT_TTY_OUT` | `--tty` | a file the TTY is appended to |
| `KIT_BDVD` | | `/dev_bdvd` as a host directory, when booting an executable rather than an image |
| `KIT_VK_DEVICE` | | the Vulkan physical device by index (default: the build's `XSPE_VK_GPU` in a device build, else the first discrete GPU) |
| `KIT_VK_OFF` | | keys turned off as the driver table (`tools/ctil/resolute/vulkan/bans.h`) turns them off, a comma list: an extension (`VK_KHR_push_descriptor`, `VK_KHR_dynamic_rendering_local_read`, `VK_EXT_depth_clip_control`, ...) or a command (`vkCmdPushDescriptorSet`); the planner takes another plan (a test of it) |
| `KIT_VK_UPLOAD_CHUNK` | | the upload buffer in allocations of at most this many MB (a test of the split) |
| `KIT_AUDIO_OUT` | | write the audio as raw 48 kHz stereo s16le to this file instead of playing it |
| `KIT_AUDIO` | | `none`: no audio |
| `KIT_INPUT` | | `none`: no SDL input (pad 0 stays connected, nothing pressed) |
| `KIT_RAP_DIR`, `KIT_KLICENSEE` | | NPDRM licenses (`src/sys/ps3/loader/README.md`) |

## Keys

A disc image that is still encrypted needs its disc key (Redump's `.dkey`
files hold it as 32 hex digits). The loader asks the host for it
(`host-disc-key`); the unix resolute looks in this order:

1. `KIT_DISC_KEY` (`--dkey`): the 32 hex digits, or the path of a `.dkey` file;
2. `KIT_KEYS_DIR/<image name>.dkey` (`--keys`), the image name being the
   image's file name without its extension;
3. `keys/<image name>.dkey` in the image's directory. For
   `/tank/ps3/<title>.iso`, that is `/tank/ps3/keys/<title>.dkey`.

A key is only ever read, never printed or logged. An image that is
decrypted already (GTA San Andreas's) needs no key.

## Window, pad and audio

With SDL 3 and a display (`DISPLAY` or `WAYLAND_DISPLAY`), the frames are
shown in a window. Closing it ends the run. Pad 0 is the first gamepad
(SDL's standard mapping) and, while the window has focus, the keyboard:

| PS3 | Keyboard | Gamepad |
|---|---|---|
| D-pad | arrow keys | D-pad |
| cross, circle, square, triangle | X, C, Z, V | south, east, west, north |
| L1, R1 | Q, E | shoulders |
| L2, R2 | 1, 3 | triggers (past half) |
| L3, R3 | F, H | stick buttons |
| start, select | Return, Backspace | start, back |
| left stick | W A S D | left stick |
| right stick | I J K L | right stick |

In press mode (`cellPadSetPortSetting`) a pressed button reports full
pressure. The audio is mixed to stereo and played through SDL
(`src/sys/ps3/lv2/README.md`, "Audio").

## Scripted input

Without a display or a gamepad, pad 0 can be driven by text, in two ways
that share one format. When either is used, SDL's pad input is not read.

**Pad scripts** (`--pad-script FILE`, setting `PAD_SCRIPT`): one command per
line, after the number of flips at which it applies; `#` starts a comment.

```
900  press cross       # buttons: cross circle square triangle l1 r1 l2 r2 l3 r3
905  release cross     #          start select up down left right
1500 stick L 0 -1      # a stick: L or R, x and y from -1 to 1 (y down positive)
1550 touch front .5 .5 # a touch panel (the Vita's): front or rear, x and y from 0 to 1 (top left 0 0)
1555 untouch front
1600 neutral           # nothing pressed, sticks centred, nothing touched
```

A line applies before the scheduler's next slice once that many flips have
happened (a slice is at most 2 million instructions, under a frame). With
`--deterministic` a script replays the same run every time.

**The control mode** (`--control`) keeps the emulator waiting for commands
on stdin, one per line, each answered by one line starting with `ok` or
`error`:

| Command | |
|---|---|
| `run N` | run N more flips; `ok frame F` |
| `press B`, `release B`, `stick L\|R X Y`, `touch front\|rear X Y`, `untouch front\|rear`, `neutral` | change pad 0 now |
| `shot` | the shown frame (headless) to `kit-shot.ppm` in the working directory |
| `status` | frame, instructions, threads, the current thread's pc, draws, skipped draws, shader modules made, failed translations, untranslated instructions; on the PS3 then the RSX's own counts (`rsx draws`, `clears`, `transfers`, `blits`, `cpu frames`), which `--no-gpu` keeps too |
| `save FILE`, `load FILE` | write the machine's state to FILE, or go on from the one in FILE (below) |
| `trace N` | print a line per draw of the next N frames: programs, counts, the state that decides where it lands, whether the presenter skipped it (`src/sys/ps3/present.lisp`) |
| `quit` | end the run (so does the end of input) |

`--control-log FILE` (setting `CONTROL_LOG`) writes every pad command with
the frame it applied at, as a pad script: a session replays with
`--pad-script FILE`. A pad script can also lead a control session (both
options): its commands apply as the frames come.

```sh
build/kit --headless --deterministic --control --control-log play.pad game.iso
run 900
press cross
run 5
release cross
shot
```

## Save states

A save state is the machine at a frame: `save FILE` in the control mode
writes it, `load FILE` or `--load-state FILE` (setting `LOAD_STATE`) goes on
from it. The image is booted first either way (the loader's state is the
image's), then the state replaces the machine's:

```sh
# once: boot to the bike ride without the GPU (about 5 minutes), keeping states
printf 'run 2850\nsave st/f2850.st\nrun 550\nsave st/f3400.st\nquit\n' |
  build/kit --no-gpu --deterministic --control --pad-script bike.pad game.iso
# then, as often as needed: 60 frames from the ride in 25 s
build/kit --headless --deterministic --control --pad-script bike.pad --load-state st/f3400.st game.iso
```

What a state holds is declared by the machine (`define-lv2-state` in
`src/sys/ps3/lv2/dispatch.lisp`, from `src/sys/ps3/main.lisp`): every global
of the HLE (kernel objects, the RSX and its registers) and of the thread
machinery (`define-machine-state` in `src/sched`: the threads, their waits,
the clock), the boot thread's PPU and the run's counters, less the HLE's call
counters (they are for profiles and hang reports) and the thread machinery's
host-mode bookkeeping and run-loop controls. ctil lists those
globals for the platform
(`<prefix>_state[]`: C name, address, size), which writes them with the
platform's share of the machine (pad 0, the guest's open files, by the guest's
paths, and their positions) and guest memory (the resident pages that are not all
zero; about 150 MB for GTA San Andreas in play). Not in it: the presenter
(host objects: surfaces and textures are made again from the RSX state and
guest memory, so a texture rendered before the save and sampled after it
is black until drawn again), the recompiler (it starts empty) and the
options (they apply again after a load).

A state is for the build that wrote it and the ones whose machine is the
same: loading checks each global by name and size, refuses a state whose
globals changed size, and reports (keeping the booted value) a global that
is only on one side. Its open files are reopened under the roots the load
runs with (`--fs-root`, the disc, `--app-home`), so a state saved from one
copy of the guest's files goes on in another; a file that cannot be reopened
is said with the path tried and the guest's. A state of an earlier version (its
magic `KITSTAT1` to `KITSTAT3`) is refused, naming both: before `KITSTAT4`
the PS3's and the Switch's held none of the thread machinery. The guest's
clock (the timebase, which reads the host's monotonic clock) goes on from the
one the state recorded, so a state saved before a reboot does not see time go
back by the host's uptime. The PS3 also checks its HLE function list: guest memory
holds the thunks and import stubs of the build that saved it, each trap index
a position in that build's list, so the state records the list's count and
hash, and a state from another list, or from before the list was recorded,
is refused with both lists said (the machine's `machine-state-check`). Changes to the presenter, the shaders or the
recompiler keep states valid; a changed HLE structure does not. With
`--deterministic`, a run from a state goes on as the run that wrote it (the
frame at 3460 from `f3400.st` is the full run's): a pad script's lines up to the state's frame apply at once (the state holds the
pad already), the rest as usual.

## Dumps for debugging

* `--dump-frames DIR`: each flip, as the presenter showed it, as a 1280x720 PPM.
* `--dump-programs DIR`: `vp-NNNN.txt` and `fp-NNNN.txt`, one for each
  distinct program a draw uses, written when it is first used. A vertex
  program's header is `vp id <identity> start <slot> uploads <n>`, followed
  by its words (4 per instruction) up to the instruction with the end
  bit. A fragment program's header is `fp address <guest address>`,
  followed by its words as they are stored (big-endian, 16-bit halves
  swapped) up to the end bit, constant slots included. And `tx-NNNN.txt`,
  one for each texture an enabled fragment unit holds at a draw (by
  address, format and size): `tx unit <u> address <guest address>`, then
  the unit's nine registers (OFFSET FORMAT ADDRESS CONTROL0 CONTROL1
  FILTER IMAGE_RECT BORDER_COLOR CONTROL3).
* `--profile`: `calls N module::function` / `calls N syscall S` for every
  HLE function and syscall called at least once per million instructions,
  then `slices N pc ADDR thread ID` for the guest addresses where at least
  50 scheduler slices ended. A thread that spins (polling a label,
  retrying a lock) shows at the top.
* `--peek ADDR`: guest words, for `llvm-mc --disassemble -triple=powerpc64`.

## One machine interface

Every machine's binary is the same program around a different machine
(`src/run/machine.lisp`). The shared part: the command line's common
options (`--headless`, `--no-gpu`, `--frames`, `--insns`,
`--dump-frames`, `--deterministic`, `--log`, `--pad-script`, `--control`,
`--control-log`, `--load-state`, `--fs-root`, `--width`, `--height`,
`--peek`, `--shot`, `--help`), the run loop and its pacing, pad scripts,
the control mode (every command, `save`/`load` included), save states,
the presenter (opened at the machine's default size), the exit status.
A machine's `main.lisp` declares only its own options
(`define-machine-options`), its state (`define-state`) and the hooks
the run calls (`machine-boot`, `machine-run`, `machine-frames`,
`machine-clock`, `machine-insns`, `machine-status`, `machine-trace`,
`machine-loaded`, `machine-summary`, `machine-peek`, `machine-size`,
`machine-open`), then `(define-machine-entry)`. Pads and the audio sink
are the platform's host interfaces, declared once (`src/lib/hosts.lisp`).
Frames are the machine's: flips (PS3), vblanks (PS1, PS2). The exit
status: 0 at a limit or the program's end, 1 when the image did not boot
(or a state did not load), 2 for bad options, 3 for a fault.

Save states work for the three machines: the PS1's state is its
packages' globals (`sys.ps1`, `sys.ps1.bios`: the CPU, the devices, the
GPU with VRAM) with guest memory (RAM); the PS2's `sys.ps2`'s.

## The PS2

A build with `-DXSPE_MACHINE=ps2` makes the PS2's binary
(src/sys/ps2/README.md); it interprets the EE (no recompiler for MIPS
yet). Its command line follows the PS3's:

```
kit [options] IMAGE
```

`IMAGE` is a disc image (a DVD's `.iso` of 2048-byte sectors, or a CD's
`.bin` of 2352-byte sectors: give the `.bin`, not the `.cue`) whose
SYSTEM.CNF's BOOT2 is booted, or a PS2 ELF executable.

| Option | |
|---|---|
| `--headless`, `--no-gpu` | as the PS3's (the GS draws in software either way) |
| `--frames N` | stop after N vertical blanks (59.94 a virtual second) |
| `--insns N` | stop after N EE instructions |
| `--dump-frames DIR` | headless: each new picture as `DIR/frame-NNNNN.ppm` (a vertical blank whose picture could have changed) |
| `--frame-hashes` | say each new picture's size and 64-bit hash (what the game run `gamerun_ps2_disc` checks) |
| `--deterministic` | the virtual clock alone: the same run every time |
| `--log N` | 0 quiet, 1 boot, modules, binds and the summary, 2 every syscall and RPC call |
| `--pad-script FILE` | pad 0 from a script, as the PS3's ("Scripted input"); frames are vertical blanks |
| `--peek ADDR` | at the end: 64 words of EE memory from ADDR |
| `--control`, `--load-state`, `--shot`, ... | the shared options ("One machine interface") |

```sh
cmake -S . -B build-ps2 -G Ninja -DXSPE_MACHINE=ps2 && ninja -C build-ps2 kit
build-ps2/kit --headless --deterministic --frames 1800 --dump-frames /tmp/frames "Vib-Ripple (Japan).bin"
```

The summary: instructions, vertical blanks, pictures, threads, syscalls;
the GS's primitives, pixels and transfers, DMA quadwords, VU programs;
syscalls without a body (*todo*) or unknown, RPC calls and those to
servers without HLE; virtual and real time. Exit status 0 at a limit or
the program's exit, 1 when the image did not boot, 2 for bad options, 3
for an exception or a deadlock.

## Profiling the binary

On FreeBSD, use `pmcstat` with `--no-gpu`. It stops sampling once the NVIDIA
driver is loaded.

```sh
pmcstat -n 50000 -P CPU_CLK_UNHALTED.THREAD_P -O /tmp/kit.pmc build/kit --no-gpu --deterministic --frames 60 game.iso
pmcstat -R /tmp/kit.pmc -G /tmp/kit.txt     # call graph, hottest functions first
```

The functions of the lowered description keep their names
(`f_<package>__<name>_<n>`). Recompiled guest code shows as unknown.

## Tests that run the binary

| Test | |
|---|---|
| `auto_<name>` (label `auto`) | each ps3autotests program (`-DXSPE_AUTOTESTS`, an RPCS3/ps3autotests checkout) run with `--no-gpu --deterministic`, its TTY or `/app_home/output.txt` against the `.expected` (`tests/sys/ps3/auto`); known failures are listed there |
| `gamerun_ps2_disc` (a game run, a build target) | a PS2 build: `XSPE_TEST_PS2_DISC` with `--no-gpu --deterministic --frame-hashes` for the frames `tests/sys/ps2/disc.txt` gives; the pictures it lists must appear, and no syscall without HLE be called (`tests/sys/ps2/kitdisc.cmake`; the log stays in `build-ps2/tests/sys/ps2/ps2_disc`) |
| `gamerun_n64_gfx` (a game run, a build target) | an N64 build with `-DXSPE_N64_GFX_CHECK=ON`: `XSPE_TEST_N64_ROM` for 600 fields with each graphics task run on the RSP and then in HLE from the same state; passes when tasks were compared and none differs (`tests/sys/n64/gfxrom.cmake`, src/sys/n64/gfx/README.md) |
| `gamerun_kit_disc` (a game run, a build target) | the disc image `XSPE_TEST_DISC` headless and deterministic for 120 flips: at least 100, no call of an unknown import or an HLE function without a body (`tests/sys/ps3/loader/kitdisc.cmake`); the frames stay in `build/tests/kit_disc/frames` |

## The PS1

A build with `-DXSPE_MACHINE=ps1` makes the PlayStation's binary
(src/sys/ps1/README.md): the R3000A interpreted, the HLE BIOS, the GPU's
picture through Vulkan.

```sh
cmake -S . -B build-ps1 -DXSPE_MACHINE=ps1 && cmake --build build-ps1 --target kit
build-ps1/kit [options] IMAGE
```

`IMAGE` is a CUE sheet with its BIN tracks (`.cue`), a raw single-track
`.bin`, an `.iso` of 2048-byte sectors, or with `--exe` a PS-X EXE. The
disc boots through SYSTEM.CNF's BOOT. The options the PS3's binary has
mean the same where they exist (`--headless`, `--no-gpu`, `--frames`,
`--insns`, `--dump-frames`, `--deterministic`, `--log`, `--pad-script`,
`--control`, `--control-log`, `--fs-root`, `--peek`); its own:

| Option | |
|---|---|
| `--frames N` | stop after N frames: vblanks (50 a second in PAL, 60 in NTSC) |
| `--log N` | as the PS3's, and 3 the CD-ROM's commands and BIOS calls, 4 every I/O port access, 5 every GP0 command |
| `--exe` | IMAGE is a PS-X EXE, side-loaded with the HLE BIOS |
| `--bios FILE` | a BIOS image (512 KiB) in the ROM instead of the HLE BIOS |
| `--cards` | memory cards in both slots: `FS-ROOT/ps1/card1.mcd` and `card2.mcd`, made blank when absent (without: no cards) |
| `--frame-hash N` | print `frame F hash H size WxH draws D` every N frames: an FNV-1a hash of the displayed picture's RGB (what the tests compare; needs no GPU) |
| `--present-every N` | show one frame in N (headless: write one PPM in N) |
| `--show-vram` | show all of VRAM (1024 x 512) instead of the display area |
| `--raster 1` | the GPU's primitives also drawn on Vulkan, exactly (src/present/raster.lisp), and VRAM shown from there; the machine's VRAM stays the reference's |
| `--raster-check N` | with `--raster 1`: every N frames shown, the Vulkan VRAM read back and compared with the reference's (`raster check frame F: VRAM equal`) |
| `--width N`, `--height N` | the presenter's size (default 640 x 480); the display area is scaled to it, so with its own size (`--width 320 --height 240`, say) the PPMs are its exact pixels |
| `--cpi N` | the CPU cycles an instruction counts (default 2) |

Time is the machine's clock, CPU cycles (33.8688 MHz): a run is the same
for the same image and input whether paced or not; paced (the default),
it never gets ahead of real time. The pad (pad 0, port 1) is a digital
pad: the keyboard and gamepad of the PS3's table, or a pad script; the
PS3's L3, R3 and sticks are not used. The audio (CD-DA, XA-ADPCM and the
SPU) goes to SDL, or raw 48 kHz stereo s16le to `KIT_AUDIO_OUT`.

The summary:

```
run: instructions 1017944986, frames 3000, draws 675883, pixels 405485782, flips 2412
run: bios calls 123019, unknown calls 0, pc 800595E4
run: virtual 60.11 s, real 15.34 s; fps emulated 49.90, real 195.56; 66 M instructions/s
```

*flips* counts changes of the display start (a game's buffer flips),
*draws* the primitives drawn, *pixels* those written; *unknown calls*
counts calls of BIOS functions the HLE does not have (each logged with
`--log 2`). The exit status is 0 for a limit or the program's end, 1 when
the image did not boot, 2 for bad options.

```sh
# Vib-Ribbon headless, every 100th frame as an exact 512 x 240 PPM
build-ps1/kit --headless --deterministic --frames 3000 --present-every 100 \
    --width 512 --height 240 --dump-frames /tmp/vib \
    "/tank/ps1/Vib Ribbon (Europe) (En,Fr,De,Es,It)/Vib-Ribbon (Europe) (En,Fr,De,Es,It).cue"
# into its first stage with a pad script (tests/sys/ps1/game.pad), sound to a file
KIT_AUDIO_OUT=/tmp/vib.raw build-ps1/kit --no-gpu --deterministic --frames 3000 \
    --pad-script tests/sys/ps1/game.pad "/tank/ps1/Vib Ribbon (Europe) (En,Fr,De,Es,It)/Vib-Ribbon (Europe) (En,Fr,De,Es,It).cue"
```

Its tests (in a ps1 build): `ps1_dev` and `ps1_mdecdiff`. With the disc
(`XSPE_TEST_PS1_CUE`) the game runs `gamerun_ps1_disc` (1000 frames of boot) and
`gamerun_ps1_game` (3000 frames into the first stage), frame hashes against
golden files, and `gamerun_ps1_game_raster` (the same with `--raster 1`, VRAM
compared every 250 frames) (tests/sys/ps1/tests.cmake; docs/tests.md, "Game runs").

## The N64

A build with `-DXSPE_MACHINE=n64` makes the Nintendo 64's binary
(src/sys/n64/README.md): the VR4300 and the RSP interpreted (two models
of the MIPS description), the RDP, the RCP's interfaces, the VI's picture
through Vulkan. The modes are `hle` (the default) and `lle`
(`-DXSPE_MODE=lle`, in its own build folder).

```sh
cmake -S . -B build-n64 -G Ninja -DXSPE_MACHINE=n64 && cmake --build build-n64 --target kit
build-n64/kit [options] IMAGE
```

`IMAGE` is a cartridge's ROM image: `.z64` (big-endian), `.v64`
(halfwords swapped) or `.n64` (words swapped), told apart by their first
bytes, not by their names. The HLE boot skips the PIF ROM: the
cartridge's IPL3 runs from DMEM with the registers and the RCP's state
that the PIF and IPL2 leave (src/sys/n64/boot.lisp). The CIC comes from
the IPL3's CRC-32, the TV standard from the header's country, the save
chip from the header (`ED` homebrew header) or a list of known games. The
shared options mean the same as for the PS3's binary; the N64's own:

| Option | |
|---|---|
| `--frames N` | stop after N frames: vertical blanks (60 a second in NTSC, 50 in PAL) |
| `--frame-hash N` | print `frame F hash H size WxH` every N frames: an FNV-1a hash of the VI's picture (needs no GPU) |
| `--present-every N` | show one frame in N (headless: write one PPM in N) |
| `--cpi N` | the PClocks (93.75 MHz) an instruction takes (default 1) |
| `--rdram 4` | 4 MiB of RDRAM, no Expansion Pak (default 8) |
| `--cic N` | the CIC: 1 6101, 2 6102, 3 6103, 4 6105, 5 6106, 6 7102, 7 8303 (default: from the IPL3) |
| `--tv N` | the TV standard: 1 PAL, 2 NTSC, 3 MPAL (default: from the country) |
| `--saves` | the cartridge's save and the Controller Paks in files: `FS-ROOT/n64/<CRC1>.sra` (SRAM or FlashRAM), `.eep`, `.mpk` |
| `--no-audio` | no audio out |
| `--pif FILE` | (lle builds) a PIF ROM image (1984 bytes), run from the reset vector instead of the HLE boot |
| `--vi-shot` | at the end, the VI's picture to `FS-ROOT/n64/vi-shot.ppm` (needs no presenter) |
| `--trace N`, `--trace-at N` | print the CPU's next N instructions (count, pc, word, Status, Cause, BadVAddr, ra) from the Nth |

Time is the machine's clock, PClocks: a run is the same for the same
image and input. Each CPU instruction takes `--cpi` PClocks (its real
cycle counts are not described); the RSP runs in step, 2/3 of them. Power
on clears RDRAM; a reset keeps it, as the console's does. The pad is controller 1, with a Controller Pak: A is
Cross, B Square, Z L2 or R2, L and R L1 and R1, the C buttons the right
stick (and C-up Triangle, C-down Circle), the stick the left stick. The
AI's samples go to SDL at 48 kHz, or raw to `KIT_AUDIO_OUT`.

The summary:

```
run: instructions 940172400, RSP instructions 118405057, frames 600, pc 80029FC4
run: virtual 10.02 s, real 18.29 s; fps emulated 59.82, real 32.80; 51 M instructions/s
```

The exit status is 0 for a limit, 1 when the image did not boot, 2 for
bad options.

Its tests (in an n64 build): `n64_dev` (in an lle build `n64_dev_lle`,
the hardware on hand-made cases), `n64_low` and `lower_n64_low` (a boot,
DMA, frames and their hashes, evaluated and lowered to C), and with a ROM
image (`XSPE_TEST_N64_ROM`) the game run `gamerun_n64_rom` (60 frames)
(tests/sys/n64/tests.cmake).

## The Atari 2600

A build with `-DXSPE_MACHINE=a2600` makes the Atari 2600's binary
(src/sys/a2600/README.md): the 6507 interpreted, the TIA and the 6532 RIOT
raced cycle by cycle. The three modes hle, mle and lle are the same
machine: the console has no firmware.

```sh
cmake -S . -B build-a2600 -G Ninja -DXSPE_MACHINE=a2600 && cmake --build build-a2600 --target kit
build-a2600/kit [options] IMAGE
```

`IMAGE` is a cartridge image of 2 KiB or 4 KiB, told apart by its size: a 2 KiB
board answers twice in the window (`$1000` and `$1800`). The program is the
cartridge, from its reset vector at `$FFFC`, which the 6507 sees at `$1FFC`.
An image of another size names a bankswitching board, which is not
described yet: the run refuses it and says so. The shared options mean
the same as for the PS3's binary; the 2600's own:

| Option | |
|---|---|
| `--tv N` | the TV standard: 1 NTSC (default), 2 PAL |
| `--difficulty N` | the console's difficulty switches: bit 0 player 0, bit 1 player 1; a bit set is pro (A) |
| `--bw` | the colour / black and white switch at black and white |
| `--p0 N`, `--p1 N` | a port's controller: 0 a joystick (default), 1 paddles |

Time is the machine's clock, the CPU's cycles: one is three of the TIA's
colour clocks, so a cycle is 88/105 microseconds on NTSC and 3000000/3546895
on PAL. A frame ends where the program ends VSYNC, or at 400 lines with
no VSYNC (the guard), so a run is the same for the same image and input.

The picture is not drawn yet: the playfield, the objects and the palette
are not described (src/sys/a2600/README.md, "What is not described yet"),
the window is black and the summary says so. The sound is not modelled
either.

The pad is the console's controllers. The joystick is the host pad's
d-pad and its Cross button (the fire, on the TIA's INPT4 and INPT5, read
through the VBLANK latch); the paddles are the two sticks (the left port's
two paddles from pad 0's left stick, the right port's from pad 1's) with
their triggers on Cross and Circle. The console's two slide switches are
the options above; game select and game reset are the host pad's Select
and Start buttons, held for as long as the script or the window presses
them. A pad script's button names are the usual ones (up, down, left,
right, cross, circle, select, start; docs/run.md, "Scripted input").

A save state holds the whole machine: the CPU, the RIOT's RAM and
registers, the TIA's latches, the cartridge and the counters (the console
has no other state).

## MS-DOS

A build with `-DXSPE_PLATFORM=dos -DXSPE_HOST=i386 -DXSPE_I386_MODEL=i486`
makes the binary for MS-DOS: `<build>/kit.elf`, a static 32-bit ELF. The
loader `XSPE.COM` runs it (tools/dosload/README.md). clang and ld.lld are
necessary. The build has no Vulkan, SDL 3, FFmpeg or host threads. Guest
memory is one window of at most 1 GiB. Measure the speed with an
`XSPE_MODE=hle` build.

```sh
cmake -S . -B build-dos -G Ninja -DCMAKE_C_COMPILER=clang -DXSPE_PLATFORM=dos \
    -DXSPE_HOST=i386 -DXSPE_I386_MODEL=i486 -DXSPE_MACHINE=n64 -DXSPE_MODE=hle
cmake --build build-dos --target kit dosload
```

On DOS (FreeDOS or MS-DOS with HimemX, no EMM386, an i486 with an FPU):

```
XSPE KIT.ELF --no-gpu D:\240P.Z64
```

The N64 shows its pictures on a 3dfx Voodoo2 when there is one
(src/sys/n64/showvd.lisp). Without one, it runs and does not show them.
`--frame-hash` does not need the card. No audio, no pads, no save
states on DOS. In 86Box (tools/dosload/dos86.py, bench.py), on the
Intel Classic/PCI with an i486DX2-66 and a Voodoo2, the interpreted hle
build gives the same frame hashes as the FreeBSD build. In the 240p Test
Suite it uses 9.4 MiB of a 16 MiB machine. Power on gives RDRAM and its
hidden bits (12 MiB) as zeros through host-mem-zero. On DOS, those pages
stay without frames until the game touches them.
It runs at about 0.1 M guest instructions a second:

| Image | Frames | Real time | ms a frame |
|---|---|---|---|
| n64-systemtest | 30 | 289.7 s | 9656 |
| 240p Test Suite | 31 | 590.9 s | 19060 |

(Boot included. The real time is the guest's: the loader's PIT clock.
16 MiB and 32 MiB give the same times.) The recompiled build
(`-DXSPE_MACHINE_INTERP=OFF`) gives the same hashes. It needs a 64 MiB
machine for the recompiler's block table, and in the first 5 frames of the
240p Test Suite it takes 19178 ms a frame (12170 interpreted): those frames
are mostly translation.
`gamerun_n64_dos` (tests/dos/tests.cmake) runs `XSPE_TEST_N64_ROM` for 60
frames on that machine.

## The Vita

A build with `-DXSPE_MACHINE=vita` makes the PS Vita's binary
(src/sys/vita/README.md): the Cortex-A9's A32 and Thumb interpreted, the
system's software as HLE by NID, its NID table made from ScarletNX's Vita
driver's `.hook` specs and committed (docs/design.md, "Tables of another
project"); `-DXSPE_MODE=lle` leaves the HLE out (every system import
unknown).

```sh
cmake -S . -B build-vita -DXSPE_MACHINE=vita
cmake --build build-vita --target kit -j3
build-vita/kit [options] GAME
```

`GAME` is a game's folder as the console keeps it, `ux0:app/<title ID>`
(`eboot.bin`, `sce_module/`, `sce_sys/`), decrypted (a dump for Vita3K: an
encrypted SELF does not load). Its update, `ux0:patch/<title ID>`, is found
beside it (`.../patch/<title ID>` for `.../app/<title ID>`) or given with
`--update DIR`: its `eboot.bin` and `sce_module/` are the ones loaded, and
its files are seen over the game's in app0:. Nothing is copied; files are
read in place as the game asks for them. The shared options mean what they
do for the other machines (`--headless`, `--no-gpu`, `--frames`, `--insns`,
`--deterministic`, `--log`, `--peek`, `--fs-root`, ...); its own:

| Option | |
|---|---|
| `--update DIR` | the game's update folder |
| `--frames N` | stop after N vblanks (60 a virtual second) |
| `--frame-hashes` | say each shown frame's 64-bit hash (headless: its pixels read back), what test vita_gxm checks |
| `--log N` | 1 the loader's summary, module starts, threads, unknown imports at their first call; 2 every import's binding, the files opened, memory blocks, the threads and HLE call counts at the end; 3 every HLE call and every unknown call |

The guest's clock is its instructions at 444 MHz; an HLE call counts as
one. Threads run one at a time on a deterministic scheduler, so a run is
the same every time. ux0: and savedata0: are directories below the
platform's root (`KIT_FS_ROOT`/`--fs-root`): `vita/ux0/...`, the save data
in `vita/ux0/user/00/savedata/<title ID>`. Pad 0 is the PS3's table's
keyboard and gamepad (L1 and R1 are the Vita's L and R). The window's
mouse touches the front panel with its left button and the rear panel with
its right button; a pad script touches them with `touch front|rear X Y`.
The motion sensors report a console at rest, face up.

The GPU (src/isa/gxm) draws through the presenter (src/isel/gxmvk*.lisp):
SceGxm's scenes and draws become the abstract graphics state; a frame buffer
the GPU drew is shown from its image. At the end of a run it says its draws
and why any was skipped, its programs and textures (`gxmvk:` lines). Until
the USSE translation merges, programs are a stub's flat colours (positions
taken as clip coordinates, a sampled texture when the program has a sampler).

```sh
# LittleBigPlanet with its update, 5 million instructions
build-vita/kit --no-gpu --deterministic --insns 5M /tank/vita/LittleBigPlanet/app/PCSA00017
```

The summary: instructions, vblanks, frame buffers set and shown, HLE
functions without a body (*todo*) and unknown imports called, virtual and
real time. Exit status 0 at a limit or the program's exit, 1 when the game
did not load, 2 for bad options, 3 for a CPU exception (an instruction the
interpreter lacks: src/isa/a32 has no VFP, NEON, exclusives or CP15 yet) or
a deadlock.

Its tests (in a vita build): `vita_load` (fixtures from our own assembly),
tests/sys/vita/tests.cmake; its game runs (docs/tests.md, "Game runs"):
`gamerun_vita_game` and `gamerun_vita_game_gxm`, registered when
`XSPE_TEST_VITA_GAME` is given.

## A synthetic emuMMC

An `nx` build in `lle` mode (src/sys/nx/README.md) boots a payload such as
Hekate, and Atmosphère's fusee after it. fusee reads the console's eMMC,
which xspe does not have: `tools/emummc` makes an emuMMC for it instead,
from a "stripped firmware" (a folder of a firmware's NCAs, the files of a
system update, not an image of a console's eMMC) and a keys file:

```sh
build/tools/emummc/emummc --fw FIRMWARE --keys prod.keys --sd sd.img -o sd.simg
build/kit --headless --frames 1500 hekate.bin --sd sd.simg --keys prod.keys
```

`sd.simg` is the SD card image `sd.img` (an MBR, a FAT32 first partition:
Hekate and Atmosphère's release) with the emuMMC after it, at the first 16
MiB boundary, and `emummc/emummc.ini` on its FAT32 naming that sector
(Atmosphère's partition emuMMC). It is a sparse image: about the
firmware's size on disk, 30 GiB as a card. Without `--sd`, the output is
the emuMMC alone (BOOT0, BOOT1, the user area), for a card's sector of
your own.

The emuMMC holds what a console's eMMC does where the firmware gives it:
the BCTs and package1 in BOOT0 and BOOT1, a GPT with the 32 GB eMMC's
partitions, package2 in BCPKG2-1 to -4, and SYSTEM and USER as FAT32
volumes encrypted with the keys file's `bis_key_02` and `bis_key_03`,
SYSTEM holding every NCA where ncm looks for it (Atmosphère's ncm builds
its content database from them). Not made: PRODINFO and PRODINFOF (the
console's calibration), SAFE, the repair BCPKG2s and the keyblobs.
`--mariko` takes Mariko's package1 and BCT, `--exfat` the exFAT boot
packages. The keys file needs `header_key`, the `key_area_key_system_NN`
of the firmware's NCAs and the two BIS keys. The firmware, the keys and
the image are a console's content: they stay on this machine.

## The JVM

A build with `-DXSPE_MACHINE=jvm` makes a binary that runs the static
`main` of one Java class file (src/sys/jvm/README.md). The bytecode is
interpreted as the edition `XSPE_JVM_MODELS` names first (`se21` by
default) describes it. The class library is HLE: only the few classes and
natives that print values with `System.out.println`. `-DXSPE_MODE=lle`
leaves the HLE out: the class loads, and its first reference to the
library stops the run with the class's name. The machine has no display:
it runs as with `--no-gpu`, so it needs neither Vulkan nor SDL3.

```sh
cmake -S . -B build-jvm -DXSPE_MACHINE=jvm -DXSPE_WITH_FFMPEG=OFF -DXSPE_WITH_VULKAN=OFF -DXSPE_WITH_SDL3=OFF
cmake --build build-jvm --target kit -j2
build-jvm/kit [options] Hello.class
```

The class file is read through the platform's host files. A "frame" is a
slice of 1000000 instructions (for `--frames` and the watchdog); the
virtual clock counts 1000 instructions a microsecond, a nominal rate. A
run stops with a named reason when the runtime cannot do a thing (a
second class, `<clinit>`, a full heap, ...), and exits with status 3.
