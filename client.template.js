window.__ModuleLoader__.load({
  id: 'dsh-plugin-adoc',
  factory: function (require) {
    var React = require('react')
    var BODY_ID = 'dsh-plugin-adoc/asciidoc'
    var VERSION = 'v12'
    var ENGINE_B64 = '__ENGINE_B64__'
    var Asciidoctor = null, initError = null
    try {
      var bin = atob(ENGINE_B64)
      var arr = new Uint8Array(bin.length)
      for (var i = 0; i < bin.length; i += 1) arr[i] = bin.charCodeAt(i)
      var engine = new TextDecoder('utf-8').decode(arr)
      var prev = globalThis.self
      globalThis.self = globalThis
      new Function(engine)()
      globalThis.self = prev
      Asciidoctor = globalThis.AsciidoctorFactory()
    } catch (e) { initError = String(e && e.message ? e.message : e) }

    var hostCtx = null

    function decode(data) {
      if (data instanceof ArrayBuffer) data = new Uint8Array(data)
      return new TextDecoder('utf-8').decode(data)
    }
    function toBase64(data) {
      if (data instanceof ArrayBuffer) data = new Uint8Array(data)
      var s = ''
      for (var i = 0; i < data.length; i += 1) s += String.fromCharCode(data[i])
      return btoa(s)
    }
    function parseAddress(address) {
      if (typeof address !== 'string') return null
      var prefix = 'dsh-resource://file/session/'
      if (address.indexOf(prefix) !== 0) return null
      var rest = address.slice(prefix.length)
      var slash = rest.indexOf('/')
      if (slash < 0) return { sessionId: decodeURIComponent(rest), path: '' }
      return { sessionId: decodeURIComponent(rest.slice(0, slash)), path: decodeURIComponent(rest.slice(slash + 1)) }
    }
    function dirOf(path) {
      var n = String(path).replace(/\\/g, '/')
      var i = n.lastIndexOf('/')
      return i < 0 ? '' : n.slice(0, i + 1)
    }
    function joinPath(base, rel) {
      if (/^[A-Za-z]:[\\/]/.test(rel) || rel.charAt(0) === '/') return rel
      var combined = dirOf(base) + rel
      var parts = combined.split('/')
      var out = []
      for (var i = 0; i < parts.length; i += 1) {
        var p = parts[i]
        if (p === '..') out.pop()
        else if (p !== '.' && p !== '') out.push(p)
      }
      return out.join('/')
    }
    function mimeOf(path) {
      var ext = String(path).toLowerCase().split('.').pop()
      if (ext === 'svg') return 'image/svg+xml'
      if (ext === 'jpg' || ext === 'jpeg') return 'image/jpeg'
      if (ext === 'gif') return 'image/gif'
      if (ext === 'webp') return 'image/webp'
      return 'image/png'
    }

    function makeReader(file, signal) {
      return function readFile(path) {
        var svc = hostCtx && hostCtx.remote && hostCtx.remote.workspaceFiles
        if (!svc || !file) return Promise.reject(new Error('no workspaceFiles'))
        return Promise.resolve(svc.readBytes(file.sessionId, path, { baseFile: file.path }, signal))
      }
    }

    async function expandIncludes(source, basePath, readFile, depth) {
      if (depth > 8) return source
      var lines = String(source).replace(/\r\n?/g, '\n').split('\n')
      var out = []
      for (var i = 0; i < lines.length; i += 1) {
        var m = /^include::([^\[]+)\[(.*)\]\s*$/.exec(lines[i].trim())
        if (!m) { out.push(lines[i]); continue }
        var rel = m[1].trim()
        try {
          var bytes = await readFile(joinPath(basePath, rel))
          var text = decode(bytes)
          out.push(await expandIncludes(text, joinPath(basePath, rel), readFile, depth + 1))
        } catch (err) {
          out.push('// include failed: ' + rel + ' (' + String(err && err.message ? err.message : err) + ')')
        }
      }
      return out.join('\n')
    }

    async function inlineImages(html, basePath, readFile) {
      var doc = new DOMParser().parseFromString(html, 'text/html')
      var imgs = Array.prototype.slice.call(doc.querySelectorAll('img'))
      await Promise.all(imgs.map(async function (img) {
        var src = img.getAttribute('src') || ''
        if (src === '' || src.indexOf('data:') === 0 || /^https?:/.test(src)) return
        try {
          var bytes = await readFile(joinPath(basePath, src))
          img.setAttribute('src', 'data:' + mimeOf(src) + ';base64,' + toBase64(bytes))
        } catch (err) {
          img.setAttribute('data-missing', src)
          img.setAttribute('alt', '图片缺失: ' + src)
        }
      }))
      return doc.body.innerHTML
    }

    var ADOC_CSS = [
      '#dsh-adoc-root{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif;font-size:14px;line-height:1.6;color:#24292f;max-width:980px;margin:0 auto;padding:14px 22px;list-style-position:outside;text-align:left;text-transform:none;letter-spacing:normal;word-spacing:normal;text-indent:0;direction:ltr;white-space:normal;font-variant:normal}',
      '#dsh-adoc-root h1{font-size:26px;line-height:1.3;margin:8px 0 18px;padding-bottom:10px;border-bottom:2px solid #eaecef;font-weight:600}',
      '#dsh-adoc-root h2{font-size:20px;line-height:1.35;margin:28px 0 12px;padding-bottom:6px;border-bottom:1px solid #eaecef;font-weight:600}',
      '#dsh-adoc-root h3{font-size:16px;margin:20px 0 8px;font-weight:600}',
      '#dsh-adoc-root h4,#dsh-adoc-root h5,#dsh-adoc-root h6{font-size:14px;margin:16px 0 6px}',
      '#dsh-adoc-root p{margin:6px 0}',
      '#dsh-adoc-root a{color:#0366d6;text-decoration:none}',
      '#dsh-adoc-root a:hover{text-decoration:underline}',
      '#dsh-adoc-root ul,#dsh-adoc-root ol{margin:8px 0;padding-left:26px;list-style-position:outside}',
      '#dsh-adoc-root li{margin:3px 0;line-height:1.55}',
      '#dsh-adoc-root li>p{margin:0}',
      '#dsh-adoc-root li>p:first-child{margin-top:0}',
      '#dsh-adoc-root li>p:last-child{margin-bottom:0}',
      '#dsh-adoc-root li>ul,#dsh-adoc-root li>ol{margin:3px 0}',
      '#dsh-adoc-root dl{margin:8px 0}',
      '#dsh-adoc-root dt{font-weight:600;margin-top:6px}',
      '#dsh-adoc-root dd{margin:2px 0 2px 20px}',
      '#dsh-adoc-root .sectionbody{overflow-x:auto}',
      '#dsh-adoc-root table{border-collapse:collapse;margin:14px 0;font-size:12.5px;display:table;width:auto;max-width:none}',
      '#dsh-adoc-root table.tableblock.fit-content{width:auto}',
      '#dsh-adoc-root th,#dsh-adoc-root td{border:1px solid #d0d7de;padding:5px 8px;text-align:left;vertical-align:top;min-width:3.2em;word-break:normal;overflow-wrap:break-word;line-height:1.45}',
      '#dsh-adoc-root tr>*:first-child{min-width:5.6em}',
      '#dsh-adoc-root th{background:#f6f8fa;font-weight:600;white-space:nowrap}',
      '#dsh-adoc-root tr:nth-child(even){background:#fafbfc}',
      '#dsh-adoc-root pre{background:#f6f8fa;border:1px solid #e1e4e8;border-radius:6px;padding:14px;overflow-x:auto;max-width:100%;font-size:12.5px;line-height:1.55;margin:14px 0;white-space:pre;text-align:left}',
      '#dsh-adoc-root code{font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;background:rgba(27,31,36,.06);padding:2px 5px;border-radius:4px;font-size:12.5px}',
      '#dsh-adoc-root pre code{background:none;padding:0}',
      '#dsh-adoc-root img{max-width:100%;height:auto;display:block;margin:10px auto}',
      '#dsh-adoc-root .imageblock{max-width:100%;margin:14px 0;text-align:center}',
      '#dsh-adoc-root .imageblock .title,#dsh-adoc-root .imageblock .caption{font-size:12.5px;color:#57606a;margin-top:6px}',
      '#dsh-adoc-root .admonitionblock{margin:16px 0;padding:10px 14px;border-left:4px solid #0366d6;background:#f1f6fd;border-radius:0 4px 4px 0}',
      '#dsh-adoc-root .admonitionblock table{border:0;margin:0;width:100%}',
      '#dsh-adoc-root .admonitionblock td{border:0;background:none;padding:0}',
      '#dsh-adoc-root .admonitionblock td.icon{width:1.9em;padding-right:8px;text-align:center;vertical-align:top}',
      '#dsh-adoc-root .admonitionblock td.icon .fa{display:inline-block;font-style:normal;font-size:15px;line-height:1.4}',
      '#dsh-adoc-root .admonitionblock.note td.icon .fa::before{content:"\\1F6C8";color:#0366d6}',
      '#dsh-adoc-root .admonitionblock.tip td.icon .fa::before{content:"\\1F4A1"}',
      '#dsh-adoc-root .admonitionblock.important td.icon .fa::before{content:"\\2757";color:#7a4bb5}',
      '#dsh-adoc-root .admonitionblock.warning td.icon .fa::before{content:"\\26A0";color:#b1721c}',
      '#dsh-adoc-root .admonitionblock.caution td.icon .fa::before{content:"\\26D4";color:#b23a3a}',
      '#dsh-adoc-root .admonitionblock.tip{border-left-color:#2f8f5b;background:#f2fbf6}',
      '#dsh-adoc-root .admonitionblock.important{border-left-color:#7a4bb5;background:#f8f4fd}',
      '#dsh-adoc-root .admonitionblock.warning{border-left-color:#b1721c;background:#fdf7ec}',
      '#dsh-adoc-root .admonitionblock.caution{border-left-color:#b23a3a;background:#fdf3f3}',
      '#dsh-adoc-root .listingblock .title,#dsh-adoc-root .exampleblock .title,#dsh-adoc-root .tableblock .title{font-weight:600;color:#57606a;font-size:12px;margin:8px 0 2px}',
      '#dsh-adoc-root .exampleblock{margin:14px 0;padding:10px 14px;border:1px solid #e1e4e8;border-radius:6px}',
      '#dsh-adoc-root .sidebarblock{margin:14px 0;padding:12px 16px;background:#f6f8fa;border:1px solid #e1e4e8;border-radius:6px}',
      '#dsh-adoc-root .sidebarblock .title{font-weight:600;margin-bottom:6px;color:#24292f}',
      '#dsh-adoc-root .openblock{margin:12px 0}',
      '#dsh-adoc-root blockquote{margin:14px 0;padding:2px 16px;border-left:4px solid #d0d7de;color:#57606a}',
      '#dsh-adoc-root hr{border:0;border-top:1px solid #eaecef;margin:24px 0}',
      '.dsh-adoc-layout{display:flex;width:100%;flex:1 1 auto;height:100%;min-height:0;background:#fff;box-sizing:border-box}',
      '.dsh-adoc-layout *{box-sizing:border-box}',
      '.dsh-adoc-layout.narrow{flex-direction:column}',
      '.dsh-adoc-layout.narrow .dsh-adoc-sidebar{flex:none;width:100%;max-width:100%;max-height:34vh;border-right:0;border-bottom:1px solid #eaecef}',
      '.dsh-adoc-layout.narrow .dsh-adoc-resizer{display:none}',
      '.dsh-adoc-sidebar{flex:0 0 var(--adoc-sidebar-w,216px);width:var(--adoc-sidebar-w,216px);max-height:100%;overflow-y:auto;border-right:1px solid #eaecef;padding:12px 8px;background:#fcfcfd}',
      '.dsh-adoc-sidebar #toc{margin:0;padding:0;background:none;border:0;max-height:none;overflow:visible}',
      '.dsh-adoc-sidebar ul{margin:0;padding-left:0;list-style:none;line-height:1.35}',
      '.dsh-adoc-sidebar li{margin:0}',
      '.dsh-adoc-sidebar a{display:block;padding:3px 8px;border-radius:4px;color:#57606a;text-decoration:none;font-size:12.5px;line-height:1.4;border-left:2px solid transparent}',
      '.dsh-adoc-sidebar a:hover{background:#f0f3f6;color:#0366d6}',
      '.dsh-adoc-sidebar a.active{background:#e7f1fb;color:#0366d6;font-weight:600;border-left-color:#0366d6}',
      '.dsh-adoc-sidebar ul ul a{padding-left:20px;font-size:12px}',
      '.dsh-adoc-sidebar ul ul ul a{padding-left:32px;font-size:11.5px}',
      '.dsh-adoc-sidebar #toctitle{font-weight:600;color:#24292f;font-size:12px;margin:0 0 8px;padding:0 8px}',
      '.dsh-adoc-main{flex:1 1 auto;min-width:0;overflow-y:auto;overflow-x:hidden}',
      '.dsh-adoc-resizer{flex:0 0 4px;cursor:col-resize;background:transparent}',
      '.dsh-adoc-resizer:hover,.dsh-adoc-resizer.dragging{background:#c8d1da}',
      '',
      '#dsh-adoc-root .sect1{margin-top:12px}',
      '#dsh-adoc-root .colist{margin:10px 0}',
      '#dsh-adoc-root .colist td{border:0;padding:2px 6px}',
      '#dsh-adoc-root .conum{display:inline-block;min-width:1.4em;height:1.4em;line-height:1.4em;text-align:center;border-radius:50%;background:#0366d6;color:#fff;font-size:11px;font-weight:600}',
      '#dsh-adoc-root .verseblock{margin:14px 0;padding:10px 16px;border-left:4px solid #d0d7de;font-style:italic;color:#57606a}',
      '#dsh-adoc-root .quoteblock{margin:14px 0;padding:2px 16px;border-left:4px solid #d0d7de;color:#57606a}',
      '#dsh-adoc-root .literalblock pre{background:#f6f8fa}'
    ].join('')

    var wrap = { height: '100%', minHeight: '320px', display: 'flex', flexDirection: 'column', background: '#fff' }
    var bar = { flex: 'none', display: 'flex', alignItems: 'center', gap: '8px', padding: '5px 12px', font: '12px/1.4 system-ui,sans-serif', color: '#777', borderBottom: '1px solid #eee' }
    var barLabel = { flex: '1 1 auto', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }
    var barBtn = { flex: 'none', font: '11px/1.4 system-ui,sans-serif', color: '#57606a', background: '#f6f8fa', border: '1px solid #d0d7de', borderRadius: '4px', padding: '1px 8px', cursor: 'pointer' }
    var SIDEBAR_WIDTH_KEY = 'dsh-adoc-sidebar-width'
    var SIDEBAR_VISIBLE_KEY = 'dsh-adoc-sidebar-visible'
    function storedWidth() {
      try { var v = parseInt(localStorage.getItem(SIDEBAR_WIDTH_KEY) || '', 10); return isNaN(v) ? 216 : Math.max(140, Math.min(420, v)) } catch (e) { return 216 }
    }
    function storedVisible() {
      try { return localStorage.getItem(SIDEBAR_VISIBLE_KEY) !== 'false' } catch (e) { return true }
    }
    var area = { flex: '1 1 auto', overflow: 'hidden', minHeight: 0, display: 'flex' }
    function findById(root, id) {
      var els = root.querySelectorAll('[id]')
      for (var i = 0; i < els.length; i += 1) if (els[i].id === id) return els[i]
      return null
    }

    function AdocBody(props) {
      var content = props.content
      var tab = props.tab
      var tabInfo
      try { tabInfo = typeof props.useTabInfo === 'function' ? props.useTabInfo() : undefined } catch (e) { tabInfo = undefined }
      var address = props.resourceAddress || (tab && tab.contentId) || (tabInfo && tabInfo.tab && tabInfo.tab.contentId)
      var holder = React.useRef(null)
      var state = React.useState({ status: 'loading', label: VERSION + ' · 渲染中' })
      var view = state[0]
      var setView = state[1]
      var dg = React.useState('')
      var diag = dg[0]
      var setDiag = dg[1]
      var vis = React.useState(storedVisible())
      var sidebarVisible = vis[0]
      var setSidebarVisible = vis[1]
      function toggleSidebar() {
        var next = !sidebarVisible
        setSidebarVisible(next)
        try { localStorage.setItem(SIDEBAR_VISIBLE_KEY, next ? 'true' : 'false') } catch (e) {}
      }

      React.useEffect(function () {
        var cancelled = false
        var controller = new AbortController()
        async function run() {
          try {
            if (initError !== null || Asciidoctor === null) {
              setView({ status: 'error', html: '<p>引擎加载失败：' + initError + '</p>', label: VERSION + ' · 引擎失败' })
              return
            }
            if (!content || content.kind !== 'bytes') {
              setView({ status: 'error', html: '<p>无法读取文件内容</p>', label: VERSION + ' · 无法读取' })
              return
            }
            var file = parseAddress(address)
            var basePath = file ? file.path : ''
            var readFile = makeReader(file, controller.signal)
            var source = decode(content.data)
            var t0 = Date.now()
            var expanded = await expandIncludes(source, basePath, readFile, 0)
            if (cancelled) return
            var t1 = Date.now()
            var html = Asciidoctor.convert(expanded, {
              safe: 'secure', standalone: false,
              attributes: { icons: 'font', 'source-highlighter': 'highlight.js', showtitle: true, 'allow-uri-read': '' },
            })
            html = await inlineImages(html, basePath, readFile)
            if (cancelled) return
            var hasInclude = /^include::/m.test(source)
            var label = VERSION + ' · ' + (t1 - t0) + 'ms' + (hasInclude ? ' · 含 include' : '')
            var doc = new DOMParser().parseFromString(html, 'text/html')
            var tocEl = doc.querySelector('#toc')
            var tocHtml = tocEl !== null ? tocEl.outerHTML : ''
            if (tocEl !== null) tocEl.parentNode.removeChild(tocEl)
            setView({ status: 'ready', tocHtml: tocHtml, bodyHtml: doc.body.innerHTML, label: label })
          } catch (err) {
            if (cancelled) return
            setView({ status: 'error', html: '<p>渲染失败：' + String(err && err.message ? err.message : err) + '</p>', label: VERSION + ' · 失败' })
          }
        }
        run()
        return function () { cancelled = true; controller.abort() }
      }, [address, content])

      React.useEffect(function () {
        var node = holder.current
        if (!node || view.status !== 'ready') return
        try {
          var shadow = node.shadowRoot || node.attachShadow({ mode: 'open' })
          var showSidebar = sidebarVisible && view.tocHtml !== ''
          var sidebar = showSidebar
            ? '<aside class="dsh-adoc-sidebar" style="--adoc-sidebar-w:' + storedWidth() + 'px">' + view.tocHtml + '</aside><div class="dsh-adoc-resizer"></div>'
            : ''
          shadow.innerHTML = '<style>' + ADOC_CSS + '</style>'
            + '<div class="dsh-adoc-layout">' + sidebar
            + '<main class="dsh-adoc-main"><div id="dsh-adoc-root">' + view.bodyHtml + '</div></main></div>'
          // CSP-safe fallback: constructable stylesheet applies even when inline <style> is blocked
          try {
            if (typeof CSSStyleSheet === 'function') {
              if (shadow.__adocSheet === undefined) {
                shadow.__adocSheet = new CSSStyleSheet()
              }
              shadow.__adocSheet.replaceSync(ADOC_CSS)
              shadow.adoptedStyleSheets = [shadow.__adocSheet]
            }
          } catch (sheetErr) { void sheetErr }
        } catch (err) { node.textContent = '注入失败：' + String(err) }
      }, [view, sidebarVisible])

      React.useEffect(function () {
        var node = holder.current
        if (!node || view.status !== 'ready') return
        var shadow = node.shadowRoot
        if (!shadow) return
        var main = shadow.querySelector('.dsh-adoc-main')
        var sidebar = shadow.querySelector('.dsh-adoc-sidebar')
        if (!main || !sidebar) return
        var links = Array.prototype.slice.call(sidebar.querySelectorAll('a[href^="#"]'))
        if (links.length === 0) return
        var targets = []
        for (var i = 0; i < links.length; i += 1) {
          var id = decodeURIComponent(links[i].getAttribute('href').slice(1))
          var el = findById(shadow, id)
          if (el !== null) targets.push({ link: links[i], el: el })
        }
        if (targets.length === 0) return
        function onScroll() {
          var mainTop = main.getBoundingClientRect().top
          var current = null
          for (var t = 0; t < targets.length; t += 1) {
            if (targets[t].el.getBoundingClientRect().top - mainTop <= 20) current = targets[t]
            else break
          }
          for (var k = 0; k < links.length; k += 1) links[k].classList.remove('active')
          if (current === null) return
          current.link.classList.add('active')
          var lr = current.link.getBoundingClientRect()
          var sr = sidebar.getBoundingClientRect()
          if (lr.top < sr.top || lr.bottom > sr.bottom) current.link.scrollIntoView({ block: 'nearest' })
        }
        function onClick(event) {
          var anchor = event.target.closest('a[href^="#"]')
          if (anchor === null) return
          event.preventDefault()
          var targetId = decodeURIComponent(anchor.getAttribute('href').slice(1))
          var target = findById(shadow, targetId)
          if (target !== null) target.scrollIntoView({ block: 'start', behavior: 'smooth' })
        }
        main.addEventListener('scroll', onScroll, { passive: true })
        sidebar.addEventListener('click', onClick)
        onScroll()
        try {
          var styleEl = shadow.querySelector('style')
          var probe = shadow.querySelector('#dsh-adoc-root li > p')
          var probeLi = probe !== null ? probe.parentNode : null
          var parts = []
          parts.push('css:' + (styleEl !== null && styleEl.textContent.length > 100 ? 'OK' : 'FAIL'))
          parts.push('pM:' + (probe !== null ? getComputedStyle(probe).marginTop : 'n/a'))
          parts.push('liH:' + (probeLi !== null ? Math.round(probeLi.getBoundingClientRect().height) : 'n/a'))
          parts.push('mainW:' + Math.round(main.getBoundingClientRect().width))
          setDiag(parts.join(' '))
        } catch (probeErr) { setDiag('probe-err') }
        var layout = shadow.querySelector('.dsh-adoc-layout')
        var observer = null
        if (layout !== null && typeof ResizeObserver === 'function') {
          observer = new ResizeObserver(function (entries) {
            if (entries.length === 0) return
            var width = entries[0].contentRect.width
            if (width < 560) layout.classList.add('narrow')
            else layout.classList.remove('narrow')
          })
          observer.observe(node)
        }
        var resizer = shadow.querySelector('.dsh-adoc-resizer')
        function onResizeStart(event) {
          event.preventDefault()
          var startX = event.clientX
          var startWidth = sidebar.getBoundingClientRect().width
          resizer.classList.add('dragging')
          function onMove(moveEvent) {
            var next = Math.max(140, Math.min(420, startWidth + moveEvent.clientX - startX))
            sidebar.style.setProperty('--adoc-sidebar-w', Math.round(next) + 'px')
            try { localStorage.setItem(SIDEBAR_WIDTH_KEY, String(Math.round(next))) } catch (e) {}
          }
          function onMoveEnd() {
            resizer.classList.remove('dragging')
            document.removeEventListener('mousemove', onMove)
            document.removeEventListener('mouseup', onMoveEnd)
          }
          document.addEventListener('mousemove', onMove)
          document.addEventListener('mouseup', onMoveEnd)
        }
        if (resizer !== null) resizer.addEventListener('mousedown', onResizeStart)
        return function () {
          main.removeEventListener('scroll', onScroll)
          sidebar.removeEventListener('click', onClick)
          if (resizer !== null) resizer.removeEventListener('mousedown', onResizeStart)
          if (observer !== null) observer.disconnect()
        }
      }, [view, sidebarVisible])

      return React.createElement('div', { style: wrap },
        React.createElement('div', { style: bar },
          React.createElement('span', { style: barLabel }, 'AsciiDoc · ' + view.label + (diag ? ' · ' + diag : '')),
          React.createElement('button', { style: barBtn, onClick: toggleSidebar, title: '显示/隐藏目录栏' }, sidebarVisible ? '隐藏目录' : '显示目录')),
        React.createElement('div', { ref: holder, style: area, 'data-adoc-preview': view.status }))
    }

    function apply(ctx) {
      hostCtx = ctx
      ctx.effect(function () {
        return ctx.documentPreviews.register({
          id: BODY_ID, extensions: ['adoc', 'asciidoc'], priority: 'extension',
          title: function () { return 'AsciiDoc' }, loading: 'bytes-complete', wrap: false,
        })
      })
      ctx.effect(function () {
        return ctx.slots.inject('sidebar.right.tab.document', function () {
          return ctx.slots.register({ name: 'sidebar.right.tab.document', key: BODY_ID }, AdocBody)
        })
      })
    }

    return {
      name: 'adoc-preview',
      inject: ['documentPreviews', 'slots', 'remote', 'remote.workspaceFiles'],
      apply: apply,
    }
  },
})