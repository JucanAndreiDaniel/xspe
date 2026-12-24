;;;; codecvt.lisp - <codecvt>: the deprecated Unicode facets.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950] [depr.locale.stdcvt]: names, template parameters, bases, explicit and the enumerators.
;;;; The enumerators' values (4, 2, 1) are not sayable in an enumeration of this form.

(in-package :libcxx)

(defcxx "codecvt" (:clause "[depr.locale.stdcvt]" :uses ("codecvt" "locale"))
  (:namespace "std"
    (:needs :class "mbstate_t" (:header "cwchar" :clause "[cwchar.syn]"))
    (:enum "codecvt_mode" (:clause "[depr.locale.stdcvt]") ("consume_header" 4) ("generate_header" 2) ("little_endian" 1))
    (:class "codecvt_utf8" (:clause "[depr.locale.stdcvt]"
             :template ((:type Elem) (:value Maxcode :ulong :default (draft 1114111))
                        (:value Mode "codecvt_mode" :default (cast "codecvt_mode" 0)))
             :bases ((:public ("codecvt" Elem :char "mbstate_t"))))
      (:public
       (:ctor ((refs :size :default 0)) (:explicit t :refused "not drafted: the encoding conversion"))
       (:dtor (:refused "not drafted: the encoding conversion"))))
    (:class "codecvt_utf16" (:clause "[depr.locale.stdcvt]"
             :template ((:type Elem) (:value Maxcode :ulong :default (draft 1114111))
                        (:value Mode "codecvt_mode" :default (cast "codecvt_mode" 0)))
             :bases ((:public ("codecvt" Elem :char "mbstate_t"))))
      (:public
       (:ctor ((refs :size :default 0)) (:explicit t :refused "not drafted: the encoding conversion"))
       (:dtor (:refused "not drafted: the encoding conversion"))))
    (:class "codecvt_utf8_utf16" (:clause "[depr.locale.stdcvt]"
             :template ((:type Elem) (:value Maxcode :ulong :default (draft 1114111))
                        (:value Mode "codecvt_mode" :default (cast "codecvt_mode" 0)))
             :bases ((:public ("codecvt" Elem :char "mbstate_t"))))
      (:public
       (:ctor ((refs :size :default 0)) (:explicit t :refused "not drafted: the encoding conversion"))
       (:dtor (:refused "not drafted: the encoding conversion"))))))
