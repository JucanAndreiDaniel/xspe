;;;; bcryptprimitives.lisp - bcryptprimitives.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/bcryptprimitives/bcryptprimitives.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "bcryptprimitives.dll" :path "C:\\Windows\\System32\\bcryptprimitives.dll")

;;; ---- ProcessPrng (wired to advapi32.lisp adv-gen-random) ----------------------------------------
;;; Facts from [WINESRC] dlls/bcryptprimitives/main.c and Microsoft CNG ProcessPrng documentation.

(defwin32-stdcall "ProcessPrng" :ret :i32 :args ((data :addr) (size :usize)) :win-ret win-bool :win-args (win-byte* win-size_t)
  (let ((n (wrap 32 size)))
    (declare (type u32 n))
    (if (and (= data 0) (> n 0))
        0
        (progn (adv-gen-random data n) 1))))

;;; STUBS (tools/winspec): 1. A stub says its name at its first call and returns 0.

