;;;; iterator.lisp - <iterator>: the concepts and tags that <algorithm>, <ranges> and containers name.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "iterator" (:clause "[iterators]" :uses ("type_traits" "concepts"))
  (:namespace "std"
    (:class "incrementable_traits" (:clause "[incrementable.traits]" :template ((:type I))
                                    :refused "needs the member and subtraction specialisations"))
    (:alias "iter_difference_t" (:clause "[incrementable.traits]" :template ((:type I)))
      (:dep ("incrementable_traits" I) "difference_type"))
    (:class "indirectly_readable_traits" (:clause "[readable.traits]" :template ((:type I))
                                          :refused "needs the member specialisations"))
    (:alias "iter_value_t" (:clause "[readable.traits]" :template ((:type I)))
      (:dep ("indirectly_readable_traits" I) "value_type"))
    (:alias "iter_reference_t" (:clause "[iterator.synopsis]" :template ((:type I)))
      (:decltype (deref (tcall "declval" ((:ref I))))))
    (:needs :function "declval" (:header "utility" :clause "[declval]"))

    (:class "input_iterator_tag" (:clause "[std.iterator.tags]" :key :struct))
    (:class "forward_iterator_tag"
      (:clause "[std.iterator.tags]" :key :struct :bases ((:public "input_iterator_tag"))))
    (:class "bidirectional_iterator_tag"
      (:clause "[std.iterator.tags]" :key :struct :bases ((:public "forward_iterator_tag"))))
    (:class "random_access_iterator_tag"
      (:clause "[std.iterator.tags]" :key :struct :bases ((:public "bidirectional_iterator_tag"))))

    (:concept "weakly_incrementable" (:clause "[iterator.concept.winc]" :template ((:type I)))
      (and ("movable" I)
           (requires ((i I))
             (:type (:dep ("incrementable_traits" I) "difference_type"))
             (:expr (op "++" i) :returns ("same_as" (:ref I)))
             (:expr (op "++" i 0)))))
    (:concept "input_or_output_iterator" (:clause "[iterator.concept.iterator]" :template ((:type I)))
      (and (requires ((i I)) (:expr (deref i))) ("weakly_incrementable" I)))
    (:concept "sentinel_for" (:clause "[iterator.concept.sentinel]" :template ((:type S) (:type I)))
      (and ("default_initializable" S) ("movable" S) ("input_or_output_iterator" I)
           (requires ((s (:ref (:const S))) (i (:ref (:const I)))) (:expr (op "==" i s)))))
    (:concept "input_iterator" (:clause "[iterator.concept.input]" :template ((:type I)))
      (and ("input_or_output_iterator" I)
           (requires () (:type ("iter_value_t" I)) (:type ("iter_reference_t" I)))))
    (:concept "forward_iterator" (:clause "[iterator.concept.forward]" :template ((:type I)))
      (and ("input_iterator" I) ("sentinel_for" I I)
           (requires ((i I)) (:expr (op "++" i 0) :returns ("same_as" I)))))
    (:concept "bidirectional_iterator" (:clause "[iterator.concept.bidir]" :template ((:type I)))
      (and ("forward_iterator" I)
           (requires ((i I))
             (:expr (op "--" i) :returns ("same_as" (:ref I)))
             (:expr (op "--" i 0) :returns ("same_as" I)))))
    (:concept "random_access_iterator" (:clause "[iterator.concept.random.access]" :template ((:type I)))
      (and ("bidirectional_iterator" I)
           (requires ((i I) (j (:ref (:const I))) (n ("iter_difference_t" I)))
             (:expr (op "+=" i n) :returns ("same_as" (:ref I)))
             (:expr (op "-" j j))
             (:expr (op "[]" j n)))))

    (:class "reverse_iterator" (:clause "[reverse.iterator]" :template ((:type I))
                                :refused "not drafted"))))
