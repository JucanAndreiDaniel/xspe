;;;; hidlay.lisp - HID's shared memory as the program reads it: each structure's size and each field's offset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/hle/services/hid_layout.h ([SCARLETNX]),
;;;; whose facts are Eden's (src/hid_core/resources/shared_memory_format.h,
;;;; ring_lifo.h, src/hid_core/hid_types.h, npad/npad_types.h,
;;;; keyboard/keyboard_types.h, debug_pad/debug_pad_types.h,
;;;; touch_screen/touch_types.h, mouse/mouse_types.h):
;;;; SPDX-FileCopyrightText: Copyright 2021, 2023 yuzu Emulator Project (GPL-2.0-or-later)
;;;; SPDX-FileCopyrightText: Copyright 2025, 2026 Eden Emulator Project
;;;;
;;;; (defhidlay lisp-name "C_NAME" value): the constant LISP-NAME, and its
;;;; name in hid_layout.h, HS_X for the size of structure X and HO_X_f for
;;;; the offset of its field f. The test horizon_hid_layout prints each
;;;; constant with its C name, and tests/sys/horizon/hidlay.cmake compares
;;;; them with the #define lines of ScarletNX's hid_layout.h. The checks at
;;;; the end hold the values to each other, as its static_asserts do.

(in-package :sys.horizon.service)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *hid-layout* nil "((\"C_NAME\" . lisp-name) ...), in the file's order"))

