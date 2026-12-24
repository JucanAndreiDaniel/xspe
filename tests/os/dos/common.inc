/* SPDX-License-Identifier: GPL-3.0-or-later */
/* what the test programs of os_dos share: printing through DOS */
.macro print label
	movw $\label, %dx
	dos_puts
.endm
/* AX as four hex digits and a new line */
.macro hex_routine
hex:	pushw %ax
	pushw %bx
	pushw %cx
	pushw %dx
	movw %ax, %bx
	movw $4, %cx
1:	rolw $4, %bx
	movb %bl, %dl
	andb $15, %dl
	addb $'0', %dl
	cmpb $'9', %dl
	jbe 2f
	addb $7, %dl
2:	dos_char_out
	decw %cx
	jnz 1b
	movb $10, %dl
	dos_char_out
	popw %dx
	popw %cx
	popw %bx
	popw %ax
	ret
.endm
