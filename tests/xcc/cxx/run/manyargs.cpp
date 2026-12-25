// SPDX-License-Identifier: GPL-3.0-or-later
// Stack arguments (>8) passed and received through the shared IR (ir-arg-word, ir-pass-args, ir-param)
extern "C" int putchar(int);

static void put_i64(long long n) {
    if (n < 0) { putchar('-'); n = -n; }
    if (n >= 10) put_i64(n / 10);
    putchar(static_cast<int>('0' + (n % 10)));
}
static void out(long long n) { put_i64(n); putchar('\n'); }

static long long sum11(long long a0, long long a1, long long a2, long long a3,
                       long long a4, long long a5, long long a6, long long a7,
                       long long a8, long long a9, long long a10) {
    return a0 + 2 * a1 + 3 * a2 + 4 * a3 + 5 * a4 + 6 * a5
         + 7 * a6 + 8 * a7 + 9 * a8 + 10 * a9 + 11 * a10;
}

struct Acc {
    long long base;
    long long add9(long long a0, long long a1, long long a2, long long a3,
                   long long a4, long long a5, long long a6, long long a7,
                   long long a8) const {
        return base + a0 + 2 * a1 + 3 * a2 + 4 * a3 + 5 * a4
             + 6 * a5 + 7 * a6 + 8 * a7 + 9 * a8;
    }
};

struct Pair {
    long long x;
    long long y;
};

static Pair make_pair10(long long a0, long long a1, long long a2, long long a3,
                        long long a4, long long a5, long long a6, long long a7,
                        long long a8, long long a9) {
    Pair p = { a0 + a2 + a4 + a6 + a8, a1 + a3 + a5 + a7 + a9 };
    return p;
}

int main() {
    out(sum11(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11));
    Acc acc = { 1000 };
    out(acc.add9(1, 2, 3, 4, 5, 6, 7, 8, 9));
    long long (*fp)(long long, long long, long long, long long,
                    long long, long long, long long, long long,
                    long long, long long, long long) = &sum11;
    out(fp(11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1));
    Pair p = make_pair10(1, 10, 2, 20, 3, 30, 4, 40, 5, 50);
    out(p.x);
    out(p.y);
    return 0;
}
