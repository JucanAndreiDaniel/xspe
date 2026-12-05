<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/nx: the Nintendo Switch

`XSPE_MACHINE=nx`. Packages `SYS.NX` (the machine) and `SYS.NX.MAIN` (the
binary's entry), on Horizon's shared area (`SYS.HORIZON`,
src/sys/horizon/README.md), which the build loads first
(`XSPE_MACHINE_BASE`).

Guests: `a64` (the CPU, src/isa/a64, interpreted: `XSPE_MACHINE_INTERP`),
`sm53` (the GPU's shaders, src/isa/sm53) and `maxwell` (the GPU's channels:
GPFIFO entries, pushbuffers, its address space; src/isa/maxwell).

The modes (`XSPE_MODE`, docs/design.md "HLE, MLE and LLE"):

| Mode | What runs | Areas |
|---|---|---|
| `lle` | the console's own software on the modelled T210: Hekate, Atmosphère's fusee, then (with the CCPLEX) Exosphère, Horizon's kernel and its system modules | the `devices` and `boot-direct` switches: src/dev, sys/nx/soc, sys/nx/bpmp |
| `mle` | a program (a game or homebrew) on Horizon's kernel and SwIPC services as xspe answers them, as a traditional emulator | the `services` switch: src/sys/horizon/kernel (IPC, the services, the file system inside it) |
| `hle` (the default) | as mle, with hooks of the game's SDK functions (none yet), commercial games only | the `services` and `hle` switches |

In mle and hle the binary takes an NRO or an ExeFS folder, loads and
relocates it in the wide space; the step that boots the kernel resets the
kernel, IPC and the services, launches the file system (the temporary
storage emptied, the RomFS of the game folder, the parent of the ExeFS
folder) and runs the main thread on the kernel. With `-DXSPE_SERVICES=OFF`
(no kernel, no hardware) the main thread runs in the A64 interpreter until
its first SVC, where it stops. A build with the kernel refuses to load a
save state: the state does not hold the kernel's yet.

## The lle mode: the T210 and the board

`-DXSPE_MODE=lle` (the `devices` and `boot-direct` switches): no Horizon
program, but the hardware a payload such as Hekate's drives, with no boot
ROM run (the T210's boot ROM is not described: the payload starts as its
RCM leaves one). `SYS.NX.SOC` (soc/soc.lisp) is the T210 as a bus: IRAM and DRAM
in the wide space at their physical addresses, the devices of src/dev in
their windows (Tegra's blocks, src/dev/tegra: I2C1-6, GPIO, MC and EMC,
SDMMC1-4, DC, DSI, SE, TSEC; TMR, the RTC, CAR, APB_MISC, PMC, PINMUX and
FUSE as baseline devices with what their drivers wait for), and the board
around them (the SD card in SDMMC1 with its detect pin PZ1, the charger,
fuel gauge and temperature sensor on I2C1, the PMIC, its RTC and the CPU
and GPU regulators on I2C5). The binary takes a payload and `--sd FILE`
(the card's backing image: a raw disk image or an Android sparse image,
`img2simg`, so a large card needs no large file): soc/boot.lisp places the payload in IRAM at
4001_0000h, as RCM does, with the SoC at reset.

The BPMP (sys/nx/bpmp) runs the payload: an ARM7TDMI (src/isa/a32, the
model arm7tdmi, with the a32-bus switch) whose every access goes through the
soc's bus, the machine's time following its instructions; a frame of the
run is the display's, and the DC's window A goes to the presenter. A device
page with no block described holds what is written to it, named once with
`--log 1`. Hekate 6.5.5's payload brings up the clocks, DRAM's controllers,
the PMIC over I2C, the display (DSI, the panel's id, the DC) and the SD card
(SDMMC1, FAT32 through its MBR), and shows its console; with an SD card
without its `bootloader` folder it says the LP0 and Minerva libraries are
missing; with Hekate's release on the card it trains DRAM (Minerva), shows
its splash, writes its blocks (the overlay) and goes on into DRAM, where it
polls the UART (7000_6000h, not described). The picture turns as the
console's panel is mounted (720 x 1280 on its side): 1280 x 720. A jump
from code to the low page and a stack fallen below IRAM are said once,
with the registers.

Atmosphère 1.12.2's fusee, from Hekate (`hekate_ipl.ini`: `autoboot=1`,
`bootwait=0`, an entry with `payload=bootloader/payloads/fusee.bin`) or
run directly, with the release on the card and `--keys`: it brings up
the PMIC, DRAM (its memory training), the display (its framebuffer at
C040_0000h), mounts the card, reads `atmosphere/package3`, runs the
TSEC's keygen (the HLE answer above) and derives its keys, its master
key test vector passing. Without an emuMMC it stops at the eMMC (SDMMC4
has no card), its fatal screen saying so. With the synthetic emuMMC of
tools/emummc on the card (docs/run.md, "A synthetic emuMMC": made from a
firmware's NCAs, 23.0.0's tried) it reads emummc.ini, package1 from
BOOT0 (the firmware's version), the BootConfig and package2 from
BCPKG2-1, decrypts package2, loads Stratosphère and configures Exosphère,
its splash on the screen; it powers the CCPLEX on (the PMC's partitions,
the flow controller's RAM repair), sets the reset vector and takes core 0
out of reset at Exosphère's start, 4003_0000h (said with --log 1); then
it waits for the secure monitor, which runs on core 0: the CCPLEX's
blocks are on the bus (the GIC-400, src/dev/gic; the flow controller, SB,
SysCtr0), its Cortex-A57s are not run yet (src/isa/a64 runs EL0 only). The fuses read as
an Icosa in production (RESERVED_ODM4 204h).

    build-nxlle/kit --headless --shot --deterministic --frames 600 hekate.bin --sd ams.img --keys prod.keys
    build-nxlle/tools/emummc/emummc --fw FIRMWARE --keys prod.keys --sd ams.img -o sd.simg
    build-nxlle/kit --headless --shot --deterministic --frames 1500 hekate.bin --sd sd.simg --keys prod.keys

    build-nxlle/kit --headless --shot --deterministic --frames 180 hekate.bin --sd sd.img

The TSEC's Falcon is not described (its ISA, and the
signed firmware it runs): STARTCPU halts it at once. **Open issue: the
TSEC as HLE.** For now, with `--keys FILE` (a keys file, `name = hex`, as
Lockpick_RCM writes one; it stays outside the tree) holding `tsec_key`
and a `tsec_root_key_0N`, STARTCPU is answered as a keygen firmware
succeeds: MAILBOX1 B0B0B0B0h, the Falcon halted, and the SE's key slots
12 and 13 holding the two keys ([AMS]). The firmware is not run or
checked. Whether the TSEC stays HLE, or its Falcon is described and its
firmware run, is not decided. The SE does AES (ECB,
CBC, OFB, CTR, key slots), SHA-256 and a random source of its own; RSA, the
SRK and the context save are refused. SD writes go to an overlay in the
wide space (sparse: memory only for the blocks written), for the run:
the backing image is never written. The devices are tested without a CPU
(tests/dev/tegra), driven as Hekate's drivers drive them.

## Plan

The port of ScarletNX's HLE (its kernel and SwIPC services are mle's here;
its nn hooks hle's), in the order of the port plan: the kernel
(threads on the thread machinery and their sync are in
src/sys/horizon/kernel, which the binary runs; handles of other
objects, memory SVCs, TLS) on the
SVC table that the build generates from ScarletNX's `hos.svc`; IPC and the
first services (src/sys/horizon/ipc: HIPC, CMIF, domains; src/sys/horizon/service: sm, set and
fsp-srv, run by the binary); the file system; hid, time, am, acc; the nn hooks; nvdrv
and GPFIFO; the Maxwell ISA; SM53 to SPIR-V; vi, present and NVN.

## The command line

`kit [options] IMAGE`. The options and settings of every machine, what the
command line refuses and what a run says first are in
[docs/run.md](../../../docs/run.md#options-of-every-machine). This page has
the machine's own.

<!-- modes -->
Modes: `hle`, `mle`, `lle` (the first is the default; `-DXSPE_MODE`).

In `hle` and `mle` a build declares no option of its own; the two below are an `lle` build's.

<!-- options -->
| Option | Default | |
|---|---|---|
| `--sd FILE` | no card | only in an `lle` build: the SD card's backing image, raw or Android sparse (`img2simg`), in SDMMC1's slot; what the guest writes lasts for the run |
| `--keys FILE` | none | only in an `lle` build: a keys file (`name = hex`); with `tsec_key` and `tsec_root_key_0N` the TSEC answers its keygen firmware as HLE |
