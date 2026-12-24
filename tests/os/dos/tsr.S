/* tsr.S - stays resident with a handler of vector 61h (INT 27h). SPDX-License-Identifier: GPL-3.0-or-later */
	.code16
	.text
	.include "dosfn.inc"
start:
	movw $handler, %dx
	movb $0x61, %al
	dos_set_vector
	movw $(resident_end - start + 0x100), %dx
	int $0x27
handler:
	pushw %ax
	pushw %dx
	pushw %ds
	pushw %cs
	popw %ds
	movw $text, %dx
	dos_puts
	popw %ds
	popw %dx
	popw %ax
	iret
text:	.ascii "from the resident handler\r\n$"
resident_end:
