;;;; algorith.lisp - <algorithm>: find, both as the template and as the object of std::ranges.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "algorithm" (:clause "[algorithms]" :uses ("concepts" "iterator" "ranges" "utility"))
  (:namespace "std"
    (:function "find" ((first I) (last I) (value (:ref (:const T)))) I
      (:clause "[alg.find]" :template ((:type I) (:type T)) :constexpr t)
      (loop while (op "!=" first last) do
        (when (op "==" (deref first) value) (ret first))
        (op "++" first))
      (ret first))
    (:namespace "ranges"
      (:object "find" (:clause "[alg.find]")
        (:call ((first I) (last S) (value (:ref (:const T))) (proj Proj :default (make Proj))) I
          (:template ((:type I :is "input_iterator") (:type S :is ("sentinel_for" I)) (:type T)
                      (:type Proj :default "identity"))
           :constexpr t)
          (loop while (op "!=" first last) do
            (when (op "==" (op "invoke" proj (deref first)) value) (ret first))
            (op "++" first))
          (ret first))
        (:call ((r (:rref R)) (value (:ref (:const T))) (proj Proj :default (make Proj))) ("borrowed_iterator_t" R)
          (:template ((:type R :is "input_range") (:type T) (:type Proj :default "identity")) :constexpr t)
          (ret ("ranges::find" ("ranges::begin" r) ("ranges::end" r) value ("ref" proj)))))
      (:needs :function "ref" (:header "functional" :clause "[refwrap.helpers]")))
    (:needs :class "identity" (:header "functional" :clause "[func.identity]"))))
