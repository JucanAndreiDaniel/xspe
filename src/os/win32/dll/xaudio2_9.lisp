;;;; xaudio2_9.lisp - xaudio2_9.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/xaudio2_9/xaudio2_9.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "xaudio2_9.dll" :path "C:\\Windows\\System32\\xaudio2_9.dll")

;;; ---- XAudio2 2.9 exports (shared COM bridge in dll/xaudio2_7.lisp, X3DAudio in dll/x3daudio1_7.lisp) ----
;;; [WINESRC] dlls/xaudio2_9/, [MSDOCS-XAUDIO2]

(macrolet ((def-xaudio2-v9 ()
             '(progn
                (defwin32-stdcall "XAudio2Create" :ordinal 1 :ret :i32 :args ((out :addr) (flags :u32) (proc :u32)) :win-ret win-hresult :win-args (win-ixaudio2** win-uint32 win-xaudio2_processor)
                  (xa-create-engine 1 out))
                (defwin32-stdcall "CreateAudioReverb" :ordinal 2 :ret :i32 :args ((out :addr)) :win-ret win-hresult :win-args (win-iunknown**)
                  (xa-create-xapo out))
                (defwin32-stdcall "CreateAudioVolumeMeter" :ordinal 3 :ret :i32 :args ((out :addr)) :win-ret win-hresult :win-args (win-iunknown**)
                  (xa-create-xapo out))
                (defwin32-cdecl "CreateFX" :ordinal 4 :ret :i32 :args ((clsid :addr) (out :addr) (init-data :addr) (init-size :u32)) :win-ret win-hresult :win-args (win-refclsid win-iunknown** win-void* win-uint32)
                  (xa-create-xapo out))
                (defwin32-cdecl "X3DAudioCalculate" :ordinal 5 :ret :void :args ((instance :addr) (listener :addr) (emitter :addr) (flags :u32) (dsp :addr))
                  (x3d-calculate instance listener emitter flags dsp)
                  nil)
                (defwin32-cdecl "X3DAudioInitialize" :ordinal 6 :ret :u32 :args ((speaker-mask :u32) (speed :f32) (instance :addr))
                  (x3d-initialize speaker-mask speed instance))
                (defwin32-stdcall "XAudio2CreateWithVersionInfo" :ordinal 7 :ret :i32 :args ((out :addr) (flags :u32) (proc :u32) (ntver :u32)) :win-ret win-hresult :win-args (win-ixaudio2** win-uint32 win-xaudio2_processor win-dword)
                  (xa-create-engine 1 out)))))
  (def-xaudio2-v9))

;;; STUBS (tools/winspec): 0. A stub says its name at its first call and returns 0.
