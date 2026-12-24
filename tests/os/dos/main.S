/* main.S - the .COM of os_dos: DOS's calls, one after another, each result printed. SPDX-License-Identifier: GPL-3.0-or-later */
	.code16
	.text
	.include "dosfn.inc"
	.include "common.inc"
start:
	movw $stack_top, %sp
	/* a child needs memory: give back all but this program's */
	movw $((stack_top - start + 0x100 + 15) >> 4), %bx
	dos_resize
	jc fail
	dos_get_version
	call hex
	print hello
	movw $1, %bx
	movw $handle_len, %cx
	movw $handle_text, %dx
	dos_write
	call hex		/* the count */

	/* a file: create, write, seek, read back, close */
	movw $0, %cx
	movw $file_name, %dx
	dos_create
	jc fail
	movw %ax, %si
	movw %ax, %bx
	movw $file_len, %cx
	movw $file_text, %dx
	dos_write
	movw %si, %bx
	movw $0, %cx
	movw $6, %dx
	movb $0, %al
	dos_seek
	call hex
	movw %si, %bx
	movw $64, %cx
	movw $buffer, %dx
	dos_read
	movw %ax, %cx
	movw $1, %bx
	movw $buffer, %dx
	dos_write
	movw %si, %bx
	movb $0, %al
	dos_ioctl
	movw %dx, %ax
	call hex
	movw %si, %bx
	dos_dup
	movw %ax, %di
	movw %si, %bx
	dos_close
	movw %di, %bx
	dos_close
	movw %si, %bx
	dos_close		/* closed: error 6 */
	call hex

	/* a file that is not there */
	movb $0, %al
	movw $no_name, %dx
	dos_open
	jnc fail
	call hex

	/* a vector of our own, and INT 21h taken over and chained to what was there */
	movw $handler, %dx
	movb $0x60, %al
	dos_set_vector
	int $0x60
	movb $0x21, %al
	dos_get_vector
	movw %bx, old21
	movw %es, old21 + 2
	movw $spy, %dx
	movb $0x21, %al
	dos_set_vector
	movb $'x', %dl
	dos_char_out
	movw old21, %dx
	pushw %ds
	movw old21 + 2, %ax
	movw %ax, %ds
	movb $0x21, %al
	dos_set_vector
	popw %ds
	movb spied, %al
	movb $0, %ah
	call hex

	/* memory: too much, then some, resized, freed twice */
	movw $0xFFFF, %bx
	dos_alloc
	jnc fail
	call hex
	movw $16, %bx
	dos_alloc
	jc fail
	movw %ax, %es
	movw $32, %bx
	dos_resize
	jc fail
	dos_free
	jc fail
	movw $1, %ax
	movw %ax, %es
	dos_free		/* no block there: error 9 */
	call hex
	pushw %ds
	popw %es

	/* an FCB: parse a name, create, two records by block, open, sizes and reads */
	movw $fcb_line, %si
	movw $fcb, %di
	movb $1, %al
	dos_parse_name
	movb $0, %ah
	call hex
	movw $fcb, %dx
	dos_fcb_create
	movw $records, %dx
	dos_set_dta
	movw $4, fcb + 14	/* the record size */
	movw $fcb, %dx
	movw $3, %cx
	dos_fcb_block_write
	movb $0, %ah
	call hex
	movw $fcb, %dx
	dos_fcb_close
	movw $fcb, %dx
	dos_fcb_open
	movw fcb + 16, %ax	/* 12 bytes */
	call hex
	movw $5, fcb + 14
	movw $0, fcb + 33	/* the block write left the random record at 3 */
	movw $buffer, %dx
	dos_set_dta
	movw $fcb, %dx
	movw $3, %cx
	dos_fcb_block_read	/* two records and a part: AL 3, CX 3 */
	movb $0, %ah
	call hex
	movw %cx, %ax
	call hex
	movb $0, buffer + 15
	movw $buffer, %si
	call puts0
	movw $fcb, %dx
	dos_fcb_seq_read	/* the end: AL 1 */
	movb $0, %ah
	call hex
	movw $fcb, %dx
	dos_fcb_close

	/* a child: an EXE with a relocation, its arguments and environment */
	movw %cs, param + 4
	movw %cs, param + 8
	movw %cs, param + 12
	movw $child_name, %dx
	movw $param, %bx
	movb $0, %al
	dos_exec
	jc fail
	dos_wait
	call hex
	dos_wait		/* read once */
	call hex

	/* a program that stays, and its vector */
	movw $tsr_name, %dx
	movw $param, %bx
	movb $0, %al
	dos_exec
	jc fail
	dos_wait
	call hex
	int $0x61
	/* a program that calls CP/M's entry, which is refused */
	movw $cpm_name, %dx
	movw $param, %bx
	movb $0, %al
	dos_exec
	jc fail
	dos_wait
	call hex

	/* a function that is not served */
	movw $child_name, %dx
	movb $0x36, %ah
	int $0x21
	jnc fail
	call hex

	/* a typed line, with a backspace */
	movb $0x0A, %al
	movw $line, %dx
	dos_in_flush
	movb $10, %dl
	dos_char_out
	movb line + 1, %al
	movb $0, %ah
	call hex
	dos_get_date
	movb $0, %ah
	call hex		/* the weekday */
	movw %dx, %ax
	call hex
	dos_get_time
	movw %cx, %ax
	call hex
	/* a handle read of the console: a line with its CR and LF */
	movw $0, %bx
	movw $64, %cx
	movw $buffer, %dx
	dos_read
	call hex

	/* last fit, and an overlay: an image at a segment, relocated by a factor, not run */
	movw $2, %bx
	movb $1, %al
	dos_alloc_strategy
	movw $64, %bx
	dos_alloc
	jc fail
	movw %ax, overlay
	call hex
	movw $child_name, %dx
	movw $overlay, %bx
	movb $3, %al
	dos_exec
	jc fail
	pushw %es
	movw overlay, %ax
	movw %ax, %es
	movw %es:1, %ax		/* the relocated word: 0009h as linked */
	popw %es
	call hex
	movw $0x4C07, %ax
	int $0x21
fail:	call hex
	print failed
	movb $1, %al
	dos_exit

handler:
	pushw %ax
	pushw %dx
	movb $'v', %dl
	dos_char_out
	movb $10, %dl
	dos_char_out
	popw %dx
	popw %ax
	iret
spy:	incb %cs:spied
	ljmpw *%cs:old21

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

hello:		.ascii "hello from a .COM\r\n$"
failed:		.ascii "FAILED\r\n$"
handle_text:	.ascii "through handle 1\r\n"
	.set handle_len, . - handle_text
file_name:	.asciz "A.TXT"
file_text:	.ascii "hello file\r\n"
	.set file_len, . - file_text
no_name:	.asciz "C:\\NONE.TXT"
child_name:	.asciz "CHILD.EXE"
tsr_name:	.asciz "TSR.COM"
cpm_name:	.asciz "CPM.COM"
fcb_line:	.asciz "  b.dat rest"
overlay:	.word 0, 0x100
records:	.ascii "abcdefghijkl"
param:		.word 0, tail, 0, 0x5C, 0, 0x6C, 0
tail:		.byte 3
		.ascii " hi\r"
line:		.byte 16, 0
		.zero 18
old21:		.word 0, 0
spied:		.byte 0
fcb:		.zero 37
buffer:		.zero 80
	.align 16
	.zero 256
stack_top:
