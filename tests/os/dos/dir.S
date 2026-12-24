/* dir.S - the .COM of os_dos for directories and searches; each result printed. SPDX-License-Identifier: GPL-3.0-or-later */
	.code16
	.text
	.include "dosfn.inc"
	.include "common.inc"
	.set dta1, 0x2000		/* past the program: a .COM owns its segment */
	.set dta2, 0x2100
	.set cwd, 0x2200

.macro path_call function, name
	movw $\name, %dx
	\function
	call result
.endm
.macro search spec, attributes
	movw $\spec, %dx
	movw $\attributes, %cx
	call list
.endm

start:
	movw $stack_top, %sp

	/* directories: made, made again, entered, asked for */
	path_call dos_mkdir, sub_lower
	path_call dos_mkdir, sub_name		/* there: 5 */
	path_call dos_mkdir, orphan		/* no parent: 3 */
	path_call dos_chdir, nowhere		/* 3 */
	path_call dos_chdir, up			/* above the root: 3 */
	path_call dos_chdir, sub_name
	call where
	path_call dos_mkdir, deep_name
	path_call dos_chdir, deep_name
	call where
	path_call dos_chdir, two_up
	call where
	path_call dos_chdir, sub_path
	path_call dos_rmdir, deep_name

	/* files relative to it, made out of order; one by its way up */
	movw $b_name, %dx
	call make
	movw $a_name, %dx
	call make
	movw $c_name, %dx
	call make
	movb $0, %al
	movw $outside, %dx
	dos_open
	call result

	movw $dta1, %dx
	dos_set_dta
	search all, 0x10		/* . .. and the files, by name */
	search all, 0
	search nothing, 0		/* 18 */
	search no_dir, 0		/* 3 */
	search from_root, 0		/* the root's .COM files */
	search by_name, 0x10

	/* two searches, one inside the other */
	movw $all, %dx
	movw $0, %cx
	dos_find_first
	jc fail
	call entry
	movw $dta2, %dx
	dos_set_dta
	movw $from_root, %dx
	dos_find_first
	jc fail
	call entry
	movw $dta1, %dx
	dos_set_dta
	dos_find_next
	jc fail
	call entry

	/* each deleted as it is found: none is missed */
	movw $texts, %dx
	movw $0, %cx
	dos_find_first
1:	jc 2f
	call entry
	movw $dta1 + 30, %dx
	dos_unlink
	jc fail
	dos_find_next
	jmp 1b
2:	call hex

	/* the FCB's search, of the current directory */
	movw $dta2, %dx
	dos_set_dta
	movw $fcb, %dx
	dos_fcb_find_first
	call fcb_entry
	movw $fcb, %dx
	dos_fcb_find_next
	movb $0, %ah
	call hex			/* FF */
	movw $xfcb, %dx			/* an extended FCB, directories too */
	dos_fcb_find_first
1:	cmpb $0, %al
	jne 2f
	movw $dta2 + 8, %si
	call name11
	movb dta2 + 6, %al
	movb $0, %ah
	call hex
	movw $xfcb, %dx
	dos_fcb_find_next
	jmp 1b
2:
	/* removing */
	path_call dos_rmdir, sub_path		/* the current one: 16 */
	path_call dos_chdir, up
	call where
	path_call dos_rmdir, sub_name		/* not empty: 5 */
	path_call dos_unlink, c_path
	path_call dos_rmdir, sub_name
	path_call dos_chdir, sub_name		/* 3 */
	path_call dos_rmdir, root		/* 5 */
	movw $0x4C00, %ax
	int $0x21
fail:	call hex
	movb $1, %al
	dos_exit

/* 0, or the error */
result:	jc 1f
	xorw %ax, %ax
1:	call hex
	ret

where:	movb $0, %dl
	movw $cwd, %si
	dos_get_dir
	movb $'\\', %dl
	dos_char_out
	jmp puts0

make:	movw $0, %cx			/* the file at DX, of 3 bytes */
	dos_create
	jc fail
	movw %ax, %bx
	movw $3, %cx
	dos_write
	jc fail
	dos_close
	jc fail
	ret

/* every entry of the search of DX with attributes CX, then what ended it */
list:	dos_find_first
1:	jc 2f
	call entry
	dos_find_next
	jmp 1b
2:	call hex
	ret

/* the DTA's entry: the name, then attributes * 256 + size */
entry:	pushw %si
	pushw %bx
	movb $0x2F, %ah			/* (the DTA: dta1 or dta2) */
	int $0x21
	movw %bx, %si
	movb %es:21(%bx), %ah
	movb %es:26(%bx), %al
	addw $30, %si
	pushw %ax
	call puts0
	popw %ax
	call hex
	popw %bx
	popw %si
	ret

/* DTA's unopened FCB at dta2: drive, name, attributes, size */
fcb_entry:
	movb $0, %ah
	call hex
	movb dta2, %al
	movb $0, %ah
	call hex
	movw $dta2 + 1, %si
	call name11
	movb dta2 + 29, %al
	movb dta2 + 12, %ah
	call hex
	ret

name11:	movw $11, %cx
1:	movb (%si), %dl
	dos_char_out
	incw %si
	decw %cx
	jnz 1b
	movb $10, %dl
	dos_char_out
	ret

puts0:	movb (%si), %dl
	testb %dl, %dl
	jz 1f
	dos_char_out
	incw %si
	jmp puts0
1:	movb $10, %dl
	dos_char_out
	ret
	hex_routine

sub_lower:	.asciz "sub"
sub_name:	.asciz "C:\\SUB"
sub_path:	.asciz "\\SUB"
orphan:		.asciz "NONE\\X"
nowhere:	.asciz "NONE"
up:		.asciz ".."
two_up:		.asciz "..\\.."
deep_name:	.asciz "DEEP"
b_name:		.asciz "B.TXT"
a_name:		.asciz "a.txt"
c_name:		.asciz "C.DAT"
c_path:		.asciz "SUB/C.DAT"
outside:	.asciz "..\\MAIN.COM"
all:		.asciz "*.*"
nothing:	.asciz "Q*.*"
no_dir:		.asciz "NONE\\*.*"
from_root:	.asciz "\\*.com"
by_name:	.asciz "C:\\SUB\\A.TXT"
texts:		.asciz "*.TXT"
root:		.asciz "\\"
fcb:		.byte 0
		.ascii "???????????"
		.zero 25
xfcb:		.byte 0xFF, 0, 0, 0, 0, 0, 0x10
		.byte 3
		.ascii "???????????"
		.zero 25
	.p2align 1
		.zero 512
stack_top:
