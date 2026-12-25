;;;; loader.lisp - Cafe OS RPX/RPL (zlib sections, imports, PowerPC relocations) and ELF32 loader.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loads either:
;;;;   1. Cafe OS RPX / RPL (32-bit big-endian ELF, e_machine=20 EM_PPC, e_type=0xFE01):
;;;;      - Decompresses SHF_RPL_ZLIB (0x08000000) sections via lib:zlib-inflate (skipping the
;;;;        4-byte big-endian uncompressed size prefix).
;;;;      - Loads SHF_ALLOC SHT_PROGBITS sections to their sh_addr and zeroes SHT_NOBITS.
;;;;      - Resolves SHT_RPL_IMPORTS (0x80000002) symbols via SHT_SYMTAB + SHT_STRTAB to Cafe OS
;;;;        HLE thunk stubs in cafe.lisp.
;;;;      - Applies SHT_RELA PowerPC relocations (R_PPC_ADDR32, R_PPC_ADDR16_LO/HI/HA,
;;;;        R_PPC_REL24, R_PPC_GHS_REL16_HA/HI/LO).
;;;;   2. Standard 32-bit big-endian PowerPC ELF32 (e_type=2 ET_EXEC, e_machine=20 EM_PPC):
;;;;      - Loads PT_LOAD segments into guest memory.

(in-package :sys.wiiu)

