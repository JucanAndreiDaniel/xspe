;;;; flash.lisp - the firmware's flash (/dev_flash): a dump's files, and open stand-ins for its fonts.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; No firmware is needed. With a firmware dump (a directory the host has for
;;;; /dev_flash: the unix resolute's --flash DIR, by default FS-ROOT/dev_flash
;;;; when there is one), /dev_flash is a mount as the others, read-only: cellFs
;;;; opens its files through the host and refuses every change with CELL_EROFS
;;;; (fs.lisp, fsdir.lisp). Without one it is no mount, and only the HLE's own
;;;; files of it open: the codecs' images (codec.lisp) and the fonts below.
;;;;
;;;; A program may read the firmware's fonts itself, as files, with a font
;;;; library of its own. No firmware is used: each font file the firmware has
;;;; [RPCS3] opens as an open font of its script, one face for all of the
;;;; script's families and weights ([NOTOFONTS]: Noto Sans for the Latin ones,
;;;; Noto Sans JP, SC and KR). The build fetches the four files
;;;; (cmake/ps3.cmake) and FLASH-FONT-PATH, which it writes, says where each
;;;; is; a stand-in the build could not fetch is not there, and its fonts are
;;;; refused by name. A font file a dump has is the console's own, and opens
;;;; in place of its stand-in.
;;;;
;;;; cellFs serves them (fs.lisp): a descriptor of kind FS-FD-FONT holds the
;;;; stand-in's number, its size and the position, and each read opens the
;;;; host file, reads and closes it, so that a descriptor holds no host handle
;;;; and a save state brings it back as it is.

(in-package :sys.ps3.lv2)

(eval-when (:compile-toplevel :load-toplevel :execute)
  ;; the firmware's font files [RPCS3], by the stand-in (FLASH-FONT-PATH's WHICH) each opens as
  (defparameter *flash-fonts*
    '((0 "SCE-PS3-RD-R-LATIN.TTF" "SCE-PS3-RD-L-LATIN.TTF" "SCE-PS3-RD-B-LATIN.TTF"
         "SCE-PS3-RD-R-LATIN2.TTF" "SCE-PS3-RD-L-LATIN2.TTF" "SCE-PS3-RD-B-LATIN2.TTF"
         "SCE-PS3-MT-R-LATIN.TTF" "SCE-PS3-SR-R-LATIN.TTF" "SCE-PS3-SR-R-LATIN2.TTF"
         "SCE-PS3-VR-R-LATIN.TTF" "SCE-PS3-VR-R-LATIN2.TTF")
      (1 "SCE-PS3-NR-R-JPN.TTF" "SCE-PS3-NR-L-JPN.TTF" "SCE-PS3-NR-B-JPN.TTF" "SCE-PS3-SR-R-JPN.TTF")
      (2 "SCE-PS3-DH-R-CGB.TTF")
      (3 "SCE-PS3-YG-R-KOR.TTF")))
  (defparameter *flash-font-dir* "/dev_flash/data/font/"))

;; the stand-in's number + 1 for the font file named by the LEN bytes at EA, 0 for any other name
(defmacro flash-font-named (ea len)
  (let ((clauses nil))
    (dolist (f *flash-fonts*)
      (dolist (name (rest f))
        (push `((and (= ,len ,(length name)) (guest-bytes= ,ea ,name)) ,(+ (first f) 1)) clauses)))
    `(cond ,@(reverse clauses) (t 0))))

;; T when the LEN-byte path at EA names something in the fonts' directory; the directory's length
(defmacro flash-font-dir-p (ea len)
  `(and (> ,len ,(length *flash-font-dir*)) (guest-bytes= ,ea ,*flash-font-dir*)))
(defmacro flash-font-dir-len () (length *flash-font-dir*))

(defun flash-font (ea len)
  "the stand-in's number + 1 when the LEN-byte guest path at EA is one of the firmware's font
   files, or 0"
  (declare (type (unsigned-byte 32) ea len))
  (if (flash-font-dir-p ea len)
      (flash-font-named (+ ea (flash-font-dir-len)) (- len (flash-font-dir-len)))
      0))

(defun flash-mounted (ea)
  "T when the host has a directory for /dev_flash, a firmware dump: EA is a guest path that
   FS-ON-FLASH holds, whose first 10 bytes are \"/dev_flash\""
  (declare (type (unsigned-byte 32) ea))
  (= (host-fs-stat ea 10) host-fs-eisdir))

(defun flash-dump-has (ea len)
  "T when a firmware dump has the file the LEN-byte guest path at EA (on the flash) names"
  (declare (type (unsigned-byte 32) ea len))
  (and (flash-mounted ea) (>= (host-fs-stat ea len) 0)))

(defun flash-font-size (which)
  "the size of font stand-in WHICH in bytes, negative when it is not there"
  (declare (type (unsigned-byte 32) which))
  (let* ((p (fs-path-scratch 1)) (h (lib:host-file-open p (flash-font-path which p))))
    (declare (type (unsigned-byte 32) p) (type (signed-byte 32) h))
    (if (< h 0)
        -1
        (let ((size (lib:host-file-size h)))
          (declare (type (signed-byte 64) size))
          (lib:host-file-close h)
          size))))

(defun flash-font-read (which off n ea)
  "N bytes at byte OFF of font stand-in WHICH to EA -> the bytes read, or negative.
   Opens/closes the host handle under sched_lock (protecting host_fd[] and path scratch) and
   releases sched_lock across the blocking host-file-read."
  (declare (type (unsigned-byte 32) which n ea) (type (unsigned-byte 64) off))
  (let* ((p (fs-path-scratch 1)) (h (lib:host-file-open p (flash-font-path which p))))
    (declare (type (unsigned-byte 32) p) (type (signed-byte 32) h))
    (if (< h 0)
        -1
        (let ((k (fs-with-sched-unlocked (lib:host-file-read (wrap 32 h) off ea n))))
          (declare (type (signed-byte 64) k))
          (lib:host-file-close h)
          k))))

(defun flash-font-missing (ea len)
  "the answer for the firmware font at EA (LEN bytes) whose stand-in is not there, said"
  (declare (type (unsigned-byte 32) ea len))
  (lib:say 0 "fs: " (text ea len)
           ": the open font that stands in for it is not in this build (cmake/ps3.cmake could not fetch it):"
           " CELL_ENOENT")
  cell_enoent)
