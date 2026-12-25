// SPDX-License-Identifier: GPL-3.0-or-later
// refused: ? with From conversion between distinct Result error types
struct Small(u8);
struct Big(u64, u64);
impl From<Small> for Big {
    fn from(s: Small) -> Big { Big(s.0 as u64, 0) }
}
fn inner() -> Result<i32, Small> { Err(Small(7)) }
fn outer() -> Result<i32, Big> {
    let x = inner()?;
    Ok(x)
}
fn main() {
    let _ = outer();
}
