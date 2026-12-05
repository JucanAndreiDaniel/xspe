;; Two views of the same pages of the wide space (src/sys/horizon/alias.lisp), the hle mode's map of a shared
;; memory: evaluated (horizon_alias, the reference) and lowered to C on the unix resolute (lower_horizon_alias,
;; a memory with no file behind it mapped at both places). Both print the same.
(in-package :sys.horizon)

(defun show (what v)
  (declare (type (unsigned-byte 64) v))
  (host-write-string what)
  (host-write-string " ")
  (host-write-hex v 8)
  (host-newline))

(define-entry main "main" ()
  (host-wmem-reserve 39)
  ;; the bytes at FROM before the alias stay, and TO shows them
  (ww32 #x7FF0000010 #xCAFEF00D)
  (ww32 #x10000010 #x11111111)
  (host-wmem-alias #x10000000 #x7FF0000000 #x2000)
  (show "to shows from's word" (wr32 #x10000010))
  ;; a write at either shows at both, on each page
  (ww32 #x10001FFC #x12345678)
  (show "from shows to's write" (wr32 #x7FF0001FFC))
  (ww32 #x7FF0000020 #xABCD1234)
  (show "to shows from's write" (wr32 #x10000020))
  ;; the page past the range is TO's own
  (ww32 #x10002000 #x55555555)
  (show "from's page past the range" (wr32 #x7FF0002000))
  ;; the alias goes: TO reads zero, FROM keeps its bytes
  (host-wmem-unalias #x10000000 #x2000)
  (show "to after the unalias" (wr32 #x10000010))
  (show "from after the unalias" (wr32 #x7FF0001FFC))
  (ww32 #x10000020 #x99999999)
  (show "from after a write at the old to" (wr32 #x7FF0000020))
  ;; a second alias of the same pages at another place, of a larger range: the first pages keep their bytes
  (host-wmem-alias #x20000000 #x7FF0000000 #x3000)
  (show "a second alias of more pages" (wr32 #x20000010))
  (ww32 #x20002004 #x77777777)
  (show "its third page" (wr32 #x7FF0002004))
  (host-wmem-unalias #x20000000 #x3000))

#-ctil (main)
