/* cpm.S - calls CALL 5, which src/os/dos refuses by name. SPDX-License-Identifier: GPL-3.0-or-later */
	.code16
	.text
	movb $2, %cl
	movb $'?', %dl
	movw $5, %ax
	call *%ax
	ret
