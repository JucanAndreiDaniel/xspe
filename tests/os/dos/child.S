/* child.S - the MZ .EXE of os_dos: its header by hand, one relocation. SPDX-License-Identifier: GPL-3.0-or-later */
	.code16
	.text
	.include "dosfn.inc"
	.include "common.inc"
	.set HEAD, 48
header:
	.ascii "MZ"
	.word (end - header) % 512
	.word (end - header + 511) / 512
	.word 1			/* relocations */
	.word HEAD / 16		/* the header's paragraphs */
	.word 16		/* minimum extra: the stack */
	.word 0xFFFF
	.word (stack - image) / 16
	.word 256
	.word 0			/* checksum */
	.word 0			/* IP */
	.word 0			/* CS */
	.word reloc - header
	.word 0
	.zero 4
reloc:	.word fixup + 1 - image, 0
	.zero HEAD - (. - header)
image:
fixup:	movw $((data - image) >> 4), %ax	/* relocated by the load segment */
	movw %ax, %ds
	movw $(greet - data), %dx
	dos_puts
	/* the command tail, from the PSP (ES) */
	movb %es:0x80, %cl
	movw $0x81, %si
1:	movb %es:(%si), %dl
	dos_char_out
	incw %si
	decb %cl
	jnz 1b
	movb $10, %dl
	dos_char_out
	/* the environment: its strings, then the program's name after the count */
	movw %es:0x2C, %ax
	movw %ax, %es
	xorw %si, %si
2:	cmpb $0, %es:(%si)
	jz 4f
3:	movb %es:(%si), %dl
	incw %si
	testb %dl, %dl
	jz 5f
	dos_char_out
	jmp 3b
5:	movb $10, %dl
	dos_char_out
	jmp 2b
4:	addw $3, %si
6:	movb %es:(%si), %dl
	testb %dl, %dl
	jz 7f
	dos_char_out
	incw %si
	jmp 6b
7:	movb $10, %dl
	dos_char_out
	/* a file left open and memory left taken: the end frees both */
	movw $0, %cx
	movw $(name - data), %dx
	dos_create
	movw $1, %bx
	dos_alloc
	movb $42, %al
	dos_exit
	.zero 15
	.align 16
data:
greet:	.ascii "child EXE$"
name:	.asciz "LEFT.OPN"
	.align 16
stack:
end:
