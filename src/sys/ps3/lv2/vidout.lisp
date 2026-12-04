;;;; vidout.lisp - cellVideoOut (exported by the cellSysutil library).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One primary output, an HDMI device, enabled, at the configured
;;;; resolution (720p until the game configures another); no secondary.
;;;; Its mode's refresh rate (VIDEO-REFRESH-RATE) is the one the vertical
;;;; blank keeps (plat.lisp): 50 Hz at 576, 59.94 Hz at the others.

(in-package :sys.ps3.lv2)

(defconstant cell_video_out_error_not_implemented #x8002B220)
(defconstant cell_video_out_error_illegal_configuration #x8002B221)
(defconstant cell_video_out_error_illegal_parameter #x8002B222)
(defconstant cell_video_out_error_parameter_out_of_range #x8002B223)
(defconstant cell_video_out_error_device_not_found #x8002B224)
(defconstant cell_video_out_error_unsupported_video_out #x8002B225)
(defconstant cell_video_out_error_unsupported_display_mode #x8002B226)

(defconstant cell_video_out_primary 0)
(defconstant cell_video_out_secondary 1)
(defconstant cell_video_out_resolution_1080 1)
(defconstant cell_video_out_resolution_720 2)
(defconstant cell_video_out_resolution_480 4)
(defconstant cell_video_out_resolution_576 5)
(defconstant cell_video_out_output_state_enabled 0)
(defconstant cell_video_out_output_state_disabled 1)
(defconstant cell_video_out_aspect_16_9 2)
(defconstant cell_video_out_scan_mode_progressive 1)
(defconstant cell_video_out_refresh_rate_59_94hz 1)
(defconstant cell_video_out_refresh_rate_50hz 2)   ; [RPCS3] Modules/cellVideoOut.h

(define-guest-struct cell-video-out-state
  (state u8) (color-space u8) (reserved u8 6)
  (resolution-id u8) (scan-mode u8) (conversion u8) (aspect u8) (reserved2 u8 2)
  (refresh-rates u16))

(define-guest-struct cell-video-out-resolution
  (width u16) (height u16))

(define-guest-struct cell-video-out-configuration
  (resolution-id u8) (format u8) (aspect u8) (reserved u8 9) (pitch u32))

(declaim (type (unsigned-byte 8) *video-resolution-id* *video-aspect*)
         (type (unsigned-byte 32) *video-pitch*))
(defparameter *video-resolution-id* 2)  ; 720p
(defparameter *video-aspect* 2)         ; 16:9
(defparameter *video-pitch* 0)          ; set by cellVideoOutConfigure

(defun video-resolution-width (id)
  (declare (type (unsigned-byte 32) id))
  (case id (1 1920) (2 1280) (4 720) (5 720) (10 1600) (11 1440) (12 1280) (13 960) (t 0)))

(defun video-refresh-rate ()
  "the refresh rate of the primary output's mode, a CELL_VIDEO_OUT_REFRESH_RATE_
   code: 576 lines is the 50 Hz mode, the others are 59.94 Hz, as the device's
   modes say (cellVideoOutGetDeviceInfo)"
  (if (= *video-resolution-id* cell_video_out_resolution_576)
      cell_video_out_refresh_rate_50hz
      cell_video_out_refresh_rate_59_94hz))

(defun video-resolution-height (id)
  (declare (type (unsigned-byte 32) id))
  (case id ((1 10 11 12 13) 1080) (2 720) (4 480) (5 576) (t 0)))

(defhle "cellSysutil" "cellVideoOutGetState" ((video-out u32) (device-index u32) (state u32))
  (cond ((= state 0) cell_video_out_error_illegal_parameter)
        ((> video-out 1) cell_video_out_error_unsupported_video_out)
        ((/= device-index 0) cell_video_out_error_device_not_found)
        ((= video-out cell_video_out_secondary)
         (guest-fill state (guest-sizeof cell-video-out-state) 0)
         (guest-set cell-video-out-state state state cell_video_out_output_state_disabled)
         cell_ok)
        (t
         (guest-fill state (guest-sizeof cell-video-out-state) 0)
         (guest-set cell-video-out-state state state cell_video_out_output_state_enabled)
         (guest-set cell-video-out-state resolution-id state *video-resolution-id*)
         (guest-set cell-video-out-state scan-mode state cell_video_out_scan_mode_progressive)
         (guest-set cell-video-out-state aspect state *video-aspect*)
         (guest-set cell-video-out-state refresh-rates state (video-refresh-rate))
         cell_ok)))

(defhle "cellSysutil" "cellVideoOutGetResolution" ((resolution-id u32) (resolution u32))
  (cond ((= resolution 0) cell_video_out_error_illegal_parameter)
        ((= (video-resolution-width resolution-id) 0) cell_video_out_error_illegal_parameter)
        (t (guest-set cell-video-out-resolution width resolution (video-resolution-width resolution-id))
           (guest-set cell-video-out-resolution height resolution (video-resolution-height resolution-id))
           cell_ok)))

(defhle "cellSysutil" "cellVideoOutConfigure"
    ((video-out u32) (config u32) (option u32) (wait-for-event u32))
  (cond ((= config 0) cell_video_out_error_illegal_parameter)
        ((/= video-out cell_video_out_primary) cell_video_out_error_unsupported_video_out)
        (t
         ;; TODO: tell the presenter (RSX) about the new mode
         (let ((rate (video-refresh-rate)))
           (setq *video-resolution-id* (guest-ref cell-video-out-configuration resolution-id config))
           (unless (= rate (video-refresh-rate)) (plat-vblank-rate-change rate)))
         (unless (= (guest-ref cell-video-out-configuration aspect config) 0)
           (setq *video-aspect* (guest-ref cell-video-out-configuration aspect config)))
         (setq *video-pitch* (guest-ref cell-video-out-configuration pitch config))
         cell_ok)))

(defhle "cellSysutil" "cellVideoOutGetResolutionAvailability"
    ((video-out u32) (resolution-id u32) (aspect u32) (option u32))
  ;; 1 when available: the scaffold offers the common modes
  (if (and (= video-out cell_video_out_primary) (/= (video-resolution-width resolution-id) 0)) 1 0))

(defhle "cellSysutil" "cellVideoOutGetConfiguration" ((video-out u32) (config u32) (option u32))
  (cond ((= config 0) cell_video_out_error_illegal_parameter)
        ((> video-out 1) cell_video_out_error_unsupported_video_out)
        (t
         (guest-fill config (guest-sizeof cell-video-out-configuration) 0)
         (when (= video-out cell_video_out_primary)
           ;; format 0: X8R8G8B8
           (guest-set cell-video-out-configuration resolution-id config *video-resolution-id*)
           (guest-set cell-video-out-configuration aspect config *video-aspect*)
           (guest-set cell-video-out-configuration pitch config
                      (if (= *video-pitch* 0) (* 4 (video-resolution-width *video-resolution-id*)) *video-pitch*)))
         cell_ok)))

(defhle "cellSysutil" "cellVideoOutGetNumberOfDevice" ((video-out u32))
  (case video-out
    (0 1)                                ; the primary output: one device
    (1 0)
    (t cell_video_out_error_unsupported_video_out)))

;;; the device: what the display (an HDMI television) reports
(defconstant cell_video_out_port_hdmi 1)
(defconstant cell_video_out_color_space_rgb 1)
(defconstant cell_video_out_device_state_available 1)
(defconstant cell_video_out_rgb_output_range_full 1)
(defconstant cell_video_out_aspect_4_3 1)

(define-guest-struct cell-video-out-display-mode
  (resolution-id u8) (scan-mode u8) (conversion u8) (aspect u8) (reserved u8 2) (refresh-rates u16))

(define-guest-struct cell-video-out-device-info
  (port-type u8) (color-space-info u8) (latency u16) (available-mode-count u8) (state u8)
  (rgb-output-range u8) (reserved u8 5)
  ;; CellVideoOutColorInfo: the primaries and white point in 1/1024, gamma a float
  (red-x u16) (red-y u16) (green-x u16) (green-y u16) (blue-x u16) (blue-y u16)
  (white-x u16) (white-y u16) (gamma u32)
  (available-modes u8 256))              ; 32 CellVideoOutDisplayMode of 8 bytes

(defun video-put-mode (info k id aspect rates)
  "display mode K of the device info at INFO"
  (declare (type (unsigned-byte 32) info k id aspect rates))
  (let ((m (+ info (guest-offset cell-video-out-device-info available-modes) (* 8 k))))
    (guest-set cell-video-out-display-mode resolution-id m id)
    (guest-set cell-video-out-display-mode scan-mode m cell_video_out_scan_mode_progressive)
    (guest-set cell-video-out-display-mode aspect m aspect)
    (guest-set cell-video-out-display-mode refresh-rates m rates)))

(defhle "cellSysutil" "cellVideoOutGetDeviceInfo" ((video-out u32) (device-index u32) (info u32))
  (cond ((= info 0) cell_video_out_error_illegal_parameter)
        ((> video-out 1) cell_video_out_error_unsupported_video_out)
        ((or (/= video-out cell_video_out_primary) (/= device-index 0)) cell_video_out_error_device_not_found)
        (t
         (guest-fill info (guest-sizeof cell-video-out-device-info) 0)
         (guest-set cell-video-out-device-info port-type info cell_video_out_port_hdmi)
         (guest-set cell-video-out-device-info color-space-info info cell_video_out_color_space_rgb)
         (guest-set cell-video-out-device-info state info cell_video_out_device_state_available)
         (guest-set cell-video-out-device-info rgb-output-range info cell_video_out_rgb_output_range_full)
         ;; Rec. 709 primaries and D65, gamma 2.2
         (guest-set cell-video-out-device-info red-x info 655)
         (guest-set cell-video-out-device-info red-y info 338)
         (guest-set cell-video-out-device-info green-x info 307)
         (guest-set cell-video-out-device-info green-y info 614)
         (guest-set cell-video-out-device-info blue-x info 154)
         (guest-set cell-video-out-device-info blue-y info 61)
         (guest-set cell-video-out-device-info white-x info 320)
         (guest-set cell-video-out-device-info white-y info 337)
         (guest-set cell-video-out-device-info gamma info #x400CCCCD)     ; 2.2f
         (video-put-mode info 0 cell_video_out_resolution_1080 cell_video_out_aspect_16_9
                         cell_video_out_refresh_rate_59_94hz)
         (video-put-mode info 1 cell_video_out_resolution_720 cell_video_out_aspect_16_9
                         cell_video_out_refresh_rate_59_94hz)
         (video-put-mode info 2 cell_video_out_resolution_480 cell_video_out_aspect_4_3
                         cell_video_out_refresh_rate_59_94hz)
         (video-put-mode info 3 cell_video_out_resolution_576 cell_video_out_aspect_4_3
                         cell_video_out_refresh_rate_50hz)
         (guest-set cell-video-out-device-info available-mode-count info 4)
         cell_ok)))

(defhle-todo "cellSysutil" "cellVideoOutRegisterCallback" "cellVideoOutUnregisterCallback")
