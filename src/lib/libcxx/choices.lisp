;;;; choices.lisp - what the draft leaves to the implementation, chosen for xcc's library.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A choice is libc's mechanism (src/lib/libc/form.lisp, libc-choose): a layer says it before the declarations are
;;;; loaded, and a body reads it as (choice :name). A number here is a choice of policy, never a limit of the
;;;; target: a limit comes from the ABI ((max-of type), (sizeof type)).

(in-package :libcxx)

;; the factor by which a vector's capacity grows when an insertion finds it full ([vector.capacity] asks only for
;; amortised constant time)
(libc-choose :cxx-vector-growth 2)
;; what bad_optional_access::what() answers ([optional.bad.access] leaves the text open)
(libc-choose :cxx-bad-optional-text "bad optional access")
;; monotonic_buffer_resource ([mem.res.monotonic.buffer]): the first buffer's size where none is given, and the
;; factor of each next one (the draft asks only for a geometric growth)
(libc-choose :cxx-monotonic-first 128)
(libc-choose :cxx-monotonic-growth 2)
