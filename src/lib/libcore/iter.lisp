;;;; iter.lisp - core::iter and the range types of core::ops.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; :missing names the methods that a trait has and that are not declared, because they need closures or a
;;;; type that is not here: the checker refuses a call that could be one of them.

(in-package :libcore)

(defcore "ops" (:clause "core::ops")
  (:struct "Range" ("Idx") (:pub "start" "Idx") (:pub "end" "Idx"))
  (:struct "RangeInclusive" ("Idx") ("start" "Idx") ("end" "Idx") ("exhausted" "bool"))
  (:struct "RangeFrom" ("Idx") (:pub "start" "Idx"))
  (:struct "RangeTo" ("Idx") (:pub "end" "Idx"))
  (:struct "RangeToInclusive" ("Idx") (:pub "end" "Idx"))
  (:struct "RangeFull" ())
  (:each ("Range" "RangeInclusive" "RangeFrom" "RangeTo" "RangeToInclusive")
    (:impl ("Idx") "Clone" ("$" "Idx") :where (("Idx" "Clone"))
      (:fn "clone" ((:ref :self)) ("$" "Idx") (:intrinsic "range_clone")))
    (:impl ("Idx") "PartialEq" ("$" "Idx") :where (("Idx" "PartialEq"))
      (:fn "eq" ((:ref :self) ("other" (:ref ("$" "Idx")))) "bool" (:intrinsic "range_eq")))
    (:impl ("Idx") "Eq" ("$" "Idx") :where (("Idx" "Eq"))))
  (:each ("RangeTo" "RangeToInclusive")
    (:impl ("Idx") "Copy" ("$" "Idx") :where (("Idx" "Copy"))))
  (:impl () "Clone" "RangeFull" (:fn "clone" ((:ref :self)) "RangeFull" "RangeFull"))
  (:impl () "Copy" "RangeFull")
  (:impl () "PartialEq" "RangeFull" (:fn "eq" ((:ref :self) ("other" (:ref "RangeFull"))) "bool" "true"))
  (:impl () "Eq" "RangeFull"))

(defcore "iter" (:clause "core::iter")
  ;; what a range counts: unstable in core, so no program names it
  (:private-trait "Step")
  (:each ("char" "i8" "i16" "i32" "i64" "i128" "isize" "u8" "u16" "u32" "u64" "u128" "usize")
    (:impl () "Step" "$"))
  (:trait "Iterator" () ()
    (:type "Item")
    (:fn "next" ((:mut :self)) ("Option" "Self::Item"))
    (:missing "size_hint" "count" "last" "nth" "step_by" "chain" "zip" "intersperse" "intersperse_with" "map"
      "for_each" "filter" "filter_map" "enumerate" "peekable" "skip_while" "take_while" "map_while" "skip" "take"
      "scan" "flat_map" "flatten" "fuse" "inspect" "by_ref" "collect" "try_collect" "collect_into" "partition"
      "try_fold" "try_for_each" "fold" "reduce" "try_reduce" "all" "any" "find" "find_map" "try_find" "position"
      "rposition" "max" "min" "max_by_key" "max_by" "min_by_key" "min_by" "rev" "unzip" "copied" "cloned" "cycle"
      "array_chunks" "sum" "product" "cmp" "cmp_by" "partial_cmp" "partial_cmp_by" "eq" "eq_by" "ne" "lt" "le" "gt"
      "ge" "is_sorted" "is_sorted_by" "is_sorted_by_key" "next_chunk" "advance_by" "map_windows" "is_partitioned"))
  (:trait "IntoIterator" () ()
    (:type "Item")
    (:type "IntoIter" "Iterator<Item = Self::Item>")
    (:fn "into_iter" (:self) "Self::IntoIter"))
  (:impl ("I") "IntoIterator" "I" :where (("I" "Iterator"))
    (:type "Item" "I::Item")
    (:type "IntoIter" "I")
    (:fn "into_iter" (:self) "I" "self"))
  (:impl ("I") "Iterator" (:mut "I") :where (("I" "Iterator"))
    (:type "Item" "I::Item")
    (:fn "next" ((:mut :self)) ("Option" "I::Item") (:mcall (:deref (:deref "self")) "next")))
  (:impl ("A") "Iterator" ("super::ops::Range" "A") :where (("A" "Step"))
    (:type "Item" "A")
    (:fn "next" ((:mut :self)) ("Option" "A") (:intrinsic "range_next")))
  (:impl ("A") "Iterator" ("super::ops::RangeInclusive" "A") :where (("A" "Step"))
    (:type "Item" "A")
    (:fn "next" ((:mut :self)) ("Option" "A") (:intrinsic "range_inclusive_next")))
  (:impl ("A") "Iterator" ("super::ops::RangeFrom" "A") :where (("A" "Step"))
    (:type "Item" "A")
    (:fn "next" ((:mut :self)) ("Option" "A") (:intrinsic "range_from_next"))))
