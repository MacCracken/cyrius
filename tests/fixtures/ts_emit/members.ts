// what stands before and around a member's name changes what it is
const k = "kk";
interface I { q: number }
class B<T> { base(x: T): T { return x; } }
class C extends B<Array<number>> implements I {
    q = 1;
    static n = 1;
    static foo(x: number) { return x; }
    static async af() { return 2; }
    static get sg(): number { return 3; }
    static *gen() { yield 4; }
    declare gone: number;
    readonly "a b" = 5;
    [k] = 6;
    private _v = 7;
    get v() { return this._v; }
    set v(x) { this._v = x; }
    get type() { return "getter named type"; }
    *it(): Generator<number> { yield* [1, 2]; const r = yield; console.log(r); }
    async *ait() { yield 8; }
    [`${k}2`]() { return 9; }
    "c d"() { return super.base([10]); }
    1() { return 11; }
    over(a: string): void;
    over(a: any) { return a; }
    get;
    static static = 12;
}
abstract class A { abstract m(): void; abstract x: number; protected abstract get y(): string; n() { return 13; } }
class D extends A { m() {} }
const c = new C();
console.log(C.n, C.foo(1), C.sg, [...C.gen()], C.static, c.q, "gone" in c, "get" in c);
c.v = 70;
console.log(c["a b"], c.kk, c.v, c.type, c.kk2(), c["c d"](), c[1](), c.over(14), new D().n(), "m" in A.prototype);
const i = c.it(); console.log(i.next().value, i.next().value, i.next().done); i.next("sent");
const o = {
    get v() { return 1; }, set v(x) { console.log("set", x); }, *g() { yield 2; }, async *ag() { yield 3; },
    get [k]() { return 4; }, [`${k}2`]() { return 5; }, "a b"() { return 6; }, async "c d"() { return 7; }, get() { return 8; },
};
o.v = 9;
console.log(o.v, [...o.g()], o.kk, o.kk2(), o["a b"](), o.get());
const E = class extends C { static own = 15; };
console.log(E.own, E.n, C.name);
console.log(await C.af(), await o["c d"]());
for await (const x of c.ait()) console.log(x);
for await (const x of o.ag()) console.log(x);
