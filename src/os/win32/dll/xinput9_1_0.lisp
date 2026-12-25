;;;; xinput9_1_0.lisp - xinput9_1_0.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/xinput9_1_0/xinput9_1_0.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "xinput9_1_0.dll" :path "C:\\Windows\\System32\\xinput9_1_0.dll")

;;; ---- XInput 9.1.0 exports (shared core in dll/xinput1_3.lisp) ----
;;; [WINESRC] dlls/xinput9_1_0/, [MSDOCS-XINPUT]

(macrolet ((def-xinput-v910 ()
             '(progn
                (defwin32-stdcall "XInputGetCapabilities" :ret :u32 :args ((index :u32) (flags :u32) (caps :addr)) :win-ret win-dword :win-args (win-dword win-dword win-xinput_capabilities*)
                  (xi-get-caps-impl index flags caps 0))
                (defwin32-stdcall "XInputGetDSoundAudioDeviceGuids" :ret :u32 :args ((index :u32) (render-guid :addr) (capture-guid :addr)) :win-ret win-dword :win-args (win-dword win-guid* win-guid*)
                  (xi-get-dsound-guids-impl index render-guid capture-guid))
                (defwin32-stdcall "XInputSetState" :ret :u32 :args ((index :u32) (vibration :addr)) :win-ret win-dword :win-args (win-dword win-xinput_vibration*)
                  (xi-set-state-impl index vibration))
                (defwin32-stdcall "XInputGetState" :ret :u32 :args ((index :u32) (state :addr)) :win-ret win-dword :win-args (win-dword win-xinput_state*)
                  (xi-get-state-impl index state 0)))))
  (def-xinput-v910))

;;; STUBS (tools/winspec): 0. A stub says its name at its first call and returns 0.
