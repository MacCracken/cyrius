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

class El {
  open;
  shut;
  nodeType = 1;
  shown = [];
  constructor(open, shut = `</${open}>`) {
    this.open = open;
    this.shut = shut;
  }
  append(x) {
    this.shown.push(x);
  }
  setAttribute(k, v) {
    this.open += ` ${k}=${JSON.stringify(String(v))}`;
  }
  toString() {
    return `<${this.open}>${this.shown.join("")}${this.shut}`;
  }
}
const document = { createElement: (name) => new El(name) };
const show = (e) => console.log(String(e));
const name = "Ann", n = 2, m = 3, none = null, list = ["x", "y"];
show(h("b", null, "Hello ", name, "!"));
show(h("p", null, n, " of ", m, " ", n > 1 ? h("i", null, "pages") : none, " ", h("a", null, "next"), " or stop"));
show(h("p", null, "one two   three ", n, "four", h("i", null, "five"), " six"));
show(h("p", null, "   "));
show(h("p", null, "a & b © A😀\u00a0| it's \"so\" \\n <b> & more"));
show(h("p", { title: "a & \"b\"", lang: '\\n "x"', id: "two\nlines" }, "}", " ", '{', " ", `}`));
const menu = { Item: ({ to, children }) => h("li", { id: to }, children), link: { a: (p) => h("a", { lang: p.to }, ...p.children) } };
class View {
  row = (p) => h("tr", null, p.children);
  all() {
    return h(this.row, null, h("td", null, "1 "), " ", h("td", null, " 2"));
  }
}
const _hidden = () => h("i", null, "_hidden");
show(h(menu.Item, { to: "#" }, "go ", h(menu.link.a, { to: "en" }, "there")));
show(new View().all());
show(h("my-list", null, h(_hidden, null), h("svg:g", null)));
const props = { lang: "de", id: "p" };
show(h("input", { disabled: true, ...props, id: "q", title: h("b", null, "t") }));
show(h("ul", null, list.map((x, i) => h("li", { id: `l${i}` }, x)), ...list));
