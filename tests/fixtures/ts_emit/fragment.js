function h(t, p, ...c) {
  if (typeof t === "function") return t(Object.assign({}, p, { children: c }));
  const e = t === null ? document.createDocumentFragment() : document.createElement(t);
  for (const k in (p || {})) {
    const v = p[k];
    if (k === "className") e.className = v;
    else if (k.slice(0, 2) === "on" && typeof v === "function") e.addEventListener(k.slice(2).toLowerCase(), v);
    else if (k in e) e[k] = v;
    else if (v != null && v !== false) e.setAttribute(k, v);
  }
  const add = (x) => { if (x == null || x === false || x === true) return; if (Array.isArray(x)) x.forEach(add); else e.append(x.nodeType ? x : String(x)); };
  c.forEach(add);
  return e;
}

class Node1 {
  nodeType = 1;
  shown = [];
  append(x) {
    if (x  instanceof  Part) {
      this.shown.push(...x.shown);
      x.shown = [];
    } else {
      this.shown.push(x);
    }
  }
  toString() {
    return this.shown.join("");
  }
}
class Part extends Node1 {
  nodeType = 11;
}
class El extends Node1 {
  name;
  attrs = "";
  constructor(name) {
    super();
    this.name = name;
  }
  setAttribute(k, v) {
    this.attrs += ` ${k}="${v}"`;
  }
  toString() {
    return `<${this.name}${this.attrs}>${super.toString()}</${this.name}>`;
  }
}
const document = { createElement: (name) => new El(String(name)), createDocumentFragment: () => new Part() };
const show = (e) => console.log(`${e.nodeType}|${e}`);
const on = true, list = ["x", "y"];
show(h(null, null, "a", h("b", null, "c")));
show(h("ul", null, h("li", null, "1"), h(null, null, h("li", null, "2"), h("li", null, "3")), h("li", null, "4")));
show(h(null, null, h("i", null, "1"), h(null, null, h("i", null, "2"), h(null, null, "3")), h("i", null, "4")));
show(h(null, null));
show(h("p", null, "a", h(null, null), "b"));
const Pair = ({ children }) => h(null, null, h("dt", null, "k"), children);
const Box = ({ head, children }) => h("div", null, head, children);
show(h("p", null, on && h(null, null, "yes ", h("b", null, "!")), on ? h(null, null, "1") : h(null, null, "2")));
show(h("dl", null, list.map((x) => h(null, null, h("dt", null, x), h("dd", null)))));
show(h("dl", null, h(Pair, null, h("dd", null, "v"))));
show(h(Box, { head: h(null, null, "h", h("hr", null)) }, h(null, null, "c")));
const kept = h(null, null, "once");
show(h("p", null, kept));
show(h("p", null, kept));
show(kept);
