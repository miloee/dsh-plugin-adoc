# dsh-plugin-adoc

[![npm version](https://img.shields.io/npm/v/dsh-plugin-adoc.svg)](https://www.npmjs.com/package/dsh-plugin-adoc)
[![npm downloads](https://img.shields.io/npm/dm/dsh-plugin-adoc.svg)](https://www.npmjs.com/package/dsh-plugin-adoc)

> Render **AsciiDoc** directly in the [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) (DSH) document preview sidebar.

Click any `.adoc` file and see the formatted document — no HTML generation step, no system-level asciidoctor.

![Wide panel: table of contents on the left](docs/screenshots/wide.png)

## Features

- **Full syntax** via the official [Asciidoctor.js](https://github.com/asciidoctor/asciidoctor.js) 3.0.4 engine (Opal runtime included, embedded into `client.js` at build time) — not a simplified parser
- **Sticky table of contents**: scroll spy highlights the current section, click to jump
- **Collapsible and resizable**: drag the divider to resize (140–420px), state persists in localStorage
- **Narrow panel aware**: below 560px the TOC folds to the top
- **include support**: `include::other.adoc[]` expands recursively from workspace files, relative paths and `..` included
- **Inline images**: `image::fig.png[]` is read and converted to a data URL
- **Style isolation**: Shadow DOM plus inherited-property resets, so host UI `line-height` / `list-style-position` / `text-align` cannot leak into the document
- **Zero runtime dependencies**: the engine is base64-embedded in `client.js`

## Install

Pick **one** of the two routes, then fully quit DSH and start it again (a page refresh is not enough).

### Option 1: download the zip and run the script (recommended)

No git, node or npm needed — the script only copies files and writes one loader row.

1. Download [`dsh-plugin-adoc.zip`](https://github.com/miloee/dsh-plugin-adoc/releases/latest/download/dsh-plugin-adoc.zip) (or pick a release on the [Releases](https://github.com/miloee/dsh-plugin-adoc/releases) page).
2. Extract it anywhere, for example `D:\plugins\dsh-plugin-adoc`.
3. Open PowerShell in that folder and run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

The script:

1. picks the profile — `desktop` by default, else `$env:DSH_PROFILE`, else the only profile under `profiles`;
2. copies the plugin to `<profile>\node_modules\dsh-plugin-adoc`;
3. appends the `adoc-tools` loader row to `<profile>\cordis.patch.yml` (backing it up first as `cordis.patch.yml.bak-adoc-<time>`);
4. verifies that `client.js` is complete and the row is present.

Running it again is safe: files are refreshed and the row is never duplicated. Success looks like `Installed dsh-plugin-adoc <version> into profile '<name>'`.

Options:

| Option | Default | Meaning |
|---|---|---|
| `-Profile <name>` | `desktop` (or `$env:DSH_PROFILE`) | Target profile; `dsh web` users pass their own profile name |
| `-DshHome <dir>` | `%USERPROFILE%\.dsh` | DSH home directory (only for custom setups) |
| `-Source <dir>` | the script's directory | Where the plugin files come from |

To remove it again, run `powershell -ExecutionPolicy Bypass -File .\uninstall.ps1` from the same folder.

> If PowerShell refuses to run the script ("execution of scripts is disabled"), use the `-ExecutionPolicy Bypass` form above; no system-wide policy change is required.

### Option 2: npm / dsh CLI, one command

The npm package name is [`dsh-plugin-adoc`](https://www.npmjs.com/package/dsh-plugin-adoc) (currently 1.1.0); it ships its own bundle patch, so installation also mounts it. `dsh` and `pnpm` must be on `PATH`:

```powershell
npm i -g pnpm      # if pnpm is missing
dsh plugin add dsh-plugin-adoc
```

`dsh plugin add` adds the package to the current profile and puts `dsh-plugin-adoc` into `dsh.profile.bundles`; the loader row comes from the package's own `cordis.patch.yml`. To remove it:

```powershell
dsh plugin remove dsh-plugin-adoc
```

If `npm view dsh-plugin-adoc version` answers 404, check that the registry is reachable (`npm config get registry` should be `https://registry.npmjs.org/`), or use Option 1.

> Do not mix the two routes. If you installed with Option 1, run `uninstall.ps1` first; `install.ps1` notices a bundle-registered copy and skips itself instead of writing a second row.

### After install

Open any `.adoc` file: the right sidebar shows the rendered document. A diagnostic line appears in the panel header, for example:

```
AsciiDoc · v12 · 3ms · css:OK pM:0px liH:22 mainW:431
```

- `v12` — client revision
- `css:OK` — styles injected
- `pM` / `liH` — measured list margin and line height (style debugging)
- `mainW` — content width

## Usage

Open any `.adoc` file. The TOC controls sit on the header's right side:

- **Hide / show contents** toggles the TOC column
- Drag the divider to resize it (140–420px)
- Click an entry to scroll smoothly to that section
- Scrolling the document highlights the current section

## Bundled host tool

The plugin also registers a host-side tool, `adoc_render`, so an agent can generate HTML directly:

```
adoc_render({ source: "D:/docs/design.adoc" })
```

It runs `asciidoctor` from WSL/the system and writes a self-contained HTML file (styles inlined), which is handy when the HTML must be delivered or uploaded. This part needs `asciidoctor` inside WSL; browser-side preview works without it, and `install.ps1` warns when WSL is missing.

## Build

```bash
npm run build
```

Regenerates `client.js` from `client.template.js` and the vendored engine. `__ENGINE_B64__` in the template is replaced with the engine's base64; the result is about 2.3MB.

If `vendor/asciidoctor.script.js` is missing, take `dist/browser/asciidoctor.js` from the `@asciidoctor/core` npm package, then:

1. change `export default function Asciidoctor` to `function Asciidoctor`
2. append `globalThis.AsciidoctorFactory = Asciidoctor;` at the end of the file

## Release (maintainers)

```powershell
npm run pack:release     # writes dist\dsh-plugin-adoc-<version>.zip and dist\dsh-plugin-adoc.zip
npm publish              # publishes the version in package.json
```

The zip holds the runtime files plus `install.ps1` / `uninstall.ps1`. Upload it as a release asset named `dsh-plugin-adoc.zip` so the README link always points at the latest build.

## Known limitations

- `stem:[...]` / `latexmath:[...]` emit LaTeX source; wire up MathJax/KaTeX to render formulas
- Large images are loaded through `remote.workspaceFiles` and can be memory heavy
- Depends on DSH client services: `documentPreviews`, `slots`, `remote.workspaceFiles`
- Only tested against DSH 0.2.2-rc.5

## License

MIT. Bundled Asciidoctor.js is MIT as well.
