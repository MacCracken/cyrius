// statements: labels, generators, for await, big integers, empty bodies, and where a statement ends
declare const ambient: number;
declare function amb(a: number): void
declare class Amb { m(): void; x: number }
declare namespace N0 { const z: number; }
namespace Types { export interface P { x: number } export type Q = P }
function over(a: string): void
function over(a: number): void
function over(a: any) { return a }
function* g(): Generator<number> { yield 1; const r = yield; console.log("r", r); yield* [2, 3] }
outer: for (const i of [1, 2, 3]) { inner: for (const j of [1, 2]) { if (j === 2) continue outer; if (i === 2) break inner; if (i === 3) break outer; console.log(i, j); } }
const it = g(); it.next(); it.next(); console.log(it.next("x").value, it.next().value);
const big = 1_000n, hex = 0xFFn;
console.log(big * 2n, hex, typeof ambient, typeof amb, typeof Amb, over(4));
let n = 0; while (n++ < 3); console.log(n);
for (n = 0; n < 5; n++); console.log(n);
if (n === 0); console.log("after an empty if");
const { "a-b": s, [`c`]: q = 6, 1: one } = { "a-b": 5, 1: 7 } as any;
const [{ e } = { e: 8 }, [h] = [9], , last] = [undefined, undefined, 0, 10] as any[];
console.log(s, q, one, e, h, last);
const ns = { C: class { v: number; constructor(v?: number) { this.v = v ?? 0; } } };
console.log(new ns.C(3).v, new ns.C().v, new ns.C!(4).v, (new ns.C as any).v, - -n, + +n, n - -1);
function back() { return
  1 }
let a = 1, b = 1; a
++b
console.log(back(), a, b, (await import("./m.js")).a, typeof import.meta.url)
function NT(this: any) { return new.target === NT; }
console.log(typeof new NT(), 6 /* a
break */ / 2);
export default n
;[1].forEach((v) => console.log("own statement", v))
