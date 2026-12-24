;;;; option.lisp - core::option and core::result.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A method that needs a closure or Debug is not declared: the checker refuses a call of it by name.

(in-package :libcore)

(defcore "option" (:clause "core::option")
  (:enum "Option" ("T") ("None") ("Some" "T"))
  (:impl ("T") () ("Option" "T")
    (:fn "is_some" ((:ref :self)) "bool" (:match (:deref "self") ((:call "Some" "_") "true") ("None" "false")))
    (:fn "is_none" ((:ref :self)) "bool" (:match (:deref "self") ((:call "Some" "_") "false") ("None" "true")))
    ;; the value; a panic for None
    (:fn "unwrap" (:self) "T" (:match "self" ((:call "Some" "v") "v") ("None" (:loop))))
    (:fn "expect" (:self ("message" (:ref "str"))) "T" (:match "self" ((:call "Some" "v") "v") ("None" (:loop))))
    (:fn "unwrap_or" (:self ("other" "T")) "T" (:match "self" ((:call "Some" "v") "v") ("None" "other")))
    ;; what was there stays with the caller
    (:fn "take" ((:mut :self)) ("Option" "T") (:call "super::mem::replace" "self" "None"))
    (:fn "replace" ((:mut :self) ("value" "T")) ("Option" "T") (:call "super::mem::replace" "self" (:call "Some" "value"))))
  (:impl ("T") "Clone" ("Option" "T") :where (("T" "Clone"))
    (:fn "clone" ((:ref :self)) ("Option" "T")
      (:match "self" ((:call "Some" "v") (:call "Some" (:mcall "v" "clone"))) ("None" "None"))))
  (:impl ("T") "Copy" ("Option" "T") :where (("T" "Copy")))
  (:impl ("T") "PartialEq" ("Option" "T") :where (("T" "PartialEq"))
    (:fn "eq" ((:ref :self) ("other" (:ref ("Option" "T")))) "bool"
      (:match (:tuple "self" "other")
        ((:tuple (:call "Some" "a") (:call "Some" "b")) (:mcall "a" "eq" "b"))
        ((:tuple "None" "None") "true")
        ("_" "false"))))
  (:impl ("T") "Eq" ("Option" "T") :where (("T" "Eq"))))

(defcore "mem" (:clause "core::mem")
  (:fn "replace" ("T") (("dest" (:mut "T")) ("value" "T")) "T" (:intrinsic "replace")))

(defcore "result" (:clause "core::result")
  (:enum "Result" ("T" "E") ("Ok" "T") ("Err" "E"))
  (:impl ("T" "E") () ("Result" "T" "E")
    (:fn "is_ok" ((:ref :self)) "bool" (:match (:deref "self") ((:call "Ok" "_") "true") ((:call "Err" "_") "false")))
    (:fn "is_err" ((:ref :self)) "bool" (:match (:deref "self") ((:call "Ok" "_") "false") ((:call "Err" "_") "true")))
    (:fn "ok" (:self) ("Option" "T") (:match "self" ((:call "Ok" "v") (:call "Some" "v")) ((:call "Err" "_") "None")))
    (:fn "err" (:self) ("Option" "E") (:match "self" ((:call "Ok" "_") "None") ((:call "Err" "e") (:call "Some" "e"))))
    (:fn "unwrap_or" (:self ("other" "T")) "T" (:match "self" ((:call "Ok" "v") "v") ((:call "Err" "_") "other"))))
  (:impl ("T" "E") "Clone" ("Result" "T" "E") :where (("T" "Clone") ("E" "Clone"))
    (:fn "clone" ((:ref :self)) ("Result" "T" "E")
      (:match "self" ((:call "Ok" "v") (:call "Ok" (:mcall "v" "clone")))
        ((:call "Err" "e") (:call "Err" (:mcall "e" "clone"))))))
  (:impl ("T" "E") "Copy" ("Result" "T" "E") :where (("T" "Copy") ("E" "Copy")))
  (:impl ("T" "E") "PartialEq" ("Result" "T" "E") :where (("T" "PartialEq") ("E" "PartialEq"))
    (:fn "eq" ((:ref :self) ("other" (:ref ("Result" "T" "E")))) "bool"
      (:match (:tuple "self" "other")
        ((:tuple (:call "Ok" "a") (:call "Ok" "b")) (:mcall "a" "eq" "b"))
        ((:tuple (:call "Err" "a") (:call "Err" "b")) (:mcall "a" "eq" "b"))
        ("_" "false"))))
  (:impl ("T" "E") "Eq" ("Result" "T" "E") :where (("T" "Eq") ("E" "Eq"))))

(defcore "convert" (:clause "core::convert")
  (:trait "From" ("T") ()
    (:fn "from" (("value" "T")) "Self"))
  ;; each type converts from itself
  (:impl ("T") "From" "T" :args ("T") (:fn "from" (("value" "T")) "T" "value")))
