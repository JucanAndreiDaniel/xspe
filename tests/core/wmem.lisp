;; The wide space (src/core/mem.lisp): 64-bit addresses in a sparse space
;; of 2^39 bytes, little-endian, apart from the flat 4 GiB. Evaluated
;; (core_wmem) and lowered to C on the unix resolute (lower_wmem): both
;; print the same.
(in-package :core)

(defun show (what v digits)
  (declare (type (unsigned-byte 64) v) (type (unsigned-byte 8) digits))
  (host-write-string what)
  (host-write-string " ")
  (host-write-hex v digits)
  (host-newline))

(define-entry main "main" ()
  (host-wmem-reserve 39)
  ;; the last doubleword of the space, and one far from it
  (wmem-write 64 #x7FFFFFFFF8 #x0123456789ABCDEF)
  (wmem-write 32 #x0012345670 #xCAFEF00D)
  (show "top64" (wmem-read 64 #x7FFFFFFFF8) 16)
  (show "top8" (wmem-read 8 #x7FFFFFFFF8) 2)
  (show "top16 at +6" (wmem-read 16 #x7FFFFFFFFE) 4)
  (show "low32" (wmem-read 32 #x0012345670) 8)
  ;; an access in big-endian order is swapped
  (show "low32 be" (wmem-read 32 #x0012345670 :be) 8)
  (wmem-write 16 #x0012345674 #x1234 :be)
  (show "be16 bytes" (wmem-read 16 #x0012345674) 4)
  ;; 128 bits: the low doubleword first
  (wmem-write 128 #x4000000000 #x00112233445566778899AABBCCDDEEFF)
  (show "128 low" (wmem-read 64 #x4000000000) 16)
  (show "128 high" (wmem-read 64 #x4000000008) 16)
  (show "128 back high" (ldb (byte 64 64) (wmem-read 128 #x4000000000)) 16)
  ;; untouched memory reads zero; the flat space is another memory
  (show "untouched" (wmem-read 64 #x5555555000) 16)
  (mem-write 32 #x12345670 #x11111111)
  (show "wide after a flat write" (wmem-read 32 #x0012345670) 8))

#-ctil (main)
