;; SELF containers of the test executable, encrypted here with the real key
;; tables: every variant must give back the ELF byte for byte
(in-package :sys.ps3.loader)

(defconstant elf-at #x50000000)
(defconstant self-at #x51000000)
(defparameter *elf-size* (make-test-elf elf-at))
(defparameter *elf-octets* (peek-octets elf-at *elf-size*))

(defun try-self (label want &rest options)
  (stage-reset)
  (let* ((n (apply #'make-test-self elf-at self-at options))
         (r (self-to-elf self-at n)))
    (if (< r 0)
        (check label r want)
        (check label (and (= r *elf-size*) (equal (peek-octets *self-elf* r) *elf-octets*)) want))))

;; the .rap transform against a vector computed with RPCS3's formulation of it
(poke-hex #x10000 "101112131415161718191a1b1c1d1e1f")
(rap-to-klicensee #x10000)
(check "rap to klicensee" (peek-hex #x10000 16) "5e4091e8993c2fba48deda9c6523c206")

(defparameter *npdrm-revision* (aref *npdrm-rev* 3))
(setf (gethash *test-content-id* *ref-licenses*) (cons 1 (hex-octets "101112131415161718191a1b1c1d1e1f")))

(try-self "app" t)
(try-self "app zlib" t :compress t)
(try-self "app older revision" t :revision (aref *app-rev* 5))
(try-self "debug zlib" t :debug t :compress t)
;; a segment that does not inflate (its Adler-32 one bit off): the loader names it and stops
(stage-reset)
(let* ((n (make-test-self elf-at self-at :debug t :compress t))
       (segext (+ self-at (guest-ref self-ext-header segext (+ self-at #x20))))
       (se (loop for i from 0 for e = (+ segext (* i (guest-sizeof self-segext)))
                 when (/= (guest-ref self-segext size e) 0) return e))
       (end (+ self-at (guest-ref self-segext offset se) (guest-ref self-segext size se) -1)))
  (mem-write 8 end (logxor (mem-read 8 end) 1))
  (check "debug zlib, a corrupt segment" (self-to-elf self-at n) ldr-e-inflate))
(try-self "npdrm free" t :type 8 :revision *npdrm-revision* :license 3)
(try-self "npdrm rap" t :type 8 :revision *npdrm-revision* :license 2
          :klicensee (hex-octets "5e4091e8993c2fba48deda9c6523c206"))
(try-self "npdrm wrong klicensee" ldr-e-decrypt :type 8 :revision *npdrm-revision* :license 2
          :klicensee (hex-octets "00000000000000000000000000000000"))
(try-self "no such revision" ldr-e-nokey :revision #x7FFF)
(clrhash *ref-licenses*)
(try-self "npdrm no license" ldr-e-nokey :type 8 :revision *npdrm-revision* :license 2
          :klicensee (hex-octets "5e4091e8993c2fba48deda9c6523c206"))

;; corrupted metadata info: byte 0 breaks the padding after it, byte 3
;; only the key (then the headers decrypt to garbage)
(defun try-corrupt (label byte)
  (stage-reset)
  (let* ((n (make-test-self elf-at self-at))
         (ea (+ self-at (mem-read 32 (+ self-at 12)) #x20 byte)))
    (mem-write 8 ea (logxor #x5A (mem-read 8 ea)))
    (check label (self-to-elf self-at n) ldr-e-decrypt)))
(try-corrupt "corrupt metadata pad" 0)
(try-corrupt "corrupt metadata key" 3)

;; boot the compressed SELF and run it to its exit
(let ((n (make-test-self elf-at self-at :compress t)))
  (ref-host-file-put "/test/EBOOT.BIN" (peek-octets self-at n)))
(defparameter *cpu* (make-ppu))
(check "boot" (ldr-boot-literal *cpu* "/test/EBOOT.BIN") 0)
(ldr-run *cpu* 1000) (ldr-run *cpu* 1000) (ldr-run *cpu* 1000)
(check "exit" (list *run-stop* (aref (ppu-gpr *cpu*) 31)) (list run-exit 5))
