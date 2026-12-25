// a constructor's `private x` declares the field `x`, first in the class, and sets it
class Base {
    constructor(protected readonly id: number) { console.log("base", id, this.id); }
}
class Plain {
    own = "field";
    later = () => this.x + this.y;      // runs when it is called: `x` is set by then
    constructor(private x: number, { a, b: [c] }: any, public y = x + 1, z?: number, readonly type?: string, ...rest: any[]) {
        console.log(this.x, x, this.y, z, this.type, a, c, rest);
        x = 70;
    }
    seen() { return this.x; }
}
class Derived extends Base {
    own = [this.id];
    constructor(id: number, public override name: string, private readonly inner = class { constructor(public deep: number) {} }) {
        const up = id + 1;
        interface Local { a: number }
        (super(up));
        console.log(this.id, this.name, this.own, new this.inner(9).deep);
    }
}
abstract class Late extends Base {
    constructor(a: number);
    constructor(private a: any) { super(a); type T = 1; const enum K { ONE = 1 } this.a += K.ONE; }
    abstract m(): void;
    get() { return this.a; }
}
class Last extends Late { m() {} }
class None extends Base { constructor(a: number) { super(a); } }
const Quoted = class { "constructor"(private readonly of: number) {} };
const p = new Plain(1, { a: 3, b: [4] }, undefined, 5, "t", 6, 7);
console.log(p.later(), p.seen(), Object.keys(p));
console.log(Object.keys(new Derived(3, "n")), new Last(5).get(), Object.keys(new None(6)), new Quoted(8));
