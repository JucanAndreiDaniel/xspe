;;;; xinput1_4.lisp - xinput1_4.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/xinput1_4/xinput1_4.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "xinput1_4.dll" :path "C:\\Windows\\System32\\xinput1_4.dll")

;;; ---- XInput 1.4 exports (shared core in dll/xinput1_3.lisp) ----
;;; [WINESRC] dlls/xinput1_4/, [MSDOCS-XINPUT]

(macrolet ((def-xinput-v14 ()
             '(progn
                (defwin32-stdcall "DllMain" :ordinal 1 :private t :ret :i32 :args ((hinst :addr) (reason :u32) (reserved :addr)) :win-ret win-bool :win-args (win-hinstance win-dword win-lpvoid)
                  1)
                (defwin32-stdcall "XInputGetState" :ordinal 2 :ret :u32 :args ((index :u32) (state :addr)) :win-ret win-dword :win-args (win-dword win-xinput_state*)
                  (xi-get-state-impl index state 0))
                (defwin32-stdcall "XInputSetState" :ordinal 3 :ret :u32 :args ((index :u32) (vibration :addr)) :win-ret win-dword :win-args (win-dword win-xinput_vibration*)
                  (xi-set-state-impl index vibration))
                (defwin32-stdcall "XInputGetCapabilities" :ordinal 4 :ret :u32 :args ((index :u32) (flags :u32) (caps :addr)) :win-ret win-dword :win-args (win-dword win-dword win-xinput_capabilities*)
                  (xi-get-caps-impl index flags caps 0))
                (defwin32-stdcall "XInputEnable" :ordinal 5 :ret :void :args ((enable :i32)) :win-ret win-void :win-args (win-bool)
                  (setq *xi-enabled* (if (= enable 0) 0 1))
                  nil)
                (defwin32-stdcall "XInputGetBatteryInformation" :ordinal 7 :ret :u32 :args ((index :u32) (type :u8) (battery :addr)) :win-ret win-dword :win-args (win-dword win-byte win-xinput_battery_information*)
                  (xi-get-battery-impl index type battery))
                (defwin32-stdcall "XInputGetKeystroke" :ordinal 8 :ret :u32 :args ((index :u32) (reserved :u32) (keystroke :addr)) :win-ret win-dword :win-args (win-dword win-dword win-pxinput_keystroke)
                  (xi-get-keystroke-impl index reserved keystroke))
                (defwin32-stdcall "XInputGetAudioDeviceIds" :ordinal 10 :ret :u32 :args ((index :u32) (render-id :addr) (render-count :addr) (capture-id :addr) (capture-count :addr)) :win-ret win-dword :win-args (win-dword win-lpwstr win-uint* win-lpwstr win-uint*)
                  (xi-get-audio-ids-impl index render-id render-count capture-id capture-count))
                (defwin32-stdcall "XInputGetStateEx" :ordinal 100 :ret :u32 :args ((index :u32) (state :addr)) :win-ret win-dword :win-args (win-dword win-xinput_state*)
                  (xi-get-state-impl index state 1))
                (defwin32-stdcall "XInputGetCapabilitiesEx" :ordinal 108 :ret :u32 :args ((reserved :u32) (index :u32) (flags :u32) (caps :addr)) :win-ret win-dword :win-args (win-dword win-dword win-dword win-xinput_capabilities_ex*)
                  (xi-get-caps-impl index flags caps 1)))))
  (def-xinput-v14))

;;; STUBS (tools/winspec): 0. A stub says its name at its first call and returns 0.
