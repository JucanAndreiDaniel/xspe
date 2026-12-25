;;;; prx.lisp - PRX modules: the image of a module LV2 loads at run time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (prx-load-image image size slot), which src/sys/ps3/lv2/prx.lisp
;;;; declares and calls from _sys_prx_load_module, takes a module file read
;;;; into staging (a SELF, decrypted to its ELF by self.lisp, or a plain
;;;; ELF) of type 0xFFA4 and puts it in module SLOT:
;;;;   PT_LOAD            each segment at an address of the PRX arena
;;;;                      (src/sys/ps3/lv2/alloc.lisp), the rest of its memory
;;;;                      size zeroed; at most PRX-SEG-MAX of them
;;;;   0x700000A4         the relocations, 24 bytes each: the offset (u64) in
;;;;                      the segment INDEX-ADDR (u8 at 11) to patch with the
;;;;                      address of segment INDEX-VALUE (u8 at 10; 0xFF: none)
;;;;                      plus the addend (u64 at 16), as the relocation TYPE
;;;;                      (u32 at 12) says
;;;;   module info        at the first segment's p_paddr - p_offset:
;;;;                      attributes, version, a 28-byte name, the TOC and the
;;;;                      export (libent) and import (libstub) tables
;;;; then binds the module's imports as the executable's are bound (elf.lisp)
;;;; and links into them the modules started before it. Layouts and the
;;;; relocation types: RPCS3's Emu/Cell/PPUModule.cpp (facts only).

(in-package :sys.ps3.loader)

