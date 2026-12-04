;;;; prx.lisp - PRX modules: loading and starting them, the kernel's linker.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A game may load PRX modules of its own (a SELF wrapping an ELF of type
;;;; 0xFFA4) from its disc or its data, start them, and call the functions
;;;; they export through import stubs, as it calls the firmware's. LV2's part:
;;;;   _sys_prx_load_module (480)   the file, read whole through sys_fs into
;;;;                                staging, goes to PRX-LOAD-IMAGE, which the
;;;;                                loader defines (src/sys/ps3/loader/prx.lisp):
;;;;                                its segments in the PRX arena (alloc.lisp),
;;;;                                relocated, its module information read, its
;;;;                                own imports bound; -> the module's id
;;;;   _sys_prx_start_module (481)  command 1: the module's exports are linked
;;;;                                (below) and the option gets its module_start
;;;;                                OPD, or -1; command 2: module_start's result,
;;;;                                SYS_PRX_RESIDENT (0) keeps the module started,
;;;;                                another value stops it and is returned
;;;; and sysPrxForUser's sys_prx_load_module and sys_prx_start_module over
;;;; them; the latter calls module_start (args, argp) in the caller's thread,
;;;; through a tail call that returns into its own thunk, and stores what it
;;;; returns at RESULT.
;;;;
;;;; Linking. A module's exported libraries (libent entries whose attributes
;;;; have bit 0) are linked when it starts into the import tables (libstub
;;;; entries) of the executable and of every module loaded: each stub slot
;;;; whose library name and FNID match takes the export's OPD address, in
;;;; place of the unbound entry the loader gave it. A module loaded later is
;;;; linked against the modules started before it. The management entry
;;;; (attribute 0x8000 without bit 0) holds module_start (NID 0xBC9A0086) and
;;;; module_stop (0xAB779874). Layouts, NIDs and codes: RPCS3's
;;;; Emu/Cell/PPUModule.cpp, lv2/sys_prx.cpp and Modules/sys_prx_.cpp (facts
;;;; only). Not modelled: unloading, stopping, fixed addresses (flags),
;;;; exported variables.

(in-package :sys.ps3.lv2)

