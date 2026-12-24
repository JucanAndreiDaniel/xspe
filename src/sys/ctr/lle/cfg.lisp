;;;; src/sys/ctr/lle/cfg.lisp

(in-package :sys.ctr.lle)

;; --- Globals ---

(declaim (type u8 *cfg9-sysprot9* *cfg9-sysprot11* *cfg9-twlunitinfo*
                  *cfg11-wificnt* *cfg11-spi-cnt* *pdn-vram-cnt* *pdn-lcd-cnt*
                  *pdn-i2s-cnt* *pdn-camera-cnt* *pdn-dsp-cnt*))
(defparameter *cfg9-sysprot9* 0)
(defparameter *cfg9-sysprot11* 0)
(defparameter *cfg9-twlunitinfo* 0)
(defparameter *cfg11-wificnt* 0)
(defparameter *cfg11-spi-cnt* 0)
(defparameter *pdn-vram-cnt* 1)
(defparameter *pdn-lcd-cnt* 1)
(defparameter *pdn-i2s-cnt* 0)
(defparameter *pdn-camera-cnt* 0)
(defparameter *pdn-dsp-cnt* 0)

(declaim (type u16 *cfg9-cardpower* *cfg11-socinfo* *pdn-sleep-cnt* *pdn-fcram-cnt*))
(defparameter *cfg9-cardpower* 0)
(defparameter *cfg11-socinfo* 7)
(defparameter *pdn-sleep-cnt* 0)
(defparameter *pdn-fcram-cnt* 3)

(declaim (type u32 *cfg9-extmemcnt9* *cfg9-bootenv* *cfg9-unitinfo*
                   *cfg11-cdma-periph* *pdn-wake-enable* *pdn-wake-reason*
                   *cfg11-mp-clkcnt* *cfg11-mp-cnt* *cfg11-gpu-cnt*
                   *cfg11-br-ovl-cnt* *cfg11-br-ovl-val* *prng-state*))
