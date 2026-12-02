;;;; ls.lisp - SPU quadword loads and stores.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Every load and store moves one aligned quadword: the effective address
;;;; is masked with 0x3FFF0 (the LSLR and the 16-byte alignment), so the low
;;;; four bits are ignored and the address wraps around the local store.
;;;; Displacements: I10 counts quadwords, I16 counts words.

(in-package :isa.spu)

(defconstant +spu-qmask+ #x3FFF0)

(defspu lqd :ri10 #x34 (rt (q i10) ra)
  (set-reg gpr rt (ls-read 128 (logand (+ (slot32 ra) (ash (sext 10 i10) 4)) +spu-qmask+))))
(defspu lqx :rr #x1c4 (rt ra rb)
  (set-reg gpr rt (ls-read 128 (logand (+ (slot32 ra) (slot32 rb)) +spu-qmask+))))
(defspu lqa :ri16 #x061 (rt (abs i16))
  (set-reg gpr rt (ls-read 128 (logand (ash (sext 16 i16) 2) +spu-qmask+))))
(defspu lqr :ri16 #x067 (rt (rel i16))
  (set-reg gpr rt (ls-read 128 (logand (pc-rel (ash (sext 16 i16) 2)) +spu-qmask+))))

(defspu stqd :ri10 #x24 (rt (q i10) ra)
  (ls-write 128 (logand (+ (slot32 ra) (ash (sext 10 i10) 4)) +spu-qmask+) (reg gpr rt)))
(defspu stqx :rr #x144 (rt ra rb)
  (ls-write 128 (logand (+ (slot32 ra) (slot32 rb)) +spu-qmask+) (reg gpr rt)))
(defspu stqa :ri16 #x041 (rt (abs i16))
  (ls-write 128 (logand (ash (sext 16 i16) 2) +spu-qmask+) (reg gpr rt)))
(defspu stqr :ri16 #x047 (rt (rel i16))
  (ls-write 128 (logand (pc-rel (ash (sext 16 i16) 2)) +spu-qmask+) (reg gpr rt)))
