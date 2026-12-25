// the forms that were always right, so that every write site of the emitter has a row
import d, { a } from "./m.js";
import e, * as ns from "./m.js";
import "./m.js";
import {} from "./m.js";
import data from "./data.json" with { type: "json", };
export * from "./m.js";
export * as all from "./m.js";
export { a as b } from "./m.js";
export const t = true, f = false, u: null | undefined = null;
const pick = (x: number): string => x > 1 ? "many" : x === 1 ? "one" : "none";
let i = 0;
do { i++; } while (i < 3)
do i++; while (i < 5);
try { throw new Error("x"); } catch { i = 7; } finally { i++; }
if (t) { console.log(pick(2), pick(1), pick(0)); } else if (f) { console.log("no"); } else console.log("never");
switch (i) { case 8: console.log("eight"); break; default: console.log("other"); }
const o: any = { m() { return this; }, x: { y: [1, 2] } };
console.log(o?.m?.()?.x?.["y"]?.[1], (o.m)().x.y[0], ((1 + 2) * 3) as number, [...o.x.y, ...[3]], d, e, ns.a, a, data.k, u, undefined);
var v; v = i += 2; v ??= 1; delete o.x; console.log(v, "x" in o, o instanceof Object, typeof void 0, !t, ~1, -1, +1, i++ + ++i);
for (const k in { p: 1 }) console.log(k);
for (let j = 0; j < 2; j++) { if (j) continue; console.log(`j${j}${`n${j}`}`); }
