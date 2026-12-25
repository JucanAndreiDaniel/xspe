/* linux_rt.ld - static-PIE layout at vaddr 0 for freestanding Linux cbcaot_exe (X1).
 * elfexe.lisp slides the runtime above the image (at least 0x70000000), applies its R_*_RELATIVE
 * relocations, and strips PT_DYNAMIC so the output is a static ET_EXEC with no dynamic loader.
 * Works identically with GNU ld, LLD, and gold without needing -Ttext-segment or --image-base.
 * SPDX-License-Identifier: GPL-3.0-or-later */
ENTRY(_start)
PHDRS
{
	text PT_LOAD FILEHDR PHDRS FLAGS(5); /* PF_R | PF_X */
	data PT_LOAD FLAGS(6);               /* PF_R | PF_W */
	dynamic PT_DYNAMIC FLAGS(6);         /* PF_R | PF_W */
	stack PT_GNU_STACK FLAGS(6);         /* PF_R | PF_W (non-executable stack) */
}
SECTIONS
{
	. = 0 + SIZEOF_HEADERS;
	.text : {
		*(.text .text.*)
		*(.rodata .rodata.*)
	} :text
	.rela.dyn : { *(.rela.dyn .rela.*) } :text
	.dynsym : { *(.dynsym) } :text
	.dynstr : { *(.dynstr) } :text
	.hash : { *(.hash) } :text
	.gnu.hash : { *(.gnu.hash) } :text
	. = ALIGN(0x4000);
	.dynamic : { *(.dynamic) } :data :dynamic
	.data.rel.ro : { *(.data.rel.ro .data.rel.ro.*) } :data
	.got : { *(.got .got.plt) } :data
	.data : {
		*(.data .data.*)
	} :data
	.bss : {
		*(.bss .bss.*)
		*(COMMON)
	} :data
	/DISCARD/ : {
		*(.eh_frame .eh_frame_hdr .note.* .comment)
	}
}
