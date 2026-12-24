;;;; loader.lisp - FM Towns loaders: Phar Lap .EXP (MP/P3), IA-32 ELF32 and flat binary.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.towns)

(defconstant +default-load+ #x00010000)
(defconstant +default-sp+   #x003F0000)
(defconstant +stage-base+   #x01000000)      ; host file staging buffer in core memory

(declaim (type u32 *entry-pc* *entry-sp* *image-size*)
         (type u8 *image-fmt*))              ; 0=none, 1=EXP(MP), 2=EXP(P3), 3=ELF32, 4=raw

(defparameter *entry-pc* +default-load+)
(defparameter *entry-sp* +default-sp+)
(defparameter *image-fmt* 0)
(defparameter *image-size* 0)

(defun stg-u8 (base off)
  (declare (type u32 base off))
  (mem-read 8 (+ base off)))

(defun stg-u16 (base off)
  (declare (type u32 base off))
  (logior (stg-u8 base off) (ash (stg-u8 base (+ off 1)) 8)))

(defun stg-u32 (base off)
  (declare (type u32 base off))
  (logior (stg-u8 base off)
          (ash (stg-u8 base (+ off 1)) 8)
          (ash (stg-u8 base (+ off 2)) 16)
          (ash (stg-u8 base (+ off 3)) 24)))

(defun load-exp-mp (base len)
  "Load Phar Lap 'MP' 32-bit protected-mode .EXP executable from staging BASE."
  (declare (type u32 base len))
  (when (< len #x20) (return-from load-exp-mp 1))
  (let* ((rem-bytes (stg-u16 base 2))
         (pages (stg-u16 base 4))
         (hdr-paras (stg-u16 base 8))
         (hdr-size (* hdr-paras 16))
         (file-end (if (= pages 0) len
                       (if (= rem-bytes 0) (* pages 512) (+ (* (- pages 1) 512) rem-bytes))))
         (img-end (min len file-end))
         (esp (stg-u32 base #x10))
         (eip (stg-u32 base #x14))
         (dst +default-load+))
    (declare (type u32 rem-bytes pages hdr-paras hdr-size file-end img-end esp eip dst))
    (when (> hdr-size img-end) (return-from load-exp-mp 1))
    (let ((n (- img-end hdr-size)))
      (declare (type u32 n))
      (dotimes (i n)
        (when (< (+ dst i) +ram-size+)
          (setf (aref *ram* (+ dst i)) (stg-u8 base (+ hdr-size i)))))
      (setq *entry-pc* (if (< eip dst) (+ dst eip) eip)
            *entry-sp* (if (= esp 0) +default-sp+ (if (< esp dst) (+ dst esp) esp))
            *image-fmt* 1
            *image-size* n)))
  0)

(defun load-exp-p3 (base len)
  "Load Phar Lap 'P3' flat 32-bit protected-mode .EXP executable from staging BASE."
  (declare (type u32 base len))
  (when (< len #x78) (return-from load-exp-p3 1))
  (let* ((img-off (stg-u32 base #x2C))
         (img-len (stg-u32 base #x30))
         (eip (stg-u32 base #x74))
         (esp (if (>= len #x80) (stg-u32 base #x7C) 0))
         (dst +default-load+))
    (declare (type u32 img-off img-len eip esp dst))
    (when (or (> img-off len) (= img-len 0)) (return-from load-exp-p3 1))
    (let ((n (min img-len (- len img-off))))
      (declare (type u32 n))
      (dotimes (i n)
        (when (< (+ dst i) +ram-size+)
          (setf (aref *ram* (+ dst i)) (stg-u8 base (+ img-off i)))))
      (setq *entry-pc* (if (< eip dst) (+ dst eip) eip)
            *entry-sp* (if (= esp 0) +default-sp+ (if (< esp dst) (+ dst esp) esp))
            *image-fmt* 2
            *image-size* n)))
  0)

(defun load-elf32 (base len)
  "Load 32-bit little-endian EM_386 ELF32 executable from staging BASE into physical RAM."
  (declare (type u32 base len))
  (when (< len 52) (return-from load-elf32 1))
  ;; Check ELF32 (class=1), little-endian (data=1), EM_386 (machine=3)
  (when (or (/= (stg-u8 base 4) 1) (/= (stg-u8 base 5) 1) (/= (stg-u16 base 18) 3))
    (return-from load-elf32 1))
  (let ((entry (stg-u32 base 24))
        (phoff (stg-u32 base 28))
        (phentsize (stg-u16 base 42))
        (phnum (stg-u16 base 44))
        (loaded 0))
    (declare (type u32 entry phoff phentsize phnum loaded))
    (dotimes (i phnum)
      (let ((po (+ phoff (* i phentsize))))
        (declare (type u32 po))
        (when (<= (+ po 32) len)
          (let ((ptype (stg-u32 base po))
                (foff (stg-u32 base (+ po 4)))
                (vaddr (stg-u32 base (+ po 8)))
                (filesz (stg-u32 base (+ po 16)))
                (memsz (stg-u32 base (+ po 20))))
            (declare (type u32 ptype foff vaddr filesz memsz))
            (when (= ptype 1)                ; PT_LOAD
              (let ((cp (min filesz (if (<= foff len) (- len foff) 0))))
                (declare (type u32 cp))
                (dotimes (k cp)
                  (phys-write8 (wrap 32 (+ vaddr k)) (stg-u8 base (+ foff k))))
                (loop for k from cp below memsz do
                  (phys-write8 (wrap 32 (+ vaddr k)) 0))
                (setq loaded (+ loaded memsz))))))))
    (setq *entry-pc* entry *entry-sp* +default-sp+ *image-fmt* 3 *image-size* loaded))
  0)

(defun towns-load-staged (base len)
  "Detect format in staging buffer BASE (Phar Lap MP/P3 .EXP, IA-32 ELF32, or raw flat binary)."
  (declare (type u32 base len))
  (when (= len 0) (return-from towns-load-staged 1))
  (cond
    ;; ELF32
    ((and (>= len 52)
          (= (stg-u8 base 0) #x7F) (= (stg-u8 base 1) #x45)
          (= (stg-u8 base 2) #x4C) (= (stg-u8 base 3) #x46))
     (load-elf32 base len))
    ;; Phar Lap MP
    ((and (>= len #x20) (= (stg-u8 base 0) #x4D) (= (stg-u8 base 1) #x50))
     (load-exp-mp base len))
    ;; Phar Lap P3
    ((and (>= len #x78) (= (stg-u8 base 0) #x50) (= (stg-u8 base 1) #x33))
     (load-exp-p3 base len))
    ;; Raw flat 32-bit binary at +default-load+
    (t
     (let ((n (min len (- +ram-size+ +default-load+))))
       (declare (type u32 n))
       (dotimes (i n)
         (setf (aref *ram* (+ +default-load+ i)) (stg-u8 base i)))
       (setq *entry-pc* +default-load+ *entry-sp* +default-sp+ *image-fmt* 4 *image-size* n))
     0)))

(defun towns-load-bytes (buf len)
  "Stage byte vector BUF of length LEN and load into FM Towns RAM."
  (declare (type (simple-array u8 (*)) buf) (type u32 len))
  (dotimes (i len)
    (mem-write 8 (+ +stage-base+ i) (aref buf i)))
  (towns-load-staged +stage-base+ len))

(defun towns-load-file (path-arg)
  "Load an FM Towns image file from argv index PATH-ARG -> 0 on success."
  (declare (type u32 path-arg))
  (arg-file-load (size path-arg +stage-base+ 4 #x00400000) "towns" "the executable"
    (towns-load-staged +stage-base+ size)))
