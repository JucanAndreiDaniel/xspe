;;;; svc.lisp - the BREW interface methods (IShell, IDisplay, IHeap, ISound, IGLES) that are implemented, each
;;;; declared once.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (defsvc-decl NUMBER lisp-name "Interface::Name" :ret type :args ((name type) ...))
;;;;
;;;; A number is the SWI immediate of the method's trampoline: the interface in bits 4 up, the vtable slot below. It is
;;;; this description's, not BREW's. Types are src/core/hook.lisp's, and the ABI is :aapcs32. The methods that one
;;;; body answers (AddRef, Release) have its one name.

(in-package :os.brew)

(os:define-svc-table)

(defsvc-decl #x10 ishell-add-ref "IBase::AddRef" :ret :u32 :args ((self :addr)))
(defsvc-decl #x11 ishell-release "IBase::Release" :ret :u32 :args ((self :addr)))
(defsvc-decl #x12 ishell-create-instance "IShell::CreateInstance"
  :ret :u32 :args ((self :addr) (clsid :u32) (pp-obj :addr)))
(defsvc-decl #x13 ishell-get-device-info "IShell::GetDeviceInfo" :ret :u32 :args ((self :addr) (p-info :addr)))
(defsvc-decl #x14 ishell-get-up-time-ms "IShell::GetUpTimeMS" :ret :u32 :args ((self :addr)))
(defsvc-decl #x15 ishell-close-applet "IShell::CloseApplet"
  :ret :u32 :args ((self :addr) (code :u32)) :outcomes (:ended))
(defsvc-decl #x20 idisplay-add-ref "IBase::AddRef" :ret :u32 :args ((self :addr)))
(defsvc-decl #x21 idisplay-release "IBase::Release" :ret :u32 :args ((self :addr)))
(defsvc-decl #x22 idisplay-get-device-bitmap "IDisplay::GetDeviceBitmap" :ret :addr :args ((self :addr)))
(defsvc-decl #x23 idisplay-clear-screen "IDisplay::ClearScreen" :ret :u32 :args ((self :addr) (rgb565 :u32)))
(defsvc-decl #x24 idisplay-fill-rect "IDisplay::FillRect"
  :ret :u32 :args ((self :addr) (xy :u32) (wh :u32) (rgb565 :u32)))
(defsvc-decl #x25 idisplay-update "IDisplay::Update" :ret :u32 :args ((self :addr)))
(defsvc-decl #x30 iheap-add-ref "IBase::AddRef" :ret :u32 :args ((self :addr)))
(defsvc-decl #x31 iheap-release "IBase::Release" :ret :u32 :args ((self :addr)))
(defsvc-decl #x32 iheap-malloc "IHeap::Malloc" :ret :addr :args ((self :addr) (size :u32)))
(defsvc-decl #x33 iheap-free "IHeap::Free" :ret :u32 :args ((self :addr) (ptr :addr)))
(defsvc-decl #x40 isound-add-ref "IBase::AddRef" :ret :u32 :args ((self :addr)))
(defsvc-decl #x41 isound-release "IBase::Release" :ret :u32 :args ((self :addr)))
(defsvc-decl #x42 isound-write-pcm "ISound::WritePCM" :ret :u32 :args ((self :addr) (buf :addr) (samples :u32)))
(defsvc-decl #x50 igles-add-ref "IBase::AddRef" :ret :u32 :args ((self :addr)))
(defsvc-decl #x51 igles-release "IBase::Release" :ret :u32 :args ((self :addr)))
(defsvc-decl #x52 igles-gl-clear-color "IGLES::glClearColor"
  :ret :u32 :args ((self :addr) (r8 :u32) (g8 :u32) (b8 :u32)))
(defsvc-decl #x53 igles-gl-clear "IGLES::glClear" :ret :u32 :args ((self :addr) (mask :u32)))
(defsvc-decl #x54 igles-gl-draw-rect "IGLES::glDrawRect"
  :ret :u32 :args ((self :addr) (xy :u32) (wh :u32) (rgb565 :u32)))
(defsvc-decl #x55 igles-egl-swap-buffers "IGLES::eglSwapBuffers" :ret :u32 :args ((self :addr)))