(defconstant prx-max 16)                   ; modules loaded at once
(defconstant prx-seg-max 4)                ; PT_LOAD segments of a module
(defconstant prx-id-base #x23000000)       ; sys_prx_object's tag
(defconstant prx-nid-module-start #xBC9A0086)
(defconstant prx-nid-module-stop #xAB779874)
(defconstant prx-attr-library 1)
(defconstant prx-attr-management #x8000)

(defconstant cell_prx_error_error #x80011001)
(defconstant cell_prx_error_unknown_module #x8001112E)
(defconstant cell_prx_error_already_started #x80011133)
(defconstant cell_prx_error_unsupported_prx_type #x80011148)
(defconstant cell_prx_error_unsupported_elf_type #x80011901)
(defconstant cell_prx_error_unsupported_relocation_type #x80011905)
(defconstant sys_prx_resident 0)

;; a module's state
(defconstant prx-free 0)
(defconstant prx-loaded 1)
(defconstant prx-starting 2)
(defconstant prx-started 3)
(defconstant prx-stopped 4)

;; a libent (export) or libstub (import) entry: the two share the first words
(define-guest-struct prx-lib
  (size u8) (unk0 u8) (version u16) (attributes u16) (num-func u16) (num-var u16)
  (num-tlsvar u16) (info-hash u8) (info-tlshash u8) (unk1 u8 2) (name u32) (nids u32)
  (addrs u32))

(defconstant prx-lib-default-size #x2C)

(declaim (type (simple-array (unsigned-byte 8) (16)) *prx-state*)
         (type (simple-array (unsigned-byte 32) (16)) *prx-toc* *prx-exports* *prx-exports-end*
               *prx-imports* *prx-imports-end* *prx-start* *prx-stop*)
         (type (simple-array (unsigned-byte 32) (64)) *prx-seg* *prx-call-lr* *prx-call-result*)
         (type (simple-array (unsigned-byte 8) (64)) *prx-call-slot*)
         (type (unsigned-byte 32) *prx-main-imports* *prx-main-imports-end*))
(defparameter *prx-state* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *prx-toc* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *prx-exports* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *prx-exports-end* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *prx-imports* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *prx-imports-end* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *prx-start* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *prx-stop* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
;; module I's segment J at PRX-MAX... (* I PRX-SEG-MAX) + J: its address in the PRX arena, 0 for none
(defparameter *prx-seg* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
;; the executable's import table, which the loader gives (src/sys/ps3/loader/elf.lisp)
(defparameter *prx-main-imports* 0)
(defparameter *prx-main-imports-end* 0)
;; sys_prx_start_module waiting for module_start, by thread slot: the module + 1 (0: none),
;; where its caller returns, where the result goes
(defparameter *prx-call-slot* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *prx-call-lr* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *prx-call-result* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))

(defun prx-reset ()
  (arena-reset *prx-arena*)
  (setq *prx-main-imports* 0 *prx-main-imports-end* 0)
  (dotimes (i prx-max)
    (setf (aref *prx-state* i) prx-free (aref *prx-toc* i) 0 (aref *prx-exports* i) 0
          (aref *prx-exports-end* i) 0 (aref *prx-imports* i) 0 (aref *prx-imports-end* i) 0
          (aref *prx-start* i) 0 (aref *prx-stop* i) 0))
  (dotimes (i 64)
    (setf (aref *prx-seg* i) 0 (aref *prx-call-slot* i) 0 (aref *prx-call-lr* i) 0
          (aref *prx-call-result* i) 0)))

(defun prx-id (slot)
  (declare (type (unsigned-byte 32) slot))
  (logior prx-id-base (+ slot 1)))

(defun prx-slot (id)
  "the slot of a loaded module's ID, or PRX-MAX"
  (declare (type (unsigned-byte 32) id))
  (let ((s (- (logand id #xFFFFFF) 1)))
    (if (and (= (logand id #xFF000000) prx-id-base) (>= (logand id #xFFFFFF) 1) (< s prx-max)
             (/= (aref *prx-state* s) prx-free))
        s
        prx-max)))

(defconstant prx-arena-end #x10000000)    ; where the mmapper's areas may start (mmapper.lisp)

(defun prx-arena-place (high)
  "put the PRX arena above the executable, whose last byte is at HIGH, up to PRX-ARENA-END"
  (declare (type (unsigned-byte 32) high))
  (let ((base (* #x10000 (ceiling (+ high 1) #x10000))))
    (declare (type (unsigned-byte 32) base))
    (setf (arena-base *prx-arena*) base
          (arena-count *prx-arena*) (if (>= base prx-arena-end)
                                        0
                                        (min arena-max-granules (ash (- prx-arena-end base) -16))))
    (arena-reset *prx-arena*)))

(defun prx-count ()
  "the modules loaded (sys_process_get_number_of_object)"
  (let ((n 0))
    (dotimes (i prx-max n)
      (when (/= (aref *prx-state* i) prx-free) (setq n (+ n 1))))))

(defun prx-free-slot (slot)
  "give back module SLOT's segments and the slot"
  (declare (type (unsigned-byte 32) slot))
  (dotimes (j prx-seg-max)
    (let ((k (+ (* slot prx-seg-max) j)))
      (arena-free *prx-arena* (aref *prx-seg* k))
      (setf (aref *prx-seg* k) 0)))
  (setf (aref *prx-state* slot) prx-free))

;; Defined by the loader (src/sys/ps3/loader/prx.lisp), over the SELF and ELF
;; readers: the module image of SIZE bytes at IMAGE (staging) into SLOT -> CELL_OK
;; with the slot's segments, TOC, export and import tables and entries set and its
;; imports bound, or an error code. Calls from this file go through the symbol.
(declaim (notinline prx-load-image))
(defun prx-load-image (image size slot)
  (declare (type (unsigned-byte 32) image size slot) (ignore image size slot))
  cell_prx_error_unsupported_prx_type)

;;; ---- the linker ----------------------------------------------------------------------------

(defun prx-names-equal (a b)
  "T when the NUL-terminated guest strings at A and B are equal (up to 128 bytes)"
  (declare (type (unsigned-byte 32) a b))
  (dotimes (i 128 t)
    (let ((x (mem-read 8 (+ a i))))
      (when (/= x (mem-read 8 (+ b i))) (return nil))
      (when (= x 0) (return t)))))

(defun prx-lib-next (p)
  (declare (type (unsigned-byte 32) p))
  (let ((size (guest-ref prx-lib size p)))
    (+ p (if (= size 0) prx-lib-default-size size))))

(defun prx-link-library (lib table end)
  "write the OPD addresses of the exported library at libent LIB into the
   stub slots of the same library and FNIDs in the libstub table [TABLE, END)
   -> the slots written"
  (declare (type (unsigned-byte 32) lib table end))
  (let ((p table) (n 0)
        (name (guest-ref prx-lib name lib)) (nids (guest-ref prx-lib nids lib))
        (addrs (guest-ref prx-lib addrs lib)) (nfunc (guest-ref prx-lib num-func lib)))
    (declare (type (unsigned-byte 32) p n))
    (loop while (< p end) do
      (when (prx-names-equal (guest-ref prx-lib name p) name)
        (let ((fnids (guest-ref prx-lib nids p)) (fstubs (guest-ref prx-lib addrs p)))
          (when (/= (guest-ref prx-lib num-var p) 0)
            (lib:say 1 "prx: TODO " (udec (guest-ref prx-lib num-var p)) " variables imported from "
                     (text name (lib:cstr-len name 128)) " are not linked"))
          (dotimes (j (guest-ref prx-lib num-func p))
            (let ((fnid (mem-read 32 (+ fnids (* 4 j)))))
              (dotimes (k nfunc)
                (when (= (mem-read 32 (+ nids (* 4 k))) fnid)
                  (mem-write 32 (+ fstubs (* 4 j)) (mem-read 32 (+ addrs (* 4 k))))
                  (setq n (+ n 1))
                  (return nil)))))))
      (setq p (prx-lib-next p)))
    n))

(defun prx-link-exports (slot table end)
  "link every library module SLOT exports into the libstub table [TABLE, END) -> the slots written"
  (declare (type (unsigned-byte 32) slot table end))
  (let ((p (aref *prx-exports* slot)) (n 0))
    (declare (type (unsigned-byte 32) p n))
    (loop while (< p (aref *prx-exports-end* slot)) do
      (when (logbitp 0 (guest-ref prx-lib attributes p))
        (setq n (+ n (prx-link-library p table end))))
      (setq p (prx-lib-next p)))
    n))

(defun prx-link-started-into (slot)
  "link the modules started before module SLOT into its import table (the loader calls this)"
  (declare (type (unsigned-byte 32) slot))
  (dotimes (i prx-max)
    (when (= (aref *prx-state* i) prx-started)
      (prx-link-exports i (aref *prx-imports* slot) (aref *prx-imports-end* slot)))))

;;; ---- starting -------------------------------------------------------------------------------

(defun prx-start-begin (slot)
  "command 1 of _sys_prx_start_module: SLOT starts and its exports are linked -> CELL_OK or an error"
  (declare (type (unsigned-byte 32) slot))
  (cond ((= slot prx-max) cell_esrch)
        ((/= (aref *prx-state* slot) prx-loaded)
         (if (= (aref *prx-state* slot) prx-started) cell_prx_error_already_started cell_prx_error_error))
        (t
         (setf (aref *prx-state* slot) prx-starting)
         (let ((n (prx-link-exports slot *prx-main-imports* *prx-main-imports-end*)))
           (declare (type (unsigned-byte 32) n))
           (dotimes (i prx-max)
             (when (and (/= i slot) (/= (aref *prx-state* i) prx-free))
               (setq n (+ n (prx-link-exports slot (aref *prx-imports* i) (aref *prx-imports-end* i))))))
           (lib:say 1 "prx: module " (hex (prx-id slot) 8) " starts, " (udec n) " import slots linked to it"))
         cell_ok)))

(defun prx-start-end (slot res)
  "command 2: module_start of SLOT returned RES -> CELL_OK, or RES when it does not stay resident"
  (declare (type (unsigned-byte 32) slot res))
  (if (= res sys_prx_resident)
      (progn (setf (aref *prx-state* slot) prx-started) cell_ok)
      (progn (lib:say 1 "prx: module " (hex (prx-id slot) 8) "'s module_start returned " (hex res 8)
                      ": it does not stay resident, stopped")
             (setf (aref *prx-state* slot) prx-stopped)
             res)))

;;; ---- the syscalls -----------------------------------------------------------------------------

(defun prx-read-file (cpu path)
  "the file at the guest PATH, read whole into staging -> its address, with its size in
   the scratch's word 2, or 0 with the sys_fs error in the scratch's word 0"
  (declare (type ppu cpu) (type (unsigned-byte 32) path))
  (let* ((w (prx-scratch))
         (e (call-lv2 "sys_fs_open" cpu path cell_fs_o_rdonly w 0 0 0)))
    (when (/= e cell_ok)
      (mem-write 32 w e)
      (return-from prx-read-file 0))
    (let* ((fd (mem-read 32 w))
           (e2 (call-lv2 "sys_fs_lseek" cpu fd 0 cell_fs_seek_end (+ w 8)))
           (size (if (= e2 cell_ok) (mem-read 64 (+ w 8)) 0))
           (buf (if (and (= e2 cell_ok) (> size 0) (< size #x10000000)) (lib:stage-alloc (wrap 32 size)) 0))
           (got 0))
      (declare (type (unsigned-byte 64) got))
      (when (/= buf 0)
        (call-lv2 "sys_fs_lseek" cpu fd 0 0 (+ w 8))
        (loop while (< got size) do
          (let ((r (call-lv2 "sys_fs_read" cpu fd (wrap 32 (+ buf got)) (- size got) (+ w 8))))
            (when (or (/= r cell_ok) (= (mem-read 64 (+ w 8)) 0)) (return nil))
            (setq got (+ got (mem-read 64 (+ w 8)))))))
      (call-lv2 "sys_fs_close" cpu fd)
      (cond ((/= e2 cell_ok) (mem-write 32 w e2) 0)
            ((or (= buf 0) (< got size)) (mem-write 32 w cell_enomem) 0)
            (t (mem-write 32 (+ w 8) (wrap 32 size)) buf)))))

(deflv2 480 "_sys_prx_load_module" ((path u32) (flags u64) (opt u32))
  (when (= path 0) (return-from hle cell_efault))
  (unless (= flags 0)
    (lib:say 1 "prx: _sys_prx_load_module of " (text path (guest-strnlen path 1024)) " with flags "
             (hex flags 16) ": only flags 0 are modelled, refused")
    (return-from hle cell_einval))
  (let ((slot prx-max))
    (declare (type (unsigned-byte 32) slot))
    (dotimes (i prx-max)
      (when (and (= slot prx-max) (= (aref *prx-state* i) prx-free)) (setq slot i)))
    (when (= slot prx-max)
      (lib:say 1 "prx: " (udec prx-max) " modules are loaded already: " (text path (guest-strnlen path 1024))
               " refused")
      (return-from hle cell_enomem))
    (let* ((mark lib::*stage-top*)
           (image (prx-read-file cpu path))
           (r (if (= image 0)
                  (mem-read 32 (prx-scratch))
                  (prx-load-image image (mem-read 32 (+ (prx-scratch) 8)) slot))))
      (setq lib::*stage-top* mark)
      (cond ((/= r cell_ok)
             (prx-free-slot slot)
             (lib:say 1 "prx: " (text path (guest-strnlen path 1024)) " is not loaded: " (hex r 8))
             r)
            (t
             (setf (aref *prx-state* slot) prx-loaded)
             (lib:say 1 "prx: " (text path (guest-strnlen path 1024)) " is module " (hex (prx-id slot) 8)
                      " at " (hex (aref *prx-seg* (* slot prx-seg-max)) 8))
             (prx-id slot))))))

;; the option of _sys_prx_start_module: size, cmd, entry, res, entry2 (u64 each)
(deflv2 481 "_sys_prx_start_module" ((id u32) (flags u64) (opt u32))
  (let ((slot (prx-slot id)))
    (cond ((or (= id 0) (= opt 0)) cell_einval)
          ((= slot prx-max) cell_esrch)
          (t (case (logand (mem-read 64 (+ opt 8)) #xF)
               (1 (let ((r (prx-start-begin slot)))
                    (when (= r cell_ok)
                      (mem-write 64 (+ opt 16) (if (= (aref *prx-start* slot) 0)
                                                   #xFFFFFFFFFFFFFFFF
                                                   (aref *prx-start* slot))))
                    r))
               (2 (prx-start-end slot (wrap 32 (mem-read 64 (+ opt 24)))))
               (t cell_prx_error_error))))))

(defhle "sysPrxForUser" "sys_prx_load_module" ((path u32) (flags u64) (opt u32))
  (call-lv2 "_sys_prx_load_module" cpu path flags opt))

;; Called again through its thunk when module_start returns, its result in r3.
(defhle "sysPrxForUser" "sys_prx_start_module"
    ((id u32) (args u32) (argp u32) (result u32) (flags u64) (opt u32))
  (:returns void)
  (let ((th *thr-current*))
    (if (/= (aref *prx-call-slot* th) 0)
        (let ((slot (- (aref *prx-call-slot* th) 1)) (res (wrap 32 (hle-gpr cpu 3))))
          (setf (aref *prx-call-slot* th) 0)
          (mem-write 32 (aref *prx-call-result* th) res)
          (prx-start-end slot res)
          (setf (ppu-npc cpu) (aref *prx-call-lr* th) (hle-gpr cpu 3) cell_ok))
        (let* ((slot (prx-slot id))
               (r (if (= result 0) cell_einval (prx-start-begin slot))))
          (cond ((/= r cell_ok) (setf (hle-gpr cpu 3) (wrap 64 (sext 32 r))))
                ((= (aref *prx-start* slot) 0)
                 (mem-write 32 result 0)
                 (prx-start-end slot 0)
                 (setf (hle-gpr cpu 3) cell_ok))
                (t
                 (setf (aref *prx-call-slot* th) (+ slot 1)
                       (aref *prx-call-lr* th) (wrap 32 (ppu-lr cpu))
                       (aref *prx-call-result* th) result)
                 (hle-tail-call cpu (aref *prx-start* slot)
                                (hle-thunk-address (hle-index "sysPrxForUser" "sys_prx_start_module"))
                                args argp)))))))
