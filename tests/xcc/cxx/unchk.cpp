// SPDX-License-Identifier: GPL-3.0-or-later
// unchk.cpp: units that the checker refuses, not having checked them. Each case after a //-- line is one unit (cases.cmake).
//-- arrow
struct A { int x; A *operator->(); };
//-- attr
[[nodiscard]] int f();
//-- bitfield
struct A { int x : 3; };
//-- conv
struct A { operator int() const; };
//-- copyctor
struct A { A(const A&); };
//-- dtor
struct A { ~A(); };
//-- except
void f() { throw 1; }
//-- friend
class A { friend void f(); };
//-- goto
void f() { L: goto L; }
//-- lambda
void f() { auto l = []{}; }
//-- linkage
extern "C" int x;
//-- longdouble
long double x;
//-- multi
struct A {}; struct B {}; struct C : A, B {};
//-- new
int *p = new int;
//-- std
void f(int *p) { for (int x : p) ; }
//-- union
union U { int a; };
//-- virtual
struct A { virtual void f(); };
//-- volatile
volatile int x;
//-- inline_namespace
namespace { int hidden = 1; } inline namespace v1 { int api() { return hidden; } } int x = api() + v1::api();
//-- braced_return
struct V { float x, y; }; V add(V a, V b) { return {a.x + b.x, a.y + b.y}; } V v = add({1, 2}, V{3, 4});
//-- float_constant
constexpr unsigned mask = (1u << 4) - 1; static_assert(mask == 15 && (5 / 2) == 2 && -5 % 2 == -1); static_assert('a' < 'b' && 1.5 > 1);
//-- block_extern
int f(); int main() { extern int g; return f() + g; }
//-- decltype
int x; int &r = x; int &&rr = 1; const double &cd = x; decltype(x) *p;
//-- template_autoret
template <class T> auto f(T t) { return t; } int x = f(1);
//-- template_classtmpl
template <class T> struct B { T v; };
//-- template_declonly
template <class T> void f(T); void g() { f(1); }
//-- template_defarg
template <class T = int> void f() {} void g() { f(); }
//-- template_dep_sig
template <class T> typename T::type f(T) { return 0; }
//-- template_discarded_refuse
template <class T> void f(T) { if constexpr (sizeof(T) > 100) { throw 1; } } void g() { f(1); }
//-- template_membertmpl
struct A { template <class T> void f(T) {} };
//-- template_nontype
template <int N> int f() { return N; } int x = f<3>();
//-- template_optmpl
struct A {}; template <class T> bool operator<(const T &, const T &) { return true; }
//-- template_pack
template <class... T> void f(T...) {}
//-- template_partial
template <class T> void f(T) {} template <class T> void f(T *) {} void g(int *p) { f(p); }
//-- template_partial_ambig
template <class T, class U> void f(T *, U) {} template <class T, class U> void f(T, U *) {} void g(int *p, int *q) { f(p, q); }
//-- requires_unchecked_refusal
struct P { int x; }; struct Sp { P *p; P *operator->() const { return p; } }; Sp sp; bool r = requires { sp->x; };
//-- requires_float_refusal
template <class T> void ff(T) requires (T(2.5) > 2) {} void gg() { ff(1); }
//-- template_requires
template <class T> requires true void f(T) {} void g() { f(1); }
//-- template_sfinae
template <class T> void f(T, T *) {} template <class T> void g(T &, T *) {} void h(int &r) { g<int&>(r, 0); }
//-- template_special
template <class T> void f(T) {} template <> void f<int>(int) {}
//-- partial_order_val_vs_cref
template <class T> int f(T) { return 1; } template <class T> int f(const T&) { return 2; } int g(int x) { return f(x); }
//-- ftmpl_retmod_distinct
template <class T> T* rmod(T); template <class T> T& rmod(T); void g() { rmod(1); }
//-- partial_spec_float_refusal
template <class T> struct PS { static constexpr int v = 0; }; template <class T> requires (T(2.5) > 2) struct PS<T*> { static constexpr int v = 1; }; int x = PS<int*>::v;
//-- concept_float_refusal
template <class T> concept FC = (T(2.5) > 2); static_assert(!FC<int>);
//-- type_constraint_float_refusal
template <class T> concept FC = (1.5 > 1); template <class T> concept HC = requires(T x) { { x } -> FC; }; static_assert(!HC<int>);
//-- partial_order_sizeof_synth_r4
template <class T> int szf(T, char (*)[sizeof(T)]) { return 1; } template <class T> int szf(T*, char (*)[8]) { return 2; } int use_szf(int *p, char (*b)[8]) { return szf(p, b); }
//-- template_unused_refuse
template <class T> void f(T) { throw 1; }
