// what GCC's headers need: each of these once failed to parse.
namespace my { typedef long size_t; using V = int; }
namespace my { struct B { using size_type = my::size_t; }; }
struct locale { class facet; class id; static const int ctype = 1; };
class locale::facet { void g(const id *) const; };
template <class T> struct ctype {};
struct D : locale::facet { const ctype<int> *c; };
struct string {};
enum class F { a, string };
void s(const string &);
template <class T, class A> struct vec {};
template <class A> struct vec<bool, A> { typedef int *ptr; void grow(); };
template <class A> void vec<bool, A>::grow() { ptr p = 0; }
struct L { void f() { struct Q { void g() {} } q; } };
struct P { struct cpp_reader *pfile; };
bool e(cpp_reader *, int);
template <class T> concept C = requires(T t) {
    requires (!requires { t.x; });
    requires ! requires { t.y; };
    { t + 1 };
};
template <class T> struct R { static int f(T) requires requires { T::x; } { return 0; } };
template <class T> struct W { using type = typename T::template nothing<T>::inner; };
struct G : W<int> { void f() { this->W<int>::operator=(*this); } };
int sz = __builtin_object_size(0, 0);
__extension__ __asm(".globl x");
int __is_pointer;
void m(__complex__ decltype(0.0bf16) z);
