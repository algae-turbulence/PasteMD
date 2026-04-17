# 开发日志：英文直引号 → 中文双引号

**日期：** 2026-04-18
**分支：** `feature/chinese-quotes-conversion`
**目标：** 让 PasteMD 在输出内容时，可选地把 ASCII 直引号 `"..."` 转换为中文双引号 `“…”`（U+201C / U+201D）。

## 需求

剪贴板中的 Markdown / HTML 在经过 Pandoc 流水线落到 Word / WPS 等目标时，源文本里的 `"..."` 希望按出现顺序交替为 `“` / `”`，在 CJK 字体下呈现为中文双引号；**代码块与行内代码内的引号不能被改动**，以免破坏代码可读性。要求默认关闭、配置可开关、覆盖全部 Pandoc 产物（DOCX / HTML / RTF / LaTeX / MD）。

单引号 / 撇号本版不处理（消歧难度高，用户未要求）。

## 方案

加一个 Pandoc Lua 过滤器，按 **每个 Inline 列表（段落 / 标题 / 表格单元格）** 为状态重置单位，交替产出左右引号。Pandoc 默认的 `Str` 遍历不会下探到 `Code` / `CodeBlock` / `RawInline` / `RawBlock` / `Math` 节点 —— 代码保护由 AST 边界天然给出，无需额外掩码。

配置标志 `convert_double_quotes_to_cjk: bool = False` 从 `config.json` → `DocumentGenerator` → `PandocIntegration` → `--lua-filter` 一路透传。

### 为什么不在文本层做预处理

- 文本层要自己重新实现代码围栏 / 行内代码 / 原始 HTML 的掩码，而 Pandoc AST 已经给你了。
- 一个过滤器覆盖 7+ 条转换管线：`md→docx` / `html→docx` / `html→md` / `md→html` / `md→rtf` / `md→latex` / `html→latex`。
- 仓库已有 `keep-latex-math.lua` / `latex-replacements.lua` 的"条件 `--lua-filter`"模板，直接沿用。

## 改动清单

| # | 文件 | 性质 | 说明 |
|---|---|---|---|
| 1 | `pastemd/lua/convert-double-quotes-to-cjk.lua` | **新增** | Inlines 过滤器，逐字遍历 `Str`，交替发 `“` / `”` |
| 2 | `pastemd/integrations/pandoc.py` | 改 | 新增常量 `LUA_CONVERT_DOUBLE_QUOTES_TO_CJK`；8 个方法新增 `convert_double_quotes_to_cjk: bool = False` 形参；命中时追加 `--lua-filter` |
| 3 | `pastemd/service/document/generator.py` | 改 | 7 个 `convert_*` 方法从 config 读取标志并透传 |
| 4 | `pastemd/config/defaults.py` | 改 | `DEFAULT_CONFIG["convert_double_quotes_to_cjk"] = False` |
| 5 | `pastemd/presentation/settings/dialog.py` | 改 | 实验性选项卡新增复选框（含灰色说明） + 保存逻辑，同时把下面 pandoc headers 组件的 grid 行号 +2 避让 |
| 6 | `pastemd/i18n/locales/{zh-CN,en-US,ja-JP}.json` | 改 | 新增 key：`settings.conversion.convert_double_quotes_cjk` / `_note` |

### Lua 过滤器核心

```lua
local LEFT, RIGHT = "\u{201C}", "\u{201D}"
-- 对每个 Inlines 列表 open 初始为 true，遇到 Str 节点逐字交替 " -> 左 / 右
```

### 幂等性

CJK 的 `“` / `”` 不是 `"`，`convert_html_to_docx_bytes` 走 `html→md→docx` 递归时再跑一遍过滤器不会二次转换。

## 打包为一体化 Windows 安装包

### 流程

1. **PyInstaller onedir** 构建：`dist/PasteMD/PasteMD.exe` + `_internal/`
   ```bash
   pyinstaller --clean -D -w -n PasteMD \
     --icon assets/icons/logo.ico \
     --add-data "assets/icons;assets/icons" \
     --add-data "pastemd/i18n/locales/zh-CN.json;pastemd/i18n/locales" \
     --add-data "pastemd/i18n/locales/en-US.json;pastemd/i18n/locales" \
     --add-data "pastemd/i18n/locales/ja-JP.json;pastemd/i18n/locales" \
     --add-data "pastemd/lua;pastemd/lua" \
     --hidden-import plyer.platforms.win.notification \
     main.py
   ```
2. **捆绑 Pandoc** 3.9.0.2：下载 `pandoc-3.9.0.2-windows-x86_64.zip`，抽出 `pandoc.exe` 放到 `dist/PasteMD/pandoc/pandoc.exe`（221 MB）。`find_pandoc()` 第一优先级命中。
3. **Inno Setup 编译**：`installer.iss` 的 `BuildDir` 改为 `dist\PasteMD`，`ISCC.exe installer.iss` → `Output/PasteMD_pandoc-Setup_v0.1.6.9rc1.exe`（77 MB，LZMA 压缩）。

### 踩过的坑

1. **`requirements.txt` 里 `mathml2omml @ git+...` 的上游仓库改名**，pip 安装时抱怨 "inconsistent name"。绕过：直接 `pip install "git+https://github.com/AlloteSoftware/mathml2omml_as.git"`，它提供的 Python 模块名依然是 `mathml2omml`，`import` 不变。
2. **PyInstaller 单文件 exe（`-F`）启动报 `[WinError 3] 系统找不到指定的路径。: 'pastemd\\i18n\\locales'`**
   根因：`pastemd/i18n/__init__.py::_get_locales_dir()` 在 fallback 分支写的是 `return fallback`，但 `fallback` 是**未经 `resource_path` 解析的相对字符串**，PyInstaller 运行时当前工作目录不是 `_MEIPASS` 所以 `os.listdir` 找不到。修复：`return resource_path(fallback)`。
3. **Inno Setup 6 官方不附带 `ChineseSimplified.isl`**，编译报 "Couldn't open include file"。从官方 issrc 仓库的 `Files/Languages/Unofficial/` 下载，放到项目本地 `installer_lang/`，`installer.iss` 引用相对路径即可。

### 产物

```
Output/PasteMD_pandoc-Setup_v0.1.6.9rc1.exe    77 MB (自带 Pandoc，双击安装即用)
```

## 验证方式

1. 安装后启动托盘程序
2. 右键托盘 → **设置** → **实验性** 选项卡 → 勾选 **"英文直引号 " 转换为中文双引号 ""**  → 保存
3. 复制 `他说："Hello, 世界"。` 到剪贴板
4. 切到 Word，按 `Ctrl+Shift+B` → 输出为 `他说:"Hello, 世界"。`
5. 关闭开关后重试 → 引号保持 ASCII `"`
6. 测试代码保护：复制包含 `` `"x"` `` 的 Markdown → 代码内引号不变，散文引号被转

## 关联规范

- 新增用户可见字符串 **必须** 同步到 `i18n/locales/{zh-CN,en-US,ja-JP}.json` 三个文件，缺 key 会静默回退到 `en-US` 导致其他语言降级（见 `CLAUDE.md` 的 i18n 约定）。
- 打包资源通过 `config/paths.py::resource_path` 解析，兼容 PyInstaller `_MEIPASS` / Nuitka `sys.frozen` / 源码运行三种模式。Lua 文件、locale JSON 都走这条。
