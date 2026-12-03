;;;; iopmod.lisp - tests of loadcore as the IOP's kernel does it: IRX modules loaded, relocated, linked and started.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; IRX files made here (ELF32 MIPS of type #xFF80, a .iopmod section and
;;;; program, one PT_LOAD, a .rel.text of R_MIPS_32, 26, HI16 and LO16), their
;;;; code assembled for the r3000a model, loaded by IOP-LOAD-MODULE and
;;;; started by IOP-START-MODULE on the IOP's R3000A:
;;;;  - A's start registers its export table "testlib" 1.2 (loadcore's
;;;;    RegisterLibraryEntries), keeps what it returned, calls sysclib's
;;;;    strlen on a string of its data and keeps the length in its bss at
;;;;    #x8010 (so a HI16/LO16 pair whose low half is negative), and returns
;;;;    0 (it stays);
;;;;  - B imports testlib 1.1: its function 4 adds a0 and a1; its function 9
;;;;    is past the table, so its stub stays `jr ra`; B returns 1;
;;;;  - C imports testlib 2.1 and D a library no one has: they do not load;
;;;;  - A again: its registration is refused (KE_LIBRARY_FOUND);
;;;;  - a file that is not an IRX does not load.

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun iop-ram (a) (ram-read32 (+ +iop-flat+ a)))

;;; ---- an IRX file -----------------------------------------------------------------------------

(defun v32 (v at x) (dotimes (i 4) (setf (aref v (+ at i)) (ldb (byte 8 (* 8 i)) x))))
(defun v16 (v at x) (dotimes (i 2) (setf (aref v (+ at i)) (ldb (byte 8 (* 8 i)) x))))