(defparameter *cfg9-extmemcnt9* 0)
(defparameter *cfg9-bootenv* 0)
(defparameter *cfg9-unitinfo* 0)
(defparameter *cfg11-cdma-periph* 0)
(defparameter *pdn-wake-enable* 0)
(defparameter *pdn-wake-reason* 0)
(defparameter *cfg11-mp-clkcnt* 0)
(defparameter *cfg11-mp-cnt* 0)
(defparameter *cfg11-gpu-cnt* 0)
(defparameter *cfg11-br-ovl-cnt* 0)
(defparameter *cfg11-br-ovl-val* 0)
(defparameter *prng-state* #x12345678)

(declaim (type (simple-array u8 (4)) *cfg11-mp-bootcnt*))
(defparameter *cfg11-mp-bootcnt* (make-array 4 :element-type 'u8 :initial-element 0))

(declaim (type (simple-array u8 (8)) *cfg11-wram-code* *cfg11-wram-data*))
(defparameter *cfg11-wram-code* (make-array 8 :element-type 'u8 :initial-element 0))
(defparameter *cfg11-wram-data* (make-array 8 :element-type 'u8 :initial-element 0))

;; --- Functions ---

(defun cfg-reset ()
  "Reset all CFG registers to defaults."
  (setf *cfg9-sysprot9* 0)
  (setf *cfg9-sysprot11* 0)
  (setf *cfg9-twlunitinfo* 0)
  (setf *cfg11-wificnt* 0)
  (setf *cfg11-spi-cnt* 0)
  (setf *pdn-vram-cnt* 1)
  (setf *pdn-lcd-cnt* 1)
  (setf *pdn-i2s-cnt* 0)
  (setf *pdn-camera-cnt* 0)
  (setf *pdn-dsp-cnt* 0)
  (setf *cfg9-cardpower* 0)
  (setf *cfg11-socinfo* 7)
  (setf *pdn-sleep-cnt* 0)
  (setf *pdn-fcram-cnt* 3)
  (setf *cfg9-extmemcnt9* 0)
  (setf *cfg9-bootenv* 0)
  (setf *cfg9-unitinfo* 0)
  (setf *cfg11-cdma-periph* 0)
  (setf *pdn-wake-enable* 0)
  (setf *pdn-wake-reason* 0)
  (setf *cfg11-mp-clkcnt* 0)
  (setf *cfg11-mp-cnt* 0)
  (setf *cfg11-gpu-cnt* 0)
  (setf *cfg11-br-ovl-cnt* 0)
  (setf *cfg11-br-ovl-val* 0)
  (setf *prng-state* #x12345678)
  ;; WRAM code banks: slot N = bank N
  (dotimes (i 8)
    (setf (aref *cfg11-wram-code* i) (logand i 7)))
  ;; WRAM data banks: slot N = bank N
  (dotimes (i 8)
    (setf (aref *cfg11-wram-data* i) (logand i 7)))
  ;; MP boot count (PDN_LGR_CPU_CNT<0-3>: cores 0..1 ready = #x30, cores 2..3 off = 0)
  (setf (aref *cfg11-mp-bootcnt* 0) #x30
        (aref *cfg11-mp-bootcnt* 1) #x30
        (aref *cfg11-mp-bootcnt* 2) 0
        (aref *cfg11-mp-bootcnt* 3) 0)
  nil)

(defun prng-next ()
  "Xorshift32 PRNG, returns u32."
  (let ((x *prng-state*))
    (declare (type u32 x))
    (setf x (logand (logxor x (ash x 13)) #xFFFFFFFF))
    (setf x (logand (logxor x (ash x -17)) #xFFFFFFFF))
    (setf x (logand (logxor x (ash x 5)) #xFFFFFFFF))
    (setf *prng-state* x)
    x))

(defun cfg11-wram-byte-read (idx)
  (declare (type u32 idx))
  (cond
    ((< idx 8) (aref *cfg11-wram-code* idx))
    ((< idx 16) (aref *cfg11-wram-data* (- idx 8)))
    (t 0)))

(defun cfg11-wram-byte-write (idx b)
  (declare (type u32 idx) (type u8 b))
  (cond
    ((< idx 8) (setf (aref *cfg11-wram-code* idx) b))
    ((< idx 16) (setf (aref *cfg11-wram-data* (- idx 8)) b)))
  nil)

;; The registers that a word, or less, at their own address reaches. Each CPU sees its own set (an offset is the
;; address). The maps below have those that an access reaches by its size or byte by byte.
(defdevice cfg9 :size #x100000000)
(defdevreg cfg9 cardpower #x10000010 :place *cfg9-cardpower* :keep #xFFFF)
(defdevreg cfg9 extmemcnt9 #x10000200 :place *cfg9-extmemcnt9* :keep #xFF)
(defdevreg cfg9 bootenv #x10010000 :place *cfg9-bootenv*)
(defdevreg cfg9 unitinfo #x10010010 :place *cfg9-unitinfo*)
(defdevreg cfg9 twlunitinfo #x10010014 :place *cfg9-twlunitinfo* :keep #xFF)
;; each read draws the next number
(defdevreg cfg9 prng (#x10011000 :count 4 :stride 4) :access :ro :read (prng-next) :read-acts t)
(defdevreg cfg9 dsp-cnt #x10141230 :place *pdn-dsp-cnt* :keep #xFF)
(define-device-access cfg9 :read cfg9-register-read :write cfg9-register-write)

(defdevice cfg11 :size #x100000000)
(defdevreg cfg11 socinfo #x10000FFC :place *cfg11-socinfo* :keep #xFF)
(defdevreg cfg11 wificnt #x10140180 :place *cfg11-wificnt* :keep #xFF)
(defdevreg cfg11 spi-cnt #x101401C0 :place *cfg11-spi-cnt* :access :ro :read (logand *cfg11-spi-cnt* #x07)
  :write ((setq *cfg11-spi-cnt* (logand v #x07))))
(defdevreg cfg11 cdma-periph #x10140200 :place *cfg11-cdma-periph*)
(defdevreg cfg11 br-ovl-cnt #x10140420 :place *cfg11-br-ovl-cnt* :keep #xFF)
(defdevreg cfg11 br-ovl-val #x10140424 :place *cfg11-br-ovl-val*)
(defdevreg cfg11 socinfo-mirror #x10140FFC :place *cfg11-socinfo* :keep #xFF)
(defdevreg cfg11 sleep-cnt #x10141000 :place *pdn-sleep-cnt* :keep #xFFFF)
(defdevreg cfg11 wake-enable #x10141008 :place *pdn-wake-enable*)
(defdevreg cfg11 wake-reason #x1014100C :place *pdn-wake-reason*)
(defdevreg cfg11 gpu-cnt #x10141200 :place *cfg11-gpu-cnt*)
(defdevreg cfg11 vram-cnt #x10141204 :place *pdn-vram-cnt* :keep #xFF)
(defdevreg cfg11 lcd-cnt #x10141208 :place *pdn-lcd-cnt* :keep #xFF)
(defdevreg cfg11 fcram-cnt #x10141210 :place *pdn-fcram-cnt* :access :ro
  :write ((setq *pdn-fcram-cnt* (if (logbitp 0 v) 3 0))))
(defdevreg cfg11 i2s-cnt #x10141220 :place *pdn-i2s-cnt* :keep #xFF)
(defdevreg cfg11 camera-cnt #x10141224 :place *pdn-camera-cnt* :keep #xFF)
(defdevreg cfg11 dsp-cnt #x10141230 :place *pdn-dsp-cnt* :keep #xFF)
(defdevreg cfg11 mp-clkcnt #x10141300 :place *cfg11-mp-clkcnt*)
(defdevreg cfg11 mp-cnt #x10141304 :place *cfg11-mp-cnt*)
(define-device-access cfg11 :read cfg11-register-read :write cfg11-register-write)

(defun cfg-sysprot9-set (v)
  (declare (type u32 v))
  (setf *cfg9-sysprot9* (logand (logior *cfg9-sysprot9* v) #xFF))
  nil)

(defun cfg-sysprot11-set (v)
  (declare (type u32 v))
  (setf *cfg9-sysprot11* (logand (logior *cfg9-sysprot11* v) #xFF))
  nil)

;; Each CPU's registers by physical address. A word, or less, at a register's own address reaches it (the PRNG's at
;; any address of its words). Some are reached by the access's size or byte by byte: they stand first.
(defbusmap cfg9-window (:bits 32 :sizes (8 16 32) :order :le :aligned :own :open 0)
  ;; SYSPROT: a byte each for the ARM9's half and the ARM11's, a write only sets bits
  (sysprot   #x10000000 1 :read (logand *cfg9-sysprot9* #xFF) :write (cfg-sysprot9-set v))
  (sysprot11 #x10000001 1 :read (logand *cfg9-sysprot11* #xFF) :write (cfg-sysprot11-set v))
  (prng      #x10011000 #x10 :read (cfg9-register-read a) :write (cfg9-register-write a v))
  (registers (:decode #x3 0) :read (cfg9-register-read a) :write (cfg9-register-write a v)))

(defbusmap cfg11-window (:bits 32 :sizes (8 16 32) :order :le :aligned :own :open 0)
  ;; the shared WRAM's 16 banks, a byte each
  (wram-banks #x10140000 16 :width 8 :read (cfg11-wram-byte-read off) :write (cfg11-wram-byte-write off (logand v #xFF)))
  ;; PDN_LGR_CPU_CNT<0-3>, on the New 3DS: cores 2 and 3 take writes
  (bootcnt-01 #x10141310 2 :width 8 :when (logbitp 2 *cfg11-socinfo*) :read (aref *cfg11-mp-bootcnt* off) :write :ignored)
  (bootcnt-23 #x10141312 2 :width 8 :when (logbitp 2 *cfg11-socinfo*)
              :read (aref *cfg11-mp-bootcnt* (+ 2 off))
              :write (setf (aref *cfg11-mp-bootcnt* (+ 2 off)) (logior (logand v #x0F) (* #x30 (logand v 1)))))
  (registers (:decode #x3 0) :read (cfg11-register-read a) :write (cfg11-register-write a v)))
