/* nro.ld - a Switch NRO of the kit: the layout the homebrew loader maps [SWITCHBREW] (src/os/horizon/loader/nro.lisp
 * reads it). SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The file is the memory image from 0: text (with the header), rodata, data, each whole pages; bss follows. The
 * linker makes a position-independent ELF, and llvm-objcopy -O binary writes the image from it.
 */
ENTRY(_start)

PHDRS
{
	text PT_LOAD FLAGS(5);
	rodata PT_LOAD FLAGS(4);
	data PT_LOAD FLAGS(6);
	dynamic PT_DYNAMIC FLAGS(6);
	tls PT_TLS;
}

SECTIONS
{
	. = 0;
	__nro_start = .;
	.text : {
		KEEP(*(.text.nro_start))
		/* the header [SWITCHBREW] ("NRO"): the offset of MOD0, 8 bytes unused, "NRO0", version, size,
		   flags, the three segments' offsets and sizes, the bss's size, then zeros to 0x80 */
		LONG(__mod0 - __nro_start)
		LONG(0) LONG(0)
		LONG(0x304F524E)
		LONG(0)
		LONG(__nro_data_end - __nro_start)
		LONG(0)
		LONG(0) LONG(__nro_text_end - __nro_start)
		LONG(__nro_text_end - __nro_start) LONG(__nro_ro_end - __nro_text_end)
		LONG(__nro_ro_end - __nro_start) LONG(__nro_data_end - __nro_ro_end)
		LONG(__bss_end - __bss_start)
		. = 0x80;
		*(.text .text.*)
		. = ALIGN(0x1000);
	} :text =0
	__nro_text_end = .;

	.rodata : { *(.rodata .rodata.*) } :rodata
	.mod0 : ALIGN(4) {
		__mod0 = .;
		LONG(0x30444F4D) /* "MOD0" */
		LONG(__dynamic_start - __mod0)
		LONG(__bss_start - __mod0)
		LONG(__bss_end - __mod0)
		LONG(0)
		LONG(0)
		LONG(0)
		/* .tbss's size, for start.c: a word of its own, for a symbol that is a size has no address */
		__tbss_bytes = .;
		LONG(SIZEOF(.tbss))
	} :rodata
	.dynsym : { *(.dynsym) } :rodata
	.dynstr : { *(.dynstr) } :rodata
	.hash : { *(.hash) } :rodata
	.gnu.hash : { *(.gnu.hash) } :rodata
	.rela.dyn : {
		__rela_start = .;
		*(.rela.*)
		__rela_end = .;
	} :rodata
	. = ALIGN(0x1000);
	__nro_ro_end = .;

	.data.rel.ro : { *(.data.rel.ro .data.rel.ro.*) } :data
	.tdata : ALIGN(16) { __tdata_start = .; *(.tdata .tdata.*) __tdata_end = .; } :data :tls
	.tbss : ALIGN(16) { *(.tbss .tbss.* .tcommon) } :data :tls
	.init_array : {
		__init_array_start = .;
		KEEP(*(SORT_BY_INIT_PRIORITY(.init_array.*)))
		KEEP(*(.init_array))
		__init_array_end = .;
	} :data
	.dynamic : { __dynamic_start = .; *(.dynamic) } :data :dynamic
	.got : { *(.got .got.plt) } :data
	.data : {
		*(.data .data.*)
		. = ALIGN(0x1000);
	} :data
	__nro_data_end = .;

	.bss : {
		__bss_start = .;
		*(.bss .bss.*) *(COMMON)
		/* the main thread's thread-local block, at its size (start.c, hz_tls_bytes) */
		. = ALIGN(16);
		__tls_main = .;
		. += 16 + ALIGN(SIZEOF(.tdata), 16) + SIZEOF(.tbss);
		. = ALIGN(0x1000);
		__bss_end = .;
	} :data

	/* start.c puts the variables 16 bytes past the thread pointer: a larger alignment would move them */
	ASSERT(ALIGNOF(.tdata) <= 16 && ALIGNOF(.tbss) <= 16, "a thread-local variable is aligned past 16 bytes")

	/DISCARD/ : { *(.interp) *(.eh_frame .eh_frame_hdr) *(.note.*) *(.comment) }
}