(defconstant pt-prx-reloc #x700000A4)
(defconstant prx-reloc-size 24)

;; PowerPC64 ELF relocation types a PRX uses
(defconstant r-ppc64-addr32 1)
(defconstant r-ppc64-addr16-lo 4)
(defconstant r-ppc64-addr16-hi 5)
(defconstant r-ppc64-addr16-ha 6)
(defconstant r-ppc64-rel24 10)
(defconstant r-ppc64-rel14 11)
(defconstant r-ppc64-addr64 38)
(defconstant r-ppc64-rel64 44)
(defconstant r-ppc64-addr16-lo-ds 57)

(define-guest-struct prx-module-info
  (attributes u16) (version u8 2) (name u8 28) (toc u32) (exports u32) (exports-end u32)
  (imports u32) (imports-end u32))

(defun prx-seg-addr (slot i)
  "the address module SLOT's segment I was loaded at, 0 for none"
  (declare (type u32 slot i))
  (if (< i prx-seg-max) (aref *prx-seg* (+ (* slot prx-seg-max) i)) 0))

(defun prx-seg-size (elf i)
  (declare (type u32 elf i))
  (wrap 32 (guest-ref elf64-phdr memsz (elf-phdr elf i))))

(defun prx-relocate-one (raddr type data)
  "patch RADDR with DATA as relocation TYPE -> CELL_OK, or the error for a type not modelled"
  (declare (type u32 raddr type) (type u64 data))
  (case type
    (1 (mem-write 32 raddr (wrap 32 data)))
    (4 (mem-write 16 raddr (wrap 16 data)))
    (5 (mem-write 16 raddr (ldb (byte 16 16) data)))
    (6 (mem-write 16 raddr (wrap 16 (+ (ldb (byte 16 16) data) (if (logbitp 15 data) 1 0)))))
    (10 (mem-write 32 raddr (logior (logand (mem-read 32 raddr) #xFC000003)
                                    (logand (wrap 32 (- data raddr)) #x03FFFFFC))))
    (11 (mem-write 32 raddr (logior (logand (mem-read 32 raddr) #xFFFF0003)
                                    (logand (wrap 32 (- data raddr)) #x0000FFFC))))
    (38 (mem-write 64 raddr data))
    (44 (mem-write 64 raddr (wrap 64 (- data raddr))))
    (57 (mem-write 16 raddr (logior (logand (mem-read 16 raddr) 3) (logand (wrap 16 data) #xFFFC))))
    (t (say 1 "prx: relocation type " (udec type) " at " (hex raddr 8) " is not modelled")
       (return-from prx-relocate-one cell_prx_error_unsupported_relocation_type)))
  cell_ok)

(defun prx-relocate (elf ph slot)
  "apply the relocation segment at program header PH of the ELF at ELF to module SLOT -> CELL_OK or an error"
  (declare (type u32 elf ph slot))
  (let ((at (+ elf (wrap 32 (guest-ref elf64-phdr offset ph))))
        (n (floor (guest-ref elf64-phdr filesz ph) prx-reloc-size))
        (phnum (guest-ref elf64-ehdr phnum elf)))
    (declare (type u32 at))
    (dotimes (i n cell_ok)
      (let* ((r (+ at (* i prx-reloc-size)))
             (offset (mem-read 64 r))
             (index-value (mem-read 8 (+ r 10)))
             (index-addr (mem-read 8 (+ r 11)))
             (type (mem-read 32 (+ r 12)))
             (addend (mem-read 64 (+ r 16)))
             (seg (prx-seg-addr slot index-addr)))
        (when (or (= seg 0) (>= index-addr phnum) (>= offset (prx-seg-size elf index-addr)))
          (say 1 "prx: relocation " (udec i) " patches offset " (hex offset 8) " of segment " (udec index-addr)
               ", which the module does not load")
          (return cell_prx_error_unsupported_prx_type))
        (when (and (/= index-value #xFF) (= (prx-seg-addr slot index-value) 0))
          (say 1 "prx: relocation " (udec i) " points into segment " (udec index-value)
               ", which the module does not load")
          (return cell_prx_error_unsupported_prx_type))
        (let ((e (prx-relocate-one (wrap 32 (+ seg offset)) type
                                   (wrap 64 (+ (if (= index-value #xFF) 0 (prx-seg-addr slot index-value)) addend)))))
          (when (/= e cell_ok) (return e)))))))

(defun prx-read-specials (slot)
  "module SLOT's module_start, module_stop, module_prologue and module_epilogue, from its management export entry"
  (declare (type u32 slot))
  (let ((p (aref *prx-exports* slot)))
    (declare (type u32 p))
    (loop while (< p (aref *prx-exports-end* slot)) do
      (let ((attr (guest-ref prx-lib attributes p)))
        (when (and (not (logbitp 0 attr)) (logtest attr prx-attr-management))
          (let ((nids (guest-ref prx-lib nids p)) (addrs (guest-ref prx-lib addrs p)))
            (dotimes (i (guest-ref prx-lib num-func p))
              (let ((nid (mem-read 32 (+ nids (* 4 i)))) (addr (mem-read 32 (+ addrs (* 4 i)))))
                (cond ((= nid prx-nid-module-start) (setf (aref *prx-start* slot) addr))
                      ((= nid prx-nid-module-stop) (setf (aref *prx-stop* slot) addr))
                      ((and (= nid prx-nid-module-exit) (= (aref *prx-stop* slot) 0))
                       (setf (aref *prx-stop* slot) addr))
                      ((= nid prx-nid-module-prologue) (setf (aref *prx-prologue* slot) addr))
                      ((= nid prx-nid-module-epilogue) (setf (aref *prx-epilogue* slot) addr))))))))
      (setq p (prx-lib-next p)))))

(defun prx-load-image (image size slot)
  (declare (type u32 image size slot))
  (let ((elf image) (esize size))
    (declare (type u32 elf esize))
    (when (= (mem-read 32 image) sce-magic)
      (let ((n (self-to-elf image size)))
        (when (< n 0)
          (say 1 "prx: the SELF does not decrypt: " (dec n))
          (return-from prx-load-image cell_prx_error_unsupported_prx_type))
        (setq elf *self-elf* esize (wrap 32 n))))
    (unless (= (elf-check elf esize em-ppc64) fmt-ok)
      (return-from prx-load-image cell_prx_error_unsupported_prx_type))
    (unless (= (guest-ref elf64-ehdr type elf) et-prx)
      (say 1 "prx: ELF type " (hex (guest-ref elf64-ehdr type elf) 4) " is not a PRX (FFA4)")
      (return-from prx-load-image cell_prx_error_unsupported_elf_type))
    (let ((phnum (guest-ref elf64-ehdr phnum elf)) (nseg 0))
      (declare (type u32 nseg))
      ;; the segments
      (dotimes (i phnum)
        (let* ((ph (elf-phdr elf i))
               (off (guest-ref elf64-phdr offset ph))
               (filesz (guest-ref elf64-phdr filesz ph))
               (memsz (guest-ref elf64-phdr memsz ph)))
          (when (and (= (guest-ref elf64-phdr type ph) pt-load) (/= memsz 0))
            (when (>= i prx-seg-max)
              (say 1 "prx: segment " (udec i) " is past the " (udec prx-seg-max) " a module may load")
              (return-from prx-load-image cell_prx_error_unsupported_prx_type))
            (when (or (> (+ off filesz) esize) (> filesz memsz) (> memsz #x10000000))
              (return-from prx-load-image cell_prx_error_unsupported_prx_type))
            (let ((at (arena-alloc *prx-arena* (wrap 32 memsz) #x10000)))
              (when (= at 0)
                (say 1 "prx: no room in the PRX arena for segment " (udec i) " of " (hex memsz 8) " bytes")
                (return-from prx-load-image cell_enomem))
              (let ((k (+ (* slot prx-seg-max) i)))
                (setf (aref *prx-seg* k) at
                      (aref *prx-seg-size* k) (wrap 32 memsz)
                      (aref *prx-seg-filesz* k) (wrap 32 filesz)
                      (aref *prx-seg-type* k) (guest-ref elf64-phdr type ph)))
              (setq nseg (max nseg (+ i 1)))
              (guest-move at (+ elf off) (wrap 32 filesz))
              (guest-zero (+ at filesz) (wrap 32 (- memsz filesz)))))))
      (setf (aref *prx-seg-count* slot) nseg)
      ;; the relocations
      (dotimes (i phnum)
        (let ((ph (elf-phdr elf i)))
          (when (= (guest-ref elf64-phdr type ph) pt-prx-reloc)
            (let ((e (prx-relocate elf ph slot)))
              (unless (= e cell_ok) (return-from prx-load-image e))))))
      ;; the module information
      (let* ((ph0 (elf-phdr elf 0))
             (info (wrap 32 (+ (prx-seg-addr slot 0) (- (guest-ref elf64-phdr paddr ph0)
                                                        (guest-ref elf64-phdr offset ph0))))))
        (when (or (= (prx-seg-addr slot 0) 0) (= (guest-ref elf64-phdr paddr ph0) 0))
          (say 1 "prx: the module has no module information")
          (return-from prx-load-image cell_prx_error_unsupported_prx_type))
        (setf (aref *prx-toc* slot) (guest-ref prx-module-info toc info)
              (aref *prx-exports* slot) (guest-ref prx-module-info exports info)
              (aref *prx-exports-end* slot) (guest-ref prx-module-info exports-end info)
              (aref *prx-imports* slot) (guest-ref prx-module-info imports info)
              (aref *prx-imports-end* slot) (guest-ref prx-module-info imports-end info)
              (aref *prx-start* slot) 0 (aref *prx-stop* slot) 0
              (aref *prx-prologue* slot) 0 (aref *prx-epilogue* slot) 0 (aref *prx-info* slot) info)
        (prx-read-specials slot)
        (say 1 "prx: module " (text (+ info 4) (cstr-len (+ info 4) 28)) ", toc " (hex (aref *prx-toc* slot) 8)
             ", module_start " (hex (aref *prx-start* slot) 8)))
      ;; its imports: the HLE's, then the modules started already (the counts stay the executable's)
      (let ((imports *elf-imports*) (libs *elf-libs*) (unknown *elf-unknown*)
            (r (elf-bind-imports (aref *prx-imports* slot) (aref *prx-imports-end* slot))))
        (setq *elf-imports* imports *elf-libs* libs *elf-unknown* unknown)
        (when (< r 0) (return-from prx-load-image cell_prx_error_unsupported_prx_type)))
      (prx-link-started-into slot)
      (unless (prx-mle-p)
        (dotimes (i phnum)
          (let* ((ph (elf-phdr elf i))
                 (at (prx-seg-addr slot i))
                 (filesz (wrap 32 (guest-ref elf64-phdr filesz ph)))
                 (flags (guest-ref elf64-phdr flags ph)))
            (when (and (= (guest-ref elf64-phdr type ph) pt-load)
                       (/= at 0)
                       (/= filesz 0)
                       (logbitp 0 flags))
              (hle-match-scan at filesz)))))
      cell_ok)))
