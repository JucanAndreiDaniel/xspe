;;;; hooks.lisp - the IPC area's hooks, defined again for the services: their reset, an object's last reference.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; src/sys/horizon/ipc/object.lisp declares SERVICES-RESET and OBJ-FREED
;;;; notinline and defines them empty; this file, after every service, gives
;;;; each service its part.

(in-package :sys.horizon.service)

(defun services-reset ()
  "the services' state as on a console fresh from the factory"
  (set-reset)
  (fsp-reset)
  (time-reset)
  (acc-reset)
  (am-reset)
  nil)

(defun obj-freed (o)
  (declare (type u32 o))
  (fsp-obj-freed o)
  (am-obj-freed o)
  nil)
