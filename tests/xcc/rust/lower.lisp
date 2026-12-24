;;;; lower.lisp - the Rust parser lowered to C and run (lower_xcc_rust)
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The lexer, the grammar and the tree are in the static subset: ctil lowers them, and the program parses
;;;; some of parse.lisp's and refuse.lisp's sources.

(in-package :xcc.rust)

(defmacro parse-lit (text)
  "parse TEXT (ASCII), then write its tree or why not"
  `(progn
     ,@(loop for c across text for i from 0 collect `(setf (aref *src* ,i) ,(char-code c)))
     (setq *nsrc* ,(length text))
     (say (rs-parse))))

(defun say (s)
  (declare (type (unsigned-byte 32) s))
  (if (= s +rs-ok+)
      (progn (rs-dump *root*) (host-newline))
      (rs-report s)))

(define-entry main "main" ()
  (parse-lit "#![no_std] use a::{b, c as d}; fn main() { let x = 1 + 2 * 3; println!(\"{}\", x >> 1); }")
  (parse-lit "impl<'a, T: Tr + 'a> S<T> where T: Copy { fn f(&'a mut self) -> Vec<Vec<T>> { self.a::<u8>() } }")
  (parse-lit "fn f() { if let Some(a @ 1..=5) = b && a <= 3 { } match x { S { y, .. } | _ if a => {} } {} -1; }")
  (parse-lit "macro_rules! m { ($($a:expr),*) => { [$($a),*] } } struct A(pub u8); static F: fn(u8) -> ! = g;")
  (parse-lit "fn f() { a == b == c; }")
  (parse-lit "fn f() { let x = 0b12; }")
  (parse-lit "const A: u8;")
  (parse-lit "fn f() { yield 1; }"))

#-ctil (main)
