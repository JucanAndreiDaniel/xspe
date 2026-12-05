# Running the emulator

## Index

* [Building](#building)
* [Usage](#usage)
* [Mode, time and guest threads](#mode-time-and-guest-threads)
* [Options of every machine](#options-of-every-machine)
* [What the command line refuses](#what-the-command-line-refuses)
* [Time](#time)
* [Settings: options and environment variables](#settings-options-and-environment-variables)
* [Keys](#keys)
* [Window, pad and audio](#window-pad-and-audio)
* [Scripted input](#scripted-input)
* [Save states](#save-states)
* [Dumps for debugging](#dumps-for-debugging)
* [One machine interface](#one-machine-interface)
* [The PS3](#the-ps3)
* [The PS2](#the-ps2)
* [The PS1](#the-ps1)
* [The N64](#the-n64)
* [MS-DOS](#ms-dos)
* [The Vita](#the-vita)
* [The Switch](#the-switch)
* [The DS](#the-ds)
* [The 3DS](#the-3ds)
* [The PS4 and the PS5](#the-ps4-and-the-ps5)
* [A synthetic emuMMC](#a-synthetic-emummc)
* [The JVM](#the-jvm)
* [Profiling the binary](#profiling-the-binary)
* [Tests that run the binary](#tests-that-run-the-binary)
* [Keeping this document current](#keeping-this-document-current)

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

`IMAGE` is what the build's machine boots: for the PS3 a disc image (`.iso`;
`PS3_GAME/USRDIR/EBOOT.BIN` is booted), a SELF, or a plain PPU ELF. Each
machine's section below says what its `IMAGE` is. One `IMAGE` is taken, and
an option may come before or after it.

`kit --help` prints all of this for the build at hand: the build's machine
and mode, the options of every machine, the options of this machine, and the
settings that have no option. It is made from the same declarations as the
parser (`define-options`, `src/run/cli.lisp`), and `tools/ci/check-docs.py`
holds this document to them ("Keeping this document current").

A number may be decimal or hex (`0x...`, `#x...`), and may carry a `k`, `M`
or `G` suffix (`--insns 500M`).

## Mode, time and guest threads

A run's first line (at `--log 1`, the default) says what runs and how:

```
run: machine ps3, mode hle; time paced; guest threads on host threads
```

`--help` says the same of the build in its second line (`this build: machine
ps3, mode hle (the build's, -DXSPE_MODE; the machine's modes: hle)`). The
three parts are independent.

**The mode** is the build's, one of three (`-DXSPE_MODE=hle|mle|lle`;
docs/design.md, "HLE, MLE and LLE"). A binary has one mode and no option
changes it:

| Mode | What it is |
|---|---|
| `hle` | Hooking. Known functions of a game (those of its SDK) are replaced by xspe's own. Its only aim is commercial games. |
| `mle` | A traditional emulator. The CPU runs the program, and xspe answers the system's kernel and services. No hardware is modelled. It must run homebrew. |
| `lle` | Full system emulation. The hardware is modelled, and the system's own firmware and boot chain run on it. |

The modes each machine has (`XSPE_MACHINE_MODES` in its `machine.cmake`; the
first is the default):

<!-- modes -->
| Machine | Modes |
|---|---|
| `ps1` | `hle` |
| `ps2` | `hle` |
| `ps3` | `hle` |
| `ps4` | `hle`, `lle` |
| `ps5` | `hle`, `lle` |
| `vita` | `hle`, `lle` |
| `nx` | `hle`, `mle`, `lle` |
| `n64` | `hle`, `lle` |
| `nds` | `hle` |
| `ctr` | `hle`, `lle` |
| `jvm` | `hle`, `lle` |

Only the Switch is split in three so far. The other machines' `hle` still
holds their system's services, which are `mle`'s by these definitions
(docs/design.md).

**The time** is the run's: `time paced` (the default) or `time deterministic`
(`--deterministic`). See "Time".

**The guest threads** are the run's too. A build with host threads
(`XSPE_THREADS_HOST=ON`: the PS3's and the Switch's default) says `guest
threads on host threads`: each guest thread runs on a host thread, in
parallel. With `--deterministic`, and in every build without host threads,
the line says `guest threads on the deterministic scheduler`: the guest
threads run in turn on one host thread, the same way every time. Save
states and the PS3's `--watch` need the deterministic scheduler, and are
refused on host threads.

## Options of every machine

The shared options (`*shared-options*` in `src/run/machine.lisp`). Each
machine's section below has the table of its own.

<!-- options: shared -->
| Option | Default | |
|---|---|---|
| `--headless` | off: a window when a display is there | render offscreen, no window |
| `--no-gpu` | off | no presenter at all: the machine's GPU still runs, nothing is drawn or shown |
| `--frames N` | 0: no limit | stop after N of the machine's frames (the PS3's flips, the others' vertical blanks) |
| `--insns N` | 0: no limit | stop after N guest instructions |
| `--dump-frames DIR` | none written | headless: write each frame shown as `DIR/frame-NNNNN.ppm`; refused with `--no-gpu` |
| `--deterministic` | off: time paced | time deterministic: the virtual clock alone, as fast as the host goes, the same run every time; the guest threads on the deterministic scheduler |
| `--log N` | 1 | 0 quiet, 1 boot and summary, more: the machine's (its section) |
| `--pad-script FILE` | the keyboard and the first gamepad | pad 0 from a script ("Scripted input") |
| `--control` | off | wait for commands on stdin between runs ("Scripted input") |
| `--control-log FILE` | no log | with `--control`: log the pad commands with their frames, a pad script; refused without `--control` |
| `--load-state FILE` | none | start from a save state ("Save states") |
| `--fs-root DIR` | `./kit-fs` | the root of the guest's file systems on the host |
| `--width N`, `--height N` | 0: the machine's size | the presenter's size |
| `--peek ADDR` | 0: none | at the end: 64 guest words from ADDR, for a disassembler |
| `--watchdog S` | 60 | after S seconds of running with no new frame, every guest thread's state, once; 0: never |
| `--shot` | off | headless: at the end, the shown frame to `kit-shot.ppm` in the working directory |
| `--help` | off | print the build's machine and mode, the options and the settings, and exit |

Examples:

```sh
# a game in a window (a gamepad or the keyboard is pad 0)
build/kit game.iso
# 300 frames offscreen, each written as a PPM
build/kit --headless --deterministic --frames 300 --dump-frames frames game.iso
# a test program, its TTY in a file
build/kit --no-gpu --deterministic --tty tty.log test.ppu.self
```

## What the command line refuses

Nothing wrong on the command line is taken silently. Each refusal is one
line, the only thing the binary writes, on stderr, and the exit status is 2.
The line names the value given, and for an option the binary does not have,
the one it is near:

```
$ build-ps1/kit --bioses scph1001.bin game.cue
kit: unknown option --bioses (did you mean --bios?); kit --help lists the options
$ build-ps1/kit --cpi 0 game.cue
kit: --cpi takes 1 to 64, and was given 0; kit --help lists the options
```

| Refused | The line |
|---|---|
| an option no declaration has | `unknown option --bioses (did you mean --bios?)` |
| a value that is not a number | `--frames needs a number, and was given 'abc'` |
| a value that is not there | `--frames needs a number, and the command line ends after it` |
| a number outside the option's values | `--cpi takes 1 to 64, and was given 0`; `--rdram takes 4 or 8, and was given 5` |
| a second `IMAGE` | `a second IMAGE, 'b.iso', after 'a.iso': one IMAGE is taken, and an option's value goes right after the option` |
| no `IMAGE` | `no IMAGE given (kit [options] IMAGE)` |
| an option that would do nothing | `--dump-frames (KIT_PRESENT_DUMP) writes the frames the presenter shows, and --no-gpu opens none: no frame would be written` |
| options a machine does not take together | the machine's own line (its section) |

A value is never clamped or replaced: an option's values are declared with
it (`:range`, `:one-of` in `define-options`), and the machines'
`machine-options-check` refuses the combinations that would leave an option
without effect. Tests: `run_options` (a test machine, every refusal) and
`kit_options` (the build's own binary).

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
after that: a number that grows during a run means the cache is too small).

The exit status is 0 for a limit or an exit, 1 when the image did not boot
(or a state did not load), 2 for a refused command line ("What the command
line refuses"), 3 for a fault or a deadlock, and 128 + the signal for
SIGTERM or SIGINT.

## Time

The machine keeps time on a virtual clock (`src/sys/ps3/lv2/thread.lisp`).
It advances one microsecond per 100 guest instructions run, and jumps to
the next deadline (a sleep, a timeout, a timer, the next vblank) when no
thread is ready. Vblanks (at the video mode's rate: 59.94 Hz, 50 Hz at
576), the audio periods and the system times the game reads are all on it.

A run's first line names which of the two it is, `time paced` or `time
deterministic`:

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
* **Deterministic** (`--deterministic`): the virtual clock alone, as fast
  as the host goes. The same image and options give the same instructions,
  flips and frames every time; the tests use it. The option also puts the
  guest threads on the deterministic scheduler ("Mode, time and guest
  threads"). On the PS3 the guest's date and the PPU's time base (`mftb`)
  are the host's on host threads, and a fixed date and the virtual clock's
  on the deterministic scheduler (`src/sys/ps3/main.lisp`).

## Settings: options and environment variables

Options that configure the platform rather than the machine are *settings*.
`define-options` hands them to the platform with `host-arg-setting`, and
the unix resolute keeps them as environment variables named
`<PREFIX>_<NAME>`. A setting that has an option can be set either way (the
option wins), and `--help` names its variable in `[ ]` at the end of the
option's line. The others have the variable alone; `--help` lists them
last. The Machine column says whose binary reads the setting.

<!-- settings -->
| Variable | Option | Machine | |
|---|---|---|---|
| `KIT_PRESENT_DUMP` | `--dump-frames` | every | the directory headless frames go to (default: none written) |
| `KIT_PAD_SCRIPT` | `--pad-script` | every | a pad script ("Scripted input"; default: none) |
| `KIT_CONTROL_LOG` | `--control-log` | every | a file the control mode's pad commands are logged to (default: none) |
| `KIT_LOAD_STATE` | `--load-state` | every | a save state to start from (default: none) |
| `KIT_FS_ROOT` | `--fs-root` | every | the guest file systems' root (default `./kit-fs`) |
| `KIT_VK_DEVICE` | | every | the Vulkan physical device by index (default: the build's `XSPE_VK_GPU` in a device build, else the first discrete GPU) |
| `KIT_VK_OFF` | | every | keys turned off as the driver table (`tools/ctil/resolute/vulkan/bans.h`) turns them off, a comma list: an extension (`VK_KHR_push_descriptor`, `VK_KHR_dynamic_rendering_local_read`, `VK_EXT_depth_clip_control`, ...) or a command (`vkCmdPushDescriptorSet`); the planner takes another plan (a test of it; default: none) |
| `KIT_VK_UPLOAD_CHUNK` | | every | the upload buffer in allocations of at most this many MB (a test of the split; default: the driver's maximum allocation) |
| `KIT_SHADE_DEBUG` | | every | a number the machine's presenter reads for a debug view of its shaders (default 0: none) |
| `KIT_AUDIO_OUT` | | every | write the audio as raw 48 kHz stereo s16le to this file instead of playing it (default: played) |
| `KIT_AUDIO` | | every | `none`: no audio (default: played through SDL) |
| `KIT_INPUT` | | every | `none`: no SDL input, pad 0 stays connected with nothing pressed (default: the keyboard and the first gamepad) |
| `KIT_RSX_DUMP` | `--dump-programs` | `ps3` | the directory RSX programs go to (default: none written) |
| `KIT_DISC_KEY` | `--dkey` | `ps3` | the disc key (hex, or a `.dkey` file; "Keys") |
| `KIT_KEYS_DIR` | `--keys` | `ps3` | where `<image name>.dkey` is looked for ("Keys") |
| `KIT_APP_HOME` | `--app-home` | `ps3` | `/app_home` (default `FS-ROOT/app_home`) |
| `KIT_TTY_OUT` | `--tty` | `ps3` | a file the TTY is appended to (default: stdout) |
| `KIT_BDVD` | | `ps3` | `/dev_bdvd` as a host directory, when booting an executable rather than an image |
| `KIT_RAP_DIR` | | `ps3` | where an NPDRM content's `<content id>.rap` is looked for (`src/sys/ps3/loader/README.md`) |
| `KIT_KLICENSEE` | | `ps3` | an NPDRM klicensee, 32 hex digits (`src/sys/ps3/loader/README.md`) |
| `KIT_PS1_GPU_RECORD` | | `ps1` | a file every GPU port word is written to, as a Lisp form `(w PORT WORD)`, for a replay |
| `KIT_N64_RDP_RECORD` | | `n64` | a file the RDP's lists are written to as Lisp forms, for a replay (`src/isa/voodoo/README.md`) |
| `KIT_N64_RDP_FRAMES` | | `n64` | with `KIT_N64_RDP_RECORD`: the frames recorded, `A-B` (default `0-0`) |

A setting is declared where its option would be: `(:setting "--option"
"NAME" ...)`, or `(:env "NAME" ...)` for one with no option, in
`src/run/machine.lisp` or the machine's `main.lisp`. One the resolutes read
(`CTIL_ENV("NAME")`) and no declaration names fails the test `docs_check`.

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
(`src/run/machine.lisp`). The shared part: the command line's shared
options ("Options of every machine") and its refusals, the run's first
line, the run loop and its pacing, pad scripts, the control mode (every
command, `save`/`load` included), save states, the presenter (opened at the
machine's default size), the exit status.
A machine's `main.lisp` declares only its own options and settings
(`define-machine-options`), its state (`define-state`) and the hooks
the run calls (`machine-options-check`, `machine-boot`, `machine-run`,
`machine-frames`, `machine-clock`, `machine-insns`, `machine-status`,
`machine-trace`, `machine-loaded`, `machine-summary`, `machine-peek`,
`machine-size`, `machine-open`, `machine-deterministic-p`), then
`(define-machine-entry)`. Pads and the audio sink
are the platform's host interfaces, declared once (`src/lib/hosts.lisp`).
Frames are the machine's: flips (PS3), vblanks (PS1, PS2). The exit
status: 0 at a limit or the program's end, 1 when the image did not boot
(or a state did not load), 2 for a refused command line, 3 for a fault.

Save states work for the three machines: the PS1's state is its
packages' globals (`sys.ps1`, `sys.ps1.bios`: the CPU, the devices, the
GPU with VRAM) with guest memory (RAM); the PS2's `sys.ps2`'s.

## The PS3

The default build (`-DXSPE_MACHINE=ps3`, src/sys/ps3): the PPU and the SPUs
recompiled, LV2 and the firmware's libraries as HLE, the RSX through
Vulkan. `IMAGE` is a disc image (`.iso`; `PS3_GAME/USRDIR/EBOOT.BIN` is
booted), a SELF, or a plain PPU ELF. Most of this document's sections
("Keys", "Window, pad and audio", "Save states", "Dumps for debugging")
describe this machine. Its own options:

<!-- options: ps3 -->
| Option | Default | |
|---|---|---|
| `--dump-programs DIR` | none written | write each RSX vertex/fragment program a draw uses, once ("Dumps for debugging") |
| `--interp` | off: the PPU and the SPUs recompiled | interpret every instruction (no recompiler) |
| `--spu-interp` | off: both recompiled | interpret the SPUs' instructions, the PPU's recompiled |
| `--spu-lockstep` | off | check every recompiled SPU block against the interpreter, every slot of its state; refused with `--interp` or `--spu-interp` (they leave no recompiled block), and in a build with host threads |
| `--quantum N` | 10000 | instructions a thread runs before the next one gets the PPU, 1 or more |
| `--dkey KEY` | looked for ("Keys") | the disc key of an encrypted image: 32 hex digits, or a `.dkey` file |
| `--keys DIR` | `keys/` beside the image | where `<image name>.dkey` is looked for |
| `--app-home DIR` | `FS-ROOT/app_home` | the guest's `/app_home` |
| `--tty FILE` | stdout | append the guest's TTY to FILE |
| `--profile` | off | at the end: HLE function and syscall call counts, and where threads spend their slices |
| `--flip-log` | off | a line per flip: `flip N wall_us W virtual_us V draws D clears C transfers T blits B ppu_us P spu_us S plat_us R`, the host's and the virtual microseconds, the RSX's counts since the previous flip, and the host's microseconds since then in PPU slices, SPU runs and the platform's turns (the RSX and the presenter) |
| `--watch ADDR[,LEN]` | none | log each write to LEN bytes (4 by default, 1 to 64) from ADDR: the bytes, the writer (a PPU thread, an SPU, the platform), the pc of its instruction or call, before and after; the PPU runs interpreted (recompiled blocks store straight to memory); needs the deterministic scheduler, so it is refused without `--deterministic` in a build with host threads |

`--log N`: 0 quiet, 1 boot and summary, 2 every import too, 3 thread
events. Its settings with no option are `KIT_BDVD`, `KIT_RAP_DIR` and
`KIT_KLICENSEE` ("Settings").

## The PS2

A build with `-DXSPE_MACHINE=ps2` makes the PS2's binary
(src/sys/ps2/README.md); it interprets the EE (no recompiler for MIPS
yet). Its command line follows the PS3's:

```
kit [options] IMAGE
```

`IMAGE` is a disc image (a DVD's `.iso` of 2048-byte sectors, or a CD's
`.bin` of 2352-byte sectors: give the `.bin`, not the `.cue`) whose
SYSTEM.CNF's BOOT2 is booted, a PS2 ELF executable, or an IRX the IOP runs
alone (as ps2link's `execiop`).

The shared options mean what they do for every machine ("Options of every
machine"): the GS draws in software with or without a presenter, frames are
vertical blanks (59.94 a virtual second), `--dump-frames` writes each new
picture (a vertical blank whose picture could have changed), and `--peek`
reads EE memory. `--log N`: 0 quiet, 1 boot, modules, binds and the
summary, 2 every syscall and RPC call. Its own options:

<!-- options: ps2 -->
| Option | Default | |
|---|---|---|
| `--frame-hashes` | off | say each new picture's size and 64-bit hash (what the game run `gamerun_ps2_disc` checks) |
| `--interp` | off | interpret every instruction; the EE has no recompiler yet, so a run is the same with and without it |
| `--cards` | off: no cards | memory cards in both slots: `FS-ROOT/ps2/mcard0.bin` and `mcard1.bin` |

```sh
cmake -S . -B build-ps2 -G Ninja -DXSPE_MACHINE=ps2 && ninja -C build-ps2 kit
build-ps2/kit --headless --deterministic --frames 1800 --dump-frames /tmp/frames "Vib-Ripple (Japan).bin"
```

The summary: instructions, vertical blanks, pictures, threads, syscalls;
the GS's primitives, pixels and transfers, DMA quadwords, VU programs;
syscalls without a body (*todo*) or unknown, RPC calls and those to
servers without HLE; virtual and real time. Exit status 0 at a limit or
the program's exit, 1 when the image did not boot, 2 for a refused command
line, 3 for an exception or a deadlock.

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
disc boots through SYSTEM.CNF's BOOT. The shared options mean what they do
for every machine ("Options of every machine"); frames are vblanks (50 a
second in PAL, 60 in NTSC), and the presenter's default size is 640 x 480:
the display area is scaled to it, so with its own size (`--width 320
--height 240`, say) the PPMs of `--dump-frames` are its exact pixels.
`--log N`: 0 quiet, 1 boot and summary, 2 unknown BIOS calls, 3 the
CD-ROM's commands and BIOS calls, 4 every I/O port access, 5 every GP0
command. Its own options:

<!-- options: ps1 -->
| Option | Default | |
|---|---|---|
| `--exe` | off | IMAGE is a PS-X EXE, side-loaded with the HLE BIOS; refused with `--bios` |
| `--bios FILE` | the HLE BIOS | a BIOS image (512 KiB) in the ROM, which boots the disc itself |
| `--cards` | off: no cards | memory cards in both slots: `FS-ROOT/ps1/card1.mcd` and `card2.mcd`, made blank when absent |
| `--frame-hash N` | 0: never | print `frame F hash H size WxH draws D` every N frames: an FNV-1a hash of the displayed picture's RGB (what the tests compare; needs no GPU) |
| `--present-every N` | 1 | show one frame in N (headless: write one PPM in N), 1 or more |
| `--show-vram` | off | show all of VRAM (1024 x 512) instead of the display area |
| `--raster N` | 0 | 1: the GPU's primitives also drawn on Vulkan, exactly (src/present/raster.lisp), and VRAM shown from there; the machine's VRAM stays the reference's; 0 or 1, and 1 is refused with `--no-gpu` |
| `--raster-check N` | 0: never | every N frames shown, the Vulkan VRAM read back and compared with the reference's (`raster check frame F: VRAM equal`); refused without `--raster 1` |
| `--cpi N` | 2 | the CPU cycles an instruction counts, 1 to 64 |

Its setting with no option is `KIT_PS1_GPU_RECORD` ("Settings").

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
the image did not boot, 2 for a refused command line.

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
shared options mean what they do for every machine ("Options of every
machine"); frames are vertical blanks (60 a second in NTSC, 50 in PAL).
The N64's own:

<!-- options: n64 -->
| Option | Default | |
|---|---|---|
| `--frame-hash N` | 0: never | print `frame F hash H size WxH` every N frames: an FNV-1a hash of the VI's picture (needs no GPU) |
| `--present-every N` | 1 | show one frame in N (headless: write one PPM in N), 1 or more |
| `--cpi N` | 1 | the PClocks (93.75 MHz) an instruction takes, 1 to 64 |
| `--rdram MIB` | 8 | RDRAM's size: 8 (with the Expansion Pak) or 4 |
| `--cic N` | from the IPL3 | the CIC: 1 6101, 2 6102, 3 6103, 4 6105, 5 6106, 6 7102, 7 8303 |
| `--tv N` | from the country | the TV standard: 1 PAL, 2 NTSC, 3 MPAL |
| `--saves` | off: kept in memory for the run | the cartridge's save and the Controller Paks in files: `FS-ROOT/n64/<CRC1>.sra` (SRAM or FlashRAM), `.eep`, `.mpk` |
| `--no-audio` | off: the AI's samples played | no audio out |
| `--vi-shot` | off | at the end, the VI's picture to `FS-ROOT/n64/vi-shot.ppm` (needs no presenter) |
| `--trace N` | 0: none | print the CPU's next N instructions (count, pc, word, Status, Cause, BadVAddr, ra) |
| `--trace-at N` | 0: the first | start `--trace` at the Nth instruction |
| `--pif FILE` | the HLE boot | only in an `lle` build: a PIF ROM image (1984 bytes), run from the reset vector |
| `--rdp-software` | off: through the Voodoo2 | only in a build with the Voodoo2 pair: the RDP draws with its own rasteriser |

Its settings with no option are `KIT_N64_RDP_RECORD` and
`KIT_N64_RDP_FRAMES` ("Settings").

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

The exit status is 0 for a limit, 1 when the image did not boot, 2 for a
refused command line.

Its tests (in an n64 build): `n64_dev` (in an lle build `n64_dev_lle`,
the hardware on hand-made cases), `n64_low` and `lower_n64_low` (a boot,
DMA, frames and their hashes, evaluated and lowered to C), and with a ROM
image (`XSPE_TEST_N64_ROM`) the game run `gamerun_n64_rom` (60 frames)
(tests/sys/n64/tests.cmake).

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
do for every machine ("Options of every machine"); frames are vblanks (60 a
virtual second). `--log N`: 1 the loader's summary, module starts, threads,
unknown imports at their first call; 2 every import's binding, the files
opened, memory blocks, the threads and HLE call counts at the end; 3 every
HLE call and every unknown call. Its own options:

<!-- options: vita -->
| Option | Default | |
|---|---|---|
| `--update DIR` | `patch/<title ID>` beside the game, when there | the game's update folder |
| `--frame-hashes` | off | say each shown frame's 64-bit hash (headless: its pixels read back), what test vita_gxm checks |
| `--state-hash` | off | at the end: a hash of the CPU's registers and of guest memory |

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
did not load, 2 for a refused command line, 3 for a CPU exception (an instruction the
interpreter lacks: src/isa/a32 has no VFP, NEON, exclusives or CP15 yet) or
a deadlock.

Its tests (in a vita build): `vita_load` (fixtures from our own assembly),
tests/sys/vita/tests.cmake; its game runs (docs/tests.md, "Game runs"):
`gamerun_vita_game` and `gamerun_vita_game_gxm`, registered when
`XSPE_TEST_VITA_GAME` is given.

## The Switch

A build with `-DXSPE_MACHINE=nx` makes the Nintendo Switch's binary
(src/sys/nx/README.md), in one of three modes ("Mode, time and guest
threads"). In `hle` and `mle`, `IMAGE` is a Switch program: an NRO, or an
ExeFS folder (`main.npdm`, `main`, `subsdk*`). Those builds declare no
option of their own. In `lle`, `IMAGE` is a payload for the BPMP, as RCM
loads one (Hekate's, say), and the binary takes two options:

<!-- options: nx -->
| Option | Default | |
|---|---|---|
| `--sd FILE` | no card | only in an `lle` build: the SD card's backing image, raw or Android sparse (`img2simg`), in SDMMC1's slot; what the guest writes lasts for the run |
| `--keys FILE` | none | only in an `lle` build: a keys file (`name = hex`); with `tsec_key` and `tsec_root_key_0N` the TSEC answers its keygen firmware as HLE |

"A synthetic emuMMC" makes the card image an `lle` run boots from.

## The DS

A build with `-DXSPE_MACHINE=nds` makes the Nintendo DS's binary
(src/sys/nds/README.md): the ARM9 interpreted, the ARM7's side answered by
an HLE. `IMAGE` is a DS card image (`.nds`). Its own options:

<!-- options: nds -->
| Option | Default | |
|---|---|---|
| `--bios7 FILE` | none | the DS's ARM7 BIOS (16 KiB): it decrypts a card image's encrypted secure area |
| `--watch ADDR` | 0: none | say each write of the ARM9 to the word at ADDR: its width, value, frame and pc |
| `--saves` | off: kept in memory for the run | the card's save memory in a file: `FS-ROOT/nds/<game code>.sav` |
| `--frame-hashes` | off | say each frame's hash (its pixels, both screens) |
| `--state-hash` | off | at the end: a hash of the ARM9's registers and of main memory |

## The 3DS

A build with `-DXSPE_MACHINE=ctr` makes the Nintendo 3DS's binary
(src/sys/ctr/README.md): the ARM11 with Horizon's kernel and its services
as HLE. `IMAGE` is a 3DS application that is not encrypted: `.cia`,
`.3ds`/`.cci`, `.cxi` or `.3dsx`. Its own option:

<!-- options: ctr -->
| Option | Default | |
|---|---|---|
| `--state-hash` | off | at the end: a hash of the CPU's registers and of the code and heap |

## The PS4 and the PS5

Builds with `-DXSPE_MACHINE=ps4` and `-DXSPE_MACHINE=ps5`
(src/sys/ps4/README.md, src/sys/ps5/README.md, src/sys/orbis/README.md)
take the shared options alone. `IMAGE` is a game's directory (`eboot.bin`,
`sce_module/`) or its executable.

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

## Keeping this document current

`tools/ci/check-docs.py` (test `docs_check`) holds this document to the
checkout, and a change that adds an option without its row here fails it:

* each option a `define-machine-options` declares has a row in the table
  under its marker (`<!-- options: shared -->`, `<!-- options: ps3 -->`,
  ...), with a default, and each row is of a declared option;
* each setting the resolutes read (`CTIL_ENV("NAME")`) is declared, so that
  `--help` lists it, and has its row under `<!-- settings -->`;
* the modes under `<!-- modes -->` are each machine's `XSPE_MACHINE_MODES`;
* the words of a run's first line are the ones this document uses;
* an option named in this document, in README.md, in docs/tests.md or in a
  machine's README is one a machine declares;
* links resolve, and a long document of docs/ has its `## Index`
  (`tools/ci/check-docs.py --index` writes it).

The test `kit_help_docs` runs the build's own binary: each option and
setting its `--help` lists has its row here.
