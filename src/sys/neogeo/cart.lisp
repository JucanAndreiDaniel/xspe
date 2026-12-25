;;;; cart.lisp - Neo Geo cartridge and ROM loaders: raw P-ROM or single-file .neo container, plus optional BIOS/S/M/C ROMs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Supports:
;;;; - Single-file .neo containers (4-byte magic "NEO\x01", 4096-byte header
;;;;   with little-endian u32 sizes for P, S, M, V1, V2, C ROMs at offsets
;;;;   04h..18h, followed by the ROM payloads in that order).
;;;; - Raw big-endian 68000 P-ROM binaries (.bin, .p1).
;;;; - Optional sidecar loaders for System BIOS (--bios), Fix S-ROM (--srom),
;;;;   Sprite C-ROM (--crom), and Z80 M1 ROM (--mrom). V1 and V2 are the YM2610's ADPCM-A and ADPCM-B
;;;;   samples; a container without V2 has ADPCM-B read V1 ([MAME] src/mame/snk/neogeo.cpp:1365-1369).

(in-package :sys.neogeo)

(defun copy-guest-bytes (dst src len)
  (declare (type u32 dst src len))
  (dotimes (i len)
    (mem-write 8 (+ dst i) (mem-read 8 (+ src i))))
  nil)

(defun cart-copy-samples (dst src len v)
  "LEN bytes of the samples' ROM V(1 or 2) to DST, at most +ADPCM-MAX+ -> the size taken"
  (declare (type u32 dst src len v))
  (let ((n (min len +adpcm-max+)))
    (declare (type u32 n))
    (when (> len n)
      (say 0 "neogeo: the V" (dec v) " ROM is " (udec len) " bytes, only " (udec n) " are loaded"))
    (copy-guest-bytes dst src n)
    n))

(defun cart-parse-neo (buf file-size)
  "unpack a NEO\\x01 container staged at BUF (FILE-SIZE bytes) -> 0 or fmt-e-format"
  (declare (type u32 buf file-size))
  (if (< file-size #x1000)
      (progn (say 0 "neogeo: .neo file is smaller than its 4096-byte header") fmt-e-format)
      (let* ((p-sz (mem-read 32 (+ buf #x04) :le))
             (s-sz (mem-read 32 (+ buf #x08) :le))
             (m-sz (mem-read 32 (+ buf #x0C) :le))
             (v1-sz (mem-read 32 (+ buf #x10) :le))
             (v2-sz (mem-read 32 (+ buf #x14) :le))
             (c-sz (mem-read 32 (+ buf #x18) :le))
             (off #x1000))
        (declare (type u32 p-sz s-sz m-sz v1-sz v2-sz c-sz off))
        (if (> (+ off p-sz s-sz m-sz v1-sz v2-sz c-sz) file-size)
            (progn (say 0 "neogeo: .neo payload sizes exceed file length") fmt-e-format)
            (progn
              (setq *prom-size* (min p-sz +prom-max+))
              (copy-guest-bytes +prom+ (+ buf off) *prom-size*)
              (setq off (+ off p-sz))
              (setq *srom-size* (min s-sz +srom-max+)
                    *srom-gen* (wrap 32 (+ *srom-gen* 1)))
              (copy-guest-bytes +srom+ (+ buf off) *srom-size*)
              (setq off (+ off s-sz))
              (setq *mrom-size* (min m-sz +mrom-max+))
              (copy-guest-bytes +mrom+ (+ buf off) *mrom-size*)
              (setq off (+ off m-sz))
              (setq *adpcma-size* (cart-copy-samples +adpcma+ (+ buf off) v1-sz 1))
              (setq off (+ off v1-sz))
              (setq *adpcmb-size* (cart-copy-samples +adpcmb+ (+ buf off) v2-sz 2))
              (setq off (+ off v2-sz))
              (setq *crom-size* (min c-sz +crom-max+))
              (copy-guest-bytes +crom+ (+ buf off) *crom-size*)
              (say 1 "neogeo: .neo loaded (P " (udec *prom-size*) ", S " (udec *srom-size*)
                   ", M " (udec *mrom-size*) ", V1 " (udec *adpcma-size*)
                   ", V2 " (udec *adpcmb-size*) ", C " (udec *crom-size*) " bytes)")
              0)))))

(defun cart-load (path-arg)
  "load a raw P-ROM or .neo container from CLI arg PATH-ARG -> 0 or error"
  (declare (type u32 path-arg))
  (let ((buf 0))
    (declare (type u32 buf))
    (arg-file-load (size path-arg (setq buf (stage-alloc size)) 8 #x02000000) "neogeo" "the cartridge"
      (if (and (>= size #x1000)
               (= (mem-read 8 buf) #x4E)        ; 'N'
               (= (mem-read 8 (+ buf 1)) #x45)  ; 'E'
               (= (mem-read 8 (+ buf 2)) #x4F)  ; 'O'
               (= (mem-read 8 (+ buf 3)) 1))
          (cart-parse-neo buf size)
          (progn
            (setq *adpcma-size* 0 *adpcmb-size* 0)
            (setq *prom-size* (min size +prom-max+))
            (copy-guest-bytes +prom+ buf *prom-size*)
            (say 1 "neogeo: raw P-ROM loaded (" (udec *prom-size*) " bytes)")
            0)))))

(defun bios-load (path-arg)
  (declare (type u32 path-arg))
  (arg-file-load (size path-arg +bios+ 8 +bios-max+) "neogeo" "the BIOS"
    (setq *bios-size* size)
    (say 1 "neogeo: BIOS loaded (" (udec size) " bytes)")
    0))

(defun srom-load (path-arg)
  (declare (type u32 path-arg))
  (arg-file-load (size path-arg +srom+ 32 +srom-max+) "neogeo" "the Fix S-ROM"
    (setq *srom-size* size *srom-gen* (wrap 32 (+ *srom-gen* 1)))
    (say 1 "neogeo: S-ROM loaded (" (udec size) " bytes)")
    0))

(defun crom-load (path-arg)
  (declare (type u32 path-arg))
  (arg-file-load (size path-arg +crom+ 128 +crom-max+) "neogeo" "the Sprite C-ROM"
    (setq *crom-size* size)
    (say 1 "neogeo: C-ROM loaded (" (udec size) " bytes)")
    0))

(defun mrom-load (path-arg)
  (declare (type u32 path-arg))
  (arg-file-load (size path-arg +mrom+ 1 +mrom-max+) "neogeo" "the Z80 M1 ROM"
    (setq *mrom-size* size)
    (say 1 "neogeo: M1 ROM loaded (" (udec size) " bytes)")
    0))
