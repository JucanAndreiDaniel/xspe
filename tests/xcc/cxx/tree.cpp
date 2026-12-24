// expressions and declarations: trees. Names decide what is a type.
struct T { int m; };
T(a);
int d(int());
int h(int(x));
void f() {
    T(b);
    T(2).m = 3;
    T *p;
    a * a;
    int (*fp)(int);
    x = 1 + 2 * 3 - -4 >> 1 >= 2 == 0 && y || z;
    x >>= 2; x &= 1; x |= 2; x ^= 3; x = a <=> b;
    x = (T)x + (x) - static_cast<T *>(p)->m;
    auto l = [x, &y](auto &&...v) mutable -> int { return (v + ...); };
    int *q = new int[10]{1, 2}; delete[] q;
    for (int i = 0; auto &e : q) {}
    if constexpr (sizeof(T) == 4) {} else if (auto v = f(); v) {}
    auto [m, n] = *p;
}
template <class U, int N = (1 > 0)> struct V : T { U u[N]; static constexpr bool k = N >> 1 > 0; };
V<V<int>> nest;
template <> struct V<char, 2> {};
