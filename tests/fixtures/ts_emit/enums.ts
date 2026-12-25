// an enum is the object TypeScript builds; a `const enum` is the same object, written first in its block
console.log(K.X, K.Y, K["Z"]);
enum E { A, B = 5, C, "d e" = 0x10, F = A | B, G = E.C + 1, H = -1, I }
const enum K { X = "x", Y = `y`, Z = "z" + X }
export enum P { default, type = 1 << 3, next }
enum E { late = 100, last = E["d e"] | late }
declare enum Ambient { Q }
const unit = 1.5, word = "w";
enum Values {
  Unit = unit,       // a variable of this file
  Half = Unit / 2,
  Then,
  Word = word,
  Text = `${Word}-${Unit}`,
  Kind = P.type,
  Size = "abc".length,
  Most = Math.max(Unit, Size, 2),
  Last = [Kind, { Size }.Size][1] ?? 0,
}
function f(): number {
  "use strict";
  const seen: number = Local.ONE;
  enum Inner { ONE = 1, TWO }
  const enum Local { ONE = 40 }
  { enum Inner { ONE = 7 } console.log(Object.keys(Inner).join()); }
  enum Inner { FOUR = TWO + 2 }
  return Inner.TWO + Inner.FOUR + seen;
}
console.log(E.A, E.B, E.C, E["d e"], E.F, E.G, E.H, E.I, E.late, E.last);
console.log(E[0], E[6], E[16], E[-1], Object.keys(E).length, typeof E);
console.log(P.default, P[8], P.next, f(), typeof Ambient);
console.log(JSON.stringify(Values));
