;;;; virtnet.lisp - VirtIO Network Device (virtio-net, device ID 1) over dev.bus.virtio.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; OASIS Virtual I/O Device (VIRTIO) Version 1.2 Specification ([VIRTIO12]),
;;;; Section 5.1 ("Network Device"): feature bits (5.1.3), device configuration
;;;; layout (5.1.4), virtio_net_hdr (5.1.6), packet TX/RX (5.1.6.2-5.1.6.4),
;;;; and control virtqueue commands (5.1.6.5).
;;;;
;;;; Built with DEFVIRTIO over :dev.bus.virtio so the device works identically
;;;; over PCI (legacy/transitional/modern), MMIO (v1/v2), and CCW transports,
;;;; on both split and packed virtqueues. Per-device state (RX filter flags,
;;;; VLAN filter bitmap, TX/RX staging buffers, and counters) is kept inside
;;;; VIO's baseline DEV-REGS array (4096 u32 words, unused by dev.bus.virtio),
;;;; so multiple virtio-net instances coexist without global mutable state.
;;;;
;;;; Not described yet: TSO/UFO/GSO segmentation offload (HOST_TSO4/6/ECN/UFO),
;;;; RSS / hash reporting, and dynamic guest offload toggling (CTRL_GUEST_OFFLOADS).

(in-package :dev.net.virtnet)

;; Status bits ([VIRTIO12] 5.1.4)
(defconstant +virtnet-s-link-up+  1)
(defconstant +virtnet-s-announce+ 2)

;; virtio_net_hdr flags ([VIRTIO12] 5.1.6)
(defconstant +vn-hdr-f-needs-csum+ 1)
(defconstant +vn-hdr-f-data-valid+ 2)

;; Control virtqueue classes & commands ([VIRTIO12] 5.1.6.5)
(defconstant +vn-ctrl-rx+        0)
(defconstant +vn-ctrl-rx-promisc+  0)
(defconstant +vn-ctrl-rx-allmulti+ 1)
(defconstant +vn-ctrl-rx-alluni+   2)
(defconstant +vn-ctrl-rx-nomulti+  3)
(defconstant +vn-ctrl-rx-nouni+    4)
(defconstant +vn-ctrl-rx-nobcast+  5)

(defconstant +vn-ctrl-mac+       1)
(defconstant +vn-ctrl-mac-table+   0)
(defconstant +vn-ctrl-mac-addr+    1)

(defconstant +vn-ctrl-vlan+      2)
(defconstant +vn-ctrl-vlan-add+    0)
(defconstant +vn-ctrl-vlan-del+    1)

(defconstant +vn-ctrl-announce+  3)
(defconstant +vn-ctrl-ann-ack+     0)

(defconstant +vn-ctrl-mq+        4)
(defconstant +vn-ctrl-mq-pairs+    0)

(defconstant +vn-ctrl-ok+        0)
(defconstant +vn-ctrl-err+       1)

;; Per-device storage layout inside (dev-regs d) (4096 u32 words)
(defconstant +st-rx-flags+   0)           ; bit0=promisc, 1=allmulti, 2=alluni, 3=nomulti, 4=nouni, 5=nobcast
(defconstant +st-pairs+      1)           ; active virtqueue pairs (default 1)
(defconstant +st-tx-lo+      2)
(defconstant +st-tx-hi+      3)
(defconstant +st-rx-lo+      4)
(defconstant +st-rx-hi+      5)
(defconstant +st-ctrl-cmds+  6)
(defconstant +st-rx-pend+    7)           ; length of staged RX packet (0 = none)
(defconstant +st-vlan-base+  16)          ; 128 words = 4096-bit VLAN filter bitmap (16..143)
(defconstant +st-tx-buf+     256)         ; 1024 words = 4096-byte TX staging buffer
(defconstant +st-rx-buf+     1280)        ; 1024 words = 4096-byte RX staging buffer
(defconstant +vn-max-pkt+    4096)

;;; ---- Packed byte buffer helpers inside (dev-regs d) -----------------------------------------

(defun vn-st (d idx)
  (declare (type vio d) (type u32 idx))
  (aref (dev-regs d) idx))

