;;;; new.lisp - <new>: the allocation functions over the C library's allocator, the new handler, launder.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950], then checked against its LaTeX source (tag n4950): each declaration of the
;;;; synopsis, its noexcept and nodiscard, and each default behaviour. The draft declares nothrow `extern const`;
;;;; it is inline here, since the form has no extern. What a replaced function owes is not said.
;;;;
;;;; The form cannot say that a program may replace an allocation function ([new.delete]). A request of 0 bytes
;;;; asks libc for 1, since the result is not to be null.

(in-package :libcxx)

(defcxx "new" (:clause "[support.dynamic]" :uses ("exception"))
  (:namespace "std"
    (:class "bad_alloc" (:clause "[bad.alloc]" :bases ((:public "exception")))
      (:method "what" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t)
        (ret (text "std::bad_alloc"))))
    (:class "bad_array_new_length" (:clause "[new.badlength]" :bases ((:public "bad_alloc")))
      (:method "what" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t)
        (ret (text "std::bad_array_new_length"))))
    (:enum "align_val_t" (:clause "[new.syn]" :scoped t :base :size))
    (:class "nothrow_t" (:clause "[new.syn]" :key :struct)
      (:ctor () (:explicit t :defaulted t)))
    (:variable "nothrow" (:const "nothrow_t") (:clause "[new.syn]" :inline t) (make "nothrow_t"))
    (:class "destroying_delete_t" (:clause "[new.syn]" :key :struct)
      (:ctor () (:explicit t :defaulted t)))
    (:variable "destroying_delete" "destroying_delete_t" (:clause "[new.syn]" :inline t :constexpr t)
      (make "destroying_delete_t"))

    (:alias "new_handler" (:clause "[new.handler]") (:ptr (:fn :void)))
    (:variable "__new_handler" "new_handler" (:clause "[new.handler]" :inline t) (null-ptr))
    (:function "set_new_handler" ((h "new_handler")) "new_handler" (:clause "[set.new.handler]" :noexcept t)
      (ret (intrinsic :atomic-exchange (addr "__new_handler") h)))
    (:function "get_new_handler" () "new_handler" (:clause "[get.new.handler]" :noexcept t)
      (ret (intrinsic :atomic-load (addr "__new_handler"))))

    (:function "launder" ((p (:ptr T))) (:ptr T)
      (:clause "[ptr.launder]" :template ((:type T)) :constexpr t :noexcept t :nodiscard t :intrinsic :launder :mandates (and (not ("is_function_v" T)) (not ("is_void_v" T)))))
    (:variable "hardware_destructive_interference_size" :size
      (:clause "[hardware.interference]" :inline t :constexpr t :intrinsic :destructive-interference-size))
    (:variable "hardware_constructive_interference_size" :size
      (:clause "[hardware.interference]" :inline t :constexpr t :intrinsic :constructive-interference-size)))
  ;; try, call the handler, try again, until there is storage or no handler
  (:function "operator new" ((n :size)) (:ptr :void)
    (:clause "[new.delete.single]" :nodiscard t :throws ("std::bad_alloc"))
    (let ((bytes (if (= n 0) 1 n)))
      (declare (type :size bytes))
      (loop while t do
        (let ((p (allocate bytes))
              (h ("std::get_new_handler")))
          (declare (type (:ptr :void) p) (type "std::new_handler" h))
          (unless (nullp p) (ret p))
          (when (nullp h) (throw (make "std::bad_alloc")))
          (call h)))))
  (:function "operator new" ((n :size) (nt (:ref (:const "std::nothrow_t")))) (:ptr :void)
    (:clause "[new.delete.single]" :nodiscard t :noexcept t)
    (try (ret ("operator new" n)) (:catch :all (ret (null-ptr)))))
  (:function "operator delete" ((p (:ptr :void))) :void (:clause "[new.delete.single]" :noexcept t)
    (deallocate p))
  (:function "operator delete" ((p (:ptr :void)) (n :size)) :void (:clause "[new.delete.single]" :noexcept t)
    ("operator delete" p))
  (:function "operator delete" ((p (:ptr :void)) (nt (:ref (:const "std::nothrow_t")))) :void
    (:clause "[new.delete.single]" :noexcept t)
    ("operator delete" p))
  ;; try, call the handler, try again, until there is storage or no handler
  (:function "operator new" ((n :size) (al "std::align_val_t")) (:ptr :void)
    (:clause "[new.delete.single]" :nodiscard t :throws ("std::bad_alloc"))
    (let ((bytes (if (= n 0) 1 n)))
      (declare (type :size bytes))
      (loop while t do
        (let ((p (allocate-aligned bytes (cast :size al)))
              (h ("std::get_new_handler")))
          (declare (type (:ptr :void) p) (type "std::new_handler" h))
          (unless (nullp p) (ret p))
          (when (nullp h) (throw (make "std::bad_alloc")))
          (call h)))))
  (:function "operator new" ((n :size) (al "std::align_val_t") (nt (:ref (:const "std::nothrow_t")))) (:ptr :void)
    (:clause "[new.delete.single]" :nodiscard t :noexcept t)
    (try (ret ("operator new" n al)) (:catch :all (ret (null-ptr)))))
  (:function "operator delete" ((p (:ptr :void)) (al "std::align_val_t")) :void
    (:clause "[new.delete.single]" :noexcept t)
    (deallocate p))
  (:function "operator delete" ((p (:ptr :void)) (n :size) (al "std::align_val_t")) :void
    (:clause "[new.delete.single]" :noexcept t)
    ("operator delete" p al))
  (:function "operator delete" ((p (:ptr :void)) (al "std::align_val_t") (nt (:ref (:const "std::nothrow_t")))) :void
    (:clause "[new.delete.single]" :noexcept t)
    ("operator delete" p al))
  (:function "operator new[]" ((n :size)) (:ptr :void)
    (:clause "[new.delete.array]" :nodiscard t)
    (ret ("operator new" n)))
  (:function "operator new[]" ((n :size) (nt (:ref (:const "std::nothrow_t")))) (:ptr :void)
    (:clause "[new.delete.array]" :nodiscard t :noexcept t)
    (try (ret ("operator new[]" n)) (:catch :all (ret (null-ptr)))))
  (:function "operator delete[]" ((p (:ptr :void))) :void (:clause "[new.delete.array]" :noexcept t)
    ("operator delete" p))
  (:function "operator delete[]" ((p (:ptr :void)) (n :size)) :void (:clause "[new.delete.array]" :noexcept t)
    ("operator delete[]" p))
  (:function "operator delete[]" ((p (:ptr :void)) (nt (:ref (:const "std::nothrow_t")))) :void
    (:clause "[new.delete.array]" :noexcept t)
    ("operator delete[]" p))
  (:function "operator new[]" ((n :size) (al "std::align_val_t")) (:ptr :void)
    (:clause "[new.delete.array]" :nodiscard t)
    (ret ("operator new" n al)))
  (:function "operator new[]" ((n :size) (al "std::align_val_t") (nt (:ref (:const "std::nothrow_t")))) (:ptr :void)
    (:clause "[new.delete.array]" :nodiscard t :noexcept t)
    (try (ret ("operator new[]" n al)) (:catch :all (ret (null-ptr)))))
  (:function "operator delete[]" ((p (:ptr :void)) (al "std::align_val_t")) :void
    (:clause "[new.delete.array]" :noexcept t)
    ("operator delete" p al))
  (:function "operator delete[]" ((p (:ptr :void)) (n :size) (al "std::align_val_t")) :void
    (:clause "[new.delete.array]" :noexcept t)
    ("operator delete[]" p al))
  (:function "operator delete[]" ((p (:ptr :void)) (al "std::align_val_t") (nt (:ref (:const "std::nothrow_t")))) :void
    (:clause "[new.delete.array]" :noexcept t)
    ("operator delete[]" p al))
  ;; the placement forms store and free nothing
  (:function "operator new" ((n :size) (p (:ptr :void))) (:ptr :void)
    (:clause "[new.delete.placement]" :nodiscard t :noexcept t)
    (ret p))
  (:function "operator delete" ((p (:ptr :void)) (place (:ptr :void))) :void
    (:clause "[new.delete.placement]" :noexcept t)
    (progn))
  (:function "operator new[]" ((n :size) (p (:ptr :void))) (:ptr :void)
    (:clause "[new.delete.placement]" :nodiscard t :noexcept t)
    (ret p))
  (:function "operator delete[]" ((p (:ptr :void)) (place (:ptr :void))) :void
    (:clause "[new.delete.placement]" :noexcept t)
    (progn)))
