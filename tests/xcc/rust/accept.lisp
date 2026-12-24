;;;; accept.lisp - the Rust checker: programs that it accepts, with their types
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :xcc.rust)

;;; ---- accepted
(check "mod a { pub mod b { pub fn f() -> u32 { 1 } } pub use b::f as g; }
use a::g; use a::b::{self, f};
pub fn h() -> u32 { g() + f() + b::f() + crate::a::g() + self::a::b::f() }")
(check "mod a { pub struct X(pub u8); pub enum E { P, Q(u8), R { v: i64 } } }
mod c { use super::a::*; use super::a::E::{self, *}; pub fn k(e: E) -> i64 { match e { P => 0, Q(n) => n as i64, E::R { v } => v } } }")
(check "mod m { pub(super) fn f() {} pub mod n { pub(crate) const C: u8 = 3; pub(in crate::m) fn g() {} pub fn h() { super::f(); g() } } fn z() { n::g() } }
pub fn u() -> u8 { m::f(); m::n::C }")
(check "mod a { pub use super::b::*; pub fn x() {} } mod b { pub use super::a::*; pub fn y() {} } fn f() { a::x(); a::y(); b::x(); b::y() }")
(check "fn f() -> u8 { fn g() -> u8 { 1 } use inner::K; mod inner { pub const K: u8 = 2; } g() + K }")
(check "fn f() { let a = 1; let b = a + 2u64; let c = 1.5; let d = c * 2.0f32; let e = 'x'; let s = \"hi\"; let t = (a, b, true); let u = [1u8, 2, 3]; let n = u[1]; let v = -5i8; let w = !0usize; let x = -128i8; let by = b\"ab\\n\"; }")
(check "fn f(x: i32) -> i32 { let mut acc = 0; let mut i = 0; while i < x { if i % 2 == 0 { acc += i; } else { acc ^= i << 1; } i += 1; } acc }")
(check "fn f() -> u32 { let mut n = 0; let v = loop { n += 1; if n > 3 { break n * 2; } }; 'o: loop { loop { break 'o; } } v }")
(check "fn f(c: bool) -> i32 { let x = if c { return 1 } else { 2 }; x }
fn g() -> ! { loop {} }
fn h(c: bool) -> u8 { if c { g() } else { 3 } }")
(check "fn f() { let a = [0u8; 4]; let s: &[u8] = &a; let r = &&a; let t: &[u8; 4] = r; let mut m = [1, 2]; let ms: &mut [i64] = &mut m; ms[0] = 1; }")
(check "fn f(x: u8) -> u8 { let y: u16 = x as u16; let c = x as char; let n = c as u32; let p = &x as *const u8; let q = p as usize; let z = 1.5 as i32; let b = true as u8; y as u8 }")
(check "fn f(p: *mut u8) -> u8 { unsafe { *p = 1; *p } }
pub unsafe fn g(p: *const u8) -> u8 { *p }
unsafe extern \"C\" { fn puts(s: *const u8) -> i32; pub safe fn abs(x: i32) -> i32; }
fn h() { let s = b\"hi\\0\"; unsafe { puts(s as *const u8); } abs(-1); }")
(check "fn add(a: u8, b: u8) -> u8 { a + b }
fn f() -> u8 { let g: fn(u8, u8) -> u8 = add; let h = add; let v = if true { g } else { add }; g(1, 2) + h(3, 4) + v(5, 6) }")
(check "pub struct P { x: i32, y: i32 }
impl P { pub fn new(x: i32) -> Self { Self { x, y: 0 } } fn sum(self) -> i32 { let P { x, y: why } = self; x + why }
  fn bump(&mut self) { self.x += 1; } }
pub fn f() -> i32 { let mut p = P::new(1); p.bump(); P::bump(&mut p); let q = P { y: 2, ..p }; q.sum() }")
(check "pub enum Shape { Dot, Line(u32), Box { w: u32, h: u32 } }
impl Shape { pub fn area(&self) -> u32 { match self { Shape::Dot => 0, Shape::Line(n) => *n, Self::Box { w, h } => *w * *h } } }
pub fn f() -> u32 { let s = Shape::Box { w: 2, h: 3 }; let l = Shape::Line(4); s.area() + l.area() + Shape::Dot.area() }")
(check "enum E { A(u8), B(u8), C }
fn f(e: &mut E) { match e { E::A(_) | E::B(1..=3) => {} E::B(n) => {} E::C => {} } }")
(check "enum E { A(bool, u8), B }
fn f(e: E, p: (bool, bool)) -> u8 { let a = match e { E::A(true, n @ 0..=9) => n, E::A(true, _) => 1, E::A(false, n) => n, E::B => 0 };
  let b = match p { (true, true) => 1, (true, false) => 2, (false, _) => 3 }; a + b }")
(check "fn f(x: u8, y: i8, c: char, s: &str, r: &(u8, bool)) { match x { 0..=127 => {} 128..=255 => {} } match y { -128..0 => {} 0 => {} 1.. => {} }
  match c { '\\0'..='\\u{D7FF}' => {} '\\u{E000}'..='\\u{10FFFF}' => {} } match s { \"a\" => {} _ => {} }
  match r { &(0, b) => {} (n, true) => {} &(_, false) => {} } }")
(check "const ZERO: u8 = 0; const LIMIT: usize = 4; static mut COUNT: u32 = 0; static NAME: &str = \"x\";
pub struct B { d: [u8; LIMIT] } const B0: B = B { d: [ZERO; LIMIT] };
fn f(n: u8) -> u32 { match n { ZERO => 1, _ => unsafe { COUNT += 1; COUNT } } }")
(check "enum E { A, B = 5, C } fn f() -> i32 { E::C as i32 + E::A as i32 }")
(check "enum E { A(u8), B } fn f(e: E) -> u8 { let E::A(x) = e else { return 0; }; if let E::B = E::B { x } else { 1 } }")
(check "pub struct W<T> { v: T }
impl<T> W<T> { pub fn new(v: T) -> W<T> { W { v } } pub fn get(&self) -> &T { &self.v } pub fn into<U>(self, u: U) -> (T, U) { (self.v, u) } }
pub enum Opt<T> { N, S(T) }
fn id<T>(t: T) -> T { t }
fn f() -> u8 { let w = W::new(id(1u8)); let x = *w.get(); let p = w.into::<i64>(2); let o: Opt<W<u8>> = Opt::N; let s = Opt::S(x); let n = Opt::<u8>::N; let g = id::<bool>(true); match s { Opt::S(v) => v, Opt::N => 0 } }")
(check "fn first<'a, T>(s: &'a [T]) -> &'a T { &s[0] }
struct Holder<'a> { r: &'a u8 }
fn f<'a>(h: &Holder<'a>) -> &'a u8 { h.r }
fn g() { let a = [1u8, 2]; let h = Holder { r: first(&a) }; let x = f(&h); }")
(check "type Pair<T> = (T, T); type Id = u32;
fn f(p: Pair<Id>) -> Id { p.0 + p.1 }")
(check "pub trait Area { fn area(&self) -> u32; fn twice(&self) -> u32 { self.area() * 2 } fn unit() -> u32; }
pub struct Sq(u32);
impl Area for Sq { fn area(&self) -> u32 { self.0 * self.0 } fn unit() -> u32 { 1 } }
fn total<T: Area>(a: &T, b: &T) -> u32 { a.area() + b.twice() + T::unit() }
pub fn f() -> u32 { total(&Sq(2), &Sq(3)) + Sq::unit() }")
(check "pub trait Area { fn area(&self) -> u32; fn twice(&self) -> u32 { self.area() * 2 } fn unit() -> u32; }
pub struct Sq(u32);
impl Area for Sq { fn area(&self) -> u32 { self.0 * self.0 } fn unit() -> u32 { 1 } }
fn total<T: Area>(a: &T, b: &T) -> u32 { a.area() + b.twice() + T::unit() }
pub fn f() -> u32 { let s = Sq(1); total(&Sq(2), &Sq(3)) + Sq::unit() + Area::area(&s) + s.twice() }")
(check "mod m { pub trait Tr { fn m(&self) -> u8; } impl Tr for u8 { fn m(&self) -> u8 { *self } } impl<T> Tr for (T, T) { fn m(&self) -> u8 { 2 } } }
use m::Tr as _;
fn f() -> u8 { 5u8.m() + (true, false).m() }")
(check "trait Base { fn b(&self) -> u8; } trait Derived: Base { fn d(&self) -> u8 { self.b() } }
struct S; impl Base for S { fn b(&self) -> u8 { 1 } } impl Derived for S {}
fn g<T: Derived>(t: T) -> u8 { t.b() + t.d() }
fn f() -> u8 { g(S) }")
(check "trait Conv<T> { fn conv(&self) -> T; }
struct S; impl Conv<u8> for S { fn conv(&self) -> u8 { 1 } } impl Conv<bool> for S { fn conv(&self) -> bool { true } }
fn use_it<A: Conv<B>, B>(a: &A) -> B { a.conv() }
fn f() -> u8 { let x: bool = use_it(&S); let y: u8 = S.conv(); y }")
(check "trait Show { fn show(&self) -> u8; } struct W<T>(T);
impl Show for u16 { fn show(&self) -> u8 { 2 } }
impl<T: Show> Show for W<T> { fn show(&self) -> u8 { self.0.show() + 1 } }
fn f() -> u8 { W(W(3u16)).show() }")
(check "struct C; impl C { const K: u8 = 3; fn k() -> u8 { Self::K } } fn f() -> u8 { C::K + C::k() }")
(check "fn main(x: u8) {}")
(check "trait T {} impl T for u8 {} fn g<A: T>(a: A) {} fn f() { g(1) }")
(check "trait T {} impl T for f32 {} fn g<A: T>(a: A) {} fn f() { g(1.0) }")
(check "struct W(u8); fn f() { let c: fn(u8) -> W = W; let w = c(1); }")
(check "fn f() { let a: [u8; 0] = []; let b = [[0u8; 2]; 2]; }")
(check "enum E { A } use E::A; fn f(e: E) { match e { A => {} } }")
(check "struct S<T>(T); impl S<u8> { fn a(&self) {} } impl S<u16> { fn a(&self) {} } fn g(s: S<u8>) { s.a(); }")
(check "trait Tr { fn m(self) -> u8; } impl Tr for u8 { fn m(self) -> u8 { self } } fn f(r: &u8) -> u8 { r.m() }")
(check "struct S; impl S { fn m(&self) {} } fn f(s: &&mut S) { s.m() }")
(check "struct S; impl S { fn m(&mut self) {} } fn f(s: &mut S) { s.m() }")
(check "struct A { b: u8 } fn f(a: &mut A) -> &mut u8 { &mut a.b }")
(check "fn f() { let x: u8 = return; }")
(check "fn f() -> u8 { loop { return 1; } }")
(check "fn f(c: bool) -> u8 { match c { true => return 1, false => return 2 } }")
(check "fn f(c: bool) -> u8 { if c { return 1; } else { return 2; } }")
(check "fn f(x: usize) { match x { 0.. => {} } }")
(check "fn f() { let x: i64 = -9223372036854775808; let y = -2147483648; }")
(check "mod m { pub fn a() {} pub mod a {} } use m::a; fn f() { a() }")
(check "trait Tr { fn a(&self) -> Self; } fn f<T: Tr>(t: &T) -> T { t.a() }")
(check "enum Never {} fn f(n: Never) -> u8 { match n {} }")
(check "trait Tr {} struct S; impl Tr for &S {} fn g<T: Tr>(t: T) {} fn f(s: &S) { g(s) }")
(check "struct S(u8, u16); fn f(s: S) -> u16 { let S(.., b) = s; b }")
(check "fn f() -> u8 { let t = (1, 2, 3); match t { (a, .., c) => a + c } }")
(check "enum E { A(u8, u8, u8) } fn f(e: E) { match e { E::A(.., 0) => {} E::A(..) => {} } }")
(check "enum E { A(u8), B { x: bool } } fn f(e: &E) -> bool { match e { E::A(x) => { let y: &u8 = x; *y == 0 } E::B { x, .. } => *x } }")
(check "fn f(o: &mut (u8, u8)) { let (a, b) = o; *a = 1; *b += 1; }")
(check "fn f() { let mut x = 1; let y = &mut x; *y += 1; let z = x as u64 + 2; }")
(check "fn f(a: u32) -> bool { a < 3 && a > 1 || !(a == 2) }")
(check "fn f(a: &u32, b: &u32) -> bool { a == b && *a < *b }")
(check "fn f(a: u32, s: u8) -> u32 { a << s >> 1 }")
(check "fn f() { let v = { let a = 1; a }; let () = (); let _ = v; }")
(check "fn f(x: u8) { let y = if x > 0 { &x } else { &0 }; }")
(check "struct S { a: u8 } impl S { fn f(Self { a }: Self) -> u8 { a } }")
(check "fn f<T>(a: T, b: T) -> T { if true { a } else { b } } fn g() -> u64 { f(1, 2) }")
(check "fn f<T>(v: &[T]) -> &T { &v[1] } fn g() { let x: u8 = *f(&[1, 2, 3]); }")
(check "mod a { struct P; pub fn leak() -> P { P } }")
(check "struct P; pub fn leak() -> P { P }")
(check "fn f(x: &mut u8) -> &mut u8 { x }")

;;; ---- core's lang items
(check "fn f(o: Option<u8>) -> u8 { match o { Some(v) => v, None => 0 } } fn g() -> u8 { f(Some(1)) + f(None) + Option::Some(2).unwrap() + Some(3).unwrap_or(4) }")
(check "fn f(r: Result<u8, bool>) -> u8 { match r { Ok(v) => v, Err(_) => 0 } } fn g() { let a: Result<u8, bool> = Ok(1); let b = a.is_ok(); let c = a.ok(); f(a); }")
(check "fn half(x: u8) -> Option<u8> { if x % 2 == 0 { Some(x / 2) } else { None } } fn f(x: u8) -> Option<u16> { let h = half(x)?; let q = half(h)?; Some(q as u16) }")
(check "struct E; struct F; impl From<E> for F { fn from(_: E) -> F { F } } fn a() -> Result<u8, E> { Err(E) } fn b() -> Result<u8, F> { let x = a()?; Ok(x) } fn c() -> Result<(), E> { a()?; Ok(()) }")
(check "#![no_std] use core::option::Option::{self, Some}; use core::cmp::Ordering; fn f() -> Option<Ordering> { Some(::core::cmp::Ordering::Less) }")
(check "struct P { x: u8 } impl Clone for P { fn clone(&self) -> Self { P { x: self.x } } } impl Copy for P {} fn f(p: P) { let a = [p; 3]; let b = p.clone(); let c = 5u8.clone(); let d = (1, 'a').clone(); }")
(check "#[allow(dead_code)] struct W<T>(T); impl<T: Clone> Clone for W<T> { fn clone(&self) -> W<T> { W(self.0.clone()) } } impl<T: Copy> Copy for W<T> {} fn f() { let a = [W(1u8); 2]; }")
(check "struct P { x: u8 } impl PartialEq for P { fn eq(&self, o: &P) -> bool { self.x == o.x } } impl Eq for P {} fn f(a: P, b: P, r: &P) -> bool { a == b && a != b && *r == a && &a == r && a.ne(&b) }")
(check "use core::cmp::Ordering; struct P(u8); impl PartialEq for P { fn eq(&self, o: &Self) -> bool { self.0 == o.0 } } impl PartialOrd for P { fn partial_cmp(&self, o: &P) -> Option<Ordering> { self.0.partial_cmp(&o.0) } } impl Eq for P {} impl Ord for P { fn cmp(&self, o: &P) -> Ordering { self.0.cmp(&o.0) } } fn f() -> bool { P(1) < P(2) && P(1) >= P(2) }")
(check "struct M; struct K; impl PartialEq<K> for M { fn eq(&self, _: &K) -> bool { true } } fn f() -> bool { M == K }")
(check "fn f<T: PartialOrd>(a: T, b: T) -> bool { a < b } fn g<T: PartialEq + Copy>(a: T) -> bool { let b = a; a == b } fn h() -> bool { f(1, 2) && g('c') && f(1.0, 2.0) }")
(check "fn f(a: (u8, bool), s: &str) -> bool { a == (1, true) && s == \"x\" && a < (2, false) && Some(1) == None && (&1, &2) == (&1, &2) }")
(check "fn f<T: Clone>(t: &T) -> (T, T) { (t.clone(), t.clone()) } fn g() { let x = f(&Some(1u8)); }")
(check "enum Option { Mine } fn f() -> Option { Option::Mine }")
(check "trait T { fn make() -> Self; } struct S; impl T for S { fn make() -> Self { S } } fn f() -> S { S::make() }")
(check "fn f(mut x: u8) -> u8 { core::mem::replace(&mut x, 2) }")

;;; ---- what core has and libcore does not declare is refused
(check "fn g<T: Copy>() {} fn f() { g::<Result<u8, &u8>>(); g::<[(u8, ()); 3]>(); g::<fn(u8)>(); }")
(check "fn f() -> Option<u8> { let x = None?; Some(x) }")
(check "struct core; impl core { fn x() {} } fn f() { core::x(); }")
(check "struct Clone; fn f(c: Clone) { let x = 1u8.clone(); }")
(check "trait Clone { fn dup(&self); } fn f() { let x = 1u8.clone(); }")
(check "fn f(x: u8) { let y = x.cmp(&1); }")
(check "fn f() -> Option<u8> { Option::<u8>::None }")
(check "enum E { A(u8), B } impl Clone for E { fn clone(&self) -> E { match self { E::A(x) => E::A(x.clone()), E::B => E::B } } } impl Copy for E {} fn f(e: E) { let a = [e; 2]; }")
(check "fn f(s: &str, t: &str) -> bool { s == t && *s == *t && s < t }")
(check "fn f() -> bool { () == () && 'a' < 'b' && true == false && 1.5 < 2.0 }")
(check "fn f(a: *const u8) -> bool { a == a }")
(check "struct S<'a> { r: &'a u8 } impl Clone for S<'_> { fn clone(&self) -> Self { loop {} } }")
(check "use core::cmp::Ordering; fn f(x: u8) -> bool { x.cmp(&1) == Ordering::Less }")
(check "fn f(x: u8) -> bool { let a = x.partial_cmp(&1); a == Some(core::cmp::Ordering::Less) }")
(check "trait T { fn clone(&self) -> u16; } struct S; impl T for S { fn clone(&self) -> u16 { 1 } } fn f() -> u16 { S.clone() }")
(check "trait T { fn is_some(&self) -> u16; } impl<A> T for Option<A> { fn is_some(&self) -> u16 { 1 } } fn f() -> bool { Some(1u8).is_some() }")
(check "trait T { fn unwrap_or(&mut self) -> u16; } impl T for Option<u8> { fn unwrap_or(&mut self) -> u16 { 1 } } fn f() -> u8 { Some(1u8).unwrap_or(2) }")
(check "fn f() { let a = Some(1u8); let b = &a; let c = b.unwrap(); }")
(check "fn f() { let a = Some(1u8); let b = &a; let c = b.clone(); let d: Option<u8> = c; }")
(check "fn f() { let mut a = Some(1u8); let b = core::mem::replace(&mut a, None); let c: Option<u8> = b; }")
(check "fn f(x: Result<u8, bool>) -> Result<u8, bool> { let a = x?; Result::Ok(a) }")
(check "fn f() -> Option<u8> { let v = Some(Some(1u8))??; Some(v) }")
(check "fn f() -> Option<u8> { loop { let x: u8 = Some(1)?; return Some(x); } }")
(check "trait T { type A; }")

;;; ---- associated types and projections
(check "trait Tr { type X; fn get(&self) -> Self::X; } struct S; impl Tr for S { type X = u8; fn get(&self) -> u8 { 1 } } fn f() -> u8 { S.get() }")
(check "trait Tr { type X; fn get(&self) -> Self::X; } fn f<T: Tr>(t: &T) -> T::X { t.get() }")
(check "trait Tr { type X; fn get(&self) -> Self::X; } fn f<T: Tr<X = u8>>(t: &T) -> u8 { t.get() }")
(check "trait Tr { type X; fn get(&self) -> Self::X; } fn f<T>(t: &T) -> <T as Tr>::X where T: Tr { let v: T::X = t.get(); v }")
(check "trait Tr { type X; fn get(&self) -> Self::X; } struct S; impl Tr for S { type X = u8; fn get(&self) -> u8 { 1 } } fn g<T: Tr>(t: T) -> T::X { t.get() } fn f() -> u8 { g(S) + 1 }")
(check "trait Tr { type X: Copy; fn get(&self) -> Self::X; } fn f<T: Tr>(t: &T) -> (T::X, T::X) { let a = t.get(); (a, a) }")
(check "trait Tr { type X; } struct S; impl Tr for S { type X = u8; } fn f(a: <S as Tr>::X) -> u8 { a }")
(check "trait Tr { type X; } struct S<T: Tr> { a: T::X } struct U; impl Tr for U { type X = u8; } fn f(s: S<U>) -> u8 { s.a }")
(check "trait A { type X; fn x(&self) -> Self::X; } trait B: A {} fn f<T: B>(t: &T) -> T::X { t.x() }")
(check "trait A { type X; fn x(&self) -> Self::X; } trait B: A<X = u8> {} fn f<T: B>(t: &T) -> u8 { t.x() }")
(check "trait Tr { type X; fn x(&self) -> Self::X; } struct W<T>(T); impl<T: Copy> Tr for W<T> { type X = T; fn x(&self) -> T { self.0 } } fn f() -> u8 { W(1u8).x() }")
(check "trait Tr { type X; fn x(&self) -> Self::X; fn two(&self) -> (Self::X, Self::X) { (self.x(), self.x()) } } struct S; impl Tr for S { type X = bool; fn x(&self) -> bool { true } } fn f() -> bool { let (a, b) = S.two(); a && b }")
(check "trait Tr { type X; } struct S; impl Tr for S { type X = Self; } fn g<T: Tr<X = T>>() {} fn f() { g::<S>() }")
(check "trait Tr { type X: Tr2; } trait Tr2 { fn m(&self) -> u8; } fn f<T: Tr>(x: T::X) -> u8 { x.m() }")
(check "trait Tr { type X; } fn f<T: Tr>(x: T::X) where T::X: Clone { let y = x.clone(); }")
(check "trait Tr<A> { type X; fn x(&self, a: A) -> Self::X; } struct S; impl Tr<u8> for S { type X = u16; fn x(&self, a: u8) -> u16 { 1 } } impl Tr<bool> for S { type X = u32; fn x(&self, a: bool) -> u32 { 1 } } fn f() -> u16 { let a: u32 = S.x(true); S.x(1u8) }")
(check "trait Tr { type X; } struct W<T>(T); impl<T> Tr for W<T> { type X = [T; 2]; } fn f<T: Copy>(a: <W<T> as Tr>::X) -> (T, T) { (a[0], a[1]) }")
(check "trait Tr { type X; type Y; } struct S; impl Tr for S { type X = Self::Y; type Y = u8; } fn f(a: <S as Tr>::X) -> u8 { a }")
(check "trait Tr { type X; fn x(&self) -> Self::X; } fn f<A: Tr, B: Tr<X = A::X>>(a: A, b: B) -> A::X { b.x() }")
(check "trait Tr { type X; fn x(&self) -> Self::X; } fn f<T: Tr<X = u8>>(a: T) -> T::X { let v: u8 = a.x(); v }")
(check "trait Tr { type X; fn x(&self) -> Self::X; } struct S; impl Tr for S { type X = u8; fn x(&self) -> u8 { 1 } } fn g<T: Tr>(t: T) -> T::X where T::X: PartialEq { let a = t.x(); if a == a { a } else { a } } fn f() -> u8 { g(S) }")
(check "trait Tr { type X; fn x(&self) -> Self::X; } struct S; impl Tr for S { type X = u8; fn x(&self) -> u8 { 1 } } struct W<T>(T); impl<T: Tr> W<T> { fn y(&self) -> Option<T::X> { Some(self.0.x()) } } fn f() -> Option<u8> { W(S).y() }")
(check "trait Tr { type X; fn x(&self) -> Self::X; } struct S; impl Tr for S { type X = Option<u8>; fn x(&self) -> Self::X { None } } fn f() -> Option<u8> { let v = S.x()?; match S.x() { Some(w) => Some(w + v), None => None } }")
(check "trait Tr { type X: Tr; fn x(&self) -> Self::X; } fn f<T: Tr>(t: T) { t.x().x().x().x().x(); }")
(check "trait Tr { type X; } fn f<T: Tr<X = u8, X = u16>>() {}")
(check "trait Tr { type X; fn m<T>(a: Self::X, t: T) -> T; } struct S; impl Tr for S { type X = u8; fn m<T>(a: u8, t: T) -> T { t } } fn f() -> bool { S::m(1, true) }")
(check "trait Tr<T> { type X; } struct S; impl<T> Tr<T> for S { type X = T; } fn f(a: <S as Tr<u8>>::X) -> u8 { a }")
(check "trait Tr { type X; fn x(self) -> Self::X; } impl<T> Tr for T { type X = (T, T); fn x(self) -> (T, T) { loop {} } } fn f() -> (u8, u8) { 1u8.x() }")
(check "trait Tr { type X; fn x(&self) -> Self::X; } struct S; impl Tr for S { type X = &'static str; fn x(&self) -> &'static str { \"a\" } } fn f() -> bool { S.x() == \"a\" }")

;;; ---- iterators, ranges and for
(check "fn f() -> u32 { let mut s = 0; for i in 0..10 { s += i; } s }")
(check "fn f() { for i in 0..=10u8 { let x: u8 = i; } for c in 'a'..'z' { let d: char = c; } }")
(check "fn f() { let a = [1u8, 2]; for x in a { let y: u8 = x; } for x in &a { let y: &u8 = x; } let mut b = [1u8]; for x in &mut b { *x += 1; } }")
(check "fn f(s: &[u16]) -> u16 { let mut t = 0; for &x in s { t += x; } t }")
(check "struct C(u8); impl Iterator for C { type Item = u8; fn next(&mut self) -> Option<u8> { None } } fn f() -> u8 { let mut t = 0; for x in C(0) { t += x; } t }")
(check "struct C; impl Iterator for C { type Item = u8; fn next(&mut self) -> Option<u8> { None } } struct V; impl IntoIterator for V { type Item = u8; type IntoIter = C; fn into_iter(self) -> C { C } } fn f() { for x in V { let y: u8 = x; } }")
(check "struct C; impl Iterator for C { type Item = u8; fn next(&mut self) -> Option<u8> { None } } struct V; impl<'a> IntoIterator for &'a V { type Item = u8; type IntoIter = C; fn into_iter(self) -> C { C } } fn f(v: V) { for x in &v { let y: u8 = x; } }")
(check "fn f() { for (a, b) in [(1u8, true)] { let c: u8 = a; let d: bool = b; } }")
(check "fn f() { 'o: for i in 0..3 { for j in i..3 { if j == 2 { break 'o; } continue; } } }")
(check "fn g<I: Iterator<Item = u8>>(i: I) -> u8 { let mut t = 0; for x in i { t += x; } t } struct C; impl Iterator for C { type Item = u8; fn next(&mut self) -> Option<u8> { None } } fn f() -> u8 { g(C) }")
(check "fn g<I: Iterator>(mut i: I) -> Option<I::Item> { i.next() } fn f() -> Option<u32> { g(0..3u32) }")
(check "fn g<I: IntoIterator>(i: I) -> u8 { let mut n = 0; for _ in i { n += 1; } n } fn f() -> u8 { g(0..3) }")
(check "fn f() { let mut r = 0..3u8; let a: Option<u8> = r.next(); let b = r.start + r.end; let c = r.clone(); }")
(check "fn f() { let r = ..; let s = 1..; let t = ..=2u8; let a: u8 = t.end; let b = s.start; }")
(check "trait M { fn m(&self) -> u8; } trait N { fn n(&self) -> u8; } impl<T: M> N for T { fn n(&self) -> u8 { self.m() } } struct S; impl N for S { fn n(&self) -> u8 { 1 } } fn f() -> u8 { S.n() }")
(check "trait M { fn m(&self); } trait N { fn n(&self); } impl<T: M> N for T { fn n(&self) {} } impl N for u8 { fn n(&self) {} }")
(check "trait N { fn n(&self); } impl<T: Clone> N for T { fn n(&self) {} } struct S; impl N for S { fn n(&self) {} } fn f() { S.n(); 1u8.n() }")
(check "struct C; impl Iterator for C { type Item = u8; fn next(&mut self) -> Option<u8> { None } } struct V; impl IntoIterator for V { type Item = u8; type IntoIter = C; fn into_iter(self) -> C { C } } fn f() -> u8 { let mut t = 0; for x in V { t += x; } t }")
(check "struct C<T>(T); impl<T: Copy> Iterator for C<T> { type Item = T; fn next(&mut self) -> Option<T> { Some(self.0) } } fn f() { for x in C(1u16) { let y: u16 = x; } for x in &mut C(true) { let y: bool = x; } }")
(check "fn f() { let v: [(u8, u8); 2] = [(1, 2), (3, 4)]; let mut s = 0u8; for &(a, b) in &v { s += a + b; } }")
(check "type P<T> = (T, T); fn g<U>(a: P<U>) -> (U, U) { a }")

;;; ---- operator traits
(check "use core::ops::Add; struct P(u8); impl Add for P { type Output = P; fn add(self, o: P) -> P { P(self.0 + o.0) } } fn f() -> u8 { (P(1) + P(2)).0 }")
(check "use core::ops::Add; struct P; impl Add<u8> for P { type Output = u16; fn add(self, o: u8) -> u16 { 1 } } fn f() -> u16 { P + 1 }")
(check "use core::ops::Add; fn sum<T: Add<Output = T>>(a: T, b: T) -> T { a + b } fn f() -> u8 { sum(1, 2) } fn g() -> f64 { sum(1.0, 2.0) }")
(check "use core::ops::{Add, Mul}; fn f<T>(a: T, b: T, c: T) -> T where T: Add<Output = T> + Mul<Output = T> + Copy { a * b + c * a }")
(check "use core::ops::Add; fn f<T: Add>(a: T, b: T) -> <T as Add>::Output { a + b }")
(check "use core::ops::Neg; struct V(i8); impl Neg for V { type Output = V; fn neg(self) -> V { V(-self.0) } } fn f() -> i8 { (-V(1)).0 }")
(check "use core::ops::Not; struct F; impl Not for F { type Output = bool; fn not(self) -> bool { true } } fn f() -> bool { !F }")
(check "use core::ops::AddAssign; struct A(u8); impl AddAssign<u8> for A { fn add_assign(&mut self, r: u8) { self.0 += r } } fn f(mut a: A) { a += 1; }")
(check "use core::ops::{Shl, BitOr}; struct B; impl Shl<u32> for B { type Output = B; fn shl(self, n: u32) -> B { B } } impl BitOr for B { type Output = B; fn bitor(self, o: B) -> B { B } } fn f() -> B { (B << 3) | B }")
(check "use core::ops::Add; struct W<T>(T); impl<T: Add<Output = T>> Add for W<T> { type Output = W<T>; fn add(self, o: W<T>) -> W<T> { W(self.0 + o.0) } } fn f() -> u32 { (W(1) + W(2)).0 }")
(check "use core::ops::Add; fn g<T: Add<Output = T> + Copy>(x: &[T; 3]) -> T { let mut a = x[0]; for &v in x { a = a + v; } a } fn f() -> u8 { g(&[1, 2, 3]) }")

;;; ---- a source leaves nothing behind: the same impls of core's traits are taken two times
(check "struct S(u8); impl Clone for S { fn clone(&self) -> S { S(self.0) } } impl Copy for S {} fn f(a: S) -> u8 { let b = a; a.0 + b.0 }")
(check "struct S(u8); impl Clone for S { fn clone(&self) -> S { S(self.0) } } impl Copy for S {} fn f(a: S) -> u8 { let b = a; a.0 + b.0 }")