(defun make-irx (words data memsz relocs name version)
  "an IRX: the image WORDS then the bytes DATA (filesz), MEMSZ in memory, RELOCS ((offset . type) ...)"
  (let* ((filesz (+ (* 4 (length words)) (length data)))
         (iopmod 116) (iopmod-size (+ 26 (length name) 1))
         (image #x100) (rel (+ image (* 4 (ceiling filesz 4)))) (rel-size (* 8 (length relocs)))
         (strtab (+ rel rel-size)) (names (format nil "~C.iopmod~C.text~C.rel.text~C.shstrtab~C"
                                                 (code-char 0) (code-char 0) (code-char 0) (code-char 0) (code-char 0)))
         (shoff (* 4 (ceiling (+ strtab (length names)) 4)))
         (v (make-array (+ shoff (* 40 5)) :element-type '(unsigned-byte 8) :initial-element 0)))
    ;; the ELF header: class 32, little-endian, type #xFF80, MIPS
    (v32 v 0 #x464C457F) (setf (aref v 4) 1 (aref v 5) 1 (aref v 6) 1)
    (v16 v 16 #xFF80) (v16 v 18 8) (v32 v 20 1) (v32 v 24 0) (v32 v 28 52) (v32 v 32 shoff)
    (v16 v 40 52) (v16 v 42 32) (v16 v 44 2) (v16 v 46 40) (v16 v 48 5) (v16 v 50 4)
    ;; programs: the .iopmod, the image
    (v32 v 52 #x70000080) (v32 v 56 iopmod) (v32 v 68 iopmod-size) (v32 v 72 iopmod-size) (v32 v 80 4)
    (v32 v 84 1) (v32 v 88 image) (v32 v 100 filesz) (v32 v 104 memsz) (v32 v 108 7) (v32 v 112 16)
    ;; .iopmod: module info none, entry 0, gp, text, data and bss sizes, version, name
    (v32 v iopmod #xFFFFFFFF) (v32 v (+ iopmod 4) 0) (v32 v (+ iopmod 8) #x8000)
    (v32 v (+ iopmod 12) (* 4 (length words))) (v32 v (+ iopmod 16) (length data))
    (v32 v (+ iopmod 20) (- memsz filesz)) (v16 v (+ iopmod 24) version)
    (dotimes (i (length name)) (setf (aref v (+ iopmod 26 i)) (char-code (char name i))))
    (loop for w in words for at from image by 4 do (v32 v at w))
    (dotimes (i (length data)) (setf (aref v (+ image (* 4 (length words)) i)) (aref data i)))
    (loop for (off . type) in relocs for at from rel by 8 do (v32 v at off) (v32 v (+ at 4) type))
    (dotimes (i (length names)) (setf (aref v (+ strtab i)) (char-code (char names i))))
    ;; sections: null, .iopmod, .text, .rel.text, .shstrtab
    (flet ((sec (k nm type off size link info)
             (let ((at (+ shoff (* 40 k))))
               (v32 v at nm) (v32 v (+ at 4) type) (v32 v (+ at 16) off) (v32 v (+ at 20) size)
               (v32 v (+ at 24) link) (v32 v (+ at 28) info) (v32 v (+ at 32) 4) (v32 v (+ at 36) (if (= type 9) 8 0)))))
      (sec 1 1 #x70000080 iopmod iopmod-size 0 0)
      (sec 2 9 1 image filesz 0 0)
      (sec 3 15 9 rel rel-size 0 2)
      (sec 4 25 3 strtab (length names) 0 0))
    v))

(defun put-file (v at)
  "the file V at flat AT -> its size"
  (dotimes (i (length v)) (mem-write 8 (+ at i) (aref v i)))
  (length v))

(defun bytes-of (s) (map 'vector #'char-code s))

;;; ---- the modules -----------------------------------------------------------------------------

(defparameter *a-words*
  (isa.mips:mips-assemble
   :r3000a
   '((addiu 29 29 -16) (sw 31 12 29)
     (lui 4 0) (addiu 4 4 #x98) (jal rle) (sll 0 0 0)          ; RegisterLibraryEntries(exports)
     (lui 8 1) (sw 2 -32748 8)                                  ; kept at #x8014
     (lui 4 0) (addiu 4 4 #xC4) (jal strlen) (sll 0 0 0)       ; strlen(message)
     (lui 8 1) (sw 2 -32752 8)                                  ; kept at #x8010
     (lw 31 12 29) (addiu 29 29 16) (jr 31) (addiu 2 0 0)
     add (jr 31) (addu 2 4 5)
     #x41E00000 0 #x0101 #x64616F6C #x65726F63                 ; imports: loadcore 1.1
     rle #x03E00008 #x24000006 0 0
     #x41E00000 0 #x0101 #x63737973 #x0062696C                 ; sysclib 1.1
     strlen #x03E00008 #x2400001B 0 0
     #x41C00000 0 #x0102 #x74736574 #x0062696C                 ; exports: testlib 1.2
     0 0 0 0 #x48 0)                                            ; 4 standard entries (start), then add
   0))

(defparameter *a-relocs*
  '((#x08 . 5) (#x0C . 6) (#x10 . 4) (#x18 . 5) (#x1C . 6) (#x20 . 5) (#x24 . 6) (#x28 . 4) (#x30 . 5) (#x34 . 6)
    (#xAC . 2) (#xB0 . 2) (#xB4 . 2) (#xB8 . 2) (#xBC . 2) (#xD0 . 2)))

(defun a-data ()
  "the message at #xC4, then a pointer to it at #xD0"
  (concatenate 'vector (bytes-of "hello iop") #(0 0 0) #(#xC4 0 0 0)))

(defun b-words (major)
  (isa.mips:mips-assemble
   :r3000a
   `((addiu 29 29 -16) (sw 31 12 29)
     (addiu 4 0 40) (jal add) (addiu 5 0 2)                     ; testlib's 4: 40 + 2
     (lui 8 0) (sw 2 #x6C 8)
     (addiu 2 0 #x77) (jal nine) (sll 0 0 0)                    ; testlib's 9: past its table
     (lui 8 0) (sw 2 #x70 8)
     (lw 31 12 29) (addiu 29 29 16) (jr 31) (addiu 2 0 1)
     #x41E00000 0 ,(logior (ash major 8) 1) #x74736574 #x0062696C
     add #x03E00008 #x24000004
     nine #x03E00008 #x24000009 0 0
     0 0)
   0))

(defparameter *b-relocs* '((#x0C . 4) (#x14 . 5) (#x18 . 6) (#x20 . 4) (#x28 . 5) (#x2C . 6)))

(defun d-words ()
  (isa.mips:mips-assemble
   :r3000a
   '((jr 31) (addiu 2 0 0)
     #x41E00000 0 #x0101 #x696C6F6E #x00000062                 ; "nolib"
     #x03E00008 #x24000001 0 0)
   0))

(defconstant +file+ #x100000)            ; where the files are put (the EE's RAM, flat)

(defun load-file (v) (iop-load-module +file+ (put-file v +file+)))

(defun start (id)
  "start module ID with the arguments \"a\" \"bc\" and run the IOP until its entry returns -> what it returned"
  (setq *iop-halt* 0)
  (mem-write 8 #x180000 97) (mem-write 8 #x180001 0) (mem-write 8 #x180002 98) (mem-write 8 #x180003 99)
  (mem-write 8 #x180004 0)
  (mem-write 8 #x180010 109) (mem-write 8 #x180011 0)   ; the path "m"
  (iop-start-module id #x180010 1 #x180000 5)
  (iop-run 10000)
  (aref *iop-mod-start* (- id 1)))

(defun iopmod-main ()
  (stage-reset)
  (iop-cpu-reset)
  (iop-kernel-reset)
  (setq *kern-log* 1)
  ;; garbage where A's bss will be
  (ram-write32 (+ +iop-flat+ #x18018) #xDEADBEEF)
  (check "A loads: id 1" (load-file (make-irx *a-words* (a-data) #x8020 *a-relocs* "testA" #x0102)) 1)
  (check "A at #x10000, its size" (list (aref *iop-mod-base* 0) (aref *iop-mod-size* 0)) '(#x10000 #x8020))
  (check "a pointer in its data relocated (R_MIPS_32)" (iop-ram #x100D0) #x100C4)
  (check "its bss zeroed" (iop-ram #x18018) 0)
  (check "its loadcore stub: j to RegisterLibraryEntries' trap" (iop-ram #x10064)
         (logior #x08000000 (ash (+ +iop-trap-base+ (* 4 (+ +iop-trap-first-lib+ 6))) -2)))
  (check "its sysclib stub: j to strlen's trap" (iop-ram #x10088)
         (logior #x08000000 (ash (+ +iop-trap-base+ (* 4 (+ +iop-trap-first-lib+ 128 27))) -2)))
  (check "the HI16 of #x18010: 2, its LO16 #x8010" (list (logand (iop-ram #x10030) #xFFFF) (logand (iop-ram #x10034) #xFFFF))
         '(2 #x8010))
  (check "A's start: 0, it stays" (start 1) 0)
  (check "its registration: 0, strlen 9" (list (iop-ram #x18014) (iop-ram #x18010)) '(0 9))
  (check "testlib 1.2 known, 5 functions, its table" (let ((l (iop-lib-find #x74736574 #x0062696C 1)))
                                                       (list (aref *iop-lib-ver* l) (aref *iop-lib-count* l) (aref *iop-lib-table* l)))
         '(#x0102 5 #x10098))
  (check "argv: m a bc" (list (iop-ram #xD000) (iop-ram #xD004) (iop-ram #xD008) (iop-ram #xD00C)
                              (logand (iop-ram #xD104) #xFFFFFF))
         (list #xD100 #xD102 #xD104 0 #x006362))
  (check "B loads: id 2, after A" (list (load-file (make-irx (b-words 1) #() #x74 *b-relocs* "testB" #x0101))
                                        (aref *iop-mod-base* 1))
         '(2 #x18100))
  (check "its stub of testlib's 4: j to A's add" (iop-ram #x18154) (logior #x08000000 (ash #x10048 -2)))
  (check "its stub of 9, past the table: jr ra still" (iop-ram #x1815C) #x03E00008)
  (check "B's start: 1, it does not stay" (start 2) 1)
  (check "40 + 2 through A, and 9's stub returned what v0 held" (list (iop-ram #x1816C) (iop-ram #x18170)) '(42 #x77))
  (check "C imports testlib 2.1: it does not load" (load-file (make-irx (b-words 2) #() #x74 *b-relocs* "testC" #x0101))
         -200)
  (check "D imports nolib: it does not load" (load-file (make-irx (d-words) #() #x2C nil "testD" #x0101)) -200)
  (check "A again: id 3" (load-file (make-irx *a-words* (a-data) #x8020 *a-relocs* "testA" #x0102)) 3)
  (let ((base (aref *iop-mod-base* 2)))
    (check "its start: 0" (start 3) 0)
    (check "its registration refused: KE_LIBRARY_FOUND" (iop-ram (+ base #x8014)) (wrap 32 -212)))
  (check "not an IRX: it does not load" (load-file (bytes-of "not an elf file at all, no, not at all....")) -201)
  nil)

(iopmod-main)
