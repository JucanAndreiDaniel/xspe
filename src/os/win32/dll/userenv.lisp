;;;; userenv.lisp - userenv.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/userenv/userenv.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "userenv.dll" :path "C:\\Windows\\System32\\userenv.dll")

;;; ---- User profile directory helpers -------------------------------------------------------------
;;; Facts from [WINESRC] (dlls/userenv/userenv_main.c) and Microsoft Userenv documentation.

(defun uenv-get-profile-dir (lp-dir lpcch-size wide)
  (declare (type u64 lp-dir lpcch-size) (type u32 wide))
  (cond ((= lpcch-size 0) (adv-set-last-error 87) 0)
        (t (let ((cap (mem-read 32 lpcch-size :le)))
             (declare (type u32 cap))
             (put-u32 lpcch-size 14) ; "C:\Users\user" + NUL
             (cond ((or (= lp-dir 0) (< cap 14))
                    (adv-set-last-error 122) ; ERROR_INSUFFICIENT_BUFFER
                    0)
                   (t
                    (sh32-put-lit lp-dir wide "C:\\Users\\user")
                    1))))))

(defwin32-stdcall "GetUserProfileDirectoryA" :ret :i32 :args ((h-token :addr) (lp-profile-dir :addr) (lpcch-size :addr)) :win-ret win-bool :win-args (win-handle win-lpstr win-lpdword)
  (declare (ignorable h-token))
  (uenv-get-profile-dir lp-profile-dir lpcch-size 0))

(defwin32-stdcall "GetUserProfileDirectoryW" :ret :i32 :args ((h-token :addr) (lp-profile-dir :addr) (lpcch-size :addr)) :win-ret win-bool :win-args (win-handle win-lpwstr win-lpdword)
  (declare (ignorable h-token))
  (uenv-get-profile-dir lp-profile-dir lpcch-size 1))

;;; STUBS (tools/winspec): 23. A stub says its name at its first call and returns 0.
(defwin32-stdcall "#138" :ordinal 138 :ret :i32 :args ((csidl :i32) (lnk-dir :addr) (lnk-filename :addr) (lnk-target :addr) (lnk-iconfile :addr) (lnk-iconid :u32) (work-directory :addr) (hotkey :u16) (win-state :u32) (comment :addr) (loc-filename-resfile :addr) (loc-filename-resid :u32)) :win-ret win-bool :win-args (win-int win-lpcstr win-lpcstr win-lpcstr win-lpcstr win-dword win-lpcstr win-word win-dword win-lpcstr win-lpcstr win-dword) :noname t)
(defwin32-stdcall "CreateAppContainerProfile" :ret :i32 :args ((container-name :addr) (display-name :addr) (description :addr) (capabilities :addr) (capability-count :u32) (container-sid :addr)) :win-ret win-hresult :win-args (win-pcwstr win-pcwstr win-pcwstr win-sid_and_attributes* win-dword win-sid**))
(defwin32-stdcall "CreateEnvironmentBlock" :ret :i32 :args ((lp-environment :addr) (h-token :addr) (b-inherit :i32)) :win-ret win-bool :win-args (win-lpvoid* win-handle win-bool))
(defwin32-stdcall "DestroyEnvironmentBlock" :ret :i32 :args ((lp-environment :addr)) :win-ret win-bool :win-args (win-lpvoid))
(defwin32-stdcall "EnterCriticalPolicySection" :ret :addr :args ((b-machine :i32)) :win-ret win-handle :win-args (win-bool))
(defwin32-stdcall "ExpandEnvironmentStringsForUserA" :ret :i32 :args ((h-token :addr) (lp-src :addr) (lp-dest :addr) (dw-size :u32)) :win-ret win-bool :win-args (win-handle win-lpcstr win-lpstr win-dword))
(defwin32-stdcall "ExpandEnvironmentStringsForUserW" :ret :i32 :args ((h-token :addr) (lp-src :addr) (lp-dest :addr) (dw-size :u32)) :win-ret win-bool :win-args (win-handle win-lpcwstr win-lpwstr win-dword))
(defwin32-stdcall "GetAllUsersProfileDirectoryA" :ret :i32 :args ((lp-profile-dir :addr) (lpcch-size :addr)) :win-ret win-bool :win-args (win-lpstr win-lpdword))
(defwin32-stdcall "GetAllUsersProfileDirectoryW" :ret :i32 :args ((lp-profile-dir :addr) (lpcch-size :addr)) :win-ret win-bool :win-args (win-lpwstr win-lpdword))
(defwin32-stdcall "GetAppliedGPOListW" :ret :u32 :args ((dw-flags :u32) (p-machine-name :addr) (p-sid-user :addr) (p-guid-extension :addr) (pp-gpolist :addr)) :win-ret win-dword :win-args (win-dword win-lpcwstr win-psid win-guid* win-pgroup_policy_objectw*))
(defwin32-stdcall "GetDefaultUserProfileDirectoryA" :ret :i32 :args ((lp-profile-dir :addr) (lpcch-size :addr)) :win-ret win-bool :win-args (win-lpstr win-lpdword))
(defwin32-stdcall "GetDefaultUserProfileDirectoryW" :ret :i32 :args ((lp-profile-dir :addr) (lpcch-size :addr)) :win-ret win-bool :win-args (win-lpwstr win-lpdword))
(defwin32-stdcall "GetProfilesDirectoryA" :ret :i32 :args ((lp-profiles-dir :addr) (lpcch-size :addr)) :win-ret win-bool :win-args (win-lpstr win-lpdword))
(defwin32-stdcall "GetProfilesDirectoryW" :ret :i32 :args ((lp-profiles-dir :addr) (lpcch-size :addr)) :win-ret win-bool :win-args (win-lpwstr win-lpdword))
(defwin32-stdcall "GetProfileType" :ret :i32 :args ((pdw-flags :addr)) :win-ret win-bool :win-args (win-dword*))
(defwin32-stdcall "LeaveCriticalPolicySection" :ret :i32 :args ((h-section :addr)) :win-ret win-bool :win-args (win-handle))
(defwin32-stdcall "LoadUserProfileA" :ret :i32 :args ((h-token :addr) (lp-profile-info :addr)) :win-ret win-bool :win-args (win-handle win-lpprofileinfoa))
(defwin32-stdcall "LoadUserProfileW" :ret :i32 :args ((h-token :addr) (lp-profile-info :addr)) :win-ret win-bool :win-args (win-handle win-lpprofileinfow))
(defwin32-stdcall "RegisterGPNotification" :ret :i32 :args ((event :addr) (machine :i32)) :win-ret win-bool :win-args (win-handle win-bool))
(defwin32-stdcall "UnloadUserProfile" :ret :i32 :args ((h-token :addr) (h-profile :addr)) :win-ret win-bool :win-args (win-handle win-handle))
(defwin32-stdcall "UnregisterGPNotification" :ret :i32 :args ((event :addr)) :win-ret win-bool :win-args (win-handle))
