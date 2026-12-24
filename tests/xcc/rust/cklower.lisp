;;;; cklower.lisp - the Rust checker lowered to C and run (lower_xcc_rust_check)
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The checker is in the static subset: ctil lowers it, and the program checks some of accept.lisp's and
;;;; reject.lisp's sources, one after another.

(in-package :xcc.rust)

(defmacro check-lit (text)
  "check TEXT (ASCII), then write the verdict and the types"
  `(progn
     ,@(loop for c across text for i from 0 collect `(setf (aref *src* ,i) ,(char-code c)))
     (setq *nsrc* ,(length text))
     (verdict (rs-check))))

(defun verdict (s)
  (declare (type (unsigned-byte 32) s))
  (cond ((= s +ck-syntax+) (rs-report (rs-parse)))
        (t (rs-check-report s)
           (when (= s +ck-ok+) (rs-check-dump)))))

(define-entry main "main" ()
  (check-lit "mod m { pub struct S { pub a: i32 } impl S { pub fn get(&self) -> i32 { self.a } } } use m::S; fn main() { let mut s = S { a: 1 }; s.a += 2; let y = s.get(); }")
  (check-lit "trait Area { fn area(&self) -> u32; fn twice(&self) -> u32 { self.area() * 2 } } struct Sq(u32); impl Area for Sq { fn area(&self) -> u32 { self.0 * self.0 } } fn total<T: Area>(a: &T) -> u32 { a.twice() } fn f() -> u32 { total(&Sq(2)) }")
  (check-lit "enum E { A(bool, u8), B } fn f(e: E) -> u8 { match e { E::A(true, n @ 0..=9) => n, E::A(true, _) => 1, E::A(false, n) => n, E::B => 0 } }")
  (check-lit "enum E { A, B } fn f(e: E) { match e { E::A => {} } }")
  (check-lit "fn f() { let x: u8 = 256; }")
  (check-lit "trait Tr {} struct A(S<u8>); struct S<T: Tr>(T);")
  (check-lit "fn f() { println!(\"x\"); }")
  (check-lit "fn half(x: u8) -> Option<u8> { if x % 2 == 0 { Some(x / 2) } else { None } } fn f(x: u8) -> Option<u16> { let h = half(x)?; Some(h as u16) }")
  (check-lit "struct P { x: u8 } impl PartialEq for P { fn eq(&self, o: &P) -> bool { self.x == o.x } } fn f(a: P, b: P) -> bool { a == b && a != b }")
  (check-lit "struct S; impl Copy for S {}")
  (check-lit "struct C; impl Iterator for C { type Item = u8; fn next(&mut self) -> Option<u8> { None } } fn f() -> u8 { let mut t = 0; for x in C { t += x; } for i in 0..3u8 { t += i; } t }")
  (check-lit "fn f() { for x in 5 {} }")
  (check-lit "use core::ops::Add; struct P(u8); impl Add for P { type Output = P; fn add(self, o: P) -> P { P(self.0 + o.0) } } fn f() -> u8 { (P(1) + P(2)).0 }")
  (check-lit "struct P; fn f(mut a: P) { a += 1; }")
  (check-lit "trait Tr { type X; fn x(&self) -> Self::X; } struct S; impl Tr for S { type X = u8; fn x(&self) -> u8 { 1 } } fn g<T: Tr>(t: T) -> T::X { t.x() } fn f() -> u8 { g(S) + 1 }")
  (check-lit "trait Tr { type X: Tr; fn x(&self) -> Self::X; } fn f<T: Tr>(t: T) { t.x().x().x().x().x(); }")
  (check-lit "trait Tr { type X; } struct S; impl Tr for S {}")
  (check-lit "fn f() { let x = 1u8; let y = x + 2; }")
  (check-lit "struct S; fn take(_: S) {} fn f() { let a = S; loop { take(a); } }")
  (check-lit "fn f() { let mut x = 0; let r = &x; x = 1; let y = *r; }")
  (check-lit "fn f() { let r; { let x = 1; r = &x; } let y = *r; }")
  (check-lit "fn f<'a>(a: &'a u8, b: &u8) -> &'a u8 { b }")
  (check-lit "struct W<'a> { r: &'a u8 } fn f(a: &u8) -> W { W { r: a } }")
  (check-lit "struct V { n: u8 } impl V { fn len(&self) -> u8 { self.n } fn push(&mut self, x: u8) { self.n = x; } } fn f(mut v: V) { v.push(v.len()); }")
  (check-lit "fn f() -> i32 { let x = 0; 1 / x }"))

#-ctil (main)
