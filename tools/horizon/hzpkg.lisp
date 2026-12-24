;;;; hzpkg.lisp - the packages of Horizon's declarations, for a generator that reads them alone.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The declarations' files (src/os/horizon/svcdef.lisp, gen/svc.lisp, ipc/wire.lisp, iface.lisp, ifaces.lisp) say
;;;; which package they are of; a kit's build defines those with the whole of core, and tools/horizon/hzgen.lisp, which
;;;; reads the declarations and nothing else, with these.

(defpackage :os.horizon
  (:use :cl))

(defpackage :os.horizon.ipc
  (:use :cl))
