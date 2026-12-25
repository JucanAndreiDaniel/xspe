;;;; aotthunk_bad_spill.lisp - aot-emit-abi-bridge refuses signatures requiring stack spills or non-int transfers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors

(in-package :rec)

(aot-emit-abi-bridge core::sysv-x86-64 core::win64 (:int :int :int :int :int) :scratch 11)
