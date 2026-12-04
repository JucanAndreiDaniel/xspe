;;;; mipsi386m.lisp - the VR4300 on IA-32: the host register map.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The first half of the VR4300 -> IA-32 pair (the glue is mipsi386.lisp):
;;;; the register map must be known before emit.lisp loads. IA-32 has 7
;;;; registers (regmap.lisp): EBP holds the state struct (src/isa/mips/
;;;; state.lisp), ESI EDI the block's hot guest registers, EAX ECX EDX EBX
;;;; the plans' temporaries (EAX ECX EDX are what a cdecl call may
;;;; clobber). Four temporaries: a 64-bit compare (SLT, SLTU) holds four
;;;; 32-bit values at once. The temporaries are the four registers with an
;;;; 8-bit low part, which SETcc writes (ESI and EDI have none). There is
;;;; no membase: a load from RDRAM adds guest memory's host address as a
;;;; displacement (mipsi386.lisp, REC-EMIT-LOAD).
;;;;
;;;; A guest GPR is 64 bits; the plans hold it as two halves of 32 bits
;;;; (src/isel/mipsi386.lisp): GPR numbers 0-31 the low halves, 32-63 the
;;;; high ones, each a 32-bit word of the state's 64-bit slot (:gprs 64,
;;;; :gpr-bits 32). The pc, npc and nnpc are 32-bit words (an HLE build);
;;;; :npc-step 4: between two instructions that do not branch, npc is the
;;;; pc + 4 and nnpc the pc + 8 (the delay slot's bookkeeping, exec.lisp).
;;;;
;;;; :slot-bits 16: the block table has 65536 slots (1.3 MiB, block.lisp),
;;;; for a 16 MiB i486 (optn64's target: the N64's 4 MiB RDRAM, its caches
;;;; and the emulator); at most 32768 blocks before every block is dropped.

(in-package :rec)

(define-regmap :vr4300
    ((:host :i386)
     (:context ebp)
     (:gpr-alias esi edi)
     (:scratch eax ecx edx ebx)
     (:gpr-bits 32)
     (:pc-bits 32)
     (:gprs 64)
     (:npc-step 4)
     (:slot-bits 16)))
