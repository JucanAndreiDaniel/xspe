;;;; xinput1_3.lisp - xinput1_3.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/xinput1_3/xinput1_3.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "xinput1_3.dll" :path "C:\\Windows\\System32\\xinput1_3.dll")

;;; ---- Shared XInput implementation (xinput1_3, xinput1_4, xinput9_1_0) ----
;;; [WINESRC] dlls/xinput1_3/xinput_main.c, include/xinput.h; [MSDOCS-XINPUT]

(defconstant +xi-err-success+ 0)
(defconstant +xi-err-bad-args+ 160)
(defconstant +xi-err-not-connected+ 1167)
(defconstant +xi-err-empty+ 4306)
(defconstant +xi-err-insufficient-buf+ 122)
(defconstant +xi-user-max+ 4)

(declaim (type u8 *xi-enabled*)
         (type (simple-array u32 (4)) *xi-packet* *xi-last-hash*)
         (type (simple-array u16 (4)) *xi-motor-l* *xi-motor-r*))
(defparameter *xi-enabled* 1)
(defparameter *xi-packet* (make-array 4 :element-type 'u32 :initial-element 1))
(defparameter *xi-last-hash* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *xi-motor-l* (make-array 4 :element-type 'u16 :initial-element 0))
(defparameter *xi-motor-r* (make-array 4 :element-type 'u16 :initial-element 0))

;; Map host HID digital button bits (src/lib/hid.lisp) to XINPUT_GAMEPAD wButtons
(defun xi-map-buttons (raw include-guide)
  (declare (type u64 raw) (type u32 include-guide))
  (logior (if (logbitp 4 raw)  #x0001 0)  ; UP -> DPAD_UP
          (if (logbitp 6 raw)  #x0002 0)  ; DOWN -> DPAD_DOWN
          (if (logbitp 7 raw)  #x0004 0)  ; LEFT -> DPAD_LEFT
          (if (logbitp 5 raw)  #x0008 0)  ; RIGHT -> DPAD_RIGHT
          (if (logbitp 3 raw)  #x0010 0)  ; START
          (if (logbitp 0 raw)  #x0020 0)  ; SELECT -> BACK
          (if (logbitp 1 raw)  #x0040 0)  ; L3 -> LEFT_THUMB
          (if (logbitp 2 raw)  #x0080 0)  ; R3 -> RIGHT_THUMB
          (if (logbitp 10 raw) #x0100 0)  ; L1 -> LEFT_SHOULDER
          (if (logbitp 11 raw) #x0200 0)  ; R1 -> RIGHT_SHOULDER
          (if (and (= include-guide 1) (logbitp 16 raw)) #x0400 0) ; HOME -> GUIDE (Ex only)
          (if (logbitp 14 raw) #x1000 0)  ; SOUTH -> A
          (if (logbitp 13 raw) #x2000 0)  ; EAST -> B
          (if (logbitp 15 raw) #x4000 0)  ; WEST -> X
          (if (logbitp 12 raw) #x8000 0))) ; NORTH -> Y

(defun xi-invert-y (v)
  "Host HID Y is down-positive; XInput sThumbLY/RY is up-positive"
  (declare (type s32 v))
  (if (<= v -32768) 32767 (- v)))

(defun xi-trigger-u8 (axis-val digital-down)
  (declare (type s32 axis-val) (type u32 digital-down))
  (let ((u (min 255 (max 0 (ash axis-val -7)))))
    (declare (type s32 u))
    (if (and (= u 0) (/= digital-down 0)) 255 (wrap 8 u))))

(defun xi-get-state-impl (index state include-guide)
  (declare (type u64 index state) (type u32 include-guide))
  (let ((idx (wrap 32 index)))
    (declare (type u32 idx))
    (cond ((= state 0) +xi-err-bad-args+)
          ((>= idx +xi-user-max+) +xi-err-not-connected+)
          (t (let* ((slot idx)
                    (raw (host-hid-sample slot)))
               (declare (type u32 slot) (type u64 raw))
               (if (not (logbitp 32 raw))
                   +xi-err-not-connected+
                   (let ((btns 0) (lt 0) (rt 0) (lx 0) (ly 0) (rx 0) (ry 0))
                     (declare (type u32 btns lt rt) (type s32 lx ly rx ry))
                     (when (/= *xi-enabled* 0)
                       (setq btns (xi-map-buttons raw include-guide)
                             lt (xi-trigger-u8 (host-hid-axis slot hid-lt) (if (logbitp 8 raw) 1 0))
                             rt (xi-trigger-u8 (host-hid-axis slot hid-rt) (if (logbitp 9 raw) 1 0))
                             lx (host-hid-axis slot hid-lx)
                             ly (xi-invert-y (host-hid-axis slot hid-ly))
                             rx (host-hid-axis slot hid-rx)
                             ry (xi-invert-y (host-hid-axis slot hid-ry))))
                     (let ((h (wrap 32 (logxor btns (ash lt 16) (ash rt 24)
                                               (wrap 32 (+ (wrap 16 lx) (ash (wrap 16 ly) 16)))
                                               (wrap 32 (+ (wrap 16 rx) (ash (wrap 16 ry) 16)))))))
                       (declare (type u32 h))
                       (when (/= h (aref *xi-last-hash* slot))
                         (setf (aref *xi-last-hash* slot) h
                               (aref *xi-packet* slot) (wrap 32 (+ (aref *xi-packet* slot) 1)))))
                     (mem-write 32 state (aref *xi-packet* slot) :le)
                     (mem-write 16 (+ state 4) btns :le)
                     (mem-write 8 (+ state 6) lt)
                     (mem-write 8 (+ state 7) rt)
                     (mem-write 16 (+ state 8) (wrap 16 lx) :le)
                     (mem-write 16 (+ state 10) (wrap 16 ly) :le)
                     (mem-write 16 (+ state 12) (wrap 16 rx) :le)
                     (mem-write 16 (+ state 14) (wrap 16 ry) :le)
                     +xi-err-success+)))))))

(defun xi-set-state-impl (index vibration)
  (declare (type u64 index vibration))
  (let ((idx (wrap 32 index)))
    (declare (type u32 idx))
    (cond ((= vibration 0) +xi-err-bad-args+)
          ((>= idx +xi-user-max+) +xi-err-not-connected+)
          (t (let ((raw (host-hid-sample idx)))
               (declare (type u64 raw))
               (if (not (logbitp 32 raw))
                   +xi-err-not-connected+
                   (progn
                     (setf (aref *xi-motor-l* idx) (mem-read 16 vibration :le)
                           (aref *xi-motor-r* idx) (mem-read 16 (+ vibration 2) :le))
                     +xi-err-success+)))))))

(defun xi-get-caps-impl (index flags caps extended)
  (declare (type u64 index flags caps) (type u32 extended))
  (let ((idx (wrap 32 index)) (fl (wrap 32 flags)))
    (declare (type u32 idx fl))
    (cond ((or (= caps 0) (and (/= fl 0) (/= fl 1))) +xi-err-bad-args+)
          ((>= idx +xi-user-max+) +xi-err-not-connected+)
          (t (let ((raw (host-hid-sample idx)))
               (declare (type u64 raw))
               (if (not (logbitp 32 raw))
                   +xi-err-not-connected+
                   (progn
                     (guest-zero caps (if (= extended 1) 28 20))
                     (mem-write 8 caps 1)                      ; XINPUT_DEVTYPE_GAMEPAD
                     (mem-write 8 (+ caps 1) 1)                ; XINPUT_DEVSUBTYPE_GAMEPAD
                     (mem-write 16 (+ caps 2) 0 :le)           ; Flags
                     (mem-write 16 (+ caps 4) #xF3FF :le)      ; Gamepad.wButtons
                     (mem-write 8 (+ caps 6) #xFF)             ; bLeftTrigger
                     (mem-write 8 (+ caps 7) #xFF)             ; bRightTrigger
                     (mem-write 16 (+ caps 8) #xFFC0 :le)      ; sThumbLX
                     (mem-write 16 (+ caps 10) #xFFC0 :le)     ; sThumbLY
                     (mem-write 16 (+ caps 12) #xFFC0 :le)     ; sThumbRX
                     (mem-write 16 (+ caps 14) #xFFC0 :le)     ; sThumbRY
                     (mem-write 16 (+ caps 16) #xFF00 :le)     ; Vibration.wLeftMotorSpeed
                     (mem-write 16 (+ caps 18) #xFF00 :le)     ; Vibration.wRightMotorSpeed
                     (when (= extended 1)
                       (mem-write 16 (+ caps 20) #x045E :le)   ; vendorId (Microsoft)
                       (mem-write 16 (+ caps 22) #x028E :le)   ; productId (Xbox 360 Controller)
                       (mem-write 16 (+ caps 24) #x0114 :le)   ; productVersion
                       (mem-write 16 (+ caps 26) 0 :le))
                     +xi-err-success+)))))))

(defun xi-get-battery-impl (index dev-type battery)
  (declare (type u64 index dev-type battery) (ignorable dev-type))
  (let ((idx (wrap 32 index)))
    (declare (type u32 idx))
    (cond ((= battery 0) +xi-err-bad-args+)
          ((>= idx +xi-user-max+) +xi-err-not-connected+)
          (t (let ((raw (host-hid-sample idx)))
               (declare (type u64 raw))
               (if (not (logbitp 32 raw))
                   +xi-err-not-connected+
                   (progn
                     (mem-write 8 battery 1)       ; BATTERY_TYPE_WIRED
                     (mem-write 8 (+ battery 1) 3) ; BATTERY_LEVEL_FULL
                     +xi-err-success+)))))))

(defun xi-get-keystroke-impl (index reserved keystroke)
  (declare (type u64 index reserved keystroke) (ignorable reserved))
  (let ((idx (wrap 32 index)))
    (declare (type u32 idx))
    (cond ((= keystroke 0) +xi-err-bad-args+)
          ((= idx #xFF) ; XUSER_INDEX_ANY
           (let ((any 0))
             (declare (type u32 any))
             (dotimes (i 4) (when (logbitp 32 (host-hid-sample i)) (setq any 1)))
             (if (= any 1) +xi-err-empty+ +xi-err-not-connected+)))
          ((>= idx +xi-user-max+) +xi-err-not-connected+)
          (t (if (logbitp 32 (host-hid-sample idx))
                 +xi-err-empty+
                 +xi-err-not-connected+)))))

(defun xi-get-dsound-guids-impl (index render-guid capture-guid)
  (declare (type u64 index render-guid capture-guid))
  (let ((idx (wrap 32 index)))
    (declare (type u32 idx))
    (cond ((>= idx +xi-user-max+) +xi-err-not-connected+)
          ((not (logbitp 32 (host-hid-sample idx))) +xi-err-not-connected+)
          (t (when (/= render-guid 0) (guest-zero render-guid 16))
             (when (/= capture-guid 0) (guest-zero capture-guid 16))
             +xi-err-success+))))

(defun xi-get-audio-ids-impl (index render-id render-count capture-id capture-count)
  (declare (type u64 index render-id render-count capture-id capture-count))
  (let ((idx (wrap 32 index)))
    (declare (type u32 idx))
    (cond ((>= idx +xi-user-max+) +xi-err-not-connected+)
          ((not (logbitp 32 (host-hid-sample idx))) +xi-err-not-connected+)
          (t (when (/= render-id 0) (mem-write 16 render-id 0 :le))
             (when (/= render-count 0) (mem-write 32 render-count 0 :le))
             (when (/= capture-id 0) (mem-write 16 capture-id 0 :le))
             (when (/= capture-count 0) (mem-write 32 capture-count 0 :le))
             +xi-err-success+))))

(macrolet ((def-xinput-v13 ()
             '(progn
                (defwin32-stdcall "DllMain" :ordinal 1 :private t :ret :i32 :args ((inst :addr) (reason :u32) (reserved :addr)) :win-ret win-bool :win-args (win-hinstance win-dword win-lpvoid)
                  1)
                (defwin32-stdcall "XInputGetState" :ordinal 2 :ret :u32 :args ((index :u32) (state :addr)) :win-ret win-dword :win-args (win-dword win-xinput_state*)
                  (xi-get-state-impl index state 0))
                (defwin32-stdcall "XInputSetState" :ordinal 3 :ret :u32 :args ((index :u32) (vibration :addr)) :win-ret win-dword :win-args (win-dword win-xinput_vibration*)
                  (xi-set-state-impl index vibration))
                (defwin32-stdcall "XInputGetCapabilities" :ordinal 4 :ret :u32 :args ((index :u32) (flags :u32) (capabilities :addr)) :win-ret win-dword :win-args (win-dword win-dword win-xinput_capabilities*)
                  (xi-get-caps-impl index flags capabilities 0))
                (defwin32-stdcall "XInputEnable" :ordinal 5 :ret :void :args ((enable :i32)) :win-ret win-void :win-args (win-bool)
                  (setq *xi-enabled* (if (= enable 0) 0 1))
                  nil)
                (defwin32-stdcall "XInputGetDSoundAudioDeviceGuids" :ordinal 6 :ret :u32 :args ((index :u32) (render-guid :addr) (capture-guid :addr)) :win-ret win-dword :win-args (win-dword win-guid* win-guid*)
                  (xi-get-dsound-guids-impl index render-guid capture-guid))
                (defwin32-stdcall "XInputGetBatteryInformation" :ordinal 7 :ret :u32 :args ((index :u32) (type :u8) (battery :addr)) :win-ret win-dword :win-args (win-dword win-byte win-xinput_battery_information*)
                  (xi-get-battery-impl index type battery))
                (defwin32-stdcall "XInputGetKeystroke" :ordinal 8 :ret :u32 :args ((index :u32) (reserved :u32) (keystroke :addr)) :win-ret win-dword :win-args (win-dword win-dword win-pxinput_keystroke)
                  (xi-get-keystroke-impl index reserved keystroke))
                (defwin32-stdcall "XInputGetStateEx" :ordinal 100 :ret :u32 :args ((index :u32) (state :addr)) :win-ret win-dword :win-args (win-dword win-xinput_state*)
                  (xi-get-state-impl index state 1)))))
  (def-xinput-v13))

;;; STUBS (tools/winspec): 0. A stub says its name at its first call and returns 0.
