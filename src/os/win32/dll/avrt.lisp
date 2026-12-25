;;;; avrt.lisp - avrt.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/avrt/avrt.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "avrt.dll" :path "C:\\Windows\\System32\\avrt.dll")

;;; ---- MMCSS thread characteristics ([WINESRC] dlls/avrt/main.c, [MSDOCS-AVRT]) ----

(defconstant +avr-max+ 64)
(defconstant +avr-base+ #x41560000)

(declaim (type (simple-array u8 (#.+avr-max+)) *avr-used*)
         (type (simple-array s32 (#.+avr-max+)) *avr-prio*)
         (type (simple-array u32 (#.+avr-max+)) *avr-idx*)
         (type u32 *avr-next-idx*))
(defparameter *avr-used* (make-array +avr-max+ :element-type 'u8 :initial-element 0))
(defparameter *avr-prio* (make-array +avr-max+ :element-type 's32 :initial-element 0))
(defparameter *avr-idx* (make-array +avr-max+ :element-type 'u32 :initial-element 0))
(defparameter *avr-next-idx* 1)

(defun avr-slot (h)
  (declare (type u64 h))
  (let ((s (wrap 64 (- h +avr-base+))))
    (if (and (>= h +avr-base+) (< s +avr-max+) (= (aref *avr-used* s) 1)) (wrap 32 s) +avr-max+)))

(defun avr-alloc (name index)
  (declare (type u64 name index))
  (cond ((or (= name 0) (= index 0))
         (wnd-err 87) ; ERROR_INVALID_PARAMETER
         0)
        (t (let ((slot +avr-max+))
             (declare (type u32 slot))
             (dotimes (i +avr-max+)
               (when (and (= slot +avr-max+) (= (aref *avr-used* i) 0)) (setq slot i)))
             (if (= slot +avr-max+)
                 (progn (wnd-err 8) 0) ; ERROR_NOT_ENOUGH_MEMORY
                 (let ((idx (mem-read 32 index :le)))
                   (declare (type u32 idx))
                   (when (= idx 0)
                     (setq idx *avr-next-idx* *avr-next-idx* (wrap 32 (+ *avr-next-idx* 1)))
                     (mem-write 32 index idx :le))
                   (setf (aref *avr-used* slot) 1 (aref *avr-prio* slot) 0 (aref *avr-idx* slot) idx)
                   (+ +avr-base+ slot)))))))

;; [WINESRC] dlls/avrt/main.c, AvSetMmThreadCharacteristicsA/W
(defwin32-stdcall "AvSetMmThreadCharacteristicsA" :ret :addr :args ((name :addr) (index :addr)) :win-ret win-handle :win-args (win-char* win-dword*)
  (avr-alloc name index))

(defwin32-stdcall "AvSetMmThreadCharacteristicsW" :ret :addr :args ((name :addr) (index :addr)) :win-ret win-handle :win-args (win-wchar* win-dword*)
  (avr-alloc name index))

(defwin32-stdcall "AvSetMmMaxThreadCharacteristicsA" :ret :addr :args ((task1 :addr) (task2 :addr) (index :addr)) :win-ret win-handle :win-args (win-char* win-char* win-dword*)
  (avr-alloc (if (/= task1 0) task1 task2) index))

(defwin32-stdcall "AvSetMmMaxThreadCharacteristicsW" :ret :addr :args ((task1 :addr) (task2 :addr) (index :addr)) :win-ret win-handle :win-args (win-wchar* win-wchar* win-dword*)
  (avr-alloc (if (/= task1 0) task1 task2) index))

;; [WINESRC] dlls/avrt/main.c, AvRevertMmThreadCharacteristics
(defwin32-stdcall "AvRevertMmThreadCharacteristics" :ret :i32 :args ((avrt-handle :addr)) :win-ret win-bool :win-args (win-handle)
  (let ((s (avr-slot avrt-handle)))
    (if (= s +avr-max+)
        (progn (wnd-err 6) 0) ; ERROR_INVALID_HANDLE
        (progn (setf (aref *avr-used* s) 0) 1))))

;; [WINESRC] dlls/avrt/main.c, AvSetMmThreadPriority
(defwin32-stdcall "AvSetMmThreadPriority" :ret :i32 :args ((avrt-handle :addr) (prio :i32)) :win-ret win-bool :win-args (win-handle win-avrt_priority)
  (let ((s (avr-slot avrt-handle)) (p (sext 32 (wrap 32 prio))))
    (declare (type u32 s) (type s32 p))
    (cond ((= s +avr-max+) (wnd-err 6) 0)
          ((or (< p -2) (> p 2)) (wnd-err 87) 0)
          (t (setf (aref *avr-prio* s) p) 1))))

;; [WINESRC] dlls/avrt/main.c, AvQuerySystemResponsiveness
(defwin32-stdcall "AvQuerySystemResponsiveness" :ret :i32 :args ((avrt-handle :addr) (value :addr)) :win-ret win-bool :win-args (win-handle win-ulong*)
  (cond ((= value 0) (wnd-err 87) 0)
        ((= (avr-slot avrt-handle) +avr-max+) (wnd-err 6) 0)
        (t (mem-write 32 value 20 :le) 1)))

;;; STUBS (tools/winspec): 7. A stub says its name at its first call and returns 0.
(defwin32-stub "AvRtCreateThreadOrderingGroup")
(defwin32-stub "AvRtCreateThreadOrderingGroupExA")
(defwin32-stub "AvRtCreateThreadOrderingGroupExW")
(defwin32-stub "AvRtDeleteThreadOrderingGroup")
(defwin32-stub "AvRtJoinThreadOrderingGroup")
(defwin32-stub "AvRtLeaveThreadOrderingGroup")
(defwin32-stub "AvRtWaitOnThreadOrderingGroup")
