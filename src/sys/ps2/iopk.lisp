;;;; iopk.lisp - the IOP's kernel as HLE: its libraries, and loadcore's module loader and linker.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Libraries. A library is a name of 8 bytes and a version (major in the
;;;; high byte). The kernel's own are HLE, numbered from 1 (+IOP-HLE-LIBS+):
;;;; an import of one is linked to the trap of its function (iopcpu.lisp).
;;;; A module's own is an export table it registers with loadcore's
;;;; RegisterLibraryEntries [PS2SDK] irx.h, loadcore.c:
;;;;
;;;;   export table: #x41C00000, next, version (16 bits), mode (16), name[8],
;;;;                 then the functions' addresses up to a 0
;;;;   import table: #x41E00000, next, version, mode, name[8], then a stub
;;;;                 per function, `jr ra` and `addiu zero, zero, number`,
;;;;                 up to two 0 words
;;;;
;;;; As loadcore.c does: an import links to the registered library of the same
;;;; name and major version (the minor is not compared); a stub's first word
;;;; becomes `j` to the function, and a number past the table's end leaves
;;;; the stub as it was (`jr ra`); with no such library the module does not
;;;; load (KE_LINKERR, -200, from modload). A registration of a name and major
;;;; already there whose minor is not newer is refused (KE_LIBRARY_FOUND,
;;;; -212); a newer one takes its place.
;;;;
;;;; Modules (IRX): ELF32 MIPS files of type #xFF80 [PS2SDK] (Play!'s
;;;; IopBios.cpp, LoadExecutable and RelocateElf): their one PT_LOAD program
;;;; is copied to memory the kernel gives (its bss, memsz past filesz,
;;;; zeroed), relocated by its SHT_REL sections against that base alone
;;;; (R_MIPS_32: the word + base; R_MIPS_26: the jump's target + base;
;;;; R_MIPS_HI16 with the R_MIPS_LO16 after it: the address they make + base,
;;;; the high half rounded for the low half's sign), its import tables, found
;;;; as loadcore finds them, by the magic word in the image, linked, and its
;;;; entry called with argc and argv (the path, then the arguments) and gp
;;;; from the .iopmod section (type #x70000080: module info, entry, gp, text,
;;;; data and bss sizes, version, name). The entry's result's low 2 bits:
;;;; 0 stays resident, 1 does not, 2 stays and can be removed.
;;;;
;;;; Kernel memory below the modules (iopcpu.lisp): the traps at #x1000, the
;;;; start's stack under #xD000 and its arguments from #xD000, the interrupt
;;;; stack under #xF000. Modules get memory from #x10000 up (TODO: sysmem's
;;;; allocator, with frees).

(in-package :sys.ps2)

(defconstant +iop-libs+ 64)
(defconstant +iop-modules+ 64)
(defconstant +iop-mem-base+ #x10000)
(defconstant +iop-start-stack+ #xD000)
(defconstant +iop-argv+ #xD000)
(defconstant +ke-linkerr+ -200)
(defconstant +ke-illegal-object+ -201)
(defconstant +ke-library-found+ -212)
(defconstant +ke-library-notfound+ -213)
(defconstant +ke-illegal-library+ -214)
(defconstant +ke-no-memory+ -400)

;; the HLE libraries, by number: name (two words, little-endian) and version (ps2sdk's import tables')
(defconstant +lib-loadcore+ 1)
(defconstant +lib-sysclib+ 2)
(defconstant +iop-hle-libs+ 2)

(declaim (type (simple-array (unsigned-byte 32) (64)) *iop-lib-n0* *iop-lib-n1* *iop-lib-ver* *iop-lib-table*
               *iop-lib-count* *iop-lib-hle*)
         (type (unsigned-byte 32) *iop-libs-used*))
(defparameter *iop-lib-n0* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *iop-lib-n1* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *iop-lib-ver* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *iop-lib-table* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)) ; an export table (IOP)
(defparameter *iop-lib-count* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)) ; its functions
(defparameter *iop-lib-hle* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))   ; the HLE number, or 0
(defparameter *iop-libs-used* 0)

