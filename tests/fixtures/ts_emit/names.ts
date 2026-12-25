// a word that is a keyword is a legal property name, and the contextual ones are identifiers
import { from as f, type as ty, delete as del, type T0, a } from "./m.js";
import type from "./m.js";
const p = { finally: (n) => n, catch: 1, default: 2, get: 3, delete: 8 } as Record<string, any>;
console.log(p.finally(1), p.catch, p?.delete, p.delete / 2 / p.default);
const m = new Map<string, number>([["k", 5]]);
console.log(m.get("k"), Array.from([1]).length, f, ty, del, a, type);
const o = { default: 1, x: 2, type, async: 3, set: 4 };
const { default: d, type: t, async, ...of } = o;
console.log(o, d, t, async, of);
class C { delete(k: number) { return k; } get = 6; static(): number { return 7; } }
console.log(new C().delete(1), new C().get, new C().static());
function from(this: any, as: number, get?: number): number { return as / 2; }
let abstract = from(4); abstract = abstract / 2;
console.log(abstract, ((of) => of)(9), (async type => type).length);
try { throw 1; } catch (get) { console.log(get); }
const x = 1;
export { x as default, x as delete };
