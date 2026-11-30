;; MIPS -> MIPS: the R5900 as its own host (the identity) and as the host of
;; the R3000A (the PS1's code on the PS2's EE); every covering checked
;; against the guest instruction on random inputs (src/isel/mipsmips.lisp)
(in-package :isel)
(print-mips-mips 'isa.mips::r5900 'isa.mips::r5900 50)
(print-mips-mips 'isa.mips::r3000a 'isa.mips::r5900 50)
