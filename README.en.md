# dsh-plugin-adoc

> Render **AsciiDoc** directly in the [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) (DSH) document preview sidebar.

Click any `.adoc` file and see the formatted document — no HTML generation step, no system-level asciidoctor.

## Features

- **Full syntax** via the official [Asciidoctor.js](https://github.com/asciidoctor/asciidoctor.js) 3.0.4 engine (1.7MB, Opal runtime included) — not a simplified parser
- **Sticky table of contents**: scroll spy highlights the current section, click to jump
- **Collapsible and resizable**: drag the divider to resize (140–420px), state persists in localStorage
- **Narrow panel aware**: below 560px the TOC folds to the top
- **include support**: `include::other.adoc[]` expands recursively from workspace files, relative paths and `..` included
- **Inline images**: `image::fig.png[]` is read and converted to a data URL
- **Style isolation**: Shadow DOM plus inherited-property resets, so host UI `line-height` / `list-style-position` / `text-align` cannot leak into the document
- **Zero runtime dependencies**: the engine is base64-embedded in `client.js`

## Install

Requires a DSH profile (desktop or `dsh web`). Example uses profile `desktop`.

```powershell
git clone https://github.com/<your-name>/dsh-plugin-adoc.git D:\plugins\dsh-plugin-adoc

$profile = "$env:USERPROFILE\.dsh\profiles\desktop"
New-Item -ItemType Directory -Force -Path "$profile\node_modules" | Out-Null
cmd /c mklink /J "$profile\node_modules\dsh-plugin-adoc" "D:\plugins\dsh-plugin-adoc"
```

Append to `%USERPROFILE%\.dsh\profiles\desktop\cordis.patch.yml`:

```yaml
- insert:
    - id: adoc-tools
      name: "dsh-plugin-adoc"
```

Restart DSH completely (not a page refresh).

## Build

```bash
npm run build
```

Regenerates `client.js` from `client.template.js` and the vendored engine.

## Known limitations

- `stem:[...]` / `latexmath:[...]` emit LaTeX source; wire up MathJax/KaTeX to render formulas
- Large images are loaded through `remote.workspaceFiles` and can be memory heavy
- Depends on DSH client services: `documentPreviews`, `slots`, `remote.workspaceFiles`

## License

MIT. Bundled Asciidoctor.js is MIT as well.
