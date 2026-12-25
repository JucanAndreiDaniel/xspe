// SPDX-License-Identifier: GPL-3.0-or-later
// ok.cpp: units that the checker accepts. Each case after a //-- line is one unit (cases.cmake).
//-- calls
extern "C" int ext_c(int);
using I = int;
int g = 3;
int add(int a, int b) { I(3); return a + b; }
int main() { int x = add(g, 2); return x - 5; }
//-- declarations
namespace N { int x = 1; using T = long; int twice(int v) { return v * 2; } }
namespace M = N;
using namespace N;
using N::x;
enum E : unsigned char { A, B = 3 };
enum class F { C, D = C + 2 };
static_assert(sizeof(int) == 4, "m");
static_assert(B == 3 && static_cast<int>(F::D) == 2);
constexpr int k = 4 * 10 + 2;
static_assert(k == 42);
const int sz = k / 2;
int arr[sz];
static_assert(sizeof arr == 84 && sizeof(long) == 8);
constexpr char s[] = "ab\n";
static_assert(sizeof s == 4);
const int *p = nullptr, &r = x, a3[3] = {1, 2};
int (*fp)(int) = &twice;
int (*fp2)(int) = M::twice;
int f(int a, int b = 2) {
  if (int q = a; q > 0) return q;
  else { for (int i = 0; i < 3; ++i) continue; }
  switch (a) { case 1: break; case 2: { int z = 1; a += z; } break; default: ; }
  while (a > 100) --a;
  do { a++; } while (a < 0);
  int arr[] = {1, 2, 3};
  for (int v : arr) a += v;
  for (auto &v : arr) v = a ? v : -v;
  unsigned u = 1u << 31;
  long long big = 0x7fffffffffff;
  return (int)a + static_cast<long>(b) + sizeof a + f(1) + x++ + fp(3) + (*fp2)(4) + u + big;
}
auto half(double d) { return d / 2; }
void g(int &r);
void g(const int &r);
void g(int &&r);
void h() { int v = 0; const int c = 1; g(v); g(c); g(1); auto *q = &v; const auto &z = 3.5f; auto &&w = v; q = &w; }
//-- classes
struct P { int x; int y = 7; };
class Counter {
public:
  Counter() : n(0), step(1) {}
  explicit Counter(int s) : n(0), step{s} {}
  void tick() { n += step; }
  int get() const { return n; }
  static int twice(int v) { return 2 * v; }
  static constexpr int limit = 10;
private:
  int n;
  int step;
};
struct V { int a, b; V(int a, int b) : a(a), b(b) {} V operator+(const V &o) const { return V(a + o.a, b + o.b); }
           bool operator==(const V &o) const { return a == o.a && b == o.b; } int &operator[](int i) { return i ? b : a; } };
