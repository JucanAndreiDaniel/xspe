;;;; relocate.lisp - the dynamic relocations of every module, and their symbols bound across modules.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; What Horizon's rtld does before a program's code runs, for each module
;;;; in load order: its RELA and REL tables (DT_RELA, DT_REL), its RELR table
;;;; (DT_RELR) and its jump slots (DT_JMPREL, RELA or REL as DT_PLTREL says).
;;;; [ELF] and [AAELF64] (ELF for the Arm 64-bit Architecture, 5.7.12
;;;; "Dynamic relocations"):
;;;;
;;;;   R_AARCH64_RELATIVE  1027  B + A
;;;;   R_AARCH64_ABS64      257  S + A
;;;;   R_AARCH64_GLOB_DAT  1025  S + A
;;;;   R_AARCH64_JUMP_SLOT 1026  S + A
;;;;
;;;; B the module's base, A the addend (REL: the word at the place), S the
;;;; symbol's address. A symbol is looked up by name in every module in load
;;;; order, the first that defines it as global or weak (st_shndx not 0,
;;;; binding 1 or 2) wins; one no module defines is 0 and counted in
;;;; *REL-UNRESOLVED* (the HLE will bind the SDK's to its own functions). A
;;;; RELR entry ([ELF] gABI, DT_RELR): an even word is the offset of a word to
;;;; relocate by B, and the bitmaps after it cover the 63 words that follow
;;;; it, bit i the word i words on. The TLS relocations are not done yet
;;;; (*REL-UNKNOWN*).

(in-package :sys.horizon)

(defconstant +r-abs64+ 257)
(defconstant +r-glob-dat+ 1025)
(defconstant +r-jump-slot+ 1026)
(defconstant +r-relative+ 1027)

(declaim (type u32 *rel-relative* *rel-abs* *rel-glob* *rel-jump* *rel-relr* *rel-unresolved* *rel-unknown*))
(defparameter *rel-relative* 0)
(defparameter *rel-abs* 0)
(defparameter *rel-glob* 0)
(defparameter *rel-jump* 0)
(defparameter *rel-relr* 0)
(defparameter *rel-unresolved* 0)
(defparameter *rel-unknown* 0)

(defun str= (a b)
  "T when the NUL-terminated strings at A and B (wide) are equal"
  (declare (type u64 a b))
  (let ((i 0))
    (declare (type u64 i))
    (loop
      (let ((x (wr8 (+ a i))))
        (when (/= x (wr8 (+ b i))) (return nil))
        (when (= x 0) (return t))
        (setq i (+ i 1))))))

(defun symbol-find (name)
  "the address of the global or weak symbol named by the string at NAME
   (wide), defined in the first module that has it -> the address, or 0"
  (declare (type u64 name))
  (let ((found 0) (done 0))
    (declare (type u64 found) (type u8 done))
    (dotimes (m *mod-count*)
      (let ((base (aref *mod-base* m)))
        (dotimes (i (aref *mod-nsyms* m))
          (let* ((s (+ base (aref *mod-symtab* m) (* i +sym-size+)))
                 (info (wr8 (+ s 4)))
                 (bind (ash info -4))
                 (shndx (ash (wr32 (+ s 4)) -16)))
            (when (and (= done 0) (/= shndx 0) (or (= bind 1) (= bind 2))
                       (str= (+ base (aref *mod-strtab* m) (wr32 s)) name))
              (setq found (+ base (wr64 (+ s 8))) done 1))))))
    found))

(defun symbol-value-of (m index)
  "S of module M's symbol INDEX: its definition in some module, or 0"
  (declare (type u32 m) (type u64 index))
  (if (= index 0)
      0
      (let* ((base (aref *mod-base* m)) (s (+ base (aref *mod-symtab* m) (* index +sym-size+)))
             (shndx (ash (wr32 (+ s 4)) -16)) (bind (ash (wr8 (+ s 4)) -4)))
        (if (and (/= shndx 0) (= bind 0))
            (+ base (wr64 (+ s 8)))                    ; a local symbol: its own
            (let ((a (symbol-find (+ base (aref *mod-strtab* m) (wr32 s)))))
              (when (= a 0) (setq *rel-unresolved* (+ *rel-unresolved* 1)))
              a)))))

(defun relocate-one (m offset type sym addend)
  "apply one relocation of module M at OFFSET"
  (declare (type u32 m) (type u64 offset type sym addend))
  (let ((base (aref *mod-base* m)))
    (cond ((= type +r-relative+)
           (ww64 (+ base offset) (wrap 64 (+ base addend)))
           (setq *rel-relative* (+ *rel-relative* 1)))
          ((= type +r-abs64+)
           (ww64 (+ base offset) (wrap 64 (+ (symbol-value-of m sym) addend)))
           (setq *rel-abs* (+ *rel-abs* 1)))
          ((= type +r-glob-dat+)
           (ww64 (+ base offset) (wrap 64 (+ (symbol-value-of m sym) addend)))
           (setq *rel-glob* (+ *rel-glob* 1)))
          ((= type +r-jump-slot+)
           (ww64 (+ base offset) (wrap 64 (+ (symbol-value-of m sym) addend)))
           (setq *rel-jump* (+ *rel-jump* 1)))
          ((= type 0) nil)
          (t (setq *rel-unknown* (+ *rel-unknown* 1))))))

(defun relocate-table (m table size rela)
  "module M's relocations at TABLE (SIZE bytes): RELA = 1 for Elf64_Rela (24
   bytes), 0 for Elf64_Rel (16)"
  (declare (type u32 m) (type u64 table size) (type u8 rela))
  (let ((base (aref *mod-base* m)) (entry (if (= rela 1) 24 16)))
    (dotimes (i (floor size entry))
      (let* ((r (+ base table (* i entry)))
             (offset (wr64 r)) (info (wr64 (+ r 8))))
        (relocate-one m offset (ldb (byte 32 0) info) (ash info -32)
                      (if (= rela 1) (wr64 (+ r 16)) (wr64 (+ base offset))))))))