(defconstant +elf32-magic+ #x7F454C46)
(defconstant +et-exec+ 2)
(defconstant +et-cafe-rpl+ #xFE01)
(defconstant +em-ppc+ 20)
(defconstant +sht-progbits+ 1)
(defconstant +sht-symtab+ 2)
(defconstant +sht-strtab+ 3)
(defconstant +sht-rela+ 4)
(defconstant +sht-nobits+ 8)
(defconstant +sht-rpl-exports+ #x80000001)
(defconstant +sht-rpl-imports+ #x80000002)
(defconstant +shf-alloc+ #x00000002)
(defconstant +shf-rpl-zlib+ #x08000000)

;; Relocation types
(defconstant +r-ppc-addr32+ 1)
(defconstant +r-ppc-addr16-lo+ 4)
(defconstant +r-ppc-addr16-hi+ 5)
(defconstant +r-ppc-addr16-ha+ 6)
(defconstant +r-ppc-rel24+ 10)
(defconstant +r-ppc-ghs-rel16-ha+ 251)
(defconstant +r-ppc-ghs-rel16-hi+ 252)
(defconstant +r-ppc-ghs-rel16-lo+ 253)

(defconstant +default-stack+ #x10FF0000)
(defconstant +inflate-scratch+ #x52000000)
(defconstant +inflate-scratch-size+ #x02000000)
(own-memory (+inflate-scratch+ +inflate-scratch-size+))
(defconstant +max-sections+ 64)

(declaim (type u32 *wiiu-entry* *wiiu-image-kind* *wiiu-imports-bound* *inflate-cursor*)
         (type (simple-array (unsigned-byte 32) (64)) *sec-buf* *sec-size* *sec-addr* *sec-type* *sec-info*))
(defparameter *wiiu-entry* 0)
(defparameter *wiiu-image-kind* 0)      ; 1: ELF32, 2: RPX/RPL
(defparameter *wiiu-imports-bound* 0)
(defparameter *inflate-cursor* +inflate-scratch+)
(defparameter *sec-buf* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *sec-size* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *sec-addr* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *sec-type* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *sec-info* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))

(defun stage-r8 (base off)
  (declare (type u32 base off))
  (mem-read 8 (wrap 32 (+ base off))))

(defun stage-r16 (base off)
  (declare (type u32 base off))
  (mem-read 16 (wrap 32 (+ base off))))

(defun stage-r32 (base off)
  (declare (type u32 base off))
  (mem-read 32 (wrap 32 (+ base off))))

(defun stage-copy-to-guest (dst-va src-backing n)
  "Copy N bytes from SRC-BACKING in staging memory to guest virtual address DST-VA."
  (declare (type u32 dst-va src-backing n))
  (dotimes (i n)
    (wiiu-write8 (wrap 32 (+ dst-va i)) (mem-read 8 (wrap 32 (+ src-backing i)))))
  nil)

(defun stage-zero-guest (dst-va n)
  (declare (type u32 dst-va n))
  (dotimes (i n)
    (wiiu-write8 (wrap 32 (+ dst-va i)) 0))
  nil)

(defun load-elf32-exec (base size)
  "Load a standard big-endian 32-bit PowerPC ELF32 executable from staging BASE."
  (declare (type u32 base size))
  (let ((entry (stage-r32 base 24))
        (phoff (stage-r32 base 28))
        (phent (stage-r16 base 42))
        (phnum (stage-r16 base 44)))
    (declare (type u32 entry phoff) (type u16 phent phnum))
    (when (or (< phent 32) (> (+ phoff (* phnum phent)) size))
      (return-from load-elf32-exec fmt-e-format))
    (dotimes (i phnum)
      (let* ((ph (+ phoff (* i phent)))
             (ptype (stage-r32 base ph))
             (poff (stage-r32 base (+ ph 4)))
             (vaddr (stage-r32 base (+ ph 8)))
             (filesz (stage-r32 base (+ ph 16)))
             (memsz (stage-r32 base (+ ph 20))))
        (declare (type u32 ph ptype poff vaddr filesz memsz))
        (when (and (= ptype 1) (> memsz 0))
          (when (or (> (+ poff filesz) size) (> filesz memsz))
            (return-from load-elf32-exec fmt-e-format))
          (stage-copy-to-guest vaddr (+ base poff) filesz)
          (when (> memsz filesz)
            (stage-zero-guest (wrap 32 (+ vaddr filesz)) (- memsz filesz))))))
    (setq *wiiu-entry* entry *wiiu-image-kind* 1)
    fmt-ok))

(defun rpx-unpack-section (base size sh-off sh-size sh-flags)
  "Return backing address and uncompressed size of a section (inflating SHF_RPL_ZLIB if set)."
  (declare (type u32 base size sh-off sh-size sh-flags))
  (if (= (logand sh-flags +shf-rpl-zlib+) 0)
      (values (+ base sh-off) sh-size fmt-ok)
      (if (or (< sh-size 6) (> (+ sh-off sh-size) size))
          (values 0 0 fmt-e-format)
          (let* ((raw-sz (stage-r32 base sh-off))
                 (dst *inflate-cursor*)
                 (got (zlib-inflate (+ base sh-off 4) (- sh-size 4) dst raw-sz)))
            (declare (type u32 raw-sz dst) (type (signed-byte 32) got))
            (if (< got 0)
                (values 0 0 fmt-e-inflate)
                (progn
                  (setq *inflate-cursor* (logand (+ dst raw-sz 15) #xFFFFFFF0))
                  (values dst raw-sz fmt-ok)))))))

(defun rpx-apply-rela (shnum rela-buf rela-size target-sec sym-buf sym-size str-buf)
  "Apply SHT_RELA PowerPC relocations for TARGET-SEC."
  (declare (type u32 shnum rela-buf rela-size target-sec sym-buf sym-size str-buf))
  (let ((count (floor rela-size 12))
        (taddr (aref *sec-addr* target-sec)))
    (declare (type u32 count taddr))
    (dotimes (i count fmt-ok)
      (let* ((r (+ rela-buf (* i 12)))
             (r-off (mem-read 32 r))
             (r-info (mem-read 32 (+ r 4)))
             (r-add (sext 32 (mem-read 32 (+ r 8))))
             (rtype (logand r-info #xFF))
             (sym-idx (ash r-info -8))
             (sym-off (* sym-idx 16)))
        (declare (type u32 r r-off r-info rtype sym-idx sym-off)
                 (type (signed-byte 32) r-add))
        (when (<= (+ sym-off 16) sym-size)
          (let* ((st-name (mem-read 32 (+ sym-buf sym-off)))
                 (st-val (mem-read 32 (+ sym-buf sym-off 4)))
                 (st-shndx (mem-read 16 (+ sym-buf sym-off 14)))
                 (sym-addr 0)
                 (patch-addr (if (>= r-off taddr) r-off (wrap 32 (+ taddr r-off)))))
            (declare (type u32 st-name st-val patch-addr sym-addr) (type u16 st-shndx))
            (cond ((and (< st-shndx shnum) (= (aref *sec-type* st-shndx) +sht-rpl-imports+))
                   (setq sym-addr (cafe-register-import (+ str-buf st-name))
                         *wiiu-imports-bound* (+ *wiiu-imports-bound* 1)))
                  ((and (< st-shndx shnum) (/= (aref *sec-addr* st-shndx) 0))
                   (setq sym-addr (if (>= st-val (aref *sec-addr* st-shndx))
                                      st-val
                                      (wrap 32 (+ (aref *sec-addr* st-shndx) st-val)))))
                  (t (setq sym-addr st-val)))
            (let ((val (wrap 32 (+ sym-addr r-add))))
              (declare (type u32 val))
              (case rtype
                (#.+r-ppc-addr32+
                 (wiiu-write32 patch-addr val))
                (#.+r-ppc-addr16-lo+
                 (wiiu-write16 patch-addr (ldb (byte 16 0) val)))
                (#.+r-ppc-addr16-hi+
                 (wiiu-write16 patch-addr (ldb (byte 16 16) val)))
                (#.+r-ppc-addr16-ha+
                 (let ((hi (ldb (byte 16 16) (wrap 32 (+ val #x8000)))))
                   (declare (type u16 hi))
                   (wiiu-write16 patch-addr hi)))
                (#.+r-ppc-rel24+
                 (let* ((delta (wrap 32 (- val patch-addr)))
                        (old (wiiu-read32 patch-addr))
                        (nw (logior (logand old #xFC000003) (logand delta #x03FFFFFC))))
                   (declare (type u32 delta old nw))
                   (wiiu-write32 patch-addr nw)))
                (#.+r-ppc-ghs-rel16-lo+
                 (let ((delta (wrap 32 (- val patch-addr))))
                   (declare (type u32 delta))
                   (wiiu-write16 patch-addr (ldb (byte 16 0) delta))))
                (#.+r-ppc-ghs-rel16-hi+
                 (let ((delta (wrap 32 (- val patch-addr))))
                   (declare (type u32 delta))
                   (wiiu-write16 patch-addr (ldb (byte 16 16) delta))))
                (#.+r-ppc-ghs-rel16-ha+
                 (let ((delta (wrap 32 (- val patch-addr))))
                   (declare (type u32 delta))
                   (wiiu-write16 patch-addr (ldb (byte 16 16) (wrap 32 (+ delta #x8000))))))))))))))

(defun load-rpx (base size)
  "Load a Cafe OS RPX/RPL image from staging BASE."
  (declare (type u32 base size))
  (let ((entry (stage-r32 base 24))
        (shoff (stage-r32 base 32))
        (shent (stage-r16 base 46))
        (shnum (stage-r16 base 48))
        (sym-sec 0)
        (str-sec 0))
    (declare (type u32 entry shoff sym-sec str-sec) (type u16 shent shnum))
    (when (or (< shent 40) (= shnum 0) (> shnum +max-sections+) (> (+ shoff (* shnum shent)) size))
      (return-from load-rpx fmt-e-format))
    (setq *inflate-cursor* +inflate-scratch+ *wiiu-imports-bound* 0)
    (dotimes (i +max-sections+)
      (setf (aref *sec-buf* i) 0 (aref *sec-size* i) 0 (aref *sec-addr* i) 0
            (aref *sec-type* i) 0 (aref *sec-info* i) 0))
    ;; Pass 1: unpack sections and load ALLOC PROGBITS / NOBITS
    (dotimes (i shnum)
      (let* ((sh (+ shoff (* i shent)))
             (stype (stage-r32 base (+ sh 4)))
             (sflags (stage-r32 base (+ sh 8)))
             (saddr (stage-r32 base (+ sh 12)))
             (soff (stage-r32 base (+ sh 16)))
             (ssize (stage-r32 base (+ sh 20)))
             (slink (stage-r32 base (+ sh 24)))
             (sinfo (stage-r32 base (+ sh 28))))
        (declare (type u32 sh stype sflags saddr soff ssize slink sinfo))
        (setf (aref *sec-addr* i) saddr
              (aref *sec-type* i) stype
              (aref *sec-info* i) sinfo)
        (cond ((= stype +sht-nobits+)
               (when (and (/= (logand sflags +shf-alloc+) 0) (> ssize 0))
                 (stage-zero-guest saddr ssize)))
              ((> ssize 0)
               (multiple-value-bind (buf rsz err) (rpx-unpack-section base size soff ssize sflags)
                 (declare (type u32 buf rsz) (type (signed-byte 32) err))
                 (when (/= err fmt-ok) (return-from load-rpx err))
                 (setf (aref *sec-buf* i) buf (aref *sec-size* i) rsz)
                 (when (= stype +sht-symtab+)
                   (setq sym-sec i str-sec slink))
                 (when (and (= stype +sht-progbits+) (/= (logand sflags +shf-alloc+) 0))
                   (stage-copy-to-guest saddr buf rsz)))))))
    ;; Pass 2: apply SHT_RELA relocations
    (when (and (> sym-sec 0) (< str-sec shnum))
      (let ((sym-buf (aref *sec-buf* sym-sec))
            (sym-sz (aref *sec-size* sym-sec))
            (str-buf (aref *sec-buf* str-sec)))
        (declare (type u32 sym-buf sym-sz str-buf))
        (dotimes (i shnum)
          (when (and (= (aref *sec-type* i) +sht-rela+) (> (aref *sec-size* i) 0))
            (let ((target (aref *sec-info* i)))
              (declare (type u32 target))
              (when (< target shnum)
                (rpx-apply-rela shnum (aref *sec-buf* i) (aref *sec-size* i)
                                target sym-buf sym-sz str-buf)))))))
    (setq *wiiu-entry* entry *wiiu-image-kind* 2)
    fmt-ok))

(defun wiiu-load-bytes (base size)
  "Load a Cafe OS RPX/RPL or big-endian PowerPC ELF32 from staging address BASE."
  (declare (type u32 base size))
  (cond ((< size 52) fmt-e-format)
        ((/= (stage-r32 base 0) +elf32-magic+) fmt-e-format)
        ((or (/= (stage-r8 base 4) 1) (/= (stage-r8 base 5) 2) (/= (stage-r16 base 18) +em-ppc+))
         fmt-e-unsupported)
        (t
         (let ((etype (stage-r16 base 16)))
           (declare (type u16 etype))
           (cond ((= etype +et-cafe-rpl+) (load-rpx base size))
                 ((= etype +et-exec+) (load-elf32-exec base size))
                 (t fmt-e-unsupported))))))

(defun wiiu-load-file (path-arg)
  "Read RPX/RPL or ELF32 file from CLI arg PATH-ARG into staging memory and load it."
  (declare (type u32 path-arg))
  (arg-file-load (size path-arg +stage-base+ 52 +stage-size+) "wiiu" "the executable"
    (wiiu-load-bytes +stage-base+ size)))

(defun init-espresso-core (cpu pir)
  (declare (type ppu cpu) (type u32 pir))
  (dotimes (i 32)
    (setf (aref (ppu-gpr cpu) i) 0 (aref (ppu-fpr cpu) i) 0 (aref (ppu-ps1 cpu) i) 0))
  (dotimes (i 1024) (setf (aref (ppu-spr cpu) i) 0))
  (dotimes (i 16) (setf (aref (ppu-sr cpu) i) 0))
  (setf (ppu-cr cpu) 0 (ppu-lr cpu) (cafe-thunk-addr +cafe-exit+) (ppu-ctr cpu) 0
        (ppu-xer cpu) 0 (ppu-fpscr cpu) 0 (ppu-pc cpu) *wiiu-entry* (ppu-npc cpu) *wiiu-entry*
        (ppu-reserve-valid cpu) 0 (ppu-exc cpu) 0
        ;; MSR: FP=1 (bit 13), ME=1 (bit 12), EE=1 (bit 15); real mode for Cafe OS HLE
        (ppu-msr cpu) #x0000B000 (ppu-hid2 cpu) 0
        (ppu-tbo cpu) 0 (ppu-dec-tb cpu) 0
        (aref (ppu-spr cpu) +spr-pir+) pir
        (aref (ppu-spr cpu) +spr-upir+) pir
        (aref (ppu-gpr cpu) 1) (- +default-stack+ (* pir #x40000)))
  nil)

(defun wiiu-boot ()
  "Initialise all three Espresso cores (PIR 0, 1, 2) and start on Core 1 at *wiiu-entry*."
  (init-espresso-core *core0* 0)
  (init-espresso-core *core1* 1)
  (init-espresso-core *core2* 2)
  (wiiu-select-core 1)
  nil)
