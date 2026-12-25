;;;; virtrng.lisp - VirtIO entropy source (device ID 4) over dev.bus.virtio.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [VIRTIO12] Section 5.4 (Entropy Device) and [VIRTIO13] Section 5.4:
;;;;   - Device ID 4 (+VIO-ID-RNG+), transitional PCI ID 1005h, PCI class 00FF00h.
;;;;   - One virtqueue: 0 = requestq. No device-specific feature bits or config space.
;;;;   - Each request places one or more device-writable buffers into requestq;
;;;;     the device fills them with entropy (up to MAX-BYTES per request) and
;;;;     returns the exact number of bytes written in the used ring entry.

(in-package :dev.crypto.virtrng)

(defconstant +vrng-default-seed+ #x9E3779B97F4A7C15)
(defconstant +vrng-default-max+ 4096)
(defconstant +vrng-ent-cap+ 256)

(defvirtio vrng-vio :type :rng :class #x00FF00 :queues 1 :queue-size 64 :in-order t)

(defstruct (virtrng (:include vio))
  (seed +vrng-default-seed+ :type u64)
  (state +vrng-default-seed+ :type u64)
  (max-bytes +vrng-default-max+ :type u32)
  ;; Optional host-injected entropy ring buffer (drained before PRNG)
  (ent-buf (make-array 256 :element-type 'u8 :initial-element 0) :type (simple-array u8 (256)))
  (ent-head 0 :type u32)
  (ent-cnt 0 :type u32)
  ;; Cached 64-bit PRNG output word (consumed 8 bytes at a time)
  (word 0 :type u64)
  (word-rem 0 :type u32)
  (bytes-served 0 :type u64))

(defun virtrng-splitmix64 (r)
  "Advance 64-bit SplitMix64 generator -> next u64."
  (declare (type virtrng r))
  (let* ((s (wrap 64 (+ (virtrng-state r) #x9E3779B97F4A7C15)))
         (z (wrap 64 (* (logxor s (ash s -30)) #xBF58476D1CE4E5B9)))
         (z2 (wrap 64 (* (logxor z (ash z -27)) #x94D049BB133111EB))))
    (declare (type u64 s z z2))
    (setf (virtrng-state r) s)
    (logxor z2 (ash z2 -31))))

(defun virtrng-next-byte (r)
  (declare (type virtrng r))
  (cond ((> (virtrng-ent-cnt r) 0)
         (let ((b (aref (virtrng-ent-buf r) (virtrng-ent-head r))))
           (declare (type u8 b))
           (setf (virtrng-ent-head r) (logand (+ (virtrng-ent-head r) 1) 255)
                 (virtrng-ent-cnt r) (- (virtrng-ent-cnt r) 1))
           b))
        (t
         (when (= (virtrng-word-rem r) 0)
           (setf (virtrng-word r) (virtrng-splitmix64 r) (virtrng-word-rem r) 8))
         (let ((b (logand (virtrng-word r) #xFF)))
           (declare (type u8 b))
           (setf (virtrng-word r) (ash (virtrng-word r) -8)
                 (virtrng-word-rem r) (- (virtrng-word-rem r) 1))
           b))))

(defun virtrng-set-seed (r seed)
  (declare (type virtrng r) (type u64 seed))
  (setf (virtrng-seed r) seed (virtrng-state r) seed (virtrng-word r) 0 (virtrng-word-rem r) 0)
  nil)

(defun virtrng-set-max-bytes (r max-bytes)
  (declare (type virtrng r) (type u32 max-bytes))
  (setf (virtrng-max-bytes r) (max 1 max-bytes))
  nil)

(defun virtrng-feed (r byte)
  "Push one external entropy byte into the device's FIFO -> 1 on accept, 0 when full."
  (declare (type virtrng r) (type u32 byte))
  (if (>= (virtrng-ent-cnt r) +vrng-ent-cap+)
      0
      (let ((tail (logand (+ (virtrng-ent-head r) (virtrng-ent-cnt r)) 255)))
        (declare (type u32 tail))
        (setf (aref (virtrng-ent-buf r) tail) (logand byte #xFF)
              (virtrng-ent-cnt r) (+ (virtrng-ent-cnt r) 1))
        1)))

(defun virtrng-setup (r rev)
  "Initialise VirtIO entropy device R for revision REV (9..13)."
  (declare (type virtrng r) (type u32 rev))
  (vrng-vio-setup r rev)
  (setf (virtrng-seed r) +vrng-default-seed+ (virtrng-state r) +vrng-default-seed+
        (virtrng-max-bytes r) +vrng-default-max+
        (virtrng-ent-head r) 0 (virtrng-ent-cnt r) 0
        (virtrng-word r) 0 (virtrng-word-rem r) 0
        (virtrng-bytes-served r) 0)
  nil)

(defun virtrng-reset (r)
  (declare (type virtrng r))
  (vio-reset r)
  (setf (virtrng-state r) (virtrng-seed r)
        (virtrng-word r) 0 (virtrng-word-rem r) 0)
  nil)

(defun virtrng-req (r q)
  (declare (type virtrng r) (type u32 q) (ignore q))
  (let ((n (wrap 32 (min (vio-out-len r) (virtrng-max-bytes r)))))
    (declare (type u32 n))
    (dotimes (i n)
      (vio-out8 r i (virtrng-next-byte r)))
    (setf (virtrng-bytes-served r) (+ (virtrng-bytes-served r) n))
    n))

(defun virtrng-event (r ev)
  "Act on a transport event EV -> EV to pass again next turn, or +VIO-EV-NONE+."
  (declare (type virtrng r) (type u32 ev))
  (let ((again +vio-ev-none+))
    (declare (type u32 again))
    (cond ((< ev #x10000)
           (let ((left (if (vio-queue-ready-p r ev) (aref (vo-q-size r) ev) 0)))
             (declare (type u32 left))
             (loop while (and (> left 0) (vio-pop r ev))
                   do (let* ((chain (vio-chain r)) (len (virtrng-req r ev)))
                        (declare (type u64 chain) (type u32 len))
                        (setq left (- left 1))
                        (unless (= len +vio-later+) (vio-push r ev chain len))))
             (vio-flush r ev)
             (when (and (= left 0) (vio-more-p r ev)) (setq again ev))))
          ((= ev +vio-ev-reset+)
           (setf (virtrng-word r) 0 (virtrng-word-rem r) 0))
          (t nil))
    again))
