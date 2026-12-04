;; test images built in guest memory: a small PPU executable (MAKE-TEST-ELF)
;; and SELF containers of it (MAKE-TEST-SELF), encrypted with the real key
;; tables (AES is symmetric: the ERK/RIV that decrypt also encrypt), and a
;; disc image (MAKE-TEST-ISO). Test code: full CL.

(in-package :sys.ps3.loader)

(defun w8 (ea v) (mem-write 8 ea v))
(defun w16 (ea v) (mem-write 16 ea v))
(defun w32 (ea v) (mem-write 32 ea v))
(defun w64 (ea v) (mem-write 64 ea v))
(defun align (x a) (* a (ceiling x a)))

;;; ---- the executable ----------------------------------------------------------------
;;; file 0x000 ehdr, 0x040 five program headers, 0x200 text (vaddr 0x10200),
;;; 0x300 data (vaddr 0x20000, 0x210 bytes in the file, 0x1000 in memory):
;;;   0x20000 entry OPD {main, toc 0x28000}
;;;   0x20010 FNIDs of sysPrxForUser: _sys_strlen, an unknown one, sys_process_exit
;;;   0x20020 their stub slots
;;;   0x20030 "sysPrxForUser"; 0x20040 "cellFooBar" (a library the HLE lacks)
;;;   0x20050 its FNID, 0x20054 its slot
;;;   0x20060 two libstub entries (0x2C each)
;;;   0x200C0 sys_process_param (PT 0x60000001); 0x200E0 the PRX param (0x60000002)
;;;   0x20110 the TLS image (PT_TLS: 16 bytes, 0x40 in memory); 0x20200 "hello"

