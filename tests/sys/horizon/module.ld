/* SPDX-License-Identifier: GPL-3.0-or-later
   The layout of a Switch module (Switchbrew "NSO", "NRO"): text from 0, then
   read only data, then data and BSS, each a PT_LOAD on a page boundary, in
   that order, as nxpack.c lays them out. */
PHDRS { text PT_LOAD FLAGS(5); ro PT_LOAD FLAGS(4); data PT_LOAD FLAGS(6); dyn PT_DYNAMIC FLAGS(6); }
SECTIONS {
  . = 0;
  .text : { *(.text.crt0) *(.text .text.*) } :text
  .plt : { *(.plt) } :text
  . = ALIGN(0x1000);
  .rodata : { *(.rodata .rodata.*) } :ro
  .dynsym : { *(.dynsym) } :ro
  .dynstr : { *(.dynstr) } :ro
  .hash : { *(.hash) } :ro
  .gnu.hash : { *(.gnu.hash) } :ro
  .rela.dyn : { *(.rela.dyn) } :ro
  .relr.dyn : { *(.relr.dyn) } :ro
  .rela.plt : { *(.rela.plt) } :ro
  . = ALIGN(0x1000);
  .data : { *(.data .data.*) } :data
  .dynamic : { *(.dynamic) } :data :dyn
  .got : { *(.got) } :data
  .got.plt : { *(.got.plt) } :data
  .bss : { __bss_start = .; *(.bss .bss.*) *(COMMON) _end = .; } :data
  /DISCARD/ : { *(.eh_frame*) *(.comment) *(.note*) *(.ARM.*) }
}
