// A fragment is its children and no element. This page's `document` does what a browser's does: an element's name
// is a string whatever it is made of, and a DocumentFragment that is appended moves its children and is empty then
class Node1 {
    nodeType = 1;
    shown: unknown[] = [];
    append(x: unknown) {
        if (x instanceof Part) { this.shown.push(...x.shown); x.shown = []; }
        else { this.shown.push(x); }
    }
    toString(): string { return this.shown.join(""); }
}
class Part extends Node1 { nodeType = 11; }
class El extends Node1 {
    attrs = "";
    constructor(private name: string) { super(); }
    setAttribute(k: string, v: unknown) { this.attrs += ` ${k}="${v}"`; }
    toString(): string { return `<${this.name}${this.attrs}>${super.toString()}</${this.name}>`; }
}
const document = {
    createElement: (name: unknown) => new El(String(name)),
    createDocumentFragment: () => new Part(),
};
const show = (e: any) => console.log(`${e.nodeType}|${e}`);
const on = true, list = ["x", "y"];

// at the top, in an element, in another fragment, and with nothing in it
show(<>a<b>c</b></>);
show(<ul><li>1</li><><li>2</li><li>3</li></><li>4</li></ul>);
show(<><i>1</i><><i>2</i><>3</></><i>4</i></>);
show(<></>);
show(<p>a<></>b</p>);

// where an element may stand: in `{ }`, in a list, as a component's children and as what it returns
interface Props { children?: unknown[]; head?: unknown }
const Pair = ({ children }: Props) => <><dt>k</dt>{children}</>;
const Box = ({ head, children }: Props) => <div>{head}{children}</div>;
show(<p>{on && <>yes <b>!</b></>}{on ? <>1</> : <>2</>}</p>);
show(<dl>{list.map((x) => <><dt>{x}</dt><dd/></>)}</dl>);
show(<dl><Pair><dd>v</dd></Pair></dl>);
show(<Box head=<>h<hr/></>><>c</></Box>);

// one that is kept is empty once it is appended
const kept = <>once</>;
show(<p>{kept}</p>);
show(<p>{kept}</p>);
show(kept);
