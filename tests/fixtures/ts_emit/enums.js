var K;
(function (K) {
  K["X"] = "x";
  K["Y"] = `y`;
  K["Z"] = "z" + K.X;
})(K || (K = {}));
console.log(K.X, K.Y, K["Z"]);
var E;
(function (E) {
  E[E["A"] = 0] = "A";
  E[E["B"] = 5] = "B";
  E[E["C"] = 6] = "C";
  E[E["d e"] = 0x10] = "d e";
  E[E["F"] = E.A | E.B] = "F";
  E[E["G"] = E.C + 1] = "G";
  E[E["H"] = -1] = "H";
  E[E["I"] = 0] = "I";
})(E || (E = {}));
export var P;
(function (P) {
  P[P["default"] = 0] = "default";
  P[P["type"] = 1 << 3] = "type";
  P[P["next"] = P["type"] + 1] = "next";
})(P || (P = {}));
(function (E) {
  E[E["late"] = 100] = "late";
  E[E["last"] = E["d e"] | E.late] = "last";
})(E || (E = {}));
const unit = 1.5, word = "w";
var Values;
(function (Values) {
  Values[Values["Unit"] = unit] = "Unit";
  Values[Values["Half"] = Values.Unit / 2] = "Half";
  Values[Values["Then"] = Values["Half"] + 1] = "Then";
  Values["Word"] = word;
  Values["Text"] = `${Values.Word}-${Values.Unit}`;
  Values[Values["Kind"] = P.type] = "Kind";
  Values[Values["Size"] = "abc".length] = "Size";
  Values[Values["Most"] = Math.max(Values.Unit, Values.Size, 2)] = "Most";
  Values[Values["Last"] = [Values.Kind, { Size: Values.Size }.Size][1] ?? 0] = "Last";
})(Values || (Values = {}));
function f() {
  "use strict";
  let Local;
  (function (Local) {
    Local[Local["ONE"] = 40] = "ONE";
  })(Local || (Local = {}));
  const seen = Local.ONE;
  let Inner;
  (function (Inner) {
    Inner[Inner["ONE"] = 1] = "ONE";
    Inner[Inner["TWO"] = 2] = "TWO";
  })(Inner || (Inner = {}));
  {
    let Inner;
    (function (Inner) {
      Inner[Inner["ONE"] = 7] = "ONE";
    })(Inner || (Inner = {}));
    console.log(Object.keys(Inner).join());
  }
  (function (Inner) {
    Inner[Inner["FOUR"] = Inner.TWO + 2] = "FOUR";
  })(Inner || (Inner = {}));
  return Inner.TWO + Inner.FOUR + seen;
}
console.log(E.A, E.B, E.C, E["d e"], E.F, E.G, E.H, E.I, E.late, E.last);
console.log(E[0], E[6], E[16], E[-1], Object.keys(E).length, typeof E);
console.log(P.default, P[8], P.next, f(), typeof Ambient);
console.log(JSON.stringify(Values));
