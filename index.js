/**
 * AsciiDoc preview bridge — renders .adoc to self-contained HTML so the DSH
 * document preview can display it in the right sidebar.
 *
 * Host-side plugin, no npm dependencies. asciidoctor runs in WSL; the file is
 * written next to its source so it is one click away in the file tree.
 */

import { spawn } from 'node:child_process'

/** Cordis plugin name. */
export const name = 'tool-adoc'
/** Services used by these tools. */
export const inject = ['tools']

const MAX_OUTPUT = 4000

/** Quote one value for a POSIX shell. */
function shQuote(value) {
  return "'" + String(value).replace(/'/g, "'\\''") + "'"
}

/** Map a Windows path to its WSL mount path. */
function toWslPath(value) {
  if (typeof value !== 'string' || value === '') return value
  const match = /^([A-Za-z]):[\\/](.*)$/.exec(value)
  if (match === null) return value
  return '/mnt/' + match[1].toLowerCase() + '/' + match[2].replace(/\\/g, '/')
}

/** Keep the tail of a diagnostic string, which is where asciidoctor puts the reason. */
function tailOf(value) {
  const text = String(value)
  return text.length > MAX_OUTPUT ? text.slice(-MAX_OUTPUT) : text
}

/** Run a bash script inside WSL. */
function runWsl(script, options) {
  const timeoutMs = (options && options.timeoutMs) || 60000
  return new Promise((resolve) => {
    const child = spawn('wsl.exe', ['-e', 'bash', '-s'], { windowsHide: true })
    let out = ''
    let err = ''
    let settled = false
    let timedOut = false
    const finish = (code) => {
      if (settled) return
      settled = true
      clearTimeout(timer)
      resolve({
        code,
        out: out.length > MAX_OUTPUT ? out.slice(-MAX_OUTPUT) : out,
        err: err.length > MAX_OUTPUT ? err.slice(-MAX_OUTPUT) : err + (timedOut ? '\ntimed out' : ''),
      })
    }
    const timer = setTimeout(() => {
      timedOut = true
      try { child.kill('SIGKILL') } catch (error) { void error }
    }, timeoutMs)
    child.stdout.on('data', (chunk) => { out += chunk.toString() })
    child.stderr.on('data', (chunk) => { err += chunk.toString() })
    child.on('error', (error) => { err += 'spawn failed: ' + String(error); finish(-1) })
    child.on('close', (code) => finish(code === null ? -1 : code))
    child.stdin.on('error', () => {})
    child.stdin.end(script, 'utf8')
  })
}

/** Register the AsciiDoc preview tool. */
export function apply(ctx) {
  ctx.tools.register({
    name: 'adoc_render',
    description: 'Render an AsciiDoc file to a self-contained HTML file next to it (asciidoctor in WSL), so the DSH document preview can show it in the right sidebar. Reports the HTML path, its size and heading count.',
    timeoutMs: 120000,
    parameters: {
      type: 'object',
      additionalProperties: false,
      properties: {
        source: { type: 'string', description: 'AsciiDoc file to render, e.g. D:/dsh_workspace/rva-e/docs/RVM16-ISA-Manual.adoc' },
        out: { type: 'string', description: 'Explicit output .html path; defaults to the source path with .html.' },
        toc: { type: 'string', description: 'TOC placement attribute: left, right, auto, none. Defaults to left.' },
      },
      required: ['source'],
    },
    output: {
      schema: {
        type: 'object',
        additionalProperties: false,
        properties: {
          ok: { type: 'boolean' },
          html: { type: 'string', description: 'Absolute Windows path of the generated HTML.' },
          bytes: { type: 'integer' },
          headings: { type: 'integer', description: 'Number of h2 sections.' },
          title: { type: 'string' },
          log: { type: 'string' },
        },
        required: ['ok', 'html', 'bytes', 'headings', 'title', 'log'],
      },
      render: (_args, value) => {
        if (!value.ok) return [{ type: 'text', text: 'render failed: ' + value.log }]
        return [{
          type: 'text',
          text: value.title + ' — ' + value.bytes + ' B, ' + value.headings + ' 节' + String.fromCharCode(10) + value.html,
        }]
      },
    },
    async execute(args, exec) {
      const sourceWsl = toWslPath(args.source)
      const outWin = args.out || String(args.source).replace(/\.[^./\\]*$/, '') + '.html'
      const script = [
        'SRC=' + shQuote(sourceWsl),
        'OUT=' + shQuote(toWslPath(outWin)),
        'TOC=' + shQuote(args.toc || 'left'),
        '[ -f "$SRC" ] || { echo "MISSING_SOURCE=$SRC"; exit 3; }',
        'command -v asciidoctor >/dev/null || { echo "NO_ASCIIDOCTOR"; exit 4; }',
        'asciidoctor -b html5 -a toc="$TOC" -a icons=font -o "$OUT" "$SRC" || exit 5',
        'python3 - "$OUT" <<PY 2>/dev/null || true',
        'import sys,re',
        'p=sys.argv[1]',
        's=open(p,encoding="utf-8").read()',
        'print("BYTES=%d" % len(s.encode("utf-8")))',
        'print("H2=%d" % len(re.findall(r"<h2", s)))',
        'm=re.search(r"<h1[^>]*>(.*?)</h1>", s, re.S)',
        'print("TITLE=%s" % (re.sub(r"<[^>]+>","",m.group(1)).strip() if m else ""))',
        'PY',
        'echo "OUT=$OUT"',
      ].join('\n')
      const result = await runWsl(script, { timeoutMs: 110000 })
      const line = (prefix) => {
        const hit = result.out.split('\n').map((entry) => entry.trim()).find((entry) => entry.startsWith(prefix + '='))
        return hit === undefined ? '' : hit.slice(prefix.length + 1)
      }
      const bytes = Number(line('BYTES') || 0)
      return {
        ok: result.code === 0 && bytes > 0,
        html: result.code === 0 ? outWin : '',
        bytes,
        headings: Number(line('H2') || 0),
        title: line('TITLE'),
        log: tailOf((result.err || '').trim() + (result.code === 0 ? '' : '\n' + result.out)),
      }
    },
  })
}
