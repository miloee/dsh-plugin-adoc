# dsh-plugin-adoc

[![npm version](https://img.shields.io/npm/v/dsh-plugin-adoc.svg)](https://www.npmjs.com/package/dsh-plugin-adoc)
[![npm downloads](https://img.shields.io/npm/dm/dsh-plugin-adoc.svg)](https://www.npmjs.com/package/dsh-plugin-adoc)

> 在 [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness)（DSH）的右侧文档预览栏里直接渲染 **AsciiDoc**。

点开任意 `.adoc` 文件就能看到排版好的文档，不需要先生成 HTML，也不需要安装系统级 asciidoctor。

![宽面板：左侧目录 + 正文](docs/screenshots/wide.png)

## 特性

- **完整语法**：内嵌官方 [Asciidoctor.js](https://github.com/asciidoctor/asciidoctor.js) 3.0.4（含 Opal 运行时，构建后内嵌进 `client.js`），不是简化解析器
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

两种方式**任选其一**，装完都要**完全退出 DSH 再重新启动**（不是刷新页面）。

### 方式一：下载 zip，运行脚本（推荐）

不需要 git、node 或 npm——脚本只做两件事：复制文件、写一行挂载配置。

1. 下载 [`dsh-plugin-adoc.zip`](https://github.com/miloee/dsh-plugin-adoc/releases/latest/download/dsh-plugin-adoc.zip)（或到 [Releases](https://github.com/miloee/dsh-plugin-adoc/releases) 页面选一个版本）。
2. 解压到任意目录，例如 `D:\plugins\dsh-plugin-adoc`。
3. 在该目录打开 PowerShell（资源管理器里 Shift + 右键 → "在此处打开 PowerShell 窗口"），执行：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

脚本会依次：

1. 定位 profile——默认 `desktop`，其次读 `$env:DSH_PROFILE`，两者都没有时取 `profiles` 下唯一的那个；
2. 把插件复制到 `<profile>\node_modules\dsh-plugin-adoc`；
3. 在 `<profile>\cordis.patch.yml` 末尾追加 `adoc-tools` 挂载项（改之前自动备份成 `cordis.patch.yml.bak-adoc-<时间>`）；
4. 校验 `client.js` 是否完整、挂载项是否写进去了。

命令可以重复执行：文件会被刷新，挂载项不会重复写。看到 `Installed dsh-plugin-adoc <版本> into profile '<名字>'` 就成功了。

常用参数：

| 参数 | 默认值 | 说明 |
|---|---|---|
| `-Profile <名字>` | `desktop`（或 `$env:DSH_PROFILE`） | 目标 profile；`dsh web` 用户填自己的 profile 名 |
| `-DshHome <目录>` | `%USERPROFILE%\.dsh` | DSH 主目录（自定义过才需要） |
| `-Source <目录>` | 脚本所在目录 | 插件文件来源 |

卸载：同一目录执行 `powershell -ExecutionPolicy Bypass -File .\uninstall.ps1`，它会删掉挂载项和复制进去的目录，并同样留备份。

> 如果提示"无法加载文件……因为在此系统上禁止运行脚本"，用上面带 `-ExecutionPolicy Bypass` 的完整命令即可，不用修改系统执行策略。

### 方式二：npm / dsh CLI 一条命令

npm 上的包名是 [`dsh-plugin-adoc`](https://www.npmjs.com/package/dsh-plugin-adoc)（当前版本 1.1.0），包自带 bundle patch，安装后会自动挂载。前提是 `dsh` 和 `pnpm` 都在 PATH 上：

```powershell
npm i -g pnpm      # 还没有 pnpm 时
dsh plugin add dsh-plugin-adoc
```

`dsh plugin add` 会把包加进当前 profile 的依赖，并把 `dsh-plugin-adoc` 写进 `dsh.profile.bundles`；挂载行来自包内的 `cordis.patch.yml`，不需要手改配置。卸载：

```powershell
dsh plugin remove dsh-plugin-adoc
```

如果 `npm view dsh-plugin-adoc version` 报 404，检查 registry 是否可用（`npm config get registry` 应为 `https://registry.npmjs.org/`），或改用方式一。

> 两种方式**不要叠加**：如果已经用方式一装过，先跑 `uninstall.ps1` 再用 npm；反之，`install.ps1` 检测到该 profile 已按 bundle 方式安装时会直接跳过，不会写第二条挂载项。

### 装完确认

重启后打开任意 `.adoc` 文件，右侧预览栏出现渲染结果即成功。顶栏会显示一行诊断信息，例如：

```
AsciiDoc · v12 · 3ms · css:OK pM:0px liH:22 mainW:431
```

- `v12`：客户端修订号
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

它会调用 WSL/系统里的 `asciidoctor` 生成自包含 HTML（样式内嵌），适合需要把 HTML 交付或上传的场景。这一项需要 WSL 里装有 `asciidoctor`；没有也能用浏览器端预览，`install.ps1` 会提示。

## 开发

```bash
npm run build       # 从 client.template.js + vendor/asciidoctor.script.js 生成 client.js
```

`client.template.js` 里的 `__ENGINE_B64__` 会被替换成引擎的 base64。构建后 `client.js` 约 2.3MB。

如果 `vendor/asciidoctor.script.js` 缺失，从 npm 包 `@asciidoctor/core` 的 `dist/browser/asciidoctor.js` 获取，然后：

1. 把 `export default function Asciidoctor` 改成 `function Asciidoctor`
2. 在文件末尾追加 `globalThis.AsciidoctorFactory = Asciidoctor;`

## 发布（维护者）

```powershell
npm run pack:release     # 生成 dist\dsh-plugin-adoc-<版本>.zip 和 dist\dsh-plugin-adoc.zip
npm publish              # 发布到 npm（版本号取自 package.json）
```

zip 里是运行所需文件 + `install.ps1` / `uninstall.ps1`，把它作为 release 资产上传成固定名字 `dsh-plugin-adoc.zip`，README 里的下载链接就始终指向最新版。

## 已知限制

- `stem:[...]` / `latexmath:[...]` 输出 LaTeX 源码（`\(x^2\)`），需要自行接入 MathJax/KaTeX 才渲染成公式
- 图片通过 DSH 的 `remote.workspaceFiles` 读取；非常大的图片会占内存
- 依赖 DSH 客户端服务：`documentPreviews`、`slots`、`remote.workspaceFiles`
- 只测过 DSH 0.2.2-rc.5

## 许可

MIT。内嵌的 Asciidoctor.js 同样是 MIT。
