// JSX is lowered and not copied, so what it means is what it shows: this page has a small `document` of its own
interface Props { children?: unknown[]; to?: string }
class El {
    nodeType = 1;
    private shown: unknown[] = [];
    constructor(private open: string, private shut = `</${open}>`) {}
    append(x: unknown) { this.shown.push(x); }
    setAttribute(k: string, v: unknown) { this.open += ` ${k}=${JSON.stringify(String(v))}`; }
    toString(): string { return `<${this.open}>${this.shown.join("")}${this.shut}`; }
}
const document = { createElement: (name: string) => new El(name) };
const show = (e: unknown) => console.log(String(e));
const name = "Ann", n = 2, m = 3, none = null, list = ["x", "y"];

// the blanks of a text, and its line breaks
show(<b>Hello {name}!</b>);
show(<p>{n} of {m} {n > 1 ? <i>pages</i> : none} <a>next</a> or stop</p>);
show(
    <p>
        one
        two   three {n}
        four

        <i>five</i> six
    </p>);
show(<p>   </p>);

// characters
show(<p>a &amp; b &copy; &#65;&#x1F600;&nbsp;| it's "so" \n &lt;b&gt; & more</p>);
show(<p title="a &amp; &quot;b&quot;" lang='\n "x"' id="two
lines">{"}"} {'{'} {`}`}</p>);

// tags that are values
const menu = {
    Item: ({ to, children }: Props) => <li id={to}>{children}</li>,
    link: { a: (p: Props) => <a lang={p.to}>{...p.children!}</a> },
};
class View {
    row = (p: Props) => <tr>{p.children}</tr>;
    all() { return <this.row><td>1 </td> <td> 2</td></this.row>; }
}
const _hidden = () => <i>_hidden</i>;
show(<menu.Item to="#">go <menu.link.a to="en">there</menu.link.a></menu.Item>);
show(new View().all());
show(<my-list><_hidden/><svg:g/></my-list>);

// attributes
const props = { lang: "de", id: "p" };
show(<input disabled {...props} id = "q" title=<b>t</b>/>);
show(<ul>{list.map((x, i) => <li id={`l${i}`}>{x}{/* } */}</li>)}{...list}</ul>);