(defparameter *test-unknown-nid* #x12345678)

(defun stub-code (slot)
  "the PPU import stub calling through SLOT"
  `((lis 12 ,(ash slot -16)) (lwz 12 ,(logand slot #xFFFF) 12) (std 2 40 1)
    (lwz 0 0 12) (lwz 2 4 12) (mtctr 0) (bctr)))

(defun test-program ()
  (append
   '(main
     (lis 3 2) (addi 3 3 #x200)            ; "hello"
     (bl strlen) (mr 31 3)                 ; r31 = 5
     (bl unknown) (bl foobar)              ; logged, return CELL_OK
     (lis 4 2) (lwz 30 #x110 4)            ; the TLS image's first word
     (ld 29 -28672 13)                     ; ... and the main thread's copy (r13 - 0x7000)
     (mr 3 31) (bl exit))
   '(strlen) (stub-code #x20020)
   '(unknown) (stub-code #x20024)
   '(exit) (stub-code #x20028)
   '(foobar) (stub-code #x20054)))

(defun put-phdr (ea type flags off vaddr filesz memsz)
  (w32 ea type) (w32 (+ ea 4) flags) (w64 (+ ea 8) off) (w64 (+ ea 16) vaddr)
  (w64 (+ ea 24) vaddr) (w64 (+ ea 32) filesz) (w64 (+ ea 40) memsz) (w64 (+ ea 48) #x10))

(defun make-test-elf (ea)
  "write the test executable at EA -> its size"
  (loop for i below #x510 do (w8 (+ ea i) 0))
  ;; header
  (w32 ea #x7F454C46) (w8 (+ ea 4) 2) (w8 (+ ea 5) 2) (w8 (+ ea 6) 1) (w8 (+ ea 7) #x66)
  (w16 (+ ea 16) 2) (w16 (+ ea 18) 21) (w32 (+ ea 20) 1) (w64 (+ ea 24) #x20000)
  (w64 (+ ea 32) #x40) (w64 (+ ea 40) 0) (w16 (+ ea 52) #x40) (w16 (+ ea 54) #x38)
  (w16 (+ ea 56) 5) (w16 (+ ea 58) #x40)
  (put-phdr (+ ea #x40) 1 5 #x200 #x10200 #x100 #x100)
  (put-phdr (+ ea #x78) 1 6 #x300 #x20000 #x210 #x1000)
  (put-phdr (+ ea #xB0) 7 4 #x410 #x20110 #x10 #x40)
  (put-phdr (+ ea #xE8) #x60000001 4 #x3C0 #x200C0 #x20 #x20)
  (put-phdr (+ ea #x120) #x60000002 4 #x3E0 #x200E0 #x28 #x28)
  ;; text
  (loop for w in (ppu-assemble (test-program) #x10200) for a from (+ ea #x200) by 4
        do (w32 a w))
  ;; data (file offset 0x300 = vaddr 0x20000)
  (let ((d (+ ea #x300)))
    (w32 d #x10200) (w32 (+ d 4) #x28000)
    (w32 (+ d #x10) (nid "_sys_strlen")) (w32 (+ d #x14) *test-unknown-nid*)
    (w32 (+ d #x18) (nid "sys_process_exit"))
    (poke-string (+ d #x30) "sysPrxForUser") (poke-string (+ d #x40) "cellFooBar")
    (w32 (+ d #x50) #xDEADBEEF)
    (flet ((lib (p name nfunc fnids fstubs)
             (w8 p #x2C) (w16 (+ p 2) 1) (w16 (+ p 4) 9) (w16 (+ p 6) nfunc)
             (w32 (+ p #x10) name) (w32 (+ p #x14) fnids) (w32 (+ p #x18) fstubs)))
      (lib (+ d #x60) #x20030 3 #x20010 #x20020)
      (lib (+ d #x8C) #x20040 1 #x20050 #x20054))
    ;; sys_process_param: size, magic, version, sdk, prio, stack 0x20 bytes
    ;; (under lv2's 4 KiB: its 64 KiB default), 1M pages
    (loop for v in (list #x20 #x13BCC5F6 #x330000 #x360001 1000 #x20 #x100000 0)
          for o from #xC0 by 4 do (w32 (+ d o) v))
    ;; sys_process_prx_param: libstubs at 0x20060..0x200B8
    (loop for v in (list #x28 #x1B434CEC 4 0 0 0 #x20060 #x200B8)
          for o from #xE0 by 4 do (w32 (+ d o) v))
    (poke-string (+ d #x110) "TLSDATA_12345678")
    (poke-string (+ d #x200) "hello"))
  #x510)

;;; ---- SELF containers ------------------------------------------------------------------

(defun zlib-stored (src n dst)
  "a zlib stream of the N bytes at SRC in one stored block at DST -> its size"
  (w8 dst #x78) (w8 (+ dst 1) #x01)
  (w8 (+ dst 2) 1) (w8 (+ dst 3) (ldb (byte 8 0) n)) (w8 (+ dst 4) (ldb (byte 8 8) n))
  (w8 (+ dst 5) (logxor #xFF (ldb (byte 8 0) n))) (w8 (+ dst 6) (logxor #xFF (ldb (byte 8 8) n)))
  (dotimes (i n) (w8 (+ dst 7 i) (mem-read 8 (+ src i))))
  (w32 (+ dst 7 n) (adler32 src n))
  (+ n 11))

(defparameter *test-content-id* "EP0000-NPEB00000_00-0000000000000001")

(defun make-test-self (elf out &key (type 4) (revision #x1C) compress debug (license 0)
                                    (klicensee nil))
  "a SELF of the ELF at ELF, written at OUT -> its size. TYPE 4 APP or 8
   NPDRM (LICENSE 2 local with KLICENSEE, the 16 key octets, or 3 free);
   COMPRESS stores the segments as zlib streams; DEBUG leaves it in the clear"
  (let* ((phnum (mem-read 16 (+ elf 56)))
         ;; the loaded segments and a PRX's relocations (0x700000A4) are sections
         (loads (loop for i below phnum
                      for ph = (+ elf #x40 (* i #x38))
                      when (and (member (mem-read 32 ph) '(1 #x700000A4)) (> (mem-read 64 (+ ph 32)) 0))
                        collect i))
         (nsec (length loads))
         (segext #x1F0) (supp (+ segext (* phnum #x20)))
         (supp-size (if (= type 8) #x90 0))
         (info (align (+ supp supp-size) 16))
         (headers (+ info #x40))
         (sections (+ headers #x20))
         (keys (+ sections (* nsec #x30)))
         (hsize (align (+ keys (* nsec 32)) 16))
         (data hsize))
    (loop for i below hsize do (w8 (+ out i) 0))
    ;; SCE header and extended header
    (w32 out #x53434500) (w32 (+ out 4) 2)
    (w16 (+ out 8) (logior revision (if debug #x8000 0))) (w16 (+ out 10) 1)
    (w32 (+ out 12) (- info #x20)) (w64 (+ out 16) hsize)
    (loop for v in (list 3 #x70 #x90 #xD0 0 segext 0 supp supp-size 0)
          for o from #x20 by 8 do (w64 (+ out o) v))
    (w64 (+ out #x70) #x1010000001000003) (w32 (+ out #x78) #x01000002)
    (w32 (+ out #x7C) type) (w64 (+ out #x80) #x0001000000000000)
    (dotimes (i #x40) (w8 (+ out #x90 i) (mem-read 8 (+ elf i))))
    (dotimes (i (* phnum #x38)) (w8 (+ out #xD0 i) (mem-read 8 (+ elf #x40 i))))
    (when (= type 8)
      (w32 (+ out supp) 3) (w32 (+ out supp 4) #x90)
      (let ((npd (+ out supp 16)))
        (w32 npd #x4E504400) (w32 (+ npd 4) 3) (w32 (+ npd 8) license)
        (poke-string (+ npd 16) *test-content-id*)))
    ;; the metadata: info key and IV, one section per loaded segment
    (dotimes (i 16) (w8 (+ out info i) (+ #xA0 i)) (w8 (+ out info 32 i) (+ #xB0 i)))
    (w32 (+ out headers 12) nsec) (w32 (+ out headers 16) (* 2 nsec))
    (loop for idx in loads for s from 0
          for ph = (+ elf #x40 (* idx #x38))
          for off = (mem-read 64 (+ ph 8)) for filesz = (mem-read 64 (+ ph 32))
          for sh = (+ out sections (* s #x30))
          for size = (if compress
                         (zlib-stored (+ elf off) filesz (+ out data))
                         (progn (dotimes (i filesz) (w8 (+ out data i) (mem-read 8 (+ elf off i))))
                                filesz))
          do (w64 sh data) (w64 (+ sh 8) size) (w32 (+ sh 16) 2) (w32 (+ sh 20) idx)
             (w32 (+ sh 32) (if debug 1 3)) (w32 (+ sh 36) (* 2 s)) (w32 (+ sh 40) (+ 1 (* 2 s)))
             (w32 (+ sh 44) (if compress 2 1))
             (let ((se (+ out segext (* idx #x20))))
               (w64 se data) (w64 (+ se 8) size) (w32 (+ se 16) (if compress 2 1))
               (w64 (+ se 24) (if debug 1 2)))
             (dotimes (i 16)
               (w8 (+ out keys (* 32 s) i) (+ (* 16 s) i 1))
               (w8 (+ out keys (* 32 s) 16 i) (+ (* 16 s) i #x40)))
             (unless debug
               (aes-set-key (+ out keys (* 32 s)) 128)
               (aes-set-iv (+ out keys (* 32 s) 16))
               (aes-ctr (+ out data) size))
             (setq data (align (+ data size) 16)))
    (w64 (+ out 24) (- data hsize))
    (unless debug
      (aes-set-key (+ out info) 128)
      (aes-set-iv (+ out info 32))
      (aes-ctr (+ out headers) (- hsize headers))
      (let ((k (max 0 (self-key-find type revision))))   ; any key for a revision without one
        (if (= type 8)
            (progn (aes-set-key-table *npdrm-erk* (* 32 k) 256) (aes-set-iv-table *npdrm-riv* (* 16 k)))
            (progn (aes-set-key-table *app-erk* (* 32 k) 256) (aes-set-iv-table *app-riv* (* 16 k)))))
      (aes-cbc-encrypt (+ out info) 64)
      (when (= type 8)
        ;; the NPDRM layer: the klicensee, decrypted with the NP klicensee key
        (let ((tmp #x5FFFF000))
          (poke-octets tmp (or klicensee (coerce *np-klic-free* 'list)))
          (aes-set-key-table *np-klic-key* 0 128)
          (aes-ecb-decrypt tmp 16)
          (aes-set-key tmp 128)
          (aes-set-iv-zero)
          (aes-cbc-encrypt (+ out info) 64))))
    data))

;;; ---- PARAM.SFO and disc images ----------------------------------------------------------------

(defun make-test-psf (ea entries)
  "a PARAM.SFO at EA of ENTRIES ((key . string-or-integer) ...) -> its size"
  (let* ((n (length entries))
         (keys-off (+ 20 (* 16 n)))
         (keys-size (align (loop for (k) in entries sum (1+ (length k))) 4))
         (data-off (+ keys-off keys-size))
         (koff 0) (doff 0))
    (flet ((le16 (a v) (w8 a (ldb (byte 8 0) v)) (w8 (1+ a) (ldb (byte 8 8) v)))
           (le32 (a v) (dotimes (i 4) (w8 (+ a i) (ldb (byte 8 (* 8 i)) v)))))
      (le32 ea #x46535000) (le32 (+ ea 4) #x101) (le32 (+ ea 8) keys-off)
      (le32 (+ ea 12) data-off) (le32 (+ ea 16) n)
      (loop for (k . v) in entries for i from 0
            for e = (+ ea 20 (* 16 i))
            for max = (if (stringp v) (align (+ 1 (length v)) 4) 4)
            do (le16 e koff) (le16 (+ e 2) (if (stringp v) #x204 #x404))
               (le32 (+ e 4) (if (stringp v) (+ 1 (length v)) 4)) (le32 (+ e 8) max)
               (le32 (+ e 12) doff)
               (poke-string (+ ea keys-off koff) k) (w8 (+ ea keys-off koff (length k)) 0)
               (if (stringp v)
                   (progn (poke-string (+ ea data-off doff) v)
                          (loop for j from (length v) below max do (w8 (+ ea data-off doff j) 0)))
                   (le32 (+ ea data-off doff) v))
               (incf koff (1+ (length k))) (incf doff max))
      (+ data-off doff))))

(defparameter *test-psf*
  '(("APP_VER" . "01.00") ("ATTRIBUTE" . #x12) ("CATEGORY" . "DG")
    ("PS3_SYSTEM_VER" . "04.2000") ("TITLE" . "Loader Test") ("TITLE_ID" . "BLES99999")))

(defun put-dirent (ea lba size dirp name &optional more-extents)
  "an ISO 9660 directory record at EA (MORE-EXTENTS: flag bit 7, the file
   goes on in the next record) -> its length"
  (let ((len (align (+ 33 (length name)) 2)))
    (loop for i below len do (w8 (+ ea i) 0))
    (w8 ea len)
    (dotimes (i 4) (w8 (+ ea 2 i) (ldb (byte 8 (* 8 i)) lba)) (w8 (+ ea 10 i) (ldb (byte 8 (* 8 i)) size)))
    (w32 (+ ea 6) lba) (w32 (+ ea 14) size)
    (w8 (+ ea 25) (logior (if dirp 2 0) (if more-extents #x80 0))) (w8 (+ ea 32) (length name))
    (poke-string (+ ea 33) name)
    len))

(defun put-dir (ea self parent entries)
  "a directory sector at EA: . and .., then ENTRIES ((name lba size dirp) ...)"
  (let ((p (+ ea (put-dirent ea self 2048 t (string (code-char 0))))))
    (incf p (put-dirent p parent 2048 t (string (code-char 1))))
    (loop for (name lba size dirp more) in entries do (incf p (put-dirent p lba size dirp name more)))))

(defun make-test-iso (ea self-ea self-size &key key)
  "a 28-sector PS3 disc image at EA holding the SELF (at most a sector) at
   SELF-EA; sectors 24 and 25 form the encrypted region, encrypted with KEY
   (16 octets) when given -> its size"
  (loop for i below (* 28 2048) do (w8 (+ ea i) 0))
  (w32 ea 2) (w32 (+ ea 12) 23) (w32 (+ ea 16) 26) (w32 (+ ea 20) 27)
  (let ((pvd (+ ea (* 16 2048))))
    (w8 pvd 1) (poke-string (+ pvd 1) "CD001") (w8 (+ pvd 6) 1)
    (poke-string (+ pvd 40) "PS3VOLUME                       ")
    (put-dirent (+ pvd 156) 18 2048 t (string (code-char 0))))
  (w8 (+ ea (* 17 2048)) 255) (poke-string (+ ea (* 17 2048) 1) "CD001")
  (let ((psf-size (make-test-psf (+ ea (* 22 2048)) *test-psf*)))
    (put-dir (+ ea (* 18 2048)) 18 18 '(("PS3_GAME" 19 2048 t)))
    (put-dir (+ ea (* 19 2048)) 19 18 `(("LICDIR" 20 2048 t) ("PARAM.SFO;1" 22 ,psf-size nil)
                                         ("USRDIR" 21 2048 t))))
  (put-dir (+ ea (* 20 2048)) 20 19 '(("LIC.DAT;1" 24 2048 nil)))
  ;; BIG.DAT: two extents, sectors 26 (2048 bytes) and 27 (100 bytes)
  (put-dir (+ ea (* 21 2048)) 21 19 `(("BIG.DAT;1" 26 2048 nil t) ("BIG.DAT;1" 27 100 nil)
                                       ("EBOOT.BIN;1" 25 ,self-size nil)))
  (poke-string (+ ea (* 26 2048)) "EXT1")
  (poke-string (+ ea (* 27 2048)) "EXT2")
  (poke-string (+ ea (* 24 2048)) "PS3LICDA")
  (dotimes (i self-size) (w8 (+ ea (* 25 2048) i) (mem-read 8 (+ self-ea i))))
  (when key
    (poke-octets #x5FFFF000 key)
    (aes-set-key #x5FFFF000 128)
    (loop for s from 24 to 25
          do (aes-set-iv-sector s) (aes-cbc-encrypt (+ ea (* s 2048)) 2048)))
  (* 28 2048))