(defun vn-set-st (d idx v)
  (declare (type vio d) (type u32 idx v))
  (setf (aref (dev-regs d) idx) v)
  nil)

(defun vn-buf-rd8 (d base off)
  (declare (type vio d) (type u32 base off))
  (let ((w (aref (dev-regs d) (+ base (ash off -2))))
        (sh (* 8 (logand off 3))))
    (declare (type u32 w sh))
    (logand (ash w (- sh)) #xFF)))

(defun vn-buf-wr8 (d base off v)
  (declare (type vio d) (type u32 base off v))
  (let* ((wi (+ base (ash off -2)))
         (sh (* 8 (logand off 3)))
         (mask (wrap 32 (ash #xFF sh)))
         (old (aref (dev-regs d) wi)))
    (declare (type u32 wi sh mask old))
    (setf (aref (dev-regs d) wi)
          (logior (logand old (wrap 32 (lognot mask))) (wrap 32 (ash (logand v #xFF) sh)))))
  nil)

(defun vn-inc64 (d lo-idx hi-idx)
  (declare (type vio d) (type u32 lo-idx hi-idx))
  (let ((nlo (wrap 32 (+ (vn-st d lo-idx) 1))))
    (declare (type u32 nlo))
    (vn-set-st d lo-idx nlo)
    (when (= nlo 0) (vn-set-st d hi-idx (wrap 32 (+ (vn-st d hi-idx) 1)))))
  nil)

(defun virtnet-tx-frames (d)
  (declare (type vio d))
  (logior (vn-st d +st-tx-lo+) (ash (vn-st d +st-tx-hi+) 32)))

(defun virtnet-rx-frames (d)
  (declare (type vio d))
  (logior (vn-st d +st-rx-lo+) (ash (vn-st d +st-rx-hi+) 32)))

(defun virtnet-ctrl-cmds (d)
  (declare (type vio d))
  (vn-st d +st-ctrl-cmds+))

(defun virtnet-rx-flags (d)
  (declare (type vio d))
  (vn-st d +st-rx-flags+))

;;; ---- Machine / test TX hook -----------------------------------------------------------------

(declaim (notinline virtnet-tx-hook))

(defun virtnet-tx-hook (d len)
  "Called when a TX Ethernet frame of LEN bytes is staged in (dev-regs d) at +ST-TX-BUF+."
  (declare (type vio d) (type u32 len) (ignore d len))
  nil)

;;; ---- Header sizing & checksum helper ([VIRTIO12] 5.1.6) -------------------------------------

(defun vn-hdr-len (d)
  "virtio_net_hdr size: 12 bytes for VERSION_1 or MRG_RXBUF, else 10 bytes (legacy)."
  (declare (type vio d))
  (if (or (not (vio-legacy-p d)) (vio-has d 15)) 12 10))

(defun vn-ctrl-q (d)
  "Control virtqueue index: 2 * max_virtqueue_pairs when MQ is negotiated, else 2 ([VIRTIO12] 5.1.2)."
  (declare (type vio d))
  (if (vio-has d 22)
      (* 2 (max 1 (wrap 32 (vio-cfg-get d 8 2))))
      2))

(defun vn-complete-csum (d len csum-start csum-offset)
  "Complete partial 16-bit one's complement checksum in TX staging buffer ([VIRTIO12] 5.1.6.2)."
  (declare (type vio d) (type u32 len csum-start csum-offset))
  (let ((cso (+ csum-start csum-offset)))
    (declare (type u32 cso))
    (when (and (< csum-start len) (<= (+ cso 2) len))
      (let ((sum 0) (i csum-start))
        (declare (type u32 sum i))
        (loop while (< (+ i 1) len) do
          (setq sum (+ sum (logior (ash (vn-buf-rd8 d +st-tx-buf+ i) 8)
                                   (vn-buf-rd8 d +st-tx-buf+ (+ i 1))))
                i (+ i 2)))
        (when (< i len)
          (setq sum (+ sum (ash (vn-buf-rd8 d +st-tx-buf+ i) 8))))
        (loop while (> sum #xFFFF) do
          (setq sum (+ (logand sum #xFFFF) (ash sum -16))))
        (let ((cs (logand (lognot sum) #xFFFF)))
          (declare (type u32 cs))
          (vn-buf-wr8 d +st-tx-buf+ cso (logand (ash cs -8) #xFF))
          (vn-buf-wr8 d +st-tx-buf+ (+ cso 1) (logand cs #xFF))))))
  nil)

;;; ---- RX delivery & filtering ([VIRTIO12] 5.1.6.3-5.1.6.4) -----------------------------------

(defun vn-rx-accept-p (d buf len)
  (declare (type vio d) (type (simple-array u8 (4096)) buf) (type u32 len))
  (when (< len 6) (return-from vn-rx-accept-p nil))
  (let ((flags (vn-st d +st-rx-flags+)))
    (declare (type u32 flags))
    (when (logbitp 0 flags) (return-from vn-rx-accept-p t)) ; PROMISC
    (let ((bcast (and (= (aref buf 0) #xFF) (= (aref buf 1) #xFF) (= (aref buf 2) #xFF)
                      (= (aref buf 3) #xFF) (= (aref buf 4) #xFF) (= (aref buf 5) #xFF)))
          (mcast (logbitp 0 (aref buf 0))))
      (cond
        (bcast (not (logbitp 5 flags)))  ; NOBCAST
        (mcast (and (not (logbitp 3 flags)) ; NOMULTI
                    (or (logbitp 1 flags) t))) ; ALLMULTI or default accept
        (t
         (when (logbitp 4 flags) (return-from vn-rx-accept-p nil)) ; NOUNI
         (when (logbitp 2 flags) (return-from vn-rx-accept-p t))   ; ALLUNI
         (and (= (aref buf 0) (logand (vio-cfg-get d 0 1) #xFF))
              (= (aref buf 1) (logand (vio-cfg-get d 1 1) #xFF))
              (= (aref buf 2) (logand (vio-cfg-get d 2 1) #xFF))
              (= (aref buf 3) (logand (vio-cfg-get d 3 1) #xFF))
              (= (aref buf 4) (logand (vio-cfg-get d 4 1) #xFF))
              (= (aref buf 5) (logand (vio-cfg-get d 5 1) #xFF))))))))

(defun vn-deliver-rx-staged (d q)
  "Deliver staged RX packet from +ST-RX-BUF+ into receive virtqueue Q -> 1 delivered, 0 waiting."
  (declare (type vio d) (type u32 q))
  (let ((len (vn-st d +st-rx-pend+)))
    (declare (type u32 len))
    (when (or (= len 0) (not (vio-live-p d)) (not (vio-queue-ready-p d q)))
      (return-from vn-deliver-rx-staged 0))
    (let* ((hlen (vn-hdr-len d))
           (mrg (vio-has d 15))
           (sent 0)
           (nbufs 0)
           (first-chain 0)
           (first-written 0))
      (declare (type u32 hlen sent nbufs first-written) (type u64 first-chain))
      (unless (vio-pop d q) (return-from vn-deliver-rx-staged 0))
      (let ((olen (wrap 32 (min (vio-out-len d) #xFFFFFFFF))))
        (declare (type u32 olen))
        (when (< olen hlen)
          (vio-push d q (vio-chain d) 0)
          (vio-flush d q)
          (return-from vn-deliver-rx-staged 0))
        ;; Zero virtio_net_hdr (flags=0, gso_type=NONE, num_buffers written below)
        (dotimes (i hlen) (vio-out8 d i 0))
        (let ((chunk (min (- olen hlen) len)))
          (declare (type u32 chunk))
          (dotimes (i chunk)
            (vio-out8 d (+ hlen i) (vn-buf-rd8 d +st-rx-buf+ i)))
          (setq sent chunk nbufs 1 first-chain (vio-chain d) first-written (+ hlen chunk)))
        ;; With MRG_RXBUF, write num_buffers=1 for single buffer or scatter across more buffers
        (if (or (= sent len) (not mrg))
            (progn
              (when (= hlen 12) (vio-vout16 d 10 1))
              (vio-push d q first-chain first-written)
              (vio-flush d q))
            ;; Multi-buffer scatter under MRG_RXBUF ([VIRTIO12] 5.1.6.3.1)
            (let* ((wseg (vio-seg-in-count d))
                   (nb-addr (if (and (< wseg (vio-seg-count d)) (>= (vio-seg-len d wseg) 12))
                                (+ (vio-seg-addr d wseg) 10) 0))
                   (more 1))
              (declare (type u32 wseg more) (type u64 nb-addr))
              (vio-vout16 d 10 1)
              (vio-push d q first-chain first-written)
              (loop while (and (< sent len) (= more 1) (< nbufs 16)) do
                (if (vio-pop d q)
                    (let* ((c2 (vio-chain d))
                           (o2 (wrap 32 (min (vio-out-len d) #xFFFFFFFF)))
                           (ch2 (min o2 (- len sent))))
                      (declare (type u64 c2) (type u32 o2 ch2))
                      (dotimes (i ch2)
                        (vio-out8 d i (vn-buf-rd8 d +st-rx-buf+ (+ sent i))))
                      (setq sent (+ sent ch2) nbufs (+ nbufs 1))
                      (vio-push d q c2 ch2))
                    (setq more 0)))
              (when (/= nb-addr 0)
                (vio-wr d nb-addr 2 nbufs (vo-be d)))
              (vio-flush d q)))
        (vn-set-st d +st-rx-pend+ 0)
        (vn-inc64 d +st-rx-lo+ +st-rx-hi+)
        1))))

(defun virtnet-receive (d buf len)
  "Inject an incoming Ethernet frame BUF[0..LEN) into virtio-net D -> 1 accepted/delivered, 0 dropped."
  (declare (type vio d) (type (simple-array u8 (4096)) buf) (type u32 len))
  (when (or (= len 0) (> len +vn-max-pkt+)) (return-from virtnet-receive 0))
  (unless (vn-rx-accept-p d buf len) (return-from virtnet-receive 0))
  (dotimes (i len) (vn-buf-wr8 d +st-rx-buf+ i (aref buf i)))
  (vn-set-st d +st-rx-pend+ len)
  (if (= (vn-deliver-rx-staged d 0) 1) 1 1))

;;; ---- TX & Control Virtqueues ([VIRTIO12] 5.1.6.2, 5.1.6.5) ----------------------------------

(defun vn-handle-tx (d q)
  (declare (type vio d) (type u32 q))
  (when (and (vio-live-p d) (vio-queue-ready-p d q))
    (let ((left +vio-qsize+) (hlen (vn-hdr-len d)))
      (declare (type u32 left hlen))
      (loop while (and (> left 0) (vio-pop d q)) do
        (let ((chain (vio-chain d))
              (ilen (wrap 32 (min (vio-in-len d) #xFFFFFFFF))))
          (declare (type u64 chain) (type u32 ilen))
          (setq left (- left 1))
          (when (> ilen hlen)
            (let ((flags (vio-in8 d 0))
                  (csum-start (wrap 32 (vio-vin16 d 6)))
                  (csum-offset (wrap 32 (vio-vin16 d 8)))
                  (plen (min (- ilen hlen) +vn-max-pkt+)))
              (declare (type u32 flags csum-start csum-offset plen))
              (dotimes (i plen)
                (vn-buf-wr8 d +st-tx-buf+ i (vio-in8 d (+ hlen i))))
              (when (and (logbitp 0 flags) (vio-has d 0)) ; CSUM feature + NEEDS_CSUM flag
                (vn-complete-csum d plen csum-start csum-offset))
              (vn-inc64 d +st-tx-lo+ +st-tx-hi+)
              (virtnet-tx-hook d plen)))
          (vio-push d q chain 0)))
      (vio-flush d q)))
  nil)

(defun vn-handle-ctrl (d q)
  "Process control virtqueue commands ([VIRTIO12] 5.1.6.5)."
  (declare (type vio d) (type u32 q))
  (when (and (vio-live-p d) (vio-queue-ready-p d q))
    (let ((left +vio-qsize+))
      (declare (type u32 left))
      (loop while (and (> left 0) (vio-pop d q)) do
        (let ((chain (vio-chain d))
              (ilen (wrap 32 (min (vio-in-len d) #xFFFFFFFF)))
              (olen (wrap 32 (min (vio-out-len d) #xFFFFFFFF)))
              (ack +vn-ctrl-err+))
          (declare (type u64 chain) (type u32 ilen olen ack))
          (setq left (- left 1))
          (when (and (>= ilen 2) (>= olen 1))
            (let ((cls (vio-in8 d 0)) (cmd (vio-in8 d 1)))
              (declare (type u32 cls cmd))
              (vn-set-st d +st-ctrl-cmds+ (wrap 32 (+ (vn-st d +st-ctrl-cmds+) 1)))
              (cond
                ;; VIRTIO_NET_CTRL_RX (class 0)
                ((and (= cls +vn-ctrl-rx+) (<= cmd +vn-ctrl-rx-nobcast+) (>= ilen 3))
                 (let ((on (if (/= (vio-in8 d 2) 0) 1 0))
                       (f (vn-st d +st-rx-flags+)))
                   (declare (type u32 on f))
                   (vn-set-st d +st-rx-flags+
                              (if (= on 1)
                                  (logior f (ash 1 cmd))
                                  (logand f (wrap 32 (lognot (ash 1 cmd))))))
                   (setq ack +vn-ctrl-ok+)))
                ;; VIRTIO_NET_CTRL_MAC (class 1)
                ((and (= cls +vn-ctrl-mac+) (= cmd +vn-ctrl-mac-addr+) (>= ilen 8))
                 (dotimes (i 6) (vio-cfg-put d i 1 (vio-in8 d (+ 2 i))))
                 (setq ack +vn-ctrl-ok+))
                ((and (= cls +vn-ctrl-mac+) (= cmd +vn-ctrl-mac-table+))
                 (setq ack +vn-ctrl-ok+))
                ;; VIRTIO_NET_CTRL_VLAN (class 2)
                ((and (= cls +vn-ctrl-vlan+) (or (= cmd +vn-ctrl-vlan-add+) (= cmd +vn-ctrl-vlan-del+)) (>= ilen 4))
                 (let* ((vid (logand (wrap 32 (vio-vin16 d 2)) #xFFF))
                        (wi (+ +st-vlan-base+ (ash vid -5)))
                        (bit (ash 1 (logand vid 31))))
                   (declare (type u32 vid wi bit))
                   (vn-set-st d wi (if (= cmd +vn-ctrl-vlan-add+)
                                       (logior (vn-st d wi) bit)
                                       (logand (vn-st d wi) (wrap 32 (lognot bit)))))
                   (setq ack +vn-ctrl-ok+)))
                ;; VIRTIO_NET_CTRL_ANNOUNCE (class 3)
                ((and (= cls +vn-ctrl-announce+) (= cmd +vn-ctrl-ann-ack+))
                 (let ((st (wrap 32 (vio-cfg-get d 6 2))))
                   (declare (type u32 st))
                   (vio-cfg-put d 6 2 (logand st (lognot +virtnet-s-announce+)))
                   (setq ack +vn-ctrl-ok+)))
                ;; VIRTIO_NET_CTRL_MQ (class 4)
                ((and (= cls +vn-ctrl-mq+) (= cmd +vn-ctrl-mq-pairs+) (>= ilen 4))
                 (let ((pairs (wrap 32 (vio-vin16 d 2)))
                       (maxp (wrap 32 (vio-cfg-get d 8 2))))
                   (declare (type u32 pairs maxp))
                   (when (and (>= pairs 1) (<= pairs maxp))
                     (vn-set-st d +st-pairs+ pairs)
                     (setq ack +vn-ctrl-ok+))))
                (t (setq ack +vn-ctrl-err+)))))
          (when (>= olen 1) (vio-out8 d 0 ack))
          (vio-push d q chain (if (>= olen 1) 1 0))))
      (vio-flush d q)))
  nil)

(defun vn-kick (d q)
  (declare (type vio d) (type u32 q))
  (let ((cq (vn-ctrl-q d)))
    (declare (type u32 cq))
    (cond
      ((= q cq) (vn-handle-ctrl d q))
      ((and (< q cq) (= (logand q 1) 0)) (vn-deliver-rx-staged d q))
      ((< q cq) (vn-handle-tx d q))
      (t nil)))
  nil)

(defun vn-reset (d)
  (declare (type vio d))
  (vn-set-st d +st-rx-flags+ 0)
  (vn-set-st d +st-pairs+ 1)
  (vn-set-st d +st-rx-pend+ 0)
  (dotimes (i 128) (vn-set-st d (+ +st-vlan-base+ i) 0))
  nil)

;;; ---- DEFVIRTIO Declaration ([VIRTIO12] 5.1) -------------------------------------------------

(defvirtio virtnet :type :net :class #x020000
  :features ((csum 0 :since 9)
             (guest-csum 1 :since 9)
             (ctrl-guest-offloads 2 :since 10)
             (mtu 3 :since 10)
             (mac 5 :since 9)
             (gso 6 :since 9 :legacy t)
             (guest-tso4 7 :since 9)
             (guest-tso6 8 :since 9)
             (guest-ecn 9 :since 9)
             (guest-ufo 10 :since 9)
             (host-tso4 11 :since 9)
             (host-tso6 12 :since 9)
             (host-ecn 13 :since 9)
             (host-ufo 14 :since 9)
             (mrg-rxbuf 15 :since 9)
             (status 16 :since 9)
             (ctrl-vq 17 :since 9)
             (ctrl-rx 18 :since 9)
             (ctrl-vlan 19 :since 9)
             (ctrl-rx-extra 20 :since 9)
             (guest-announce 21 :since 9)
             (mq 22 :since 10)
             (ctrl-mac-addr 23 :since 10))
  :offer (csum guest-csum mtu mac mrg-rxbuf status ctrl-vq ctrl-rx ctrl-vlan guest-announce mq ctrl-mac-addr)
  :needs ((ctrl-rx ctrl-vq)
          (ctrl-vlan ctrl-vq)
          (ctrl-rx-extra ctrl-vq)
          (guest-announce ctrl-vq)
          (mq ctrl-vq)
          (ctrl-mac-addr ctrl-vq))
  :config ((mac0 0 1 :rw t :init #x52)
           (mac1 1 1 :rw t :init #x54)
           (mac2 2 1 :rw t :init #x00)
           (mac3 3 1 :rw t :init #x12)
           (mac4 4 1 :rw t :init #x34)
           (mac5 5 1 :rw t :init #x5A)
           (status 6 2 :init 1)
           (max-virtqueue-pairs 8 2 :init 1)
           (mtu 10 2 :init 1500))
  :queues (max-virtqueue-pairs 2 1)
  :queue-size 256
  :kick vn-kick
  :reset vn-reset)

(defun virtnet-set-mac (d b0 b1 b2 b3 b4 b5)
  "Configure 6-byte Ethernet MAC address in virtio-net config space."
  (declare (type vio d) (type u32 b0 b1 b2 b3 b4 b5))
  (vio-cfg-put d 0 1 (logand b0 #xFF))
  (vio-cfg-put d 1 1 (logand b1 #xFF))
  (vio-cfg-put d 2 1 (logand b2 #xFF))
  (vio-cfg-put d 3 1 (logand b3 #xFF))
  (vio-cfg-put d 4 1 (logand b4 #xFF))
  (vio-cfg-put d 5 1 (logand b5 #xFF))
  nil)

(defun virtnet-set-link (d up)
  "Set link-up status (UP = 1 or 0) and send configuration change notification."
  (declare (type vio d) (type u32 up))
  (let* ((st (wrap 32 (vio-cfg-get d 6 2)))
         (nst (if (/= up 0) (logior st +virtnet-s-link-up+) (logand st (lognot +virtnet-s-link-up+)))))
    (declare (type u32 st nst))
    (vio-cfg-put d 6 2 nst)
    (vio-config-notify d))
  nil)