(declaim (type (simple-array (unsigned-byte 32) (64)) *iop-mod-base* *iop-mod-size* *iop-mod-entry* *iop-mod-gp*
               *iop-mod-version* *iop-mod-start* *iop-mod-n0* *iop-mod-n1*)
         (type (unsigned-byte 32) *iop-mods* *iop-mem-next* *iop-mod-starting*))
(defparameter *iop-mod-base* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *iop-mod-size* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *iop-mod-entry* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *iop-mod-gp* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *iop-mod-version* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *iop-mod-start* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)) ; the entry's result
(defparameter *iop-mod-n0* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)) ; the name's first 8 bytes
(defparameter *iop-mod-n1* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *iop-mods* 0)               ; modules loaded; a module's id is its index + 1
(defparameter *iop-mem-next* +iop-mem-base+)
(defparameter *iop-mod-starting* 0)       ; the module whose entry runs (its id), 0: none

(defmacro iop-not-there (lib fn)
  `(progn (setq *iop-hle-missing* (+ *iop-hle-missing* 1))
          (say 0 "iop: " ,lib "'s function " (udec ,fn) " has no HLE: it returns -1")
          (iop-return #xFFFFFFFF)))

(declaim (type (unsigned-byte 32) *iop-hle-missing*))
(defparameter *iop-hle-missing* 0)        ; calls of kernel functions without HLE

(defmacro iop-mem32 (va) `(ram-read32 (iop-flat (logand ,va #x1FFFFFFF))))

(defun iop-mem-write32 (va v)
  (declare (type (unsigned-byte 32) va v))
  (ram-write32 (iop-flat (logand va #x1FFFFFFF)) v)
  nil)

(defun iop-lib-add (n0 n1 ver table count hle)
  "a library in the kernel's list -> its index, or -1 when the list is full"
  (declare (type (unsigned-byte 32) n0 n1 ver table count hle))
  (if (>= *iop-libs-used* +iop-libs+)
      -1
      (let ((i *iop-libs-used*))
        (setf (aref *iop-lib-n0* i) n0 (aref *iop-lib-n1* i) n1 (aref *iop-lib-ver* i) ver
              (aref *iop-lib-table* i) table (aref *iop-lib-count* i) count (aref *iop-lib-hle* i) hle)
        (setq *iop-libs-used* (+ i 1))
        i)))

(defun iop-lib-find (n0 n1 major)
  "the library of that name and major version -> its index, or -1"
  (declare (type (unsigned-byte 32) n0 n1 major))
  (dotimes (i *iop-libs-used* -1)
    (when (and (= (aref *iop-lib-n0* i) n0) (= (aref *iop-lib-n1* i) n1)
               (= (ash (aref *iop-lib-ver* i) -8) major))
      (return i))))

(defun iop-kernel-reset ()
  "the kernel with its own libraries and no module"
  (setq *iop-libs-used* 0 *iop-mods* 0 *iop-mem-next* +iop-mem-base+ *iop-mod-starting* 0)
  ;; "loadcore", "sysclib\0", as ps2sdk's import tables name and number them
  (iop-lib-add #x64616F6C #x65726F63 #x0101 0 0 +lib-loadcore+)
  (iop-lib-add #x63737973 #x0062696C #x0101 0 0 +lib-sysclib+)
  nil)

;;; ---- loading ---------------------------------------------------------------------------------

(declaim (type (simple-array (unsigned-byte 32) (8)) *iop-hi16-at*))
(defparameter *iop-hi16-at* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))

(defun iop-relocate (elf base size)
  "apply the SHT_REL sections of the ELF at flat ELF to the image at IOP address BASE (SIZE bytes) -> 0, or
   -201 for a relocation of a type the loader has not, out of the image, or a HI16 with no LO16 after it"
  (declare (type (unsigned-byte 32) elf base size))
  (let ((shoff (ram-read32 (+ elf 32))) (shnum (ram-read16 (+ elf 48))) (hi-n 0) (img (iop-flat base)))
    (declare (type (unsigned-byte 32) shoff shnum hi-n img))
    (dotimes (s shnum 0)
      (let ((sh (+ elf shoff (* 40 s))))
        (when (= (ram-read32 (+ sh 4)) 9)          ; SHT_REL
          (let ((rel (+ elf (ram-read32 (+ sh 16)))) (n (floor (ram-read32 (+ sh 20)) 8)))
            (dotimes (k n)
              (let* ((off (ram-read32 (+ rel (* 8 k)))) (type (logand (ram-read32 (+ rel (* 8 k) 4)) #xFF))
                     (a (+ img off)))
                (when (> (+ off 4) size)
                  (say 0 "iop: a relocation at " (hex off 8) " is past the module's " (udec size)
                       " bytes: the module does not load (-201)")
                  (return-from iop-relocate +ke-illegal-object+))
                (case type
                  (2 (ram-write32 a (wrap 32 (+ (ram-read32 a) base))))
                  (4 (let ((w (ram-read32 a)))
                       (ram-write32 a (logior (logand w #xFC000000)
                                              (logand (+ (logand w #x3FFFFFF) (ash base -2)) #x3FFFFFF)))))
                  ;; a HI16 waits for the LO16 after it (one or more HI16s may share it)
                  (5 (when (>= hi-n 8)
                       (say 0 "iop: more than 8 HI16 relocations before a LO16: the module does not load (-201)")
                       (return-from iop-relocate +ke-illegal-object+))
                     (setf (aref *iop-hi16-at* hi-n) off)
                     (setq hi-n (+ hi-n 1)))
                  (6 (let* ((w (ram-read32 a)) (lo (sext 16 (logand w #xFFFF))))
                       (ram-write32 a (logior (logand w #xFFFF0000) (logand (+ lo base) #xFFFF)))
                       (dotimes (j hi-n)
                         (let* ((h (+ img (aref *iop-hi16-at* j))) (hw (ram-read32 h))
                                (ahl (wrap 32 (+ (ash (logand hw #xFFFF) 16) lo base))))
                           (ram-write32 h (logior (logand hw #xFFFF0000) (logand (ash (+ ahl #x8000) -16) #xFFFF)))))
                       (setq hi-n 0)))
                  (t (say 0 "iop: a relocation of type " (udec type) " at " (hex off 8)
                          ": the IOP's loader has no such type: the module does not load (-201)")
                     (return-from iop-relocate +ke-illegal-object+)))))
            (unless (= hi-n 0)
              (say 0 "iop: a HI16 relocation with no LO16 after it: the module does not load (-201)")
              (return-from iop-relocate +ke-illegal-object+))))))))

(defun iop-link-imports (base size who)
  "link the import tables in the image at IOP address BASE (SIZE bytes) -> 0, or -200 when a library is not there
   (said, with WHO, the flat address of the module's name)"
  (declare (type (unsigned-byte 32) base size who))
  (let ((img (iop-flat base)))
    (declare (type (unsigned-byte 32) img))
    (do ((off 0 (+ off 4))) ((> (+ off 20) size) 0)
      (when (and (= (ram-read32 (+ img off)) #x41E00000) (= (logand (ram-read16 (+ img off 10)) 7) 0)
                 (iop-import-table-p (+ img off) (- size off)))
        (let* ((t0 (+ img off)) (n0 (ram-read32 (+ t0 12))) (n1 (ram-read32 (+ t0 16)))
               (ver (ram-read16 (+ t0 8))) (lib (iop-lib-find n0 n1 (ash ver -8))))
          (declare (type (signed-byte 32) lib))
          (if (< lib 0)
              (progn
                (say 0 "iop: " (text who (cstr-len who 64)) " imports " (text (+ t0 12) (cstr-len (+ t0 12) 8)) " "
                     (udec (ash ver -8)) "." (udec (logand ver #xFF))
                     ": no library of that name and major version: the module does not load (-200)")
                (return-from iop-link-imports +ke-linkerr+))
              (let ((s (+ t0 20)))
                (declare (type (unsigned-byte 32) s))
                (loop while (/= (ram-read32 s) 0) do
                  (let ((fn (logand (ram-read32 (+ s 4)) #xFFFF)) (target 0))
                    (declare (type (unsigned-byte 32) fn target))
                    (if (/= (aref *iop-lib-hle* lib) 0)
                        (if (< fn 128)
                            (setq target (+ +iop-trap-base+ (* 4 (+ +iop-trap-first-lib+ (* 128 (- (aref *iop-lib-hle* lib) 1)) fn))))
                            (say 0 "iop: an import of function " (udec fn) " of a kernel library: past its 128, left `jr ra`"))
                        (when (< fn (aref *iop-lib-count* lib))
                          (setq target (iop-mem32 (+ (aref *iop-lib-table* lib) 20 (* 4 fn))))))
                    (unless (= target 0)
                      (ram-write32 s (logior #x08000000 (logand (ash target -2) #x3FFFFFF)))))
                  (setq s (+ s 8)))
                ;; linked (mode bit 1), as loadcore's aLinkClient marks it
                (ram-write16 (+ t0 10) (logior (logand (ram-read16 (+ t0 10)) (lognot 6)) 2))))))))
  0)

(defun iop-import-table-p (a room)
  "is there an import table's stub list at flat A (ROOM bytes): stubs whose second word is an addiu, up to two
   0 words (loadcore's CheckCallerStub)"
  (declare (type (unsigned-byte 32) a room))
  (let ((s (+ a 20)) (end (+ a room)) (n 0))
    (declare (type (unsigned-byte 32) s end n))
    (loop while (and (<= (+ s 8) end) (/= (ram-read32 s) 0) (= (ash (ram-read32 (+ s 4)) -26) 9)
                     (or (= (ram-read32 s) #x03E00008) (= (ash (ram-read32 s) -26) 2))) do
      (setq s (+ s 8) n (+ n 1)))
    (and (> n 0) (<= (+ s 8) end) (= (ram-read32 s) 0) (= (ram-read32 (+ s 4)) 0))))

(defun iop-load-module (elf size)
  "load the IRX of SIZE bytes at flat ELF: copied, relocated, linked -> its id (1 on), or a kernel error (-201
   not an IRX, -400 no memory, -200 an import not there), said"
  (declare (type (unsigned-byte 32) elf size))
  (unless (and (>= size 52) (= (ram-read32 elf) #x464C457F) (= (logand (ram-read16 (+ elf 16)) #xFFFE) #xFF80)
               (= (ram-read16 (+ elf 18)) 8))
    (say 0 "iop: a module that is not an IRX (an ELF of type #xFF80 for MIPS): it does not load (-201)")
    (return-from iop-load-module +ke-illegal-object+))
  (when (>= *iop-mods* +iop-modules+)
    (say 0 "iop: more than " (udec +iop-modules+) " modules: it does not load (-400)")
    (return-from iop-load-module +ke-no-memory+))
  (let ((phoff (ram-read32 (+ elf 28))) (phnum (ram-read16 (+ elf 44))) (load 0) (iopmod 0))
    (declare (type (unsigned-byte 32) phoff phnum load iopmod))
    (dotimes (i phnum)
      (let ((ph (+ elf phoff (* 32 i))))
        (case (ram-read32 ph)
          (1 (setq load ph))
          (#x70000080 (setq iopmod (+ elf (ram-read32 (+ ph 4))))))))
    (when (or (= load 0) (= iopmod 0))
      (say 0 "iop: an IRX without its program or its .iopmod: it does not load (-201)")
      (return-from iop-load-module +ke-illegal-object+))
    (let* ((filesz (ram-read32 (+ load 16))) (memsz (ram-read32 (+ load 20)))
           (base *iop-mem-next*) (id (+ *iop-mods* 1)))
      (declare (type (unsigned-byte 32) filesz memsz base id))
      (when (> (+ base memsz) +iop-size+)
        (say 0 "iop: a module of " (udec memsz) " bytes: no room left from " (hex base 8) ": it does not load (-400)")
        (return-from iop-load-module +ke-no-memory+))
      (guest-move (iop-flat base) (+ elf (ram-read32 (+ load 4))) filesz)
      (guest-zero (+ (iop-flat base) filesz) (- memsz filesz))
      (let ((r (iop-relocate elf base filesz)))
        (unless (= r 0) (return-from iop-load-module r)))
      (let ((r (iop-link-imports base filesz (+ iopmod 26))))
        (unless (= r 0) (return-from iop-load-module r)))
      (let ((i *iop-mods*))
        (setf (aref *iop-mod-base* i) base (aref *iop-mod-size* i) memsz
              (aref *iop-mod-entry* i) (wrap 32 (+ base (ram-read32 (+ elf 24))))
              (aref *iop-mod-gp* i) (wrap 32 (+ base (ram-read32 (+ iopmod 8))))
              (aref *iop-mod-version* i) (ram-read16 (+ iopmod 24))
              (aref *iop-mod-start* i) #xFFFFFFFF
              (aref *iop-mod-n0* i) (iop-name-word (+ iopmod 26) 0)
              (aref *iop-mod-n1* i) (iop-name-word (+ iopmod 26) 4)))
      (setq *iop-mods* id *iop-mem-next* (* 256 (ceiling (+ base memsz) 256)))
      (when (>= *kern-log* 1)
        (say 0 "iop: module " (udec id) " " (text (+ iopmod 26) (cstr-len (+ iopmod 26) 64)) " at " (hex base 8)
             ", " (udec memsz) " bytes"))
      id)))

(defun iop-name-word (a k)
  "the word of bytes K-K+3 of the NUL-ended name at flat A, its bytes after the NUL 0"
  (declare (type (unsigned-byte 32) a k))
  (let ((n (cstr-len a 8)) (w 0))
    (declare (type (unsigned-byte 32) n w))
    (dotimes (j 4)
      (when (< (+ k j) n) (setq w (logior w (ash (ram-read8 (+ a k j)) (* 8 j))))))
    w))

(defun iop-start-module (id path path-len args args-len)
  "call module ID's entry with argc and argv: the PATH-LEN bytes at flat PATH, then the ARGS-LEN bytes at flat
   ARGS, strings one after the other (0: none); gp its own. The IOP then runs it (IOP-RUN), and the entry's
   result is the module's when it returns"
  (declare (type (unsigned-byte 32) id path path-len args args-len))
  (let* ((i (- id 1)) (p (+ +iop-argv+ 256)) (argc 1) (n0 (min path-len 255)))
    (declare (type (unsigned-byte 32) i p argc n0))
    (guest-move (iop-flat p) path n0)
    (iop-bus-write 8 (+ p n0) 0)
    (iop-mem-write32 +iop-argv+ p)
    (setq p (+ p n0 1))
    (let ((k 0))
      (declare (type (unsigned-byte 32) k))
      (loop while (and (< k (min args-len 3000)) (< argc 63)) do
        (let ((n (cstr-len (+ args k) (- args-len k))))
          (iop-mem-write32 (+ +iop-argv+ (* 4 argc)) p)
          (guest-move (iop-flat p) (+ args k) n)
          (iop-bus-write 8 (+ p n) 0)
          (setq p (+ p n 1) k (+ k n 1) argc (+ argc 1)))))
    (iop-mem-write32 (+ +iop-argv+ (* 4 argc)) 0)
    (setq *iop-mod-starting* id *iop-halt* 0)
    (iop-set-gpr 28 (aref *iop-mod-gp* i))
    (iop-call-guest (aref *iop-mod-entry* i) argc +iop-argv+ +iop-start-stack+ +iop-cont-start+))
  nil)

(defun iop-module-started (v)
  "the entry of the module starting returned V"
  (declare (type (unsigned-byte 32) v))
  (unless (= *iop-mod-starting* 0)
    (setf (aref *iop-mod-start* (- *iop-mod-starting* 1)) v)
    (when (>= *kern-log* 1)
      (say 0 "iop: module " (udec *iop-mod-starting*) "'s start returned " (hex v 8)))
    (setq *iop-mod-starting* 0))
  nil)

;;; ---- the kernel's libraries ------------------------------------------------------------------

(defun iop-register-library (table)
  "loadcore's RegisterLibraryEntries(TABLE) -> 0, or -214 (not an export table), -212 (that name and major,
   not older, there already), -400 (the list is full)"
  (declare (type (unsigned-byte 32) table))
  (if (/= (iop-mem32 table) #x41C00000)
      +ke-illegal-library+
      (let* ((n0 (iop-mem32 (+ table 12))) (n1 (iop-mem32 (+ table 16)))
             (ver (logand (iop-mem32 (+ table 8)) #xFFFF)) (old (iop-lib-find n0 n1 (ash ver -8))) (count 0))
        (declare (type (signed-byte 32) old) (type (unsigned-byte 32) count))
        (loop while (and (< count 512) (/= (iop-mem32 (+ table 20 (* 4 count))) 0)) do (setq count (+ count 1)))
        (cond ((and (>= old 0) (<= (logand ver #xFF) (logand (aref *iop-lib-ver* old) #xFF))) +ke-library-found+)
              ((>= old 0)
               (setf (aref *iop-lib-ver* old) ver (aref *iop-lib-table* old) table (aref *iop-lib-count* old) count
                     (aref *iop-lib-hle* old) 0)
               0)
              ((< (iop-lib-add n0 n1 ver table count 0) 0) +ke-no-memory+)
              (t 0)))))

(defconstant +iop-sink-flat+ #x1C210000)  ; where a kernel function's bad pointer lands (64 KiB)

(defun iop-cstr (va)
  "the flat address of the IOP's memory at VA; a VA that is not memory is said, the IOP stops, and a sink stands
   for it"
  (declare (type (unsigned-byte 32) va))
  (let ((f (iop-flat (logand va #x1FFFFFFF))))
    (if (/= f 0)
        f
        (progn (say 0 "iop: a kernel function's pointer " (hex va 8) " is not memory: the IOP stops")
               (setq *iop-halt* 1)
               +iop-sink-flat+))))

(defun iop-loadcore (fn)
  (declare (type (unsigned-byte 16) fn))
  (case fn
    ((4 5) (iop-return 0))                                   ; FlushIcache, FlushDcache: nothing cached here
    (6 (iop-return (wrap 32 (iop-register-library (iop-gpr 4)))))
    (t (iop-not-there "loadcore" fn))))

(defun iop-sysclib (fn)
  (declare (type (unsigned-byte 16) fn))
  (let ((a0 (iop-gpr 4)) (a1 (iop-gpr 5)) (a2 (iop-gpr 6)))
    (declare (type (unsigned-byte 32) a0 a1 a2))
    (case fn
      (12 (guest-move (iop-cstr a0) (iop-cstr a1) a2) (iop-return a0))           ; memcpy
      (14 (dotimes (i a2) (iop-bus-write 8 (+ a0 i) (logand a1 #xFF))) (iop-return a0)) ; memset
      (22 (iop-return (wrap 32 (iop-strcmp a0 a1))))                             ; strcmp
      (23 (let ((n (cstr-len (iop-cstr a1) #x100000)))                           ; strcpy
            (guest-move (iop-cstr a0) (iop-cstr a1) (+ n 1)) (iop-return a0)))
      (27 (iop-return (cstr-len (iop-cstr a0) #x100000)))                        ; strlen
      (t (iop-not-there "sysclib" fn)))))

(defun iop-strcmp (a b)
  (declare (type (unsigned-byte 32) a b))
  (let ((i 0))
    (declare (type (unsigned-byte 32) i))
    (loop
      (let ((x (iop-bus-read 8 (+ a i))) (y (iop-bus-read 8 (+ b i))))
        (when (or (/= x y) (= x 0)) (return (- x y)))
        (setq i (+ i 1))))))

(defun iop-library-call (lib fn)
  "the kernel's function FN of HLE library LIB, called from its trap"
  (declare (type (unsigned-byte 16) lib fn))
  (case lib
    (1 (iop-loadcore fn))
    (2 (iop-sysclib fn))
    (t (say 0 "iop: a trap of library " (udec lib) ", which the kernel has not: it returns -1")
       (iop-return #xFFFFFFFF)))
  nil)
