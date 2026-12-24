;;;; parse.lisp - the Rust parser (tools/xcc/rust): a tree for each production of the grammar
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Our own programs. The golden file holds each source and the tree of each of its items.

(in-package :xcc.rust)

;;; ---- the lexer -----------------------------------------------------------------------------------
(parse "#!/usr/bin/env run
const A: u32 = 0x_1f_u32 + 0o17 + 0b10i8 + 1_000 + 1f32 + 2.5e-3 + 1E+_2f64 + 7.;")
(parse "const A: X = ('a', '\\'', '\\x7f', '\\u{10_FFFF}', b'\\xff', \"a\\
     b\\n\", r#\"q\"q\"#, br\"\\\", cr##\"#\"##, c\"\\xff\", true, false, '→', \"→\");")
(parse "/* a /* nested */ comment */ //// not a doc
/*** not a doc */ /**/
/// outer
/** outer block */
fn f() { //! inner
 /*! inner block */ }")
(parse "fn r#fn<'r#for>(r#struct: &'r#for u8) { 'a: loop { break 'a; } }")
(parse "fn f() { t.0.1; 1..2; 1. ; 1.max(2); x . await ? ; }")
(parse "fn f(union: u8) { let raw = union; let safe = &raw; let macro_rules = &raw const raw; &raw mut x; let auto = default; }")

;;; ---- attributes, visibility and paths ------------------------------------------------------------
(parse "#![no_std] #![cfg_attr(test, feature(x))]
#[derive(Clone, Copy)] #[doc = \"d\"] #[unsafe(no_mangle)] #[a::b[c]] #[x { y }] pub struct U;")
(parse "pub fn a() {} pub(crate) fn b() {} pub(super) fn c() {} pub(self) fn d() {} pub(in ::x::y) fn e() {}")

;;; ---- items ---------------------------------------------------------------------------------------
(parse "const fn a() {} async fn b() {} unsafe fn c() {} extern \"C\" fn d() {} extern fn e() {}
const async unsafe extern r\"C\" fn f() -> ! {}")
(parse "fn f(mut self, (a, b): (u8, u8), _: u8, #[x] y: impl Fn(u8) -> u8,) {}")
(parse "impl S { fn a(self) {} fn b(&mut self) {} fn c(&'a self) {} fn d(self: Box<Self>) {} fn e(mut self: Pin<&mut Self>) {} fn f(#[a] &'_ mut self, x: u8) {} }")
(parse "struct A; struct B(); struct C(pub u8, #[a] pub(crate) u16,); struct D<T>(T) where T: Copy; struct E<T> where T: Copy, { t: T } struct F {}")
(parse "enum E {} enum F<T> { #[a] A = 1 << 2, pub B { #[b] pub x: T, }, C(), }")
(parse "union U<T> where T: Copy { a: u32, b: T }")
(parse "fn f<>() {} fn g<'a: 'b + 'c, 'b:, 'c: 'a +, #[x] T: ?Sized + for<'x> Fn(&'x u8) + (Send) + = Vec<u8>, U:, const N: usize = { 1 + 1 }, const M: i32 = -1, const K: u8 = K>() {}")
(parse "fn f<T>() where 'a: 'b, for<'a> &'a T: Tr<'a, Item = u8, N = 3, M = { 4 }, O: Copy + 'a, P<'a> = T, Q = -1>, T: {}")
(parse "trait A {} unsafe trait B<T>: Clone + 'static where T: Copy { type X: Copy = u8; type Y<'a> where Self: 'a; const C: u8; const D: u8 = 1; fn f(&self); fn g() {} m!(); }")
(parse "impl<T> S<T> where T: Copy { pub const X: u8 = 1; pub(crate) fn f() {} m! {} } unsafe impl<'a> Send for &'a S {} impl <T as Tr>::X {} impl<const N: usize> Tr<N> for [u8; N] {}")
(parse "mod a; unsafe mod b {} mod c { #![x] use super::*; mod d { fn f() {} } }")
(parse "use a; use ::b::c; use a::*; use ::*; use *; use {a, b::{c, d as e}, self}; use a::{self as f, *,}; use a::b as _; use crate::x; use super::super::y; use a::{};")
(parse "extern crate a; extern crate self as b; extern crate c as _;")
(parse "unsafe extern \"C\" { #![x] pub fn a(x: u8, ...); safe fn b(); unsafe fn c(v: ...); pub safe static D: u8; unsafe static mut E: u8; static F: u8; m!(); }")
(parse "type A = u8; pub type B<T> where T: Copy = Vec<T>; type C<T> = T where T: Copy;")
(parse "const _: () = (); static mut S: [u8; 4] = [0; 4]; static T: &str = \"t\";")
(parse "macro_rules! m { () => {}; ($($a:expr),* ; $b:tt $(,)?) => { $( f($a); )* $crate::x($b) }; [$x:ident] => [1]; }
macro_rules! n ( (a) => (b) ); m!(1, 2; [x]); n![a b c]; ::a::b! { () }")
(parse "m! { fn ( [ { } ] ) 'a \"s\" >>= <<= .. ... => -> :: # $ ? ~ @ 1.5 union _ yield }")

;;; ---- types ---------------------------------------------------------------------------------------
(parse "type A = (); type B = (u8); type C = (u8,); type D = (u8, u16, u32); type E = [u8]; type F = [[u8; 2]; N + 1];")
(parse "type A = *const u8; type B = *mut *const u8; type C = &u8; type D = &&mut u8; type E = &'a mut [u8]; type F = !; type G = _; type H = Self;")
(parse "type A = fn(); type B = unsafe extern \"C\" fn(u8, _: i32, x: u8, ...) -> !; type C = for<'a> fn(&'a u8) -> &'a u8; type D = extern fn(#[a] u8,);")
(parse "type A = Box<dyn Fn() + Send + 'static>; type B = &dyn for<'a> Tr<'a>; fn c() -> impl Iterator<Item = u8> + '_ {} fn d(x: &impl Copy) -> impl Sized + use<'a, T, Self,> {}")
(parse "type A = ::std::vec::Vec<u8>; type B = Vec::<u8>; type C = <Vec<u8> as IntoIterator>::Item; type D = <<A as B>::C as D>::E; type E = <[u8]>::F; type F = m!(u8); type G = Fn::(u8) -> u8;")
(parse "type A = A<B<C<D>>>; type B = X<{ N }, 1, -2, \"s\", 'c', true, T, 'a,>; type C = X<>;")
(parse "fn f() { let v: Vec<Vec<u8>>= x; let w: A<B<C>>=y; }")

;;; ---- statements ----------------------------------------------------------------------------------
(parse "fn f() { ; let a; let mut b: u8; let c = 1; let (d, e): (u8, u8) = f(); let Some(g) = h else { return }; #[a] let i = 0; i }")
(parse "fn f() { struct S; fn g() {} use x; const C: u8 = 0; static D: u8 = 0; union U { a: u8 } macro_rules! m { () => {} } #[a] m!(); m! {} - 1; m![0] - 1; }")
(parse "fn f() { {} -1; unsafe {} *p = 1; if a {} [0]; while b {} (c); match d {} &e; loop {} |x| x; for _ in f {} ..; const {} -1; 'l: {} -1; }")
(parse "fn f() { match x {}.len(); {a}? + 1; if a { b } else { c }.d(); let v = {1} + 2; (match x {}) - 1; x = if a { 1 } else { 2 } as u8; }")

;;; ---- expressions ---------------------------------------------------------------------------------
(parse "fn f() { a = b = c; a += 1; a -= 1; a *= 1; a /= 1; a %= 1; a ^= 1; a &= 1; a |= 1; a <<= 1; a >>= 1; }")
(parse "fn f() { a || b && c == d | e ^ f & g << h >> i + j - k * l / m % n as u8 as u16; -a; !b; *c; &d; &mut e; &&f; & &g; }")
(parse "fn f() { a != b; a < b; a > b; a <= b; a >= b; (a < b) == (c > d); a & &b; a && &&b; a | |x| x; }")
(parse "fn f() { a..b; a..; ..b; ..; a..=b; ..=b; x[..]; x[1..]; for i in 0.. {} }")
(parse "fn f() { (); (a); (a,); (a, b,); []; [a, b,]; [x; n + 1]; a[i][j]; g(); g(a, b,); a.b; a.0; a.b(); a.b::<T, 3>(c); x?.y?; f.await; (s.f)(1); }")
(parse "fn f() { <T as A>::g; <[u8]>::len(x); ::a::b::<u8>::c(); Vec::<u8>::new(); Self::X; self.a; super::b(); crate::c; a::<<T as B>::C>(); }")
(parse "fn f() { S {}; S { a, b: 1, 0: 2, ..d }; a::S::<u8> { #[c] x }; if x == S {} {} if x == (S { a }) {} match S { _ => S {} } for x in y {} while let [a] = b {} }")
(parse "fn f() { || 1; |a, b: u8| a + b; |&(x, _): &(u8, u8),| -> u8 { x }; move || {}; async {}; async move { a.await }; async |x| x; async move || {}; #[a] || 2; }")
(parse "fn f() { return; return 1; break; break 'a; break 'a 1; break x + 1; continue; continue 'a; x = _; (_, a) = b; a && return; }")
(parse "fn f() { if a {} else if b {} else {} 'a: while c {} 'b: for x in y {} 'c: loop {} unsafe { g() } const { 1 } let l = loop { break 1 }; }")
(parse "fn f() { if let A | B = c {} if let x = a && b && let y = c && d == e {} while let Some(x) = i.next() && x > 0 {} }")
(parse "fn f() { match x { A if a && b => 1, B if let Some(y) = z && y => 2, C => unsafe { 3 } D => { 4 }, E => {}.f() } }")
(parse "fn f() { match x { #![a] #[b] | A | B => return, C => break, _ => loop {} } }")
(parse "fn f() { g(#[a] x, #[b] 1); [#[c] 1]; let x = #[d] 2 + 1; m!(a) + m![b]; vec![0; n].len(); matches!(x, Some(_)); }")

;;; ---- patterns ------------------------------------------------------------------------------------
(parse "fn f() { let _; let x; let mut x; let ref x; let ref mut x; let x @ _; let ref x @ Some(y @ 1); let -1; let 'c'; let \"s\"; let 1.5; let true; }")
(parse "fn f() { let a..=b; let a..b; let a..; let ..b; let ..=b; let -5..=-1; let 'a'..='z'; let X::MIN..=0; let <u8>::MIN..; }")
(parse "fn f() { let &a; let &mut a; let &&a; let & &mut a; let (); let (a); let (a,); let (a, .., b); let []; let [a, rest @ .., 1..=3]; let (..); }")
(parse "fn f() { let S {}; let S { a, ref b, mut c, ref mut d, e: (f, _), 0: g, #[h] i, .. }; let E::V(); let E::V(a, ..,); let <T>::C; let m!(x); }")
(parse "fn f() { match x { | A | B => 0, (1 | 2, S { a: C | D }) => 1, [E | F, ..] => 2, box_ => 3 } for (i, x) in y {} |(a, b)| 0; }")

;;; ---- found in a corpus ----------------------------------------------------------------------------
(parse "fn f() { a as u32 <= 0x7F && b as i32 <= c; x as Vec<u8>; y as fn() -> u8; }")
(parse "type A = unsafe extern \"efiapi\" fn(_: *mut u8, _: ...) -> u8;")
(parse "//! d
#![x]
//! e
m! {}")
(parse "fn f<'_x>(x: &'_ u8, y: &'static u8) { match x { A => m! {} | B, C => m! {}, _ => {} } }")
(parse "fn f() where <I as T>::O: A, <T as U>::P: B {}")
