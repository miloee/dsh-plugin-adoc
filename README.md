# dsh-plugin-adoc

> 在 [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness)（DSH）的右侧文档预览栏里直接渲染 **AsciiDoc**。

点开任意 `.adoc` 文件就能看到排版好的文档，不需要先生成 HTML，也不需要安装系统级 asciidoctor。

![宽面板：左侧目录 + 正文](docs/screenshots/wide.png)

## 特性

- **完整语法**：内嵌官方 [Asciidoctor.js](https://github.com/asciidoctor/asciidoctor.js) 3.0.4（1.7MB，含 Opal 运行时），不是简化解析器
- **左侧目录栏**：滚动实时高亮当前章节，点击平滑跳转
- **可折叠 / 可拖宽**：目录栏宽度 140–420px 可拖拽调整，状态写入 localStorage
- **窄面板自适应**：预览栏窄于 560px 时自动把目录折叠到顶部
- **include 展开**：`include::other.adoc[]` 递归读取工作区文件展开，支持相对路径和 `..`
- **图片内联**：`image::fig.png[]` 读取本地文件转成 data URL，不依赖静态服务
- **样式隔离**：Shadow DOM + 继承属性重置，宿主 UI 的 `line-height`、`list-style-position`、`text-align` 不会污染正文
- **零运行时依赖**：引擎以 base64 内嵌在 `client.js`，没有 npm 依赖、没有外部资源请求

## 为什么不用现成方案

DSH 的文档预览原生支持 Markdown / HTML / 图片 / PDF，但没有 AsciiDoc。常见做法是先用 asciidoctor 生成 HTML 再预览——这样每改一次都要重新生成，而且生成的文件会弄脏仓库。本插件把渲染放在浏览器端完成，点开即看。

## 安装

> 需要一个已安装的 DSH（桌面版或 `dsh web`）。以下以桌面版 profile `desktop` 为例。

### 1. 克隆仓库

```powershell
git clone https://github.com/<your-name>/dsh-plugin-adoc.git D:\plugins\dsh-plugin-adoc
```

### 2. 链接进 profile 的 node_modules

DSH 的加载器按 **profile 目录**解析包名，所以把包放进 `<profile>/node_modules` 即可（开发期用目录联接，改代码立即生效）：

```powershell
$profile = "$env:USERPROFILE\.dsh\profiles\desktop"
New-Item -ItemType Directory -Force -Path "$profile\node_modules" | Out-Null
cmd /c mklink /J "$profile\node_modules\dsh-plugin-adoc" "D:\plugins\dsh-plugin-adoc"
```

### 3. 在 profile 的 patch 里挂载

编辑 `%USERPROFILE%\.dsh\profiles\desktop\cordis.patch.yml`，在末尾追加：

```yaml
- insert:
    - id: adoc-tools
      name: "dsh-plugin-adoc"
```

### 4. 重启 DSH

完全退出再启动（不是刷新页面）。之后点开任意 `.adoc` 文件，右侧预览栏就会出现渲染结果。

顶栏会显示一行诊断信息，例如：

```
AsciiDoc · v12 · 3ms · css:OK pM:0px liH:22 mainW:431
```

- `v12`：插件版本
- `css:OK`：样式注入成功
- `pM/liH`：列表段落的实际 margin 与行高（排查样式问题用）
- `mainW`：正文区宽度

## 使用

打开任意 `.adoc` 文件即可。目录栏按钮在顶栏右侧：

- **隐藏目录 / 显示目录**：切换目录栏
- 拖动目录栏与正文之间的分隔条：调整宽度（140–420px）
- 点击目录项：平滑滚动到对应章节
- 滚动正文：目录自动高亮当前章节

## 附带的 host 工具

插件同时注册了一个 host 侧工具 `adoc_render`，可以在对话里让 agent 直接生成 HTML：

```
adoc_render({ source: "D:/docs/design.adoc" })
```

它会调用 WSL/系统里的 `asciidoctor` 生成自包含 HTML（样式内嵌），适合需要把 HTML 交付或上传的场景。

## 开发

```bash
npm run build       # 从 client.template.js + vendor/asciidoctor.script.js 生成 client.js
```

`client.template.js` 里的 `__ENGINE_B64__` 会被替换成引擎的 base64。构建后 `client.js` 约 2.3MB。

如果 `vendor/asciidoctor.script.js` 缺失，从 npm 包 `@asciidoctor/core` 的 `dist/browser/asciidoctor.js` 获取，然后：

1. 把 `export default function Asciidoctor` 改成 `function Asciidoctor`
2. 在文件末尾追加 `globalThis.AsciidoctorFactory = Asciidoctor;`

## 已知限制

- `stem:[...]` / `latexmath:[...]` 输出 LaTeX 源码（`\(x^2\)`），需要自行接入 MathJax/KaTeX 才渲染成公式
- 图片通过 DSH 的 `remote.workspaceFiles` 读取；非常大的图片会占内存
- 依赖 DSH 客户端服务：`documentPreviews`、`slots`、`remote.workspaceFiles`
- 只测过 DSH 0.2.2-rc.5

## 许可

MIT。内嵌的 Asciidoctor.js 同样是 MIT。
