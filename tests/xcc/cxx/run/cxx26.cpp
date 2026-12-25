// SPDX-License-Identifier: GPL-3.0-or-later
// Runtime C++20/26 template, partial-ordering, requires, delegating-ctor, and reversed <=> tests
extern "C" int putchar(int);

void put_i64(long long n) {
    if (n < 0) { putchar('-'); n = -n; }
    if (n >= 10) put_i64(n / 10);
    putchar(static_cast<int>('0' + (n % 10)));
}
void out(long long n) { put_i64(n); putchar('\n'); }

template<class T> int arrpick(T&) { return 1; }
template<class T> int arrpick(T (&)[4]) { return 2; }

struct SC {
    int v;
    int operator<=>(int x) const { return v - x; }
};
struct Ord { int v; };
Ord operator<=>(int, Ord o) { return Ord{-o.v}; }
struct SC2 {
    int v;
    Ord operator<=>(int x) const { return Ord{v - x}; }
};

template<class... T> struct K { static constexpr int n = 0; };
template<class A> struct K<A> { static constexpr int n = 1; };
template<class A, class... R> struct K<A, R...> { static constexpr int n = 2; };

template<class T> int fp2(T a) requires requires { a + 1; } { return 1; }
int fp2(long a) { return 2; }

template<class T> struct H { static int k(T a) { return a * 3; } };
static_assert(requires { H<int>::k(1); });

template<class T> struct DT {
    T x;
    DT(T v) : x(v) {}
    DT() : DT<T>(42) {}
};

template<bool B, class T = int> struct eif {};
template<class T> struct eif<true, T> { typedef T type; };
template<class T, typename eif<sizeof(T) == 1, int>::type = 0> int ef(T) { return 1; }
template<class T, typename eif<sizeof(T) != 1, int>::type = 0> int ef(T) { return 2; }

int main() {
    int a4[4] = {1, 2, 3, 4};
    int a1 = 0;
    out(arrpick(a4));
    out(arrpick(a1));
    out(1 < SC{2});
    out(3 < SC{2});
    out((1 <=> SC2{2}).v);
    out((3 <=> SC2{2}).v);
    out((2 <=> SC2{2}).v);
    out(K<>::n);
    out(K<int>::n);
    out(K<int, double>::n);
    out(fp2(4));
    out(H<int>::k(2));
    DT<int> d;
    out(d.x);
    out(ef('a'));
    out(ef(1));
    return 0;
}
