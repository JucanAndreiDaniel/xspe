;;;; codecvt.lisp - <codecvt>: the deprecated Unicode facets.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "codecvt" (:clause "[depr.locale.stdcvt]" :uses ("codecvt" "locale"))
  (:namespace "std"
    (:enum "codecvt_mode" (:clause "[depr.locale.stdcvt]") "consume_header" "generate_header" "little_endian")
    (:class "codecvt_utf8" (:clause "[depr.locale.stdcvt]" :refused "not drafted: the encoding conversion"))
    (:class "codecvt_utf16" (:clause "[depr.locale.stdcvt]" :refused "not drafted: the encoding conversion"))
    (:class "codecvt_utf8_utf16" (:clause "[depr.locale.stdcvt]" :refused "not drafted: the encoding conversion"))))
