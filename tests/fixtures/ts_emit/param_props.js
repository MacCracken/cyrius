class Base {
  id;
  constructor(id) {
    this.id = id;
    console.log("base", id, this.id);
  }
}
class Plain {
  x;
  y;
  type;
  own = "field";
  later = () => this.x + this.y;
  constructor(x, { a, b: [c] }, y = x + 1, z, type, ...rest) {
    this.x = x;
    this.y = y;
    this.type = type;
    console.log(this.x, x, this.y, z, this.type, a, c, rest);
    x = 70;
  }
  seen() {
    return this.x;
  }
}
class Derived extends Base {
  name;
  inner;
  own = [this.id];
  constructor(id, name, inner = class {
    deep;
    constructor(deep) {
      this.deep = deep;
    }
  }) {
    const up = id + 1;
    (super(up));
    this.name = name;
    this.inner = inner;
    console.log(this.id, this.name, this.own, new this.inner(9).deep);
  }
}
class Late extends Base {
  a;
  constructor(a) {
    let K;
    (function (K) {
      K[K["ONE"] = 1] = "ONE";
    })(K || (K = {}));
    super(a);
    this.a = a;
    this.a += K.ONE;
  }
  get() {
    return this.a;
  }
}
class Last extends Late {
  m() {
  }
}
class None extends Base {
  constructor(a) {
    super(a);
  }
}
const Quoted = class {
  of;
  "constructor"(of) {
    this.of = of;
  }
};
const p = new Plain(1, { a: 3, b: [4] }, undefined, 5, "t", 6, 7);
console.log(p.later(), p.seen(), Object.keys(p));
console.log(Object.keys(new Derived(3, "n")), new Last(5).get(), Object.keys(new None(6)), new Quoted(8));