struct B { int bx; int get() const { return bx; } };
struct D : B { int dx; };
int use(const B &b) { return b.get(); }
int main() {
  P p{1}; P q = {2, 3}; P r = p;
  Counter c; Counter d(5); c.tick(); d.tick();
  V v(1, 2), w{3, 4}; V u = v + w; bool e = u == v; bool ne = u != v; u[0] = 3;
  D dd{}; dd.bx = 1; B *bp = &dd; const B &br = dd; int t = use(dd) + bp->get() + br.bx;
  return c.get() + d.get() + Counter::twice(3) + Counter::limit + p.y + q.x + r.x + t + e + ne + u[1];
}
//-- accept_1
int f(int *p, int n) { int s = 0; for (int i = 0; i < n; i++) s += p[i]; return s; }
//-- accept_2
const char *const names[] = {"a", "bb"}; int n = sizeof names / sizeof *names; static_assert(sizeof names / sizeof names[0] == 2);
//-- accept_3
struct A { int x; struct A *next; }; int len(const A *a) { int n = 0; for (; a; a = a->next) ++n; return n; }
//-- accept_4
typedef unsigned long size_t; size_t f(const char *s) { const char *p = s; while (*p) ++p; return p - s; }
//-- accept_7
enum Color { red, green }; int f(Color c) { switch (c) { case red: return 1; case green: return 2; } return 0; } int x = red + 1;
//-- accept_9
struct S { static int count; int id; S() : id(count++) {} }; int S::count = 0; S a, b[3];
//-- accept_11
void f(int (&a)[3]) { for (int &v : a) v = 0; } void g() { int a[3]; f(a); int *p = a; p += 1; p - a; }
//-- accept_12
int (*table[2])(int); int id(int x) { return x; } void s() { table[0] = id; table[1] = &id; table[0](1); }
//-- accept_13
struct A { int v; A &operator=(int x) { v = x; return *this; } int operator()(int y) const { return v + y; } }; int f() { A a{}; a = 3; return a(1); }
//-- accept_14
void f(long); void f(int); void g(short s, char c) { f(s); f(c); f(1u + 1L); }
//-- accept_15
using F = void(int); F *p; void q(int) {} void r() { p = q; p = nullptr; if (p) p(1); }
//-- template_adl
namespace N { struct S { int v; }; int get(const S &s) { return s.v; } } template <class T> int call(const T &t) { return get(t); } int f() { N::S s{1}; return call(s); }
//-- template_array
template <class T> int len(const T (&)[3]) { return 3; } int a[3]; int n = len(a);
//-- template_explicit
template <class R, class A> R conv(A a) { return static_cast<R>(a); } long x = conv<long>(1);
//-- template_fwd
template <class T> int f(T &&) { return 1; } void g() { int x = 0; const int c = 0; f(x); f(c); f(2); }
//-- template_ifc
template <class T> int k(T v) { if constexpr (sizeof(T) > 4) return 8; else return 4; } int a = k(1) + k(1L);
//-- template_inmember
template <class T> T id(T t) { return t; } struct A { int f() { return id(n); } int n; }; 
//-- template_max
template <class T> T mx(T a, T b) { return a < b ? b : a; } int i = mx(1, 2); long l = mx(1L, 2L); double d = mx<double>(1, 2.5);
//-- template_member
struct V { int x; int get() const { return x; } }; template <class T> int g(const T &t) { return t.get() + t.x; } int f() { V v{1}; return g(v); }
//-- template_nested
template <class T> T id(T t) { return t; } template <class T> T twice(T t) { return id(t) + id<T>(t); } int x = twice(3);
//-- template_prefer
template <class T> int f(T) { return 1; } int f(int) { return 2; } int a = f(1) + f(1L);
//-- template_ptr
template <class T> T deref(const T *p) { return *p; } int x = 4; int y = deref(&x);
//-- template_qual
namespace N { template <class T> T one() { return T(1); } } int x = N::one<int>();
//-- template_recursive
template <class T> T fact(T n) { return n > 1 ? n * fact(n - 1) : 1; } int x = fact(5);
//-- template_refs
template <typename T> void sw(T &a, T &b) { T t = a; a = b; b = t; } void f() { int x = 1, y = 2; sw(x, y); }
//-- template_unused_ok
template <class T> T add(T a, T b) { return a + b; }
//-- template_dependentname
template <class T> void f(T) { typename T::type x; }
//-- template_dep_inst
template <class T> void f(T) { typename T::type x = 1; } struct A { using type = int; }; void g() { f(A{}); }
//-- template_ifc_dep_discard
template <class T> int f(T t) { if constexpr (sizeof(T) > 4) return t.big(); else return t; } int x = f(1);
//-- template_ifc_sa_false
template <class T> void f(T) { if constexpr (sizeof(T) > 4) { static_assert(false); } } void g() { f(1); }
//-- template_dep_constexpr
template <class T> void f(T) { constexpr int n = sizeof(T); int a[n]; if constexpr (n > 4) {} }
//-- member_tmpl_conv
struct S { int k; template <class T> long f(T x, long y) { return x + y + k; } }; S s{3}; long r = s.f(1, 2);
//-- partial_spec_cv
template <class T> struct RC { static constexpr int v = 1; }; template <class T> struct RC<const T> { static constexpr int v = 2; }; template <class T> struct RP { static constexpr int v = 1; }; template <class T> struct RP<const T*> { static constexpr int v = 2; }; static_assert(RC<int>::v == 1 && RC<const int>::v == 2 && RP<int*>::v == 1 && RP<const int*>::v == 2);
//-- partial_spec_nontype
template <int A, int B> struct Same { static constexpr int v = 0; }; template <int N> struct Same<N, N> { static constexpr int v = 1; }; static_assert(Same<3, 3>::v == 1 && Same<1, 2>::v == 0);
//-- inline_static_redecl
struct I { inline static int x = 5; }; int I::x;
//-- adl_class_tmpl
namespace N { template <class T> struct Box { T v; }; int pick(Box<int> b) { return b.v; } } int q = pick(N::Box<int>{7});
//-- nested_pack_expand
template<class... Ts> struct List { static constexpr int n = sizeof...(Ts); }; template<class T> struct Wrap { static constexpr int n = T::n; }; template<class... Ts> struct Outer { static constexpr int n = Wrap<List<Ts...>>::n; }; static_assert(Outer<int, double, char>::n == 3);
//-- var_tmpl_nested_spec
template<class T> struct Tag { static constexpr int v = 1; }; template<class T> constexpr int val = 0; template<class T> requires (Tag<T>::v == 1) constexpr int val<T*> = 3; static_assert(val<int> == 0 && val<int*> == 3);
//-- requires_binary_concept
template<typename T, typename U> concept same_as = __is_same(T, U); template<typename T> concept HasInt = requires(T x) { { x } -> same_as<int&>; }; static_assert(HasInt<int> && !HasInt<double>);
//-- trailing_requires_sfinae
template<typename T> int pick(T) requires (__is_same(T, int)) { return 1; } template<typename T> int pick(T) requires (__is_same(T, double)) { return 2; } int r1 = pick(1) + pick(2.0);
//-- ftmpl_proto_overloads
template<typename T> int fp(T*); template<typename T> int fp(T&); int use_fp(int x, int *p) { return fp(x) + fp(p); } template<typename T> int fm(T); template<typename T> int fm(T x) { return x; } int r2 = fm(3); struct C { template<class T> C(T); }; C c(1);
//-- constexpr_on_demand
struct K { static constexpr int h(int x) { constexpr int k = 5; return x + k; } static constexpr int v = h(7); }; static_assert(K::v == 12);
//-- spaceship_reversed
struct A { int v; int operator<=>(int x) const { return v - x; } }; bool lt = 1 < A{2}; int r = 1 <=> A{2};
//-- explicit_dtor_call
struct D { ~D() {} }; void f(D *p, int *q) { using I = int; p->~D(); q->~I(); }
//-- constrained_member_order
template<bool B> struct S1 { void f() = delete; void f() requires B {} }; template<bool B> struct S2 { void f() requires B {} void f() = delete; }; void g() { S1<true> a; a.f(); S2<true> b; b.f(); }
//-- var_tmpl_qual_spec
namespace N { template<class T> constexpr int v = 1; } template<> constexpr int N::v<int> = 2; static_assert(N::v<double> == 1 && N::v<int> == 2);
//-- tt_default_arg
template<class T> struct Box { T x; }; template<template<class> class C = Box, class T = int> struct Hold { C<T> c; }; Hold<> h{{5}};
//-- brace_elide_union
union U { int a; double b; }; struct W { U u; int k; }; W w{1, 2};
//-- delegating_ctor_qual_base
namespace N { struct A { int x; A(int v) : x(v) {} }; } struct A : N::A { A() : N::A(3) {} }; A a;
//-- noexcept_complete_class
struct S { void f() noexcept(sizeof(S) >= 4) {} int x; }; S s;
//-- std_inline_ordering
namespace std { inline namespace __1 { struct strong_ordering { int v; }; } } auto r = (1 <=> 2);
//-- requires_params_aogo
template<class T> concept Addable = requires(T a) { a + a; }; static_assert(Addable<int>);
//-- base_same_name_aogo
namespace n { struct X { int b; X(int v) : b(v) {} }; } struct X : n::X { X(int v) : n::X(v) {} }; int use_x() { X x(4); return x.b; }
//-- pack_partial_spec
template<class... Ts> struct Count { static constexpr int v = 0; }; template<class T, class... Rest> struct Count<T, Rest...> { static constexpr int v = 1 + Count<Rest...>::v; }; static_assert(Count<>::v == 0 && Count<int, double, char>::v == 3);
//-- pack_fn_deduce
template<class... Ts> constexpr int npack(Ts...) { return sizeof...(Ts); } template<class T, class... Ts> constexpr int ntail(T, Ts...) { return sizeof...(Ts); } static_assert(npack() == 0 && npack(1, 2.0, 'a') == 3 && ntail(1, 2, 3) == 2);
//-- constexpr_nested_eval_aogo
constexpr int sub(int a, int b) { return a - b; } template<int N> constexpr int g(int a) { static_assert(N > 0); return a * 10; } enum E { e = sub(100, g<4>(2)) }; static_assert(e == 80);
//-- proto_ret_sfinae_aogo
template<bool B, class T> struct ei {}; template<class T> struct ei<true, T> { typedef T type; }; template<class T> typename ei<sizeof(T) == 1, char>::type gr(T); template<class T> typename ei<sizeof(T) != 1, long>::type gr(T); static_assert(sizeof(gr('a')) == 1 && sizeof(gr(1)) == sizeof(long));
//-- noexcept_fwd_aogo
struct SN { int f() noexcept(noexcept(static_cast<SN*>(nullptr)->g())) { return 1; } int g() noexcept { return 2; } int h() { return 1; } int k() noexcept(noexcept(static_cast<SN*>(nullptr)->h())) { return 2; } }; static_assert(noexcept(static_cast<SN*>(nullptr)->f()) && !noexcept(static_cast<SN*>(nullptr)->k()));
//-- static_cast_explicit_bool
struct BO { explicit operator bool() const { return true; } }; BO bo; static_assert(requires { static_cast<bool>(bo); });
//-- partial_order_array_ref
template<class T> char arrpick(T&); template<class T> int arrpick(T (&)[4]); int arr4[4]; int arr1; static_assert(sizeof(arrpick(arr4)) == sizeof(int) && sizeof(arrpick(arr1)) == 1);
//-- ftmpl_overload_ast_eq
template<bool B, class T> struct ei2 {}; template<class T> struct ei2<true, T> { typedef T type; }; template<class T> typename ei2<sizeof(T) == 1, int>::type opf(T); template<class T> typename ei2<sizeof(T) != 1, int>::type opf(T); template<class T> int arrf(T (&)[4]); template<class T> int arrf(T (&)[8]); template<class T> int trf(T) requires (__is_integral(T)); template<class T> int trf(T) requires (__is_floating_point(T)); int a4[4]; int a8[8]; int use_ast_eq() { return opf('a') + opf(1) + arrf(a4) + arrf(a8) + trf(1) + trf(1.5); }
//-- ftmpl_proto_default_merge
template<class T = int> constexpr int fd(T); template<class T> constexpr int fd(T x) { return x; } static_assert(fd(5) == 5);
//-- noexcept_trailing_dtor_conv
struct NX { auto f() noexcept(noexcept(static_cast<NX*>(nullptr)->ok())) -> int { return 1; } ~NX() noexcept(noexcept(static_cast<NX*>(nullptr)->ok())) {} operator bool() const noexcept(noexcept(static_cast<const NX*>(nullptr)->ok())) { return true; } int ok() const noexcept { return 0; } }; static_assert(noexcept(static_cast<NX*>(nullptr)->f()) && noexcept(static_cast<NX*>(nullptr)->~NX()) && noexcept(static_cast<bool>(*static_cast<const NX*>(nullptr))));
//-- spaceship_reversed_sign
struct SC { int v; int operator<=>(int x) const { return v - x; } }; struct Ord { int v; }; Ord operator<=>(int, Ord o) { return Ord{-o.v}; } struct SC2 { int v; Ord operator<=>(int x) const { return Ord{v - x}; } }; int use_sc() { return (1 <=> SC{2}) + (3 <=> SC{2}) + (1 <=> SC2{2}).v; }
//-- delegating_ctor_tmpl
template<class T> struct DT { T x; DT(T v) : x(v) {} DT() : DT<T>(42) {} }; int use_dt() { DT<int> d; return d.x; }
//-- pack_spec_vs_exact_r1
template<class... T> struct K { static constexpr int n = 0; }; template<class A> struct K<A> { static constexpr int n = 1; }; template<class A, class... R> struct K<A, R...> { static constexpr int n = 2; }; static_assert(K<>::n == 0 && K<int>::n == 1 && K<int, double>::n == 2);
//-- trailing_requires_param_r2
template<class T> constexpr int fp2(T a) requires requires { a + 1; } { return 1; } constexpr int fp2(long a) { return 2; } static_assert(fp2(4) == 1);
//-- requires_class_body_kept_r3
template<class T> struct H { static constexpr int k(T a) { return a * 3; } }; static_assert(requires { H<int>::k(1); }); static_assert(H<int>::k(2) == 6);
//-- requires_const_param
template<class T> concept CanAssignConst = requires(const T t) { t = 1; }; static_assert(!CanAssignConst<int>);
//-- enable_if_nttp_sfinae
template<bool B, class T = int> struct eif {}; template<class T> struct eif<true, T> { typedef T type; }; template<class T, typename eif<sizeof(T) == 1, int>::type = 0> constexpr int ef(T) { return 1; } template<class T, typename eif<sizeof(T) != 1, int>::type = 0> constexpr int ef(T) { return 2; } static_assert(ef('a') == 1 && ef(1) == 2);
