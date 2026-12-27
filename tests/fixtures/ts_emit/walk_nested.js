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

function row({ id, body }, ...rest) {
  const parts = [id, body, fmt(id, 1)];
  const opts = { method: "POST", "data-id": id, ...rest };
  const msg = `id=${id} body=${body}`;
  switch (id) {
    case 0:
      return h("li", { className: "z", "data-id": id }, body, h("span", null));
    default:
      return h("ul", null, parts, h("time", null, msg));
  }
}
function loops(arr, o) {
  for (let i = 0; i < arr.length; i = i + 1) {
    console.log(arr[i]);
  }
  for (const x of arr) {
    console.log(x);
  }
  for (const k in o) {
    console.log(k);
  }
}
async function asyncWithNestedArrow() {
  const xs = [1, 2, 3];
  const ys = xs.map((n) => n + 1);
  await Promise.resolve(ys);
}
class AsyncHolder {
  async render() {
    const rows = [1, 2].map((m) => m * 2);
    await Promise.resolve(rows);
  }
}
const asyncArrow = async (n) => {
  const w = [n].map((m) => m);
  return await Promise.resolve(w);
};
export { row, loops, asyncWithNestedArrow, AsyncHolder, asyncArrow };
