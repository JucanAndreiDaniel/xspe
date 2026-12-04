# References

xspe cites its sources. **Rule:** every fact, algorithm or table taken
from somewhere else is cited here, and the code or document that uses it
points at the entry by its key, e.g. `[BURS88]`. That includes
specifications, papers, other projects read as a facts reference, and
measurements. A cited version must be exact: an edition, an order number, a
tag or a commit. Something known only from memory, with no source yet, is
marked *(unverified)* where it is used, and is not listed here until a source
is found. Generated files name their input and its version or hash in their
header, as well as being listed here.

Keys are stable: never renumber or reuse one. Add new entries in the section
they belong to.

## Specifications and manuals

### Guest: PowerPC and Cell

- **[PPCISA]** IBM. *PowerPC Architecture Book, Version 2.02*, Books I–III
  (User Instruction Set, Virtual Environment, Operating Environment), January
  28, 2005. The PPU's instruction semantics (src/isa/ppc). Book I
  (`PPC_Vers202_Book1_public.pdf`, PDF SHA-256
  `d7802da975d0787feb5fecebec8116cf0b9413716c838037d8397cb623055246`, as
  mirrored at https://kib.kiev.ua/x86docs/POWER/ISA/) chapter 4 is the FPU
  of src/isa/ppc/fpu.lisp and ldst.lisp (sections and pages cited there):
  the FPSCR (4.2.2), single precision (4.3.5.1), rounding (4.3.6), the
  exceptions (4.4), the instructions (4.6), the estimates and fsel (5.2.1.1,
  5.2.2), the conversion models (appendix A).
- **[AVPEM]** Freescale Semiconductor. *AltiVec Technology Programming
  Environments Manual* (ALTIVECPEM), Rev. 3, 04/2006 (`ALTIVECPEM.pdf` from
  https://www.nxp.com/docs/en/reference-manual/ALTIVECPEM.pdf, PDF SHA-256
  `c16686d07e509cf059d9d11d7c3c807dea259497fc74d8fced41846f865406cd`). The
  VMX instructions (src/isa/ppc/vmx.lisp); its floating point (3.2: NJ,
  NaNs, the exceptions' results) and each float instruction's page.
- **[CBEPH]** IBM, Sony, Toshiba. *Cell Broadband Engine Programming Handbook*.
  The PPU's Cell-specific behaviour (src/isa/ppc/model/cell.lisp), the SPU
  channels and MFC (src/isa/spu). *Version not pinned.*
- **[SPUISA]** IBM, Sony, Toshiba. *Synergistic Processor Unit Instruction Set
  Architecture*, Version 1.2, January 27, 2007 (`SPU_ISA_v12.pdf`, PDF
  SHA-256 `36b38bc02b0317c1bb1c8500999138cb1ebba2248e4b38a96bca33d896e8e395`,
  as mirrored at http://www.ece.stonybrook.edu/~midor/ESE545/). The SPU's
  instructions (src/isa/spu); section 9 (p. 195-201: the extended-range
  single precision, double precision, the FPSCR) is src/isa/spu/float.lisp.
- **[PPC64ELF]** *64-bit PowerPC ELF Application Binary Interface Supplement*,
  version 1.9. 2004. Function descriptors (OPDs), the TOC, calling convention
  (src/sys/ps3/lv2/abi.lisp).

### Host: x86-64, SPIR-V, Vulkan

- **[SDM]** Intel Corporation. *Intel 64 and IA-32 Architectures Software
  Developer's Manual, Volume 2: Instruction Set Reference*, order number
  325383-093US. PDF SHA-256
  `d137a7887787bbb06c1a8b8bafd51958d8d2e16b4dff987a03226c845cca1516`. Every
  x86-64 form in src/isa/x86/gen (tools/sdmgen; cpmfile `intel-sdm-vol2`).
- **[SPIRV]** The Khronos Group. *SPIR-V* machine-readable grammars, from
  KhronosGroup/SPIRV-Headers commit `496543121ce6419f23d6fa5d7194ba66c36212d2`
  (core grammar, and `extinst.glsl.std.450.grammar.json` version 100
  revision 2). src/isa/spirv/gen (tools/spvgen; cpmfile `spirv-headers`).
- **[VKXML]** The Khronos Group. Vulkan API registry `registry/vk.xml`, from
  KhronosGroup/Vulkan-Headers tag `v1.4.367`. src/isa/vk/gen (tools/vkgen;
  cpmfile `vulkan-headers`).
- **[VKPROF]** The Khronos Group / LunarG. *Vulkan-Profiles*, profile
  `profiles/LunarG/VP_LUNARG_minimum_requirements.json`, tag
  `vulkan-sdk-1.4.363.0`. The spec's required limits and features in
  src/isa/vk/gen/limits.lisp (tools/vkgen/limits.cmake; cpmfile
  `vulkan-profiles`).
- **[GLSL450]** The Khronos Group. *GLSL.std.450*, the extended instruction
  set specification, version 1.00, revision 2 (its grammar is [SPIRV]'s
  `extinst.glsl.std.450.grammar.json`). The semantics of the GLSL.std.450
  instructions in src/isa/spirv/ext450.lisp, the packing functions of
  src/core/shade.lisp (packUnorm4x8 and friends).
- **[VKSPEC]** The Khronos Group. *Vulkan 1.4 specification*, Vulkan-Docs tag
  `v1.4.367` (the release of [VKXML]): "Precision and Operation of SPIR-V
  Instructions" (operation precisions in src/isa/spirv/flt.lisp, ext450.lisp)
  and the shader interface rules (src/isa/spirv/shade.lisp).
- **[FLOATCTL]** The Khronos Group. *SPV_KHR_float_controls*, SPIR-V
  extension, revision 4 (the revision the GT 1030's driver reports, [GT1030]).
  The SignedZeroInfNanPreserve execution mode translated RSX programs declare.
- **[SRGB]** IEC 61966-2-1:1999, *Multimedia systems and equipment – Colour
  measurement and management – Default RGB colour space – sRGB*. The sRGB
  transfer functions of src/core/shade.lisp and the PKG/UPG and texture sRGB
  conversions in src/isel/rsxspvt.lisp.
- **[IEEE754]** IEEE. *IEEE Standard for Floating-Point Arithmetic*, IEEE Std
  754-2019. doi:10.1109/IEEESTD.2019.8766229. The IEEE primitives every float
  semantics is written with (src/core/float.lisp, docs/float.md): the
  operations (5.3-5.7), rounding (4.3), NaNs (6.2), exceptions and tininess
  (7), minimum/maximum (9.6).
- **[BoldoMuller11]** S. Boldo, J.-M. Muller. *Exact and Approximated Error
  of the FMA*, IEEE Transactions on Computers 60(2), 2011, 157-164.
  doi:10.1109/TC.2010.139. ErrFma (Algorithm 4) and its Theorem 2: the exact
  error of a fused multiply-add under bounds on the exponents, which the
  directed-rounding lowering of `ffma` checks (docs/float.md, ctilrt.h).
- **[IEEE754R08]** IEEE. *IEEE Standard for Floating-Point Arithmetic*, IEEE
  Std 754-2008. doi:10.1109/IEEESTD.2008.4610935. minNum and maxNum (5.3.1),
  the primitives `fminnum`/`fmaxnum` (src/core/float.lisp).

### GPU: AMD GCN (src/isa/gcn)

- **[AMDCI]** Advanced Micro Devices. *AMD Sea Islands Series Instruction
  Set Architecture*, Reference Guide, Revision 1.3, December 2013 (AMD
  document 70653), https://docs.amd.com/api/khub/documents/YO8RUh~LIQ5Cx3M_Kq9qkg/content,
  PDF SHA-512 `25901878594d84854d9456393410b81360771beb221b5b95b4373f940968bbc09e9374ca9edc5df17c4c1d8cd870efc7f1d247241ed4bf99435454c9eb128955`
  (pinned in cpmfile.json). Chapter 13, "Microcode Formats": the formats
  and opcodes of src/isa/gcn/gen (tools/gcngen), errata G-1 to G-6 in
  src/isa/gcn/README.md.
- **[X8664ABI]** *System V Application Binary Interface, AMD64 Architecture
  Processor Supplement* (the psABI): argument registers (3.2.3), the
  relocation types src/sys/orbis/link.lisp applies. *Version not pinned.*
- **[DREPPER-TLS]** U. Drepper. *ELF Handling For Thread-Local Storage*,
  version 0.20, 2013: TLS variant II (src/sys/orbis/cpu.lisp).
- **[LSB-EH]** The Linux Foundation. *Linux Standard Base Core
  Specification 3.0*, 10.6 "Exception Frames" (`.eh_frame_hdr`: version,
  `eh_frame_ptr_enc`, the encoded `eh_frame_ptr`; the DWARF pointer
  encodings, 10.5.1): the unwind information libkernel reports
  (src/sys/orbis/hle/posix.lisp). *Version as named.*

### RISC-V (src/isa/rv64, the skeleton of docs/isa.md)

- **[RVUNPRIV]** RISC-V International. *The RISC-V Instruction Set Manual,
  Volume I: Unprivileged Architecture*, version 20240411
  (`unpriv-isa-asciidoc.pdf` of riscv/riscv-isa-manual release `20240411`,
  PDF SHA-256
  `82f88088f1a159062f0dee6b8fc1f43afb9c889d6eea69083c21f1e79f55d83d`),
  CC-BY-4.0. Chapters 1.4-1.5 (byte order), 2 (RV32I) and 4 (RV64I): the
  semantics in src/isa/rv64/rv64i.lisp and state.lisp, quoted there.
- **[RVOPC]** riscv/riscv-opcodes, https://github.com/riscv/riscv-opcodes,
  commit `0d854ad60bdd23ddbd13986563005a7187313e78`, BSD-3-Clause:
  `arg_lut.csv` and `extensions/{rv_i,rv64_i,rv_m,rv64_m,rv_a,rv64_a,rv_f,
  rv64_f,rv_d,rv64_d,rv_zicsr,rv_zifencei}`. Every encoding in
  src/isa/rv64/gen/opcodes.lisp (tools/rvgen; cpmfile `riscv-opcodes`).

### MIPS (src/isa/mips: the PS1's R3000A, the PS2's R5900)

- **[BINUTILS]** GNU binutils 2.44, `opcodes/mips-opc.c` (the MIPS opcode
  table of the GNU assembler and disassembler), GPL-3.0-or-later;
  `binutils-2.44.tar.xz` from https://ftp.gnu.org/gnu/binutils/, SHA-512 in
  cpmfile.json (`binutils`). Every encoding in src/isa/mips/gen/opcodes.lisp
  (tools/mipsgen), with each instruction's membership of MIPS I, MIPS III
  and the R5900 (`INSN_5900`).
- **[MIPSIV]** C. Price. *MIPS IV Instruction Set*, revision 3.2, MIPS
  Technologies, September 1995. The instruction descriptions (operation
  pseudo-code) of MIPS I-IV for 32- and 64-bit processors: the semantics in
  src/isa/mips/mips1.lisp, quoted there; the delay slots and the 32-bit
  results sign-extended in 64-bit registers (state.lisp).
- **[R3000]** Integrated Device Technology. *IDT R30xx Family Software
  Reference Manual*, revision 1.0, 1994. The R3000A's load delay slot and
  coprocessor 0 (src/isa/mips/model/r3000a.lisp, exec.lisp).
- **[PSXSPX]** M. Korth (nocash) and contributors. *Nocash PSX
  Specifications* (psx-spx), the community-maintained edition,
  https://github.com/psx-spx/psx-spx.github.io, commit
  `6d7d1bc106a7e0b616b0330fe58401ab1ba57f0f` (2026-10-08), chapters
  "CPU Specifications" (`docs/cpuspecifications.md`) and "Geometry
  Transformation Engine (GTE)" (`docs/geometrytransformationenginegte.md`).
  The PS1's R3000A as measured on the hardware: values MIPS leaves
  undefined (division by zero, bltzal/bgezal linking), the load delay and
  lwl/lwr's merge with a load in flight (src/isa/mips/mips1.lisp,
  exec.lisp); coprocessor 0, the exception entry, the interrupt quirk of
  GTE commands (cop0r3k.lisp); the GTE's registers, every command's
  formulas, its saturation, FLAG and the UNR division table (gte.lisp);
  the PS-X EXE header (tests/isa/mips/psexe.c). The PS1 machine
  (src/sys/ps1, src/isa/psxgpu) relies on the chapters "Memory Map",
  "I/O Map", "Interrupts", "DMA Channels", "Timers", "Graphics Processing
  Unit (GPU)" (commands, rendering attributes, masking, wrapping, GPUSTAT,
  GP1, timings, dithering), "Sound Processing Unit (SPU)" (ADPCM, pitch,
  the Gaussian table, envelopes, voice flags, noise, transfers, IRQ),
  "CDROM Drive" (ports, commands, responses, delays, stat, GetID, sector
  delivery) and "CDROM Format", "Serial Interfaces (SIO)", "Controllers and
  Memory Cards" (the pad's sequence), "Kernel (BIOS)" (the function tables,
  memory map, events, threads, exceptions), "CDROM File Formats" (SYSTEM.CNF,
  PS-X EXE), each cited where used (`docs/<chapter>.md` of the same commit).
- **[EECORE]** Sony Computer Entertainment Inc. *EE Core Instruction Set
  Manual* (PlayStation 2 developer documentation). The R5900's own
  instructions (MULT with rd, MADD, pipeline 1, SA, LQ/SQ, MMI, COP0, the
  FPU, the COP2 moves) in src/isa/mips/ee.lisp, cop0.lisp, mmi.lisp,
  fpu.lisp, vu0.lisp. *Version not pinned: no copy was at hand while the
  files were written; the operations quoted were checked against
  [PCSX2].*
- **[EEUM]** Sony Computer Entertainment Inc. *EE Core User's Manual*
  (PlayStation 2 developer documentation). The 128-bit GPRs, HI/LO and
  pipeline 1 (ch. 3), exception processing and COP0 (ch. 4, 5), the FPU's
  non-IEEE arithmetic and flags (ch. 8). *Version not pinned, as
  [EECORE].*
- **[VUUM]** Sony Computer Entertainment Inc. *VU User's Manual*
  (PlayStation 2 developer documentation). VU0's macro mode, its
  registers, flags (MAC, Status, Clipping) and arithmetic
  (src/isa/mips/vu0.lisp, eefloat.lisp). *Version not pinned, as
  [EECORE].*
- **[PCSX2]** PCSX2, https://github.com/PCSX2/pcsx2, commit
  `2d5faa627ff54f3fb2a69a43286181bee071a1c3` (tag v2.2.0),
  GPL-3.0-or-later; the files `pcsx2/R5900OpcodeTables.cpp` (SHA-256
  `b2ca3198b76b5bb152dfab9e46e049c0eaef9b9d94584c122af98726e6c05af0`),
  `R5900OpcodeImpl.cpp`, `MMI.cpp`, `FPU.cpp`, `R5900.cpp`, `COP2.cpp`,
  `VU0.cpp`, `VUops.cpp`, `VUflags.cpp`, `DebugTools/DisR5900asm.cpp`
  (read, not copied, except the decode tables). An EE implementation
  written apart from binutils: its decode tables are the independent
  reference of the R5900's encodings (tests/isa/mips/pcsx2.lisp,
  `mips_eeenc`), and its interpreter settles what the manuals leave open
  (division by zero, SA's unit, the odd words of PHMADH/PHMSBH, VRNEXT's
  LFSR, CTC2's writable bits, CPCOND[2], the operand of SQRT.S), each
  cited where used. For the PS2 machine (src/sys/ps2, src/isa/gs,
  src/isa/vu) also, of the same commit and read the same way: the GS's
  local memory tables `pcsx2/GS/GSTables.cpp` and `GSLocalMemory.h`
  (the layouts of src/isa/gs/lmem.lisp were checked against them),
  `GS/GSRegs.h`, `GS/GSState.cpp` (the vertex queue, PACKED registers),
  `Gif*.cpp`, `Vif_Codes.cpp`, `Vif_Unpack.cpp` (UNPACK's V2/V3 writes,
  filling, MODE 3), `VUops.cpp` (the micro decode tables), `Dmac.h`,
  `Hw.h`, `Counters.cpp`.
- **[GSUM]** Sony Computer Entertainment Inc. *GS User's Manual*
  (PlayStation 2 developer documentation): the GS's registers, local
  memory, drawing and transfers. *Version not pinned (not on the
  server); every fact taken from it was checked against [PCSX2] or
  [PS2TEK].*
- **[PS2TEK]** psi-rockin, *ps2tek*, https://github.com/psi-rockin/ps2tek,
  commit `1c9166066c3ab9ad089a4d12088acaa9476df4b6` (`index.html`):
  the PS2's memory maps (EE, IOP), registers, DMAC, GIF, VIF, SIF.

### AArch64 and the Switch's GPUs (src/isa/a64, src/isa/sm53, src/isa/sm86)

- **[SCARLETNX]** ScarletNX, https://github.com/scarletnx/ScarletNX, commit
  `6954af4202ee3073a3ea4f6effdac90cdfbe9f09` (2026-11-29),
  GPL-3.0-or-later. The Sail and the decode files that `tools/sailscaf`
  reads (docs/a64-from-sail.md): `src/common/cpu/aarch64/sail/a64.sail`
  (an extract of [SAILARM]), `nx.sail` (its EL0 fixups) and `a64.roots`;
  `src/nx/gpu/shader/sail/*.sail` with `sm53.roots` and `sm86.roots`;
  `src/nx/gpu/shader/sm53.decode` (its encodings are [EDEN]'s) and
  `sm86.decode` (its encodings are [NAK]'s); `src/nx/hle/svc/hos.svc`, which
  the build reads (cmake/horizon.cmake), and `tools/svcgen/svcgen.c`, which
  xspe's tools/svcgen ports: both carry Eden's `tools/svc_generator.py`
  (its declarations and register allocation, GPL-3.0-or-later and
  GPL-2.0-or-later). `tools/sailscaf/parse.c` and
  `sailgen.h` are ScarletNX's `tools/sailgen` front end, copied unchanged.
  Horizon's IPC and services (src/sys/horizon/ipc, src/sys/horizon/service):
  `src/nx/hle/kernel/ipc.c` and
  `ipc.h` (HIPC and CMIF parsed and answered, domains, sessions, the
  control requests), `src/nx/hle/services/sm.c` and `set.c` (ported from
  Eden's `sm.cpp` and `settings_server.cpp`, `system_settings_server.cpp`,
  `settings_types.h`, `system_version.cpp`: copyright 2026 Eden Emulator
  Project, 2018 and 2021 yuzu Emulator Project, GPL-2.0-or-later),
  `result_codes.inc` (the results' names), and `tools/swipc/swipc.c`, whose
  lexer, parser and layout of each command xspe's tools/swipcgen ports.
  src/sys/horizon/ipc/gen/ifaces.lisp as committed is what swipcgen writes
  from this commit's `types.swipc`, `sm.swipc` and `set.swipc`, then
  src/sys/horizon/service/fs.swipc, time.swipc and pl.swipc. These three
  are the .swipc files that ScarletNX removed when it answered their
  services natively, each copied unchanged (below a note) from the last
  commit that has it: `src/nx/hle/filesystem/fs.swipc` at
  `3e55ae453d8ce31449e508785bdd5f0dd98e35e5` (removed by 3781d4c4),
  `src/nx/hle/services/time.swipc` at
  `8faabf0862601fbf283ea64115ba27eee4539bb1` (removed by d0e7cedb) and
  `src/nx/hle/services/pl.swipc` at
  `d0e7cedbc0c659a9640d8d25a5ad7ea43cc91dc4` (removed by 9d371eb8); its
  `types.swipc` is the same at those commits and at this one. Horizon's
  file system service (src/sys/horizon/fs, src/sys/horizon/service/fsp.lisp):
  at commit `3e55ae453d8ce31449e508785bdd5f0dd98e35e5`, the last before its
  fsp-srv went (3781d4c4: ScarletNX answers `nn::fs` natively since), `fs.c`
  (the RomFS image from a `romfs/` folder, ported from Eden's
  `src/core/file_sys/fsmitm_romfsbuild.cpp`, copyright 2018 and 2019 yuzu
  Emulator Project, GPL-2.0-or-later; the save folders; the IStorage,
  IFileSystem, IFile and IDirectory handlers and their checks) and
  `src/common/filesystem/tree.c` (the paths, create, remove and rename).
  src/isa/a64/gen/enc.lisp (412 encodings), src/isa/sm53/gen/enc.lisp (252
  forms) and src/isa/sm86/gen/enc.lisp (355 forms) as committed are what
  sailscaf writes from this commit, byte for byte. The input is not pinned
  (`XSPE_SCARLETNX_DIR`): a later commit is cited here when a regeneration
  changes a file. Its PS Vita driver at commit
  `9ef32632dafe236dc06939e93b9ac1e3a4e366fd` (2026-11-29), read for facts
  and behaviour, not translated (src/sys/vita): `docs/platforms/vita/README.md`,
  `src/vita/loader/image.c` (the SELF, the SCE ELF, the relocation formats,
  the import stubs and variable references), `src/vita/runtime/process.c`,
  `process.h` and `main.c` (the memory map, the module_start chain, the
  shipped modules' places), `src/vita/hle/*.c` (what each system function
  answers), and `src/vita/hle/*.hook`, which the build reads
  (cmake/vita.cmake, tools/vnidgen, written for xspe): the NIDs, names and
  signatures of the system's functions. Copyright the ScarletNX
  contributors, GPL-3.0-or-later.
- **[SAILARM]** sail-arm, https://github.com/rems-project/sail-arm, commit
  `5416ef6b43e9527c38dc71fb752259c1d01a47e1`, the Armv9.4-A model
  (`arm-v9.4-a/src/instrs64.sail`, `v8_base.sail`): Arm's ASL translated to
  Sail, copyright Arm Limited and its authors, BSD-3-Clause-Clear.
  [SCARLETNX]'s `a64.sail` is the part of it that its subsets reach, copied
  as it is. The A64 decode clauses (the encodings of src/isa/a64/gen) and
  the pseudocode the semantics in src/isa/a64 are written from.
- **[EDEN]** Eden, https://git.eden-emu.dev/eden-emu/eden, commit
  `33bd5c78d6f4d97e7c7d6167096e798b82da2c54`,
  `src/shader_recompiler/frontend/maxwell/maxwell.inc` (copyright 2021
  yuzu Emulator Project, GPL-2.0-or-later). The Maxwell (SM53) opcode
  patterns of [SCARLETNX]'s `sm53.decode`, and through it of
  src/isa/sm53/gen/enc.lisp. Checked: each of the 257 patterns of
  `sm53.decode` whose name maps to one of `maxwell.inc`'s (`_R` `_reg`,
  `_C` `_cbuf`, `_I` `_imm`) has the same bits at this commit; the other
  nine are SHF and LEA under other names.
- **[NAK]** Mesa's NAK, the NVIDIA compiler of Mesa,
  `src/nouveau/compiler/nak/sm70_encode.rs` (the encoder of SM70 to SM89)
  and `sph.rs`, copyright 2022-2023 Collabora, Ltd., MIT; read in the
  scarletnx/mesa fork at commit `ddccd84425715d8b60525627bcd526800b863235`
  (the file last changed in `3c253c7f2363f07bff5167cc6a51148333fc55f3`).
  The SM86 opcodes and operand fields of [SCARLETNX]'s `sm86.decode`, and
  through it of src/isa/sm86/gen/enc.lisp. The opcodes NAK does not emit
  (FSEL, R2P, I2FP, DEPBAR and four surface forms) are ScarletNX's own,
  from programs it captured, as `sm86.decode`'s header says.

- **[LZ4BLOCK]** Y. Collet. *LZ4 Block Format Description*,
  `doc/lz4_Block_format.md` of https://github.com/lz4/lz4, tag `v1.10.0`
  (commit `ebb370ca83af193212df4dcbadcc5d87bc0de2f0`), BSD-2-Clause. The
  block format src/sys/horizon/loader/lz4.lisp decodes and
  tests/sys/horizon/nxpack.c writes (sequences, the end rules).
- **[AAELF64]** Arm. *ELF for the Arm 64-bit Architecture (AArch64)*,
  `aaelf64/aaelf64.rst` of https://github.com/ARM-software/abi-aa, commit
  `47ff1c95a125e34ada367b497684e5b3fd4670a9`. The dynamic relocations
  (5.7.12) src/sys/horizon/loader/relocate.lisp applies.
- **[SWITCHBREW]** Switchbrew, https://switchbrew.org/wiki, the pages
  "NSO", "NRO", "NPDM" and "SVC" as of 2026-12-02, and "IPC Marshalling"
  and "Error codes" as of 2026-12-03 (a wiki: no revision is pinned, the
  facts are checked against [SCARLETNX]'s loader.c, hos.svc, ipc.c and
  result_codes.inc). The executable formats of src/sys/horizon/loader, the
  SVC numbers, the message format and the results of src/sys/horizon/ipc.

### PlayStation Vita (src/sys/vita)

- **[VITADEVWIKI]** The PS Vita developer wiki, https://wiki.henkaku.xyz/vita,
  the pages "SELF File Format", "SCE ELF", "System File Object (SFO) (PSF)"
  and "ScePower" as of 2026-12-02 (a wiki: no revision is pinned; the
  formats are checked against [SCARLETNX]'s image.c and the games' files).
  The SELF header's offsets and segment infos, the module info, the import
  and export tables, the relocation entry formats, param.sfo.
- **[VITAHEADERS]** vitasdk, vita-headers, https://github.com/vitasdk/vita-headers,
  MIT. `include/psp2/kernel/*.h`, `io/*.h`, `ctrl.h`, `display.h`, `rtc.h`:
  the structures, flags and error codes of the system's functions; `db/360/*.yml`
  (firmware 3.60): the names of the NIDs that [SCARLETNX]'s .hook files do
  not have (sceKernelGetStdin, sceKernelGetStdout, sceKernelGetStderr,
  sceKernelGetModuleInfoByAddr, _sceUlobjMgrRegisterLibultProtocolRevision,
  sceDisplayGetVcount), looked up as of 2026-12-02. [SCARLETNX]'s NIDs are
  vita-headers'. `include/psp2/gxm.h` at commit
  `c00157c2abd6dfa05c126e7f2f4efb29e8431ba6` (2026-12-02): SceGxm's error
  codes and enumerations (texture, colour, depth and attribute formats and
  their swizzles, the texture types, filters and address modes, depth and
  stencil functions and operations, cull, polygon, region clip and primitive
  modes, blend factors and functions, the parameter categories, types and
  semantics) and its structures' layouts (src/isa/gxm, src/sys/vita/hle/gxm.lisp).
  At commit `c00157c2abd6dfa05c126e7f2f4efb29e8431ba6`
  (2026-11-11): `db/360/*.yml`, the 717 names of src/sys/vita/nidmore.lisp;
  `include/psp2/fiber.h`, `touch.h`, `motion.h`, `ctrl.h`, `common_dialog.h`,
  `message_dialog.h`, `ime_dialog.h`, `savedata_dialog.h`, `apputil.h`,
  `registrymgr.h`, `sysmodule.h`, `audioout.h`, `audioin.h`, `ngs.h`,
  `net/*.h`, `np/*.h`, `kernel/modulemgr.h`, `io/dirent.h` and
  `psp2common/kernel/*.h`: the structures, constants and error codes of the
  functions in src/sys/vita/hle.
- **[VITATOOLCHAIN]** vitasdk, vita-toolchain, https://github.com/vitasdk/vita-toolchain,
  `src/sce-elf.h` (MIT): the layouts of `sce_module_info_raw`, the import
  and export entries (`sce_module_imports_raw`, `_short_raw`,
  `sce_module_exports_raw`) and the relocation entries.
- **[AAPCS32]** Arm. *Procedure Call Standard for the Arm Architecture*,
  `aapcs32/aapcs32.rst` of https://github.com/ARM-software/abi-aa (2024Q3):
  6.1.2 (the base standard's parameter passing), 6.5 (the VFP variant's
  co-processor registers, back-filling), the results' places, as
  tools/vnidgen lays the HLE's arguments out.
- **[AAELF32]** Arm. *ELF for the Arm Architecture*, `aaelf32/aaelf32.rst` of
  the same repository (2024Q3), 5.6: the relocation codes
  src/sys/vita/loader/reloc.lisp applies (ABS32, REL32, PREL31, the
  branches, MOVW and MOVT in A32 and Thumb, TARGET1, TARGET2, V4BX).
- **[ARMARM]** Arm. *Arm Architecture Reference Manual for A-profile
  architecture*, DDI 0487 K.a: TPIDRURO (CP15 c13, c0, 3), the user
  read-only thread ID register the Vita's kernel points at a thread's TLS.
- **[FFMPEG]** FFmpeg 9.0.2 (the release cpmfile.json pins, its hash
  there), LGPL-2.1-or-later, `libavcodec/atrac9tab.h`: ATRAC9's sample
  rates by index (`at9_tab_samplerates`), samples a frame
  (`at9_tab_sri_frame_log2`) and channel layouts (`at9_block_layout`),
  which src/sys/vita/hle/audiodec.lisp reads from a configuration word;
  `libavcodec/atrac9dec.c`: the extradata it takes (12 bytes, the
  configuration at 4) and the block size.
- **[C99]** ISO/IEC 9899:1999, *Programming languages - C*, 7.19.6.1 (the
  fprintf conversions f F e E g G a A, their flags, width and precision),
  which src/sys/vita/hle/clib.lisp's formatted output follows; checked
  against the host's libc on 13 formats (tests/sys/vita/sys.s).

### The PS Vita's GPU shaders (src/isa/usse, src/isel/ussespv*.lisp)

- [SCARLETNX] at commit `9ef32632dafe236dc06939e93b9ac1e3a4e366fd`
  (2026-11-29), its `src/vita/gpu/`: `usse.decode` (the encodings, which
  are Vita3K's patterns: written as src/isa/usse's DEFUSSE strings),
  `sail/usse*.sail` (what each instruction computes, the operand decode of
  each: written by hand as the OPS- functions and bodies), `usse.c` (the
  operand model: banks, doubled registers, the internal registers, the
  swizzle tables, loads, stores, packing, repeats, predicates, the walk of
  a program's blocks, the GXP interface), `usse_constants.inc` (the
  FPCONSTANT tables), `gxp.h` (the GXP layout), `sail/usse_mem_spirv.h`
  (the gather's register layout and weights). GPL-3.0-or-later; ScarletNX
  ported them from [VITA3K] (GPL-2.0-or-later).
- [VITA3K] at commit `f68b6ee` (2026), read for facts: the patterns of
  `vita3k/shader/src/usse_translator_entry.cpp` for SOP3, I8MAD, VLDST,
  SMP, PHAS, NOP, BR, SMLSI, SMBO, KILL, LIMM, DEPTHF and SPEC (tests/isa/usse
  checks the fixed bits of ours against them); `translator/alu.cpp` sop3
  (its operands, selectors, complements and operations); `translator/data.cpp`
  vldst (the store: op 2, src2 the data, the address and REG_INDEX_BASE);
  `translator/texture.cpp` smp (sb_mode 2 ".info", dim 3 a cube). Vita3K
  has no semantics for I8MAD, I8MAD2, a call or a return: xspe refuses them.
- No document of the SGX's USSE from Imagination is used: none is public.
  What no source gives is marked *(unverified)* in the files.

### AArch32 (src/isa/a32: the Switch's Cortex-A57, the PS Vita's Cortex-A9)

- **[INSTRS32]** sail-arm's AArch32 instructions,
  `arm-v9.4-a/src/instrs32.sail` at [SAILARM]'s commit
  `5416ef6b43e9527c38dc71fb752259c1d01a47e1` (copyright Arm Limited and its
  authors, BSD-3-Clause-Clear). The decode clauses `tools/sailscaf --arm32`
  makes src/isa/a32/gen/enc.lisp from (1020 encodings: the roots of
  `tools/sailscaf/a32.roots`), and the decode and execute functions the
  semantics are written from, which gen/stubs.lisp quotes.
- **[ARMARM7]** Arm Limited. *ARM Architecture Reference Manual, ARMv7-A
  and ARMv7-R edition*, ARM DDI 0406C.d, 2018.
  https://developer.arm.com/documentation/ddi0406/cd/. The ARMv7-A the a9
  model is (src/isa/a32/model/a9.lisp): PL0's CP15 registers (B4.1), the
  VFPv3 and Advanced SIMD pseudocode where ARMv8 changed it (FPRecipStep,
  FPRSqrtStep not fused: A2.7.6; the FPSCR's Len and Stride: A2.7.4), the
  exclusive monitors (A3.4).
- **[ARMARM-A]** Arm Limited. *Arm Architecture Reference Manual for
  A-profile architecture*, ARM DDI 0487 (the AArch32 chapters, G and
  J1; [INSTRS32] is its Armv9.4-A pseudocode in Sail).
  https://developer.arm.com/documentation/ddi0487/. The a57 model's ARMv8.0
  AArch32 (src/isa/a32/model/a57.lisp).
- **[A9TRM]** Arm Limited. *Cortex-A9 Technical Reference Manual*, revision
  r4p1, ARM DDI 0388I, 2012.
  https://developer.arm.com/documentation/ddi0388/i/. The Cortex-A9's
  implementation choices: no generic timer, no hardware divide, the CP15
  registers PL0 reaches.
- **[A9FPU]** Arm Limited. *Cortex-A9 Floating-Point Unit Technical
  Reference Manual*, revision r4p1, ARM DDI 0408I, 2012.
  https://developer.arm.com/documentation/ddi0408/i/. VFPv3-D32 with the
  half-precision conversions; no trapped FP exceptions (the FPSCR's enables
  RAZ/WI); the short vectors not supported.
- **[A9NEON]** Arm Limited. *Cortex-A9 NEON Media Processing Engine
  Technical Reference Manual*, revision r4p1, ARM DDI 0409I, 2012.
  https://developer.arm.com/documentation/ddi0409/i/. The Advanced SIMD
  the a9 model has, with its half-precision conversions.
- **[A57TRM]** Arm Limited. *Cortex-A57 MPCore Processor Technical Reference
  Manual*, revision r1p3, ARM DDI 0488H, 2016.
  https://developer.arm.com/documentation/ddi0488/h/. The a57 model: the
  optional features it has (CRC32, the Cryptographic Extension), no trapped
  FP exceptions.

### PlayStation 5 (src/sys/ps5, src/isa/rdna)

- **[RDNA2ISA]** Advanced Micro Devices. *"RDNA 2" Instruction Set
  Architecture Reference Guide*, 30 November 2020 (AMD document 70648,
  `rdna2-shader-instruction-set-architecture.pdf` from
  https://gpuopen.com/download/rdna2-shader-instruction-set-architecture.pdf,
  291 pages, PDF SHA-256
  `22aec03f2706dba2e148ffde1f3a25d5cdd42c71a96f95240aeb48d995d44795`;
  cpmfile `amd-rdna2-isa`). Chapter 2.1 (wave32 and wave64), chapter 3
  (the wave's state: Table 2, the PC 3.2, EXEC 3.3, STATUS 3.4, SCC 3.8,
  VCC 3.9) for src/isa/rdna/state.lisp; chapter 13 (every microcode
  format's field table, 13.1-13.9, and the operand codes of Tables 63 and
  75) for src/isa/rdna/formats.lisp. Its licence lets it be read, not
  copied: it is not in the tree.

- **[ROADPS5]** Mark Cerny, *The Road to PS5*, Sony Interactive
  Entertainment, a presentation of 18 March 2020, and Sony's
  announcement of the same day ("Unveiling New Details of PlayStation 5:
  Hardware Technical Specs", PlayStation Blog). The PS5's hardware in
  src/sys/ps5/README.md: the Zen 2 cores and their clock, the GPU's
  compute units and clock, the memory, the SSD and its decompressor, the
  Tempest audio unit. *Not pinned (a video and a blog post).*

### File formats and algorithms

- **[ECMA119]** Ecma International. *ECMA-119, Volume and File Structure of
  CDROM for Information Interchange* (= ISO 9660). Disc images, directory
  records, multi-extent files (src/lib/iso.lisp). *Edition not pinned.*
- **[JOLIET]** Microsoft Corporation. *Joliet Specification: CD-ROM
  Recording Spec ISO 9660:1988 Extensions for Unicode*, version 1, 1995
  *(unverified: from memory)*: a supplementary volume descriptor whose
  escape sequence is "%/@", "%/C" or "%/E" holds a directory tree with
  UCS-2 big-endian names (src/lib/iso.lisp); a PS3 disc image read here
  has one, with names its primary tree cannot hold.
- **[ECMA130]** Ecma International. *ECMA-130, Data interchange on read-only
  120 mm optical data disks (CD-ROM)*, 2nd edition, June 1996. The 2352-byte
  raw sector (sync, header, the Mode 2 subheader before 2048 bytes of user
  data) of a PS1 disc's data track (tests/isa/mips/psexe.c).
- **[ELF]** *System V Application Binary Interface*, ELF generic ABI (gABI).
  Headers, program headers, TLS (src/lib/elf.lisp). *Edition not pinned.*
- **[RFC1950]** P. Deutsch, J-L. Gailly. *ZLIB Compressed Data Format
  Specification version 3.3*. RFC 1950, 1996.
- **[RFC1951]** P. Deutsch. *DEFLATE Compressed Data Format Specification
  version 1.3*. RFC 1951, 1996. Compressed SELF segments (src/lib/inflate.lisp).
- **[FIPS197]** NIST. *Advanced Encryption Standard (AES)*. FIPS PUB 197.
  SELF and disc sector decryption (src/lib/aes.lisp).
- **[FIPS180]** NIST. *Secure Hash Standard (SHS)*. FIPS PUB 180-4, 2015.
  SHA-1 for NIDs (src/lib/sha1.lisp).
- **[MORTON66]** G. M. Morton. *A computer oriented geodetic data base and a
  new technique in file sequencing*. Technical report, IBM Ltd., Ottawa, 1966.
  Z-order (Morton) layout of swizzled RSX textures and surfaces.

## Papers (methods)

- **[BURS88]** E. Pelegrí-Llopart, S. L. Graham. Optimal code generation for
  expression trees: an application BURS theory. *Proc. 15th ACM
  SIGPLAN-SIGACT Symposium on Principles of Programming Languages (POPL '88)*,
  pp. 294–308, 1988. doi:10.1145/73560.73586. Bottom-up rewrite tiling with
  costs: src/isel/tile.lisp.
- **[AGT89]** A. V. Aho, M. Ganapathi, S. W. K. Tjiang. Code generation using
  tree matching and dynamic programming. *ACM Transactions on Programming
  Languages and Systems* 11(4):491–516, 1989. doi:10.1145/69558.75700.
  Dynamic-programming covering (src/isel/tile.lisp `cover`).
- **[IBURG92]** C. W. Fraser, D. R. Hanson, T. A. Proebsting. Engineering a
  simple, efficient code-generator generator. *ACM Letters on Programming
  Languages and Systems* 1(3):213–226, 1992. doi:10.1145/151640.151642.
  Generating selectors from a tile grammar with costs.
- **[DR10]** J. Dias, N. Ramsey. Automatically generating instruction
  selectors using declarative machine descriptions. *Proc. 37th ACM
  SIGPLAN-SIGACT Symposium on Principles of Programming Languages (POPL '10)*,
  pp. 403–416, 2010. doi:10.1145/1706299.1706346. The closest prior work to
  xspe's approach: selectors derived from semantics of both machines
  (src/isel, docs/isel.md).
- **[SLED97]** N. Ramsey, M. F. Fernández. Specifying representations of
  machine instructions. *ACM Transactions on Programming Languages and
  Systems* 19(3):492–524, 1997. doi:10.1145/256167.256225. Encoders and
  decoders from declarative encodings (src/core/isa.lisp, src/isa/x86/enc.lisp).
- **[KING76]** J. C. King. Symbolic execution and program testing.
  *Communications of the ACM* 19(7):385–394, 1976.
  doi:10.1145/360248.360252. src/isel/symexec.lisp.
- **[MASS87]** H. Massalin. Superoptimizer: a look at the smallest program.
  *Proc. 2nd International Conference on Architectural Support for
  Programming Languages and Operating Systems (ASPLOS II)*, pp. 122–126,
  1987. doi:10.1145/36206.36194. Checking candidate code on random inputs
  (`verify-spu`, `verify-ppu`).
- **[DENALI02]** R. Joshi, G. Nelson, K. Randall. Denali: a goal-directed
  superoptimizer. *Proc. ACM SIGPLAN 2002 Conference on Programming Language
  Design and Implementation (PLDI '02)*, pp. 304–314, 2002.
  doi:10.1145/512529.512566 (also *ACM SIGPLAN Notices* 37(5),
  doi:10.1145/543552.512566). Equality axioms (rewrites) that let a matcher
  see equal values: `defrewrite`.
- **[BA06]** S. Bansal, A. Aiken. Automatic generation of peephole
  superoptimizers. *Proc. 12th International Conference on Architectural
  Support for Programming Languages and Operating Systems (ASPLOS XII)*,
  pp. 394–403, 2006. doi:10.1145/1168857.1168906. Equivalence-checked
  rewrite rules, guest-to-host translation by learned rules.
- **[QEMU05]** F. Bellard. QEMU, a fast and portable dynamic translator.
  *Proc. USENIX Annual Technical Conference, FREENIX Track*, 2005. Block-based
  dynamic binary translation with a code cache (src/rec).
- **[RVSDG20]** N. Reissmann, J. C. Meyer, H. Bahmann, M. Själander. RVSDG:
  an intermediate representation for optimizing compilers. *ACM Transactions
  on Embedded Computing Systems* 19(6):1–28, 2020. doi:10.1145/3391902. The
  generated recompiler's region graph (docs/meta.md).
- **[STOKE13]** E. Schkufza, R. Sharma, A. Aiken. Stochastic
  superoptimization. *Proc. 18th International Conference on Architectural
  Support for Programming Languages and Operating Systems (ASPLOS '13)*,
  pp. 305–316, 2013. doi:10.1145/2451116.2451150. MCMC over host programs
  (docs/meta.md).
- **[EGG21]** M. Willsey, C. Nandi, Y. R. Wang, O. Flatt, Z. Tatlock,
  P. Panchekha. egg: fast and extensible equality saturation. *Proceedings
  of the ACM on Programming Languages* 5(POPL):1–29, 2021.
  doi:10.1145/3434304. E-graphs and saturation (docs/meta.md).
- **[TATE09]** R. Tate, M. Stepp, Z. Tatlock, S. Lerner. Equality
  saturation: a new approach to optimization. *Proc. 36th ACM
  SIGPLAN-SIGACT Symposium on Principles of Programming Languages (POPL '09)*,
  pp. 264–276, 2009. doi:10.1145/1480881.1480915. Equality saturation
  (docs/meta.md).
- **[SKETCH06]** A. Solar-Lezama, L. Tancau, R. Bodik, S. Seshia,
  V. Saraswat. Combinatorial sketching for finite programs. *Proc. 12th
  International Conference on Architectural Support for Programming Languages
  and Operating Systems (ASPLOS XII)*, pp. 404–415, 2006.
  doi:10.1145/1168857.1168907. CEGIS: holes solved against counterexamples
  (docs/meta.md).
- **[GJTV11]** S. Gulwani, S. Jha, A. Tiwari, R. Venkatesan. Synthesis of
  loop-free programs. *Proc. 32nd ACM SIGPLAN Conference on Programming
  Language Design and Implementation (PLDI '11)*, pp. 62–73, 2011.
  doi:10.1145/1993498.1993506. Synthesis from a library of components (the
  host catalogue) (docs/meta.md).
- **[SOUPER17]** R. Sasnauskas, Y. Chen, P. Collingbourne, J. Ketema,
  G. Lup, J. Taneja, J. Regehr. Souper: a synthesizing superoptimizer.
  arXiv:1711.04422v2, 2017. doi:10.48550/arXiv.1711.04422 (DataCite; no
  Crossref record). Solver-proved, costed, cached integer rules
  (docs/meta.md).
- **[GRASP99]** J. P. Marques-Silva, K. A. Sakallah. GRASP: a search
  algorithm for propositional satisfiability. *IEEE Transactions on
  Computers* 48(5):506–521, 1999. doi:10.1109/12.769433. Conflict-driven
  clause learning (tools/ctil/src/sat.c).
- **[CHAFF01]** M. W. Moskewicz, C. F. Madigan, Y. Zhao, L. Zhang, S. Malik.
  Chaff: engineering an efficient SAT solver. *Proc. 38th Design Automation
  Conference (DAC '01)*, pp. 530–535, 2001. doi:10.1145/378239.379017. Two
  watched literals, VSIDS (tools/ctil/src/sat.c).
- **[BOLDO08]** S. Boldo, G. Melquiond. Emulation of FMA and correctly
  rounded sums: proved algorithms using rounding to odd. *IEEE Transactions
  on Computers* 57(4):462–471, 2008. doi:10.1109/TC.2007.70819. Rounding to
  odd at two or more extra bits makes a second rounding exact: the PowerPC
  single-precision instructions on double operands (src/isa/ppc/fpu.lisp
  `fp-round-op`) and vrsqrtefp (vmx.lisp).
- **[TSEITIN70]** G. S. Tseitin. On the complexity of derivation in
  propositional calculus. *Studies in Constructive Mathematics and
  Mathematical Logic, Part 2*, pp. 115–125, 1970.
  doi:10.1007/978-1-4899-5327-8_25. The clauses of an AND gate
  (tools/ctil/src/sat.c).
- **[ERH94]** Ana M. Erosa and Laurie J. Hendren. "Taming Control Flow: A
  Structured Approach to Eliminating Goto Statements", Proceedings of the
  1994 International Conference on Computer Languages (ICCL '94), IEEE
  (pages and DOI *(unverified)*); read at
  http://citeseerx.ist.psu.edu/viewdoc/download?doi=10.1.1.42.1485&rep=rep1&type=pdf,
  the link [SHADPS4]'s `src/shader_recompiler/frontend/structured_control_flow.cpp`
  (lines 282-284, after yuzu's) gives for its structurizer. Goto elimination
  by moving a goto outward/inward until it is a sibling of its label, then
  replacing it by a conditional or a loop. src/isel/gcnspvt.lisp
  ("structured control flow": the forms a compiler emits, without the
  movements).

## Projects read as facts references

These are read for facts only (encodings, numbers, observed behaviour); their
code is never translated or copied. Cite the file and the commit.

- **[VITA3K]** Vita3K, https://github.com/Vita3K/Vita3K, GPL-2.0-or-later,
  commit `f68b6ee` for the shader facts (src/isa/usse, above):
  read for facts only, through [SCARLETNX], whose image.c follows its
  `vita3k/modules` relocation and import stub handling (the stub that the
  loader fills with MOVW, MOVT and BX R12) and whose GXM and USSE parts are
  ported from it. Nothing of it is in src/sys/vita. The PS Vita GPU's facts
  (src/isa/gxm: the swizzled and tiled layouts, the levels' and cube faces'
  places, SceGxmTexture's control words, the GXP header and parameters) come
  through [SCARLETNX]'s src/vita/gpu at commit
  `9ef32632dafe236dc06939e93b9ac1e3a4e366fd` (2026-11-29: gxm.h, gxp.h,
  texture.h, render.c, swizzle.glsl), which cites Vita3K at commit f68b6ee
  (*unverified* here: Vita3K itself was not read); its src/vita/hle/gxm.c
  for SceGxm's answers (src/sys/vita/hle/gxm.lisp, written again in Lisp).

- **[GCCINT11]** Free Software Foundation. *GNU Compiler Collection (GCC)
  Internals*, for GCC 11.1.0, section 18.15 "Condition Code Status" with
  18.15.1 "Representation of condition codes using (cc0)" and 18.15.2
  "Representation of condition codes using registers",
  https://gcc.gnu.org/onlinedocs/gcc-11.1.0/gccint/Condition-Code.html.
  The last release whose manual documents cc0: the implicit condition code
  ("all instructions can have an implicit clobber of the condition codes";
  "In the past the definition and use were always adjacent") and its
  replacement, condition codes in registers of a `MODE_CC` mode chosen per
  comparison by `SELECT_CC_MODE`. docs/norm.md, topic 2 (flags as
  registers).
- **[GCCCC0]** Segher Boessenkool. "Remove CC0", GCC commit
  `bd1cd0d0e0fecc6ac8632c266591767392480746` (2021-05-04; read on the
  gcc-mirror/gcc GitHub mirror,
  https://github.com/gcc-mirror/gcc/commit/bd1cd0d0e0fecc6ac8632c266591767392480746),
  in GCC 12's development: "This removes CC0 and all directly related
  infrastructure"; `CC_STATUS`, `NOTICE_UPDATE_CC` and friends deleted and
  poisoned. docs/norm.md, topic 2.

- **[SHADPS4]** The shadPS4 project, https://github.com/shadps4-emu/shadPS4,
  commit `8317cf44e0ac0a8f2bcde36f369ede568a1bc5a1` (2026-11-29),
  GPL-2.0-or-later. A reference for facts and behaviour only, as [RPCS3] is
  for the PS3: no code is translated from it. Used for: the SELF header
  and segment table, the PS4 ELF extensions (program header and dynamic
  tags, `src/core/loader/elf.h`), module loading, NID strings and the
  library/module ids of imported symbols (`src/core/module.cpp`), the
  relocations the linker applies (`src/core/linker.cpp`); the libraries'
  NIDs, arguments and results (`src/core/libraries/`); the Liverpool's
  PM4 packets and registers (`src/video_core/amdgpu/`). Each use names
  its file (src/sys/orbis, src/sys/ps4).
- **[ANYPS5]** AnyPS5, https://github.com/boykopovar/AnyPS5, commit
  `189134728476d32ed72f674ff0b382446680982e` (2026-12-02), GPL-2.0-only:
  a relinker of PS5 executables and implementations of the PS5's system
  libraries, read for facts only, no code taken (src/sys/ps5, src/isa/rdna): the SELF container's two
  magics, its header and segment records (`tools/unwrap_self.py`), the
  Sony ELF program header and dynamic tags
  (`core/relinker/elfpatcher/include/elfpatcher/general/ElfConstants.hpp`),
  the PS5's libraries and their NIDs (`core/libs/prx`), and its view of
  the GPU's ISA as gfx1013 (`tools/gfx1013_isa_forms.txt`,
  `tools/isa_profiles.py`).
- **[RPCS3]** The RPCS3 project, https://github.com/RPCS3/rpcs3, commit
  `4421bdee3e4584e51d389183eb236b8090a1bcdf` (2026-11-29), GPL-2.0-only.
  Used for: the PS3 key tables (src/sys/ps3/loader/keys.lisp), the disc
  region table and its crypto (`rpcs3/Loader/ISO.cpp`), the Cell `fres` /
  `frsqrte` estimate tables, RSX method and format numbers, LV2 syscall
  numbers and error codes. The HLE's checks, error codes and structure
  layouts (paths below `rpcs3/Emu/Cell/`):
  * LV2's mmapper (src/sys/ps3/lv2/mmapper.lisp): syscalls 329-337
    (`lv2/sys_mmapper.cpp`), where areas are searched
    (`rpcs3/Emu/Memory/vm.cpp`, `_find_map`), the IPC key rules
    (`lv2/sys_sync.h`, `lv2_obj::create`), sysPrxForUser's wrappers
    (`Modules/sys_mmapper_.cpp`);
  * cellFs's fsync and free space (src/sys/ps3/lv2/fs.lisp):
    `lv2/sys_fs.cpp` (`sys_fs_fsync`, `sys_fs_disk_free`, fcntl
    0xC0000002, the mount points' block sizes), `Modules/cellFs.cpp`;
  * cellGame's game data creation (src/sys/ps3/lv2/game.lisp):
    `Modules/cellGame.cpp` (`cellGameCreateGameData`,
    `cellGameContentPermit`), `Modules/cellGame.h`;
  * cellKb and cellMouse with nothing connected
    (src/sys/ps3/lv2/kbmouse.lisp): `Modules/cellKb.cpp`, `cellKb.h`,
    `Modules/cellMouse.cpp`, `cellMouse.h`, `Emu/Io/Keyboard.h`;
  * cellRtc (src/sys/ps3/lv2/rtc.lisp): `Modules/cellRtc.cpp`, `cellRtc.h`
    (the tick and its Unix epoch, `CellRtcDateTime`, the checks);
  * libnet and cellNetCtl with no network (src/sys/ps3/lv2/net.lisp):
    `Modules/sys_net_.cpp`, `sys_net_.h`, `Modules/cellNetCtl.cpp`,
    `cellNetCtl.h`;
  * sceNp and sceNpCommerce2 offline (src/sys/ps3/lv2/np.lisp):
    `Modules/sceNp.cpp`, `sceNp.h`, `Modules/sceNpCommerce2.cpp`,
    `sceNpCommerce2.h`;
  * sceNpTrophy's game info and unlock state (src/sys/ps3/lv2/trophy.lisp):
    `Modules/sceNpTrophy.cpp`, `sceNpTrophy.h`;
  * `cellGcmSetTileInfo` (src/sys/ps3/lv2/gcmsys.lisp): `Modules/cellGcmSys.cpp`;
  * the GCM user command and `cellGcmSetFlipImmediate`'s id check
    (src/isa/rsx/nv406e.lisp, src/sys/ps3/lv2/gcmsys.lisp):
    `rpcs3/Emu/RSX/rsx_methods.cpp` (`user_command`), `Modules/cellGcmSys.cpp`;
  * PS3 discs read by their Joliet tree (src/lib/iso.lisp):
    `rpcs3/Loader/ISO.cpp` (`iso_parse_file_system`).
  * cellSpurs (src/sys/ps3/lv2/spurs.lisp): `Modules/cellSpurs.h`,
    `Modules/cellSpurs.cpp`, `Modules/cellSpursSpu.cpp` (the instance and
    taskset layouts and checks, a task's info, its local store at start:
    the kernel context at 0x100, the taskset policy module's at 0x2700, its
    registers, the taskset system calls), `SPUThread.cpp` (an SPU thread's
    send_event and throw_event through its mailboxes, the event's source
    and data).
  * SPURS LF queues (src/sys/ps3/lv2/spurs.lisp): `Modules/cellSync.h`,
    `Modules/cellSync.cpp` (the CellSyncLFQueue layout, its checks and its
    initial state per direction; the version 1 push of the other
    directions: `_cellSyncLFQueueGetPushPointer`, `CompletePushPointer`),
    `Modules/cellSpurs.cpp` (an LF queue's errors as SPURS task errors,
    `SyncErrorToSpursError`). RPCS3 has nothing of SPURS queues
    (`cellSpursQueue*`): their layout and protocol (the counters and their
    open state, the waiter lists, which waiter the PPU signals) were
    measured by running a game task's own push code on queue states. RPCS3 leaves the ANY2ANY push and pop
    unimplemented; the ANY2ANY protocol the HLE follows (pointers, the
    waiter word and slots, which waiter a push signals) was measured
    instead, by running a game task's own libsync code (getting and
    completing a pop pointer) in an SPU interpreter on queue states, and
    checking 1627 pops and 472 waits against a model of the push.
  * `sys_spu_initialize` (src/sys/ps3/lv2/spu.lisp): `lv2/sys_spu.cpp`
    (at most 5 raw SPUs);
  * SPURS job chains (src/sys/ps3/lv2/spursjob.lisp): `Modules/cellSpurs.h`,
    `Modules/cellSpurs.cpp` (the job chain, its attribute and guard
    layouts, the command words, the checks and codes; RPCS3 has no job
    manager). What a job sees (its descriptor's header and DMA lists, its
    binary's entry at 0x10, its context's fields) was read from a game's
    job binaries and descriptors.
  * SPURS event flags (src/sys/ps3/lv2/spurs.lisp): `Modules/cellSpurs.h`,
    `Modules/cellSpurs.cpp` (the CellSpursEventFlag layout, its checks, the
    attach's queue and SPU port, a PPU waiter's mask, slot and pending
    receive, the events the SPU side leaves for it).

  The RSX programs (src/isa/rsx/vp.lisp, fp.lisp,
  src/isel/rsxspvt.lisp): the vertex program's word layout and opcodes
  (`rpcs3/Emu/RSX/Program/RSXVertexProgram.h`), its semantics, writeback and
  control flow (`VertexProgramDecompiler.cpp`,
  `GLSLInterpreter/VertexInterpreter.glsl`); the fragment program's word
  layout, opcodes, inputs and halfword swap (`RSXFragmentProgram.h`,
  `Assembler/FPOpcodes.h`, `Assembler/FPToCFG.cpp`), its semantics,
  precision clamps and hardware-test notes (`FragmentProgramDecompiler.cpp`),
  the R/H register aliasing (`Assembler/Passes/FP/RegisterDependencyPass.cpp`);
  the vertex outputs' meaning, output mask bits and user clip planes
  (`VK/VKVertexProgram.cpp`, `Program/GLSLCommon.cpp`, `rsx_decode.h`,
  `gcm_enums.h`). The area a clear covers, the scissor region
  (`rpcs3/Emu/RSX/VK/VKGSRender.cpp`, `VKGSRender::clear`), for
  NV4097_CLEAR_SURFACE in src/isa/rsx/nv4097.lisp. Where a texture's
  levels lie: a DXT texture without the LN bit is packed, its pitch
  register ignored, faces aligned to 128 bytes; with LN every level has
  the register's pitch (`rpcs3/Emu/RSX/Common/TextureUtils.cpp`,
  `get_subresources_layout_impl`), for src/isa/rsx/texture.lisp.
- **[PLAY]** Play!, https://github.com/jpd002/Play-, commit
  `1f27232772e484bfb79364b751b84f41f4c87481` (2026-10-24), BSD-2-Clause.
  An emulator whose PS2 kernel and IOP modules are HLE, read for that HLE's
  behaviour (src/sys/ps2): `Source/ee/PS2OS.cpp` (the syscalls, the
  interrupt dispatch, the custom syscall table at #x10000), `SIF.cpp`,
  `Source/SifDefs.h` (the SIF command protocol), `Source/iop/Iop_Cdvdfsv.cpp`,
  `Iop_FileIoHandler1000.cpp`, `Iop_Loadcore.cpp` (the RPC servers).
- **[PS2SDK]** ps2sdk, https://github.com/ps2dev/ps2sdk, commit
  `ed66925bd24ad521c3e5b2ccf94e968867a4e5a6` (AFL-2.0 / BSD): headers
  and sources read for facts: `ee/kernel/include/syscallnr.h` (syscall
  numbers), `sifcmd.h`, `sifdma.h`, `ee/kernel/src/sifcmd.c` (the EE's
  side of the command protocol), `iop/system/msifrpc/src/msifrpc.c` (the
  multi-threaded RPC's packets), `common/include/sifcmd-common.h`.
- **[PS3AUTO]** RPCS3's PS3 autotests, https://github.com/RPCS3/ps3autotests,
  commit `b5cff063354cbfaa8027621f39561e4a2a1543dc` (2022-01-16). Expected
  outputs from real hardware (tests/sys/ps3/auto).
- **[UCAS]** ucas, commit `526ad07c908c275242f399a13f96fa54166b101c`
  (2026-12-01): the x86-64, GT 1030, RTX 3060 Ti (ga104), Steam Deck
  (vangogh) and RTX 4090 cost tables, and the generic CPU and GPU models
  derived from them (src/isa/x86/cost, src/isa/spirv/cost, src/core/cost;
  tools/costgen): `src/x86data.c`, the prelude in `src/parse.c`,
  `src/model.c`, and `tests/{gt1030,ga104,vangogh,rtx4090}/results`. The
  tables' own sources are listed in ucas. Techniques reimplemented from it (docs/meta.md): the and-inverter
  graph and CDCL solver of `src/sat.c` (tools/ctil/src/sat.c), bit-blasting
  expressions into it from `src/nodesat.c` (src/isel/prove.lisp), CEGIS with
  holes from `src/cf_synth.c`, MCMC from `src/stoch.c`, saturation and
  extraction from `src/egraph.c`, fusion covering from `src/fuse.c`, float
  circuits from `src/fpsat.c`, block costs from `src/x86mca.c`.
- **[PSDEVWIKI]** PS3 Developer Wiki, https://www.psdevwiki.com/ps3/. Community
  documentation of PS3 formats and system software. *Pages and dates not
  pinned yet; cite the page and its revision when used.*
- **[ENVYTOOLS]** envytools / nouveau documentation of NVIDIA hardware
  (https://github.com/envytools/envytools), for the NV40-family 3D class the
  RSX derives from. *Commit not pinned yet.*

- **[XPS1EMU]** xps1emu, the PS1 emulator of the xpos project (its emulation
  core derived from psxe, https://github.com/allkern/psxe, by L. Alarcón,
  MIT), `src/bin/xps1emu/cpu.c` and `gte.c` at xpos commit
  `89713b2de6f94e28d82ccd916d6e63490983a03c` (2026-11-18). Not copied: the
  differential tests mips_gtediff and mips_cpudiff build them on the host
  from `XSPE_XPS1EMU_DIR` and compare the R3000A and GTE descriptions with
  them on random cases (tests/isa/mips/gtediff.c, cpudiff.c). Where it
  differs from [PSXSPX] (tests/isa/mips/cpudiff.c lists it), the
  description follows [PSXSPX]. Its GPU (`gpu.c`, `gpu_raster.c`,
  `gpu_defer.c`) is likewise built by tests/isa/psxgpu/rastdiff.c
  (psxgpu_rastdiff); its HLE BIOS (`hle.c`, after psx-spx and psxhlebios)
  and its machine (bus, timers, CD-ROM, video timing) were read for
  behaviour by src/sys/ps1 (no code taken; MIT, see its `LICENSE.psxe`),
  and the whole emulator built on the host gives the reference frames the
  PS1 machine's were compared with (src/sys/ps1/README.md, "State").
- **[LLVMMC]** LLVM 23.1.2, `llvm-mc --triple=riscv64 -show-encoding` (the
  FreeBSD package `llvm23`): the RV64 words that tests/isa/rv64/enc.lisp
  expects, an assembler written apart from riscv-opcodes. Likewise
  `--triple=mipsel -mcpu=mips1` and `--triple=mips64el -mcpu=r5900` for the
  MIPS words of tests/isa/mips/enc.lisp, enc1.lisp, gte.lisp and eeenc.lisp,
  apart from binutils (the R5900's MIPS III; movn/movz with `-mcpu=mips4`,
  which LLVM's r5900 does not enable). LLVM's r5900 has MIPS III but not the
  EE's own instructions: those are checked against [PCSX2]'s decode tables;
  its mips1 has no rfe, cfc2, ctc2, bc2f, bc2t: those are checked against
  [PSXSPX]'s encoding table.

## Measurements

- **[GT1030]** Costs and limits measured on, or reported by, the author's
  NVIDIA GT 1030: the gt1030 cost model ([UCAS]) and the device limits and
  format support from `vulkaninfo --json` at build time
  (`XSPE_VK_LIMITS=device`).
- **[RTX4090]** Costs measured on an NVIDIA GeForce RTX 4090 (AD102, sm_89;
  driver 621.01, Windows 11, SM clock 2775 MHz) by ucas's GT 1030 corpus,
  2026-12-01: the rtx4090 cost model ([UCAS], `tests/rtx4090`).
- **[GA104]** Costs measured on an NVIDIA GeForce RTX 3060 Ti (GA104, sm_86;
  driver 620.70.06) by ucas's GT 1030 corpus, 2026-11-16: the ga104 cost
  model ([UCAS], `tests/ga104`).
- **[VANGOGH]** Costs measured on the Steam Deck's AMD Custom GPU 0932
  (VanGogh, gfx10.3 / RDNA2; RADV, Mesa 26.x) by ucas's GT 1030 corpus,
  2026-11-16, the mean of two runs: the vangogh cost model ([UCAS],
  `tests/vangogh`).
