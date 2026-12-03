;;;; set.lisp - set and set:sys: the system's language, region, nickname, firmware version and settings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/hle/services/set.c ([SCARLETNX]), which is
;;;; ported from Eden (src/core/hle/service/set/settings_server.cpp,
;;;; settings_types.h, system_settings_server.cpp,
;;;; src/core/file_sys/system_archive/system_version.cpp):
;;;; SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2018, 2021 yuzu Emulator Project (GPL-2.0-or-later)
;;;;
;;;; The interfaces are set.swipc's (src/sys/horizon/ipc/gen/ifaces.lisp).
;;;;
;;;;   * nn::settings::Language, 0 to 17, each with its LanguageCode (8
;;;;     characters, NUL-padded), the region of a console sold with it and
;;;;     its keyboard layout. *SET-LANGUAGE* is the system's (1, English
;;;;     (US); one out of range is taken as 1).
;;;;   * GetAvailableLanguageCodes (1) lists 15 at most, as before 4.0.0;
;;;;     GetAvailableLanguageCodes2 (5) all 18. Each writes as many as the
;;;;     buffer holds.
;;;;   * MakeLanguageCode (2): LanguageOutOfRange past 17.
;;;;   * GetDeviceNickName (11): "xspe", cut to leave room for the NUL.
;;;;   * GetFirmwareVersion (3, 4): 12.1.0, the version ScarletNX reports
;;;;     (whose languages are the 18 here), laid out as the SystemVersion
;;;;     archive holds it.
;;;;   * set:sys's settings are kept for the run, each at first as on a
;;;;     console fresh from the factory: the vibration's volume 1.0, the
;;;;     battery percentage on, the rest 0, the keyboard layout the
;;;;     language's until it is set.
;;;;   * GetSettingsItemValue (38): no setting is kept, the value is empty
;;;;     (size 0), as the @stub GetSettingsItemValueSize says.
;;;;
;;;; Not ported yet: the key code maps (GetKeyCodeMap 7 and 9, 4 KiB tables
;;;; for each layout): answered as a stub, counted and said once.

(in-package :sys.horizon.service)

