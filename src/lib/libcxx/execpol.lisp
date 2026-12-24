;;;; execpol.lisp - <execution>: the four policies and their trait.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against N4950: [execution.syn], [execpol.type], the four policy classes and [execpol.objects].
;;;; Not checked: nothing of these clauses; the draft leaves the policies' members unspecified. A throwing element
;;;; access function ends the program, which the algorithms' bodies say, not this header.

(in-package :libcxx)

(defcxx "execution" (:clause "[execpol]" :uses ("type_traits"))
  (:namespace "std"
    (:class "is_execution_policy" (:clause "[execpol.type]" :template ((:type T)) :key :struct
                                   :bases ((:public ("bool_constant" nil)))))
    (:variable "is_execution_policy_v" :bool (:clause "[execution.syn]" :template ((:type T)) :inline t :constexpr t)
      (static ("is_execution_policy" T) "value"))
    (:namespace "execution"
      (:class "sequenced_policy" (:clause "[execpol.seq]"))
      (:variable "seq" "sequenced_policy" (:clause "[execpol.objects]" :inline t :constexpr t)
        (make "sequenced_policy"))
      (:class "parallel_policy" (:clause "[execpol.par]"))
      (:variable "par" "parallel_policy" (:clause "[execpol.objects]" :inline t :constexpr t)
        (make "parallel_policy"))
      (:class "parallel_unsequenced_policy" (:clause "[execpol.parunseq]"))
      (:variable "par_unseq" "parallel_unsequenced_policy" (:clause "[execpol.objects]" :inline t :constexpr t)
        (make "parallel_unsequenced_policy"))
      (:class "unsequenced_policy" (:clause "[execpol.unseq]"))
      (:variable "unseq" "unsequenced_policy" (:clause "[execpol.objects]" :inline t :constexpr t)
        (make "unsequenced_policy")))
    (:class "is_execution_policy"
      (:clause "[execpol.type]" :specializes ("execution::sequenced_policy") :key :struct
       :bases ((:public ("bool_constant" t)))))
    (:class "is_execution_policy"
      (:clause "[execpol.type]" :specializes ("execution::parallel_policy") :key :struct
       :bases ((:public ("bool_constant" t)))))
    (:class "is_execution_policy"
      (:clause "[execpol.type]" :specializes ("execution::parallel_unsequenced_policy") :key :struct
       :bases ((:public ("bool_constant" t)))))
    (:class "is_execution_policy"
      (:clause "[execpol.type]" :specializes ("execution::unsequenced_policy") :key :struct
       :bases ((:public ("bool_constant" t)))))))
