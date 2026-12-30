# The Cyrius website

A static site: open `index.html`, or serve this folder from any web server. It loads nothing from another host.

It is not published, and GitHub Pages is off on purpose (the user, 2026-12-29): the site gets an address of its own when
the language is made public.

| File | What it is |
|------|------------|
| `index.html` | the front page |
| `tour.html` | the language tour, sixteen programs |
| `site.css` | the styles, light and dark |
| `site.ts` | the script's source |
| `site.js` | generated from `site.ts` by `cycc` |
| `seed.js` | generated: `bootstrap/asm` in base64, drawn as the wall on the front page |
| `fonts/` | Special Gothic, Special Gothic Expanded One and Red Hat Mono, with their licenses (OFL 1.1) |

Regenerate the two generated files from the repository root:

```sh
build/cycc --emit-js < docs/webpage/site.ts > docs/webpage/site.js
printf 'const SEED = "%s";\n' "$(base64 -w0 bootstrap/asm)" > docs/webpage/seed.js
```

## What to update at a release

The pages carry 6.8.7's figures, written by hand:

- the version: in the footer of both pages, the install heading, the changelog link under the installer, and the
  sentences that say what the samples ran on
- the version and its release date: under the install command at the top of `index.html`
- the sizes of the seed, `cybs` and `cycc`: in the text of `index.html`, and in `site.ts`, which scales the two squares
- the length of the seed's source: `wc -l bootstrap/asm.cyr`
- the size chart: from `docs/size-comparisons.md`. A bar's `--v` is its size divided by the largest one, and the
  figure after each size is that document's × column
- the counts of library modules and test programs: from the *Corpus* row of `docs/development/state.md`
- the platform table: from `docs/platform-status.md`

Every sample is a whole program. Its output was recorded from `cyrius run` in an empty folder, so run a sample again
when you change it. Ten steps of the tour end in a line that begins **Try**. Each names one change to the program and
what happens then, and the generics step shows the compiler's message in full. Those were recorded the same way: make
the change, run it, and copy what it says.