;; the result: Switchbrew "Error codes", module 105, description << 9 | module
(defconstant rc-set-language-out-of-range #x4E269) ; 105-625 LanguageOutOfRange

(defconstant set-languages 18)
(defconstant set-languages-v1 15)  ; GetAvailableLanguageCodes, from before 4.0.0

;; the LanguageCode of each Language, its 8 bytes as a word
(declaim (type (simple-array (unsigned-byte 64) (18)) *set-code*)
         (type (simple-array (unsigned-byte 8) (18)) *set-region* *set-layout*))
(defparameter *set-code*
  (make-array 18 :element-type '(unsigned-byte 64)
                 :initial-contents '(#x616A             ; ja
                                     #x53552D6E65       ; en-US
                                     #x7266             ; fr
                                     #x6564             ; de
                                     #x7469             ; it
                                     #x7365             ; es
                                     #x4E432D687A       ; zh-CN
                                     #x6F6B             ; ko
                                     #x6C6E             ; nl
                                     #x7470             ; pt
                                     #x7572             ; ru
                                     #x57542D687A       ; zh-TW
                                     #x42472D6E65       ; en-GB
                                     #x41432D7266       ; fr-CA
                                     #x3931342D7365     ; es-419
                                     #x736E61482D687A   ; zh-Hans
                                     #x746E61482D687A   ; zh-Hant
                                     #x52422D7470)))    ; pt-BR
;; nn::settings::system::RegionCode: 0 Japan, 1 USA, 2 Europe, 4 HongKongTaiwanKorea, 5 China
(defparameter *set-region*
  (make-array 18 :element-type '(unsigned-byte 8) :initial-contents '(0 1 2 2 2 2 5 4 2 2 2 4 2 1 1 5 4 1)))
;; nn::settings::KeyboardLayout: 0 Japanese, 1 EnglishUs, 2 EnglishUsInternational, 3 EnglishUk, 4 French,
;; 5 FrenchCa, 6 Spanish, 7 SpanishLatin, 8 German, 9 Italian, 10 Portuguese, 11 Russian, 12 Korean,
;; 13 ChineseSimplified, 14 ChineseTraditional
(defparameter *set-layout*
  (make-array 18 :element-type '(unsigned-byte 8) :initial-contents '(0 1 4 8 9 6 13 12 2 10 11 14 3 5 7 13 14 10)))

;; the system's language, and set:sys's settings for the run
(declaim (type (unsigned-byte 32) *set-language* *set-color-set* *set-vibration* *set-keyboard-layout*)
         (type (unsigned-byte 8) *set-lock-screen* *set-quest* *set-battery-percentage* *set-speaker-auto-mute*
               *set-layout-set*))
(defparameter *set-language* 1)
(defparameter *set-color-set* 0)            ; nn::settings::system::ColorSet: 0 BasicWhite
(defparameter *set-vibration* #x3F800000)   ; the volume, an f32's bits: 1.0
(defparameter *set-keyboard-layout* 0)
(defparameter *set-lock-screen* 0)
(defparameter *set-quest* 0)
(defparameter *set-battery-percentage* 1)
(defparameter *set-speaker-auto-mute* 0)
(defparameter *set-layout-set* 0)

;; the IPC area's hook (src/sys/horizon/ipc/object.lisp), defined again
(defun services-reset ()
  "the services' state as on a console fresh from the factory"
  (setq *set-color-set* 0 *set-vibration* #x3F800000 *set-keyboard-layout* 0 *set-lock-screen* 0
        *set-quest* 0 *set-battery-percentage* 1 *set-speaker-auto-mute* 0 *set-layout-set* 0)
  nil)

(defun set-language ()
  (if (< *set-language* set-languages) *set-language* 1))

(defun set-list-languages (a size max)
  "up to MAX codes into the buffer of SIZE bytes at A, as many as fit -> how many"
  (declare (type (unsigned-byte 64) a size) (type (unsigned-byte 32) max))
  (let ((n (min max (ash size -3))))
    (declare (type (unsigned-byte 32) n))
    (dotimes (i n) (ww64 (+ a (* 8 i)) (aref *set-code* i)))
    n))

;; nn::settings::system::FirmwareVersion, 0x100 bytes as the SystemVersion
;; archive holds them: major, minor and micro at 0..2, the revision's major
;; and minor at 4 and 5, the platform at 0x08, the version hash at 0x28 (left
;; empty), the display version at 0x68 and the display title at 0x80
(defmacro define-firmware-version (&rest fields)
  (let ((bytes (make-array 256 :initial-element 0)))
    (loop for (off v) on fields by #'cddr
          do (if (stringp v)
                 (dotimes (i (length v)) (setf (aref bytes (+ off i)) (char-code (char v i))))
                 (setf (aref bytes off) v)))
    `(defun set-firmware-byte (i)
       "byte I of the firmware version"
       (declare (type (unsigned-byte 32) i))
       (case i
         ,@(loop for i from 0 below 256 unless (= (aref bytes i) 0) collect `(,i ,(aref bytes i)))
         (t 0)))))

(define-firmware-version 0 12 1 1 2 0 4 1 #x08 "NX" #x68 "12.1.0" #x80 "NintendoSDK Firmware for NX 12.1.0-1.0")

(defun set-firmware-version (a size)
  (declare (type (unsigned-byte 64) a size))
  (dotimes (i (min size 256)) (ww8 (+ a i) (set-firmware-byte i)))
  nil)

(defconstant +nickname+ #x65707378)   ; "xspe"
(defconstant nickname-length 4)

(defservice settings "nn::settings::ISettingsServer"
  (get-language-code
   (out-put code 8 (aref *set-code* (set-language)))
   rc-ok)
  (get-available-language-codes
   (setq count (set-list-languages codes codes-size set-languages-v1))
   rc-ok)
  (make-language-code
   (if (>= language set-languages)
       rc-set-language-out-of-range
       (progn (out-put code 8 (aref *set-code* language)) rc-ok)))
  (get-available-language-code-count
   (setq count (min set-languages set-languages-v1))
   rc-ok)
  (get-region-code
   (setq region (aref *set-region* (set-language)))
   rc-ok)
  (get-available-language-codes2
   (setq count (set-list-languages codes codes-size set-languages))
   rc-ok)
  (get-available-language-code-count2
   (setq count set-languages)
   rc-ok)
  (get-quest-flag
   (setq quest *set-quest*)
   rc-ok)
  (get-device-nick-name
   (when (> name-size 0)
     (dotimes (i name-size) (ww8 (+ name i) 0))
     (dotimes (i (min (- name-size 1) nickname-length))
       (ww8 (+ name i) (ldb (byte 8 (* 8 i)) +nickname+))))
   rc-ok))

(defservice settings-sys "nn::settings::ISystemSettingsServer"
  (get-firmware-version (set-firmware-version version version-size) rc-ok)
  (get-firmware-version2 (set-firmware-version version version-size) rc-ok)
  (get-lock-screen-flag (setq flag *set-lock-screen*) rc-ok)
  (set-lock-screen-flag (setq *set-lock-screen* (if (/= flag 0) 1 0)) rc-ok)
  (get-color-set-id (setq id (sext 32 *set-color-set*)) rc-ok)
  (set-color-set-id (setq *set-color-set* (wrap 32 id)) rc-ok)
  (get-vibration-master-volume (setq volume *set-vibration*) rc-ok)
  (set-vibration-master-volume (setq *set-vibration* volume) rc-ok)
  (get-settings-item-value
   (dotimes (i value-size) (ww8 (+ value i) 0))
   (setq size 0)
   rc-ok)
  (get-speaker-auto-mute-flag (setq flag *set-speaker-auto-mute*) rc-ok)
  (set-speaker-auto-mute-flag (setq *set-speaker-auto-mute* (if (/= flag 0) 1 0)) rc-ok)
  (get-quest-flag (setq flag *set-quest*) rc-ok)
  (set-quest-flag (setq *set-quest* (if (/= flag 0) 1 0)) rc-ok)
  (get-battery-percentage-flag (setq flag *set-battery-percentage*) rc-ok)
  (set-battery-percentage-flag (setq *set-battery-percentage* (if (/= flag 0) 1 0)) rc-ok)
  (get-keyboard-layout
   (setq layout (if (= *set-layout-set* 1) *set-keyboard-layout* (aref *set-layout* (set-language))))
   rc-ok)
  (set-keyboard-layout (setq *set-keyboard-layout* layout *set-layout-set* 1) rc-ok))