(defun relocate-relr (m)
  (declare (type u32 m))
  (let ((base (aref *mod-base* m)) (where 0))
    (declare (type u64 where))
    (dotimes (i (floor (aref *mod-relrsz* m) 8))
      (let ((e (wr64 (+ base (aref *mod-relr* m) (* 8 i)))))
        (if (= (logand e 1) 0)
            (progn
              (ww64 (+ base e) (wrap 64 (+ base (wr64 (+ base e)))))
              (setq *rel-relr* (+ *rel-relr* 1) where (+ e 8)))
            (progn
              (dotimes (k 63)
                (when (logbitp (+ k 1) e)
                  (let ((p (+ base where (* 8 k))))
                    (ww64 p (wrap 64 (+ base (wr64 p))))
                    (setq *rel-relr* (+ *rel-relr* 1)))))
              (setq where (+ where (* 63 8)))))))))

(defun relocate-all ()
  "apply every module's relocations, in load order"
  (setq *rel-relative* 0 *rel-abs* 0 *rel-glob* 0 *rel-jump* 0 *rel-relr* 0 *rel-unresolved* 0
        *rel-unknown* 0)
  (dotimes (m *mod-count*)
    (when (/= (aref *mod-relasz* m) 0) (relocate-table m (aref *mod-rela* m) (aref *mod-relasz* m) 1))
    (when (/= (aref *mod-relsz* m) 0) (relocate-table m (aref *mod-rel* m) (aref *mod-relsz* m) 0))
    (when (/= (aref *mod-relrsz* m) 0) (relocate-relr m))
    (when (/= (aref *mod-pltrelsz* m) 0)
      (relocate-table m (aref *mod-jmprel* m) (aref *mod-pltrelsz* m)
                      (if (= (aref *mod-pltrel* m) dt-rel) 0 1)))))