(defmacro defhidlay (name c value)
  `(progn (eval-when (:compile-toplevel :load-toplevel :execute)
            (unless (assoc ,c *hid-layout* :test #'string=)
              (setq *hid-layout* (append *hid-layout* (list (cons ,c ',name))))))
          (defconstant ,name ,value)))

;; ---- the whole block (0x40000 bytes) and where each device's part starts
(defhidlay hs-shm "HS_HidSharedMemory" #x40000)
(defhidlay ho-debug-pad "HO_HidSharedMemory_debug_pad" #x0)
(defhidlay ho-touchscreen "HO_HidSharedMemory_touchscreen" #x400)
(defhidlay ho-mouse "HO_HidSharedMemory_mouse" #x3400)
(defhidlay ho-keyboard "HO_HidSharedMemory_keyboard" #x3800)
(defhidlay ho-home-button "HO_HidSharedMemory_home_button" #x4c00)
(defhidlay ho-capture-button "HO_HidSharedMemory_capture_button" #x5000)
(defhidlay ho-unique-pad "HO_HidSharedMemory_unique_pad" #x5a00)
(defhidlay ho-npad "HO_HidSharedMemory_npad" #x9a00)
(defhidlay ho-gesture "HO_HidSharedMemory_gesture" #x3ba00)
(defhidlay ho-console-six-axis "HO_HidSharedMemory_console_six_axis_sensor" #x3c200)
(defhidlay ho-npad-condition "HO_HidSharedMemory_npad_condition" #x3e200)

;; ---- the global Npad condition: the SDK's GetNpadJoyHoldType reads it before any Npad has a state
(defhidlay hs-condition "HS_HidNpadCondition" #x10)
(defhidlay ho-condition-initialized "HO_HidNpadCondition_is_initialized" #x4)
(defhidlay ho-condition-hold-type "HO_HidNpadCondition_hold_type" #x8)
(defhidlay ho-condition-valid "HO_HidNpadCondition_is_valid" #xc)

;; ---- a ring of samples: a header, then the entries, each a sampling number and a state
(defhidlay hs-lifo-header "HS_HidCommonLifoHeader" #x20)
(defhidlay ho-lifo-unused "HO_HidCommonLifoHeader_unused" #x0)
(defhidlay ho-lifo-buffer-count "HO_HidCommonLifoHeader_buffer_count" #x8)
(defhidlay ho-lifo-tail "HO_HidCommonLifoHeader_tail" #x10)
(defhidlay ho-lifo-count "HO_HidCommonLifoHeader_count" #x18)

;; ---- one npad: an entry per Npad id at this stride, its state at the start
(defhidlay hs-npad-entry "HS_HidNpadSharedMemoryEntry" #x5000)
(defhidlay hs-npad-state "HS_HidNpadInternalState" #x43f8)
(defhidlay ho-npad-style-set "HO_HidNpadInternalState_style_set" #x0)
(defhidlay ho-npad-joy-assignment-mode "HO_HidNpadInternalState_joy_assignment_mode" #x4)
(defhidlay ho-npad-full-key-color "HO_HidNpadInternalState_full_key_color" #x8)
(defhidlay ho-npad-joy-color "HO_HidNpadInternalState_joy_color" #x14)
(defhidlay ho-npad-full-key-lifo "HO_HidNpadInternalState_full_key_lifo" #x28)
(defhidlay ho-npad-handheld-lifo "HO_HidNpadInternalState_handheld_lifo" #x378)
(defhidlay ho-npad-joy-dual-lifo "HO_HidNpadInternalState_joy_dual_lifo" #x6c8)
(defhidlay ho-npad-joy-left-lifo "HO_HidNpadInternalState_joy_left_lifo" #xa18)
(defhidlay ho-npad-joy-right-lifo "HO_HidNpadInternalState_joy_right_lifo" #xd68)
(defhidlay ho-npad-palma-lifo "HO_HidNpadInternalState_palma_lifo" #x10b8)
(defhidlay ho-npad-system-ext-lifo "HO_HidNpadInternalState_system_ext_lifo" #x1408)
(defhidlay ho-npad-full-key-six-axis "HO_HidNpadInternalState_full_key_six_axis_sensor_lifo" #x1758)
(defhidlay ho-npad-handheld-six-axis "HO_HidNpadInternalState_handheld_six_axis_sensor_lifo" #x1e60)
(defhidlay ho-npad-joy-dual-left-six-axis "HO_HidNpadInternalState_joy_dual_left_six_axis_sensor_lifo" #x2568)
(defhidlay ho-npad-joy-dual-right-six-axis "HO_HidNpadInternalState_joy_dual_right_six_axis_sensor_lifo" #x2c70)
(defhidlay ho-npad-joy-left-six-axis "HO_HidNpadInternalState_joy_left_six_axis_sensor_lifo" #x3378)
(defhidlay ho-npad-joy-right-six-axis "HO_HidNpadInternalState_joy_right_six_axis_sensor_lifo" #x3a80)
(defhidlay ho-npad-device-type "HO_HidNpadInternalState_device_type" #x4188)
(defhidlay ho-npad-system-properties "HO_HidNpadInternalState_system_properties" #x4190)
(defhidlay ho-npad-system-button-properties "HO_HidNpadInternalState_system_button_properties" #x4198)
(defhidlay ho-npad-battery-level "HO_HidNpadInternalState_battery_level" #x419c)
(defhidlay ho-npad-footer-attribute "HO_HidNpadInternalState_applet_footer_ui_attribute" #x41a8)
(defhidlay ho-npad-footer-type "HO_HidNpadInternalState_applet_footer_ui_type" #x41ac)
(defhidlay ho-npad-gc-trigger-lifo "HO_HidNpadInternalState_gc_trigger_lifo" #x4228)
(defhidlay ho-npad-lark-type "HO_HidNpadInternalState_lark_type_l_and_main" #x43e0)

;; controller colours
(defhidlay hs-controller-color "HS_HidNpadControllerColor" #x8)
(defhidlay hs-full-key-color "HS_HidNpadFullKeyColorState" #xc)
(defhidlay hs-joy-color "HS_HidNpadJoyColorState" #x14)

;; buttons and sticks
(defhidlay hs-npad-lifo "HS_HidNpadCommonLifo" #x350)
(defhidlay ho-npad-lifo-storage "HO_HidNpadCommonLifo_storage" #x20)
(defhidlay hs-npad-storage "HS_HidNpadCommonStateAtomicStorage" #x30)
(defhidlay ho-npad-storage-sampling "HO_HidNpadCommonStateAtomicStorage_sampling_number" #x0)
(defhidlay ho-npad-storage-state "HO_HidNpadCommonStateAtomicStorage_state" #x8)
(defhidlay hs-npad-common "HS_HidNpadCommonState" #x28)
(defhidlay ho-common-sampling "HO_HidNpadCommonState_sampling_number" #x0)
(defhidlay ho-common-buttons "HO_HidNpadCommonState_buttons" #x8)
(defhidlay ho-common-stick-l "HO_HidNpadCommonState_analog_stick_l" #x10)
(defhidlay ho-common-stick-r "HO_HidNpadCommonState_analog_stick_r" #x18)
(defhidlay ho-common-attributes "HO_HidNpadCommonState_attributes" #x20)

;; motion
(defhidlay hs-six-axis-lifo "HS_HidNpadSixAxisSensorLifo" #x708)
(defhidlay ho-six-axis-lifo-storage "HO_HidNpadSixAxisSensorLifo_storage" #x20)
(defhidlay hs-six-axis-storage "HS_HidSixAxisSensorStateAtomicStorage" #x68)
(defhidlay hs-six-axis-state "HS_HidSixAxisSensorState" #x60)
(defhidlay ho-six-axis-acceleration "HO_HidSixAxisSensorState_acceleration" #x10)
(defhidlay ho-six-axis-direction "HO_HidSixAxisSensorState_direction" #x34)
(defhidlay ho-six-axis-attributes "HO_HidSixAxisSensorState_attributes" #x58)

;; GameCube controller triggers
(defhidlay ho-gc-trigger-lifo-storage "HO_HidNpadGcTriggerLifo_storage" #x20)
(defhidlay hs-gc-trigger-storage "HS_HidNpadGcTriggerStateAtomicStorage" #x18)

;; ---- the touch screen
(defhidlay ho-touch-lifo "HO_HidTouchScreenSharedMemoryFormat_lifo" #x0)
(defhidlay hs-touch-lifo "HS_HidTouchScreenLifo" #x2c38)
(defhidlay ho-touch-lifo-storage "HO_HidTouchScreenLifo_storage" #x20)
(defhidlay hs-touch-storage "HS_HidTouchScreenStateAtomicStorage" #x298)
(defhidlay hs-touch-screen-state "HS_HidTouchScreenState" #x290)
(defhidlay ho-touch-count "HO_HidTouchScreenState_count" #x8)
(defhidlay ho-touch-touches "HO_HidTouchScreenState_touches" #x10)
(defhidlay hs-touch "HS_HidTouchState" #x28)
(defhidlay ho-touch-attribute "HO_HidTouchState_attribute" #x8)
(defhidlay ho-touch-finger "HO_HidTouchState_finger" #xc)
(defhidlay ho-touch-x "HO_HidTouchState_position_x" #x10)
(defhidlay ho-touch-y "HO_HidTouchState_position_y" #x14)
(defhidlay ho-touch-diameter-x "HO_HidTouchState_diameter_x" #x18)
(defhidlay ho-touch-diameter-y "HO_HidTouchState_diameter_y" #x1c)
(defhidlay ho-touch-rotation "HO_HidTouchState_rotation_angle" #x20)

;; ---- keyboard, mouse and debug pad
(defhidlay ho-keyboard-lifo "HO_HidKeyboardSharedMemoryFormat_lifo" #x0)
(defhidlay hs-keyboard-state "HS_HidKeyboardState" #x30)
(defhidlay ho-mouse-lifo "HO_HidMouseSharedMemoryFormat_lifo" #x0)
(defhidlay hs-mouse-state "HS_HidMouseState" #x28)
(defhidlay hs-debug-pad-state "HS_HidDebugPadState" #x20)

;; ---- the checks, at load: a ring holds 17 entries, each an 8-byte sampling number before its state; the npad's
;; rings follow each other; ten npad entries end where the gesture block starts; sixteen touches fill a touch
;; screen state
(defconstant hid-lifo-entries 17)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defmacro hidlay-check (&rest checks)
    `(progn ,@(loop for (name form) on checks by #'cddr
                    collect `(eval-when (:compile-toplevel :load-toplevel :execute)
                               (unless ,form (error "hid layout: ~A" ',name)))))))

(hidlay-check
  npad-storage (= hs-npad-storage (+ 8 hs-npad-common))
  npad-lifo (= hs-npad-lifo (+ hs-lifo-header (* hid-lifo-entries hs-npad-storage)))
  npad-lifo-storage (= ho-npad-lifo-storage hs-lifo-header)
  six-axis-storage (= hs-six-axis-storage (+ 8 hs-six-axis-state))
  six-axis-lifo (= hs-six-axis-lifo (+ hs-lifo-header (* hid-lifo-entries hs-six-axis-storage)))
  touch-storage (= hs-touch-storage (+ 8 hs-touch-screen-state))
  touch-lifo (= hs-touch-lifo (+ hs-lifo-header (* hid-lifo-entries hs-touch-storage)))
  touches (= hs-touch-screen-state (+ ho-touch-touches (* 16 hs-touch)))
  touch-room (<= (+ ho-touchscreen hs-touch-lifo) ho-mouse)
  colors (= ho-npad-joy-color (+ ho-npad-full-key-color hs-full-key-color))
  first-lifo (= ho-npad-full-key-lifo (+ ho-npad-joy-color hs-joy-color))
  handheld (= ho-npad-handheld-lifo (+ ho-npad-full-key-lifo hs-npad-lifo))
  joy-dual (= ho-npad-joy-dual-lifo (+ ho-npad-handheld-lifo hs-npad-lifo))
  joy-left (= ho-npad-joy-left-lifo (+ ho-npad-joy-dual-lifo hs-npad-lifo))
  joy-right (= ho-npad-joy-right-lifo (+ ho-npad-joy-left-lifo hs-npad-lifo))
  palma (= ho-npad-palma-lifo (+ ho-npad-joy-right-lifo hs-npad-lifo))
  system-ext (= ho-npad-system-ext-lifo (+ ho-npad-palma-lifo hs-npad-lifo))
  full-key-six-axis (= ho-npad-full-key-six-axis (+ ho-npad-system-ext-lifo hs-npad-lifo))
  handheld-six-axis (= ho-npad-handheld-six-axis (+ ho-npad-full-key-six-axis hs-six-axis-lifo))
  dual-left-six-axis (= ho-npad-joy-dual-left-six-axis (+ ho-npad-handheld-six-axis hs-six-axis-lifo))
  dual-right-six-axis (= ho-npad-joy-dual-right-six-axis (+ ho-npad-joy-dual-left-six-axis hs-six-axis-lifo))
  left-six-axis (= ho-npad-joy-left-six-axis (+ ho-npad-joy-dual-right-six-axis hs-six-axis-lifo))
  right-six-axis (= ho-npad-joy-right-six-axis (+ ho-npad-joy-left-six-axis hs-six-axis-lifo))
  device-type (= ho-npad-device-type (+ ho-npad-joy-right-six-axis hs-six-axis-lifo))
  gc-trigger (= ho-npad-lark-type (+ ho-npad-gc-trigger-lifo ho-gc-trigger-lifo-storage
                                     (* hid-lifo-entries hs-gc-trigger-storage)))
  npad-size (<= hs-npad-state hs-npad-entry)
  npad-entries (= (+ ho-npad (* 10 hs-npad-entry)) ho-gesture)
  whole (< ho-console-six-axis hs-shm)
  condition (<= (+ ho-npad-condition hs-condition) hs-shm))
