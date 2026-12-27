# `devon.nvim` — Azalea 的原生 UI 需求与接入契约

Azalea [`v0.1.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.1.0) 的[锁文件](https://github.com/poryatlas/azalea.nvim/blob/v0.1.0/lazy-lock.json)已锁定 [Devon 正式版 `v0.2.1`](https://github.com/poryatlas/devon.nvim/releases/tag/v0.2.1) 的解引用提交 `4cf867648d1e94c5e165c9962f5eead3babe3e5f`。该版本包含[终端输入模式修复](https://github.com/poryatlas/devon.nvim/pull/9)。参见[依赖核验与验收记录](V0.1_RELEASE.zh-CN.md#devon)。

第 3 节的场景 B–D 包含远期需求，第 5 节描述当前宿主使用的接口。宿主接入和验收见 [Base UI 契约](../specs/001-v01-foundation/contracts/base-ui-api.md)。

---

## 1. 背景、定位与核心边界

### 1.1 为什么要独立建设原生 UI 组件库

编辑器宿主与多类面向 CLI / 守护进程 / 配置控制面 / 代码评审的 Neovim 前端，共同需要一套风格统一、纯键盘友好、行为可预测的轻量 UI 底座（窗口与布局、稳定 ID 树、多语言表格、流式日志、实时过滤框、带预览确认弹窗、多行批注输入与状态栏进度反馈）。经调研社区既有方案，直接绑定传统第三方 UI 包装库存在三类长期摩擦：

1. **上游维护滞后与回归冻结风险**：例如 [`MunifTanjim/nui.nvim`](https://github.com/MunifTanjim/nui.nvim) 自 `0.4.0` 后转为低频维护，主干引入的树行号回归（[`#421`](https://github.com/MunifTanjim/nui.nvim/issues/421)，修复 [`#422`](https://github.com/MunifTanjim/nui.nvim/pull/422) 截至 2026-12-02 仍未合入）迫使消费方停留在旧版本，无法同时获得后续边框与窗口保护修复。
2. **多字节文本、输入文本锁与全局选项冲突**：部分现成表格组件在 CJK、组合音标与 emoji 局部更新时错位并损坏边框；部分输入框在 `on_lines` 文本锁（textlock）内同步回调 `on_change` 导致跨缓冲写入触发 `E565`（参见 [`nui.nvim` `input/init.lua`](https://github.com/MunifTanjim/nui.nvim/blob/f535005e6ad1016383f24e39559833759453564e/lua/nui/input/init.lua#L82-L93) 与 Neovim [textlock 文档](https://neovim.io/doc/user/api.html#api-buffer-updates)）；另有部分组件在快速连打时丢字，或修改全局 `mousemoveevent`、残留全局 `vim.on_key`。
3. **跨项目独立演进与复用需求**：将 UI 底座抽离为独立插件仓库 `devon.nvim` 后，`azalea.nvim` 与多个独立外部工具前端只需以常规插件方式声明依赖，既能统一交互体验与视觉语义，又避免让外部工具反向耦合任何特定编辑器配置。

### 1.2 最低 Neovim 版本要求（`>= 0.12.0`）

Devon 和 Azalea 均要求 **Neovim ≥ 0.12.0**。Azalea 在最低版本 `0.12.0`、参考版 `0.12.6` 和兼容性测试目标 `0.13.0` 上验证同一套控制台夹具。

- Azalea 保持 `vim.o.winborder = ""` 的默认状态，避免 [lazy.nvim 的全屏遮罩](https://github.com/folke/lazy.nvim/blob/v11.17.5/lua/lazy/view/float.lua#L143)缩框。Devon 只读该选项。宿主为可见浮窗指定 `"rounded"`，结构浮窗用 `"none"`。若终端连边框也容纳不下，Devon 可以降级为无边框显示。
- 缓冲区局部自动命令使用 `buffer`，不与 `pattern` 混用。
- 列宽与截断按当前 Neovim 的 `strdisplaywidth()` 计算。高亮按最终渲染行的 UTF-8 字节偏移定位。需要完整原文时从数据模型读取。

### 1.3 核心约束与显式非目标

- **零外部运行时依赖**。Devon 使用 Neovim 内置 Lua 和 API，没有 `plugin/` 启动脚本。`require("devon")`、能力检查、`text.compile`、`text.fit` 和进度读取无副作用。`setup()` 或首次需要高亮的操作才注册默认高亮和 `ColorScheme` 钩子。
- **键盘与 SSH**。在 `mouse = ""` 下提供完整交互，无空闲轮询或重绘。Devon 不更改全局鼠标、边框和剪贴板设置，不主动查询系统剪贴板，不发起网络请求。
- **生命周期**。各实例释放自己的事件订阅、定时器和缓冲区资源。宿主不重复注册布局监听器，客户端随视图关闭取消自己的异步任务。
- **独立实现**。以下社区方案只作为交互和架构参考，保留各项目的许可边界。

**显式非目标（Non-Goals）**：
- 不替代或接管全局 `vim.ui.input`、`vim.ui.select`、`vim.notify` 或编辑器命令行/消息 UI（由宿主配置自由决定，如 `azalea.nvim` 宿主侧保留 `mini.input`、`fzf-lua` 与 `mini.statusline`）。
- 不实现通用 CSS / Flexbox 引擎、响应式虚拟 DOM 框架或全屏鼠标画布。
- 不做隐藏未挂载文本的虚拟滚动（避免破坏原生 `/` 全文检索与跨屏复制）。
- 不内置子进程执行器、HTTP/RPC 客户端、鉴权、配置合并或业务领域状态持久化。

---

## 2. 开源原生 Neovim UI 工程经验与反模式

综合考察社区长期活跃的原生 Neovim UI 实现（包括 `lazy.nvim`、`mason.nvim`、`codediff.nvim`、`snacks.nvim`、`grug-far.nvim`、`kubectl.nvim`、`overseer.nvim`、`oil.nvim`、`neogit`、`fzf-lua`、`mini.nvim` 等），提炼出 `devon.nvim` 应当遵循的 **8 条核心工程模式**与 **5 类禁止反模式**。其中 [`esmuellert/codediff.nvim` PR #260](https://github.com/esmuellert/codediff.nvim/pull/260) 是最具代表性的去外部 UI 库先例，以精简的原生 `line`、`split`、`tree` 完整替代了 `nui.nvim`。

### 2.1 采纳的 8 条工程模式

| 编号 | 工程模式 | 公开 GitHub 参考 | 对 `devon.nvim` 的具体要求 |
| --- | --- | --- | --- |
| **P1** | **结构化片段编译为真实文本行 + 字节区间 Extmark** | [`lazy.nvim` `view/text.lua`](https://github.com/folke/lazy.nvim/blob/306a05526ada86a7b30af95c5cc81ffba93fef97/lua/lazy/view/text.lua#L63-L113) · [`mason.nvim` `ui/display.lua`](https://github.com/mason-org/mason.nvim/blob/2a6940af80375532e5e9e7c1f2fc6319a1b7a69d/lua/mason-core/ui/display.lua#L29-L43) · [`overseer.nvim` `render.lua`](https://github.com/stevearc/overseer.nvim/blob/a93d9f6d6defdac4bcd6d2c8ba988650e42e0a0e/lua/overseer/render.lua#L5-L48) | 所有可供 `/` 搜索与复制的文本、ID、徽标、右对齐附加列、日志与片段均写入真实缓冲行，再按最终行 UTF-8 字节区间 `[start_byte, end_byte)` 施加 `extmarks`。严禁用 `#text` 计算显示宽度，虚拟文本仅作可选装饰。 |
| **P2** | **逻辑身份独立于屏幕行号** | [`mason.nvim` 光标恢复](https://github.com/mason-org/mason.nvim/blob/2a6940af80375532e5e9e7c1f2fc6319a1b7a69d/lua/mason-core/ui/display.lua#L294-L319) · [`codediff.nvim` `ui/lib/tree.lua`](https://github.com/esmuellert/codediff.nvim/blob/d72a1ece94826ca3e46744b5d76b44306038ff7c/lua/codediff/ui/lib/tree.lua#L189-L269) · [反例：`nui.nvim#421`](https://github.com/MunifTanjim/nui.nvim/issues/421) | 表格与树均以唯一稳定 `id` 持久化选中态与展开态；重绘时先整体构建完整的下一代 `id -> row` 与 `row -> id` 双向索引再原子发布，并结合 `winsaveview()` 同时恢复选中项与视口偏移。 |
| **P3** | **显式缓冲所有权与幂等拆卸** | [`snacks.nvim` `win.lua`](https://github.com/folke/snacks.nvim/blob/882c996cf28183f4d63640de0b4c02ec886d01f2/lua/snacks/win.lua#L541-L581) · [`codediff.nvim` `ui/lib/split.lua`](https://github.com/esmuellert/codediff.nvim/blob/d72a1ece94826ca3e46744b5d76b44306038ff7c/lua/codediff/ui/lib/split.lua#L56-L106) | 区分自有展示缓冲、可编辑的提示缓冲、调用方出借的展示缓冲与只读借入的代码缓冲。借入代码仅添加独立命名空间的装饰，关闭时保留原文、映射和外部标记。 |
| **P4** | **生产者取消、代次守卫与 fast-event 安全** | [`grug-far.nvim` `tasks.lua`](https://github.com/MagicDuck/grug-far.nvim/blob/91b7e58b6ffc6ddad5acb7a7c1df21257724449e/lua/grug-far/tasks.lua#L84-L123) | 客户端为请求分配代次与取消令牌。通过 `vim.schedule` 回到主循环后复核代次、挂载状态和目标句柄，再打开窗口或更新内容。 |
| **P5** | **流式批量刷写与阅读位置保护** | [`grug-far.nvim` 更新队列](https://github.com/MagicDuck/grug-far.nvim/blob/91b7e58b6ffc6ddad5acb7a7c1df21257724449e/lua/grug-far/actions/search.lua#L133-L158) · [`kubectl.nvim` 日志会话](https://github.com/ramilito/kubectl.nvim/blob/e60cadd8845cced40b9feb1f996faf576a5f6ea8/lua/kubectl/views/logs/session.lua#L139-L185) | 日志缓冲设 `undolevels = -1` 防撤销历史无限增长；内置半行拼接、有界批量刷写与顶部裁剪（裁剪时同步修正读者光标与 `topline`）；按窗口判断是否处于末尾，仅开启跟随且位于末尾时自动滚底。 |
| **P6** | **单根布局接管缩放、内外部关闭分离与焦点保护** | [`snacks.nvim` `layout.lua`](https://github.com/folke/snacks.nvim/blob/882c996cf28183f4d63640de0b4c02ec886d01f2/lua/snacks/layout.lua#L112-L164) | 每个布局拥有可释放的窗口与缩放监听器。内部重排保持控制台和已打开的过滤框，外部关闭触发关联窗格清理。 |
| **P7** | **输入框单一完成路径与防文本锁** | [`snacks.nvim` `input.lua`](https://github.com/folke/snacks.nvim/blob/882c996cf28183f4d63640de0b4c02ec886d01f2/lua/snacks/input.lua#L122-L135) · [反例：`nui.nvim` `input`](https://github.com/MunifTanjim/nui.nvim/blob/f535005e6ad1016383f24e39559833759453564e/lua/nui/input/init.lua#L82-L93) | 过滤框合并变化，在文本锁外派发 `on_change`。提交时读取当前输入并等待待处理粘贴，完成清理后恰好调用一次 `done`。 |
| **P8** | **单一动作表驱动映射、页脚 / `winbar` 与 `g?` 速查** | [`snacks.nvim` 页脚生成](https://github.com/folke/snacks.nvim/blob/882c996cf28183f4d63640de0b4c02ec886d01f2/lua/snacks/win.lua#L843-L861) · [`mason.nvim` 头部组件](https://github.com/mason-org/mason.nvim/blob/2a6940af80375532e5e9e7c1f2fc6319a1b7a69d/lua/mason/ui/components/header.lua#L23-L31) | 同一动作表驱动映射、提示与帮助。展示窗格默认用 `g?` 打开帮助，保留 `?` 反向搜索。借入代码窗格默认保留原生 `q`、`g?`。窄屏按可用空间压缩或省略提示。 |

### 2.2 明确禁止的反模式

1. **禁止用虚拟文本覆盖空行承载数据内容**（破坏 `/`、`yy` 与视觉选择）。
2. **禁止在 `on_lines` 回调中同步调用用户 `on_change`**（跨缓冲写入触发 textlock `E565`）。
3. **禁止用 `on_change` 缓存值充当 `<CR>` 提交值**（SSH 粘包与快打合并时必然丢字）。
4. **禁止在分屏提示栏中修改缓冲首行**（污染搜索、复制与行号映射，并破坏借入缓冲；必须使用 `winbar`）。
5. **禁止把非原生嵌套配置直接透传给 `nvim_open_win()`，或将 `border`/`title`/`footer` 传入分屏配置**。

---

## 3. 四类消费场景与顶层需求抽象

本文档覆盖 **1 类编辑器宿主（场景 A）+ 2 类外部控制面前端（场景 B/C）+ 1 类差异评审工作台前端（场景 D）**，共四类领域无关消费场景。场景 A 是当前接入范围。B、C、D 列出后续客户端的使用需求，实际可用接口以锁定提交的能力声明为准。

| 消费场景原型 | 核心业务交互需求与关键边界 | 驱动出的组件能力范畴 |
| --- | --- | --- |
| **A. 编辑器宿主基础 UI（`azalea.nvim`）** | 无鼠标纯键盘 SSH 交互；自有与借入多语言数据表；立即可取消的局部过滤框；默认停在“取消”的键盘确认弹窗；不刷屏的并发替换式单行状态栏进度与一次性通知委托；聚焦过滤框期间控制台仍响应缩放重排与流式日志追加；显式文本复制辅助而不触发隐式剪贴板查询。 | 语义主题令牌、`style`、`popup`、`split`、`layout`、`table`、`tree`、`log`、`prompt`、`confirm`、`help`、`notify`/`status`、`yank` |
| **B. 后台守护进程与多路由 / 遥测控制台** | 同一工作台切换多个视图（路由概览、可折叠分组/节点树、高频活跃连接表、配额/健康摘要、实时日志）；流式延迟探测可中途取消且**单节点局部刷新**（带右对齐延迟/状态列）不抖动光标；切换作用域立即作废迟到探测回包；支持多选批量关闭活跃连接；摘要诚实区分零值、未知、陈旧、估算与不可用（文本+颜色双编码）；详情窗保留完整可复制片段与诊断报告。 | `tabs` 视图头、`tree:update_node` 与树表混合列、`table` 排序/过滤/多选批量动作、`kv` 摘要卡片、`log` 暂停/恢复与未读/截断指示、统一三态（`loading`/`empty`/`error`）、`on_cursor` 详情跟随、代次守卫 |
| **C. 分层配置与资源控制平面** | 展示多层配置（全局 / 本机 / 项目）生效来源、可见性授权、启停状态与漂移/新鲜度徽标；在开关矩阵中暂存多项变更；任何磁盘写操作前先展示可滚动的只读 dry-run 差异预览（支持 `diff` 语法高亮），默认选中“取消”；若底层状态变化导致预览失效，支持将确认窗标记为过期、禁用确认项并允许按 `r` 重新生成预览（权威复核由后端执行）。 | 语义文本徽标、`table`/`tree` 多选与开关矩阵、`confirm` 附带可滚动只读预览窗格与 `mark_stale` / `on_regenerate`、控制台局部 `select` 动作选择器 |
| **D. 结构化代码差异评审工作台** | 在文件列表、差异区块与批注树间纯键盘跳转（跳转前写入 `m'` 跳转表）；批注锚定稳定 ID、修订号、新旧侧与行号范围；借入真实代码缓冲时用独立命名空间施加 sign / 虚行装饰，且绝不破坏 `diff`/`scrollbind` 等窗口选项；多行批注编辑窗在切换窗格时保留草稿，并在独立进程退出（`VimLeavePre`）时支持同步落盘回调；显式区分“提交（含空评审）/ 主动取消 / 未提交直接关闭窗口”三种结果。 | 多行 `composer` 浮窗、草稿保留与 `VimLeavePre` 落盘钩子、锚定导航与只读装饰辅助、三态退出语义 |

---

## 4. 分层架构与功能范畴

### 4.1 四层模块架构

```mermaid
flowchart TB
  subgraph L3["Layer 3 · 宿主配置、反馈与能力协商"]
    SETUP["setup(opts?) · api_level · has() · :checkhealth devon"]
    FEEDBACK["notify() / status() / status_items() · yank()"]
  end

  subgraph L2["Layer 2 · 交互控件层"]
    DATA["数据视图：table · tree · log"]
    INPUT["交互与决策：prompt · confirm"]
  end

  subgraph L1["Layer 1 · 窗口与布局编排层"]
    WIN["win（popup / split）· layout（单窗格或双窗格）"]
    CHROME["chrome · actions（含帮助）"]
  end

  subgraph L0["Layer 0 · 渲染与生命周期内核"]
    THEME["theme · style"]
    TEXT["text · render"]
    BUF["buf · guard"]
  end

  L3 --> L0
  L2 --> L1
  L2 --> L0
  L1 --> L0
```

### 4.2 当前能力边界

- **可直接接入**。两窗格内可挂载树、表格或日志。使用带稳定 ID 的数据刷新视图，通过浮动过滤框或嵌入式提示框收集输入。需要确认时使用默认选择取消的确认框。宿主负责全局输入、选择和状态栏。
- **后续需求**。三窗格、嵌套布局、缩放、树的懒展开和局部节点更新、批量标记、日志暂停与未读计数、确认预览及过期重建、视图标签、键值摘要、局部选择器与多行批注均不作为当前依赖。接入这些功能前应重新核对目标版本和可用接口。

### 4.3 上游接口来源

[入口模块](https://github.com/poryatlas/devon.nvim/blob/4cf867648d1e94c5e165c9962f5eead3babe3e5f/lua/devon/init.lua)提供统一的 `require("devon")` 门面。[帮助文档](https://github.com/poryatlas/devon.nvim/blob/4cf867648d1e94c5e165c9962f5eead3babe3e5f/doc/devon.txt)和 [LuaCATS 类型](https://github.com/poryatlas/devon.nvim/blob/4cf867648d1e94c5e165c9962f5eead3babe3e5f/lua/devon/types.lua)随版本固定。类型中标注预留、候选或未来版本的字段不代表当前支持。

---

## 5. 通用数据结构与接口需求契约

下文的 `ui` 指 `require("devon")`。Azalea 的宿主桥接模块为 `require("azalea.ui")`。

### 5.1 核心共享类型约定

| 类型 | 当前接入约定 |
| --- | --- |
| `DevonFragment` / `DevonLine` | 片段支持字符串或带高亮的文本。编译得到 `text` 和 `spans`，区间使用从 0 开始、左闭右开的 UTF-8 字节偏移。 |
| `DevonColumnSpec` / `DevonRowSpec` | 列有唯一 `id` 和 `title`。行有表内唯一的稳定字符串 `id` 和按列 ID 索引的 `cells`，可附加 `hl` 和 `data`。单元格可为字符串或含 `text` 的表。 |
| `DevonTreeNode` | `id` 在整棵树内唯一，`label` 是显示文本。用 `children` 描述子树，`expanded` 仅指定首次出现时的状态。可携带 `hl`、`data`。 |
| `DevonPaneRef` / `DevonAnchor` | `{ layout = layout, pane = name }` 按名称引用逻辑窗格。`anchor` 可传窗格引用或窗口 ID。会重排的界面优先传窗格引用。 |
| `DevonActionSpec` | `key`、`desc`、`fn` 为必填项，默认 `mode = "n"`、`nowait = false`。回调从 `ctx` 获取窗口、缓冲区和可用的行 ID 等信息。 |
| `DevonStatusItem` | 每个进度快照含 `key`、`text`、`level`、`done`、单调毫秒时间戳 `updated_at`，可带 `status`、`percent`、`title` 和 `source`。 |

### 5.2 初始化、主题令牌与能力协商

Devon `v0.2.1` 的 `api_level = 2`，兼容一级 API。宿主启动与健康检查共用同一规则，要求数值 `api_level >= 1`，再逐项调用 `ui.has(feature)`。客户端按实际使用的功能独立检查。

| 使用范围 | 能力键 |
| --- | --- |
| Azalea v0.1 必需的 9 项 | `layout`、`tree`、`table`、`log`、`prompt`、`confirm`、`actions`、`status`、`buf` |
| 一级 API 中的其他稳定能力，直接依赖时另查 | `win`、`render`、`chrome`、`guard`、`health` |
| 实验性测试辅助，不参与宿主启动判断 | `testing`、`testing.grid` |

`ui.help` 属于 `actions`，`ui.yank` 属于 `buf`，直接创建 `ui.popup` 或 `ui.split` 要检查 `win`。这些门面名称不能作为能力键。`ui.require({ api = 1, features = ... })` 也可批量检查，返回布尔值及失败原因。

宿主只调用一次 `ui.setup(opts)`，传入以下配置。

- `border = "rounded"`、`help_key = "g?"`。
- Azalea 的 `icon_style = "ascii"` 映射为 `icons = { preset = "ascii" }`，显式 `"glyph"` 映射为 `{ preset = "nerd" }`。Devon 还支持 `"unicode"` 及带 `preset` 的覆盖表。[14 个图标槽位](https://github.com/poryatlas/devon.nvim/blob/4cf867648d1e94c5e165c9962f5eead3babe3e5f/lua/devon/theme.lua#L299-L314)为 `expanded`、`collapsed`、`leaf`、`indent_guide`、`mark`、`truncate`、`separator`、`hint_sep`、`prompt`、`ok`、`warn`、`error`、`info` 和 `loading`。
- `highlights` 使用 Devon 的语义组名，提供适用于真彩与内置主题的链接。Devon 管理 21 个 `Devon*` 组和 `ColorScheme` 重连，保留用户定义。状态徽标同时给出文字和颜色。
- `on_status_change` 触发状态栏重绘。宿主保留默认通知路径，独立客户端不替换全局设置。

### 5.3 样式构造、窗口层级与窗口卫生

- `ui.style.popup_opts(opts?, setup_opts?)` 与 `ui.style.split_opts(opts?, setup_opts?)` 返回 `fits`、`inner_width`、`inner_height` 和 `win_opts`。浮窗结果还包含 `config` 和 `degraded_border`。尺寸不足时不要强行打开窗口。
- 自有展示、可编辑、出借展示和只读借入分别对应 `owned_display`、`owned_editable`、`lent_display`、`borrowed_readonly`。借入代码窗格使用 `role = "code"`，保留编辑器窗口设置，不把真实文件用作展示缓冲区。
- `ui.text.compile(fragments, opts?)` 返回单行 `DevonLine`。自定义视图使用 `ui.render.apply(bufnr, ns, doc, opts?)` 更新真实文本和命名空间内的标记。

### 5.4 窗口句柄、响应式布局、视图头与帮助绑定

- `ui.popup(opts?)`、`ui.split(opts?)` 以及各自的 `.new(opts?)` 构造窗口句柄。`:open()` 返回窗口 ID 或 `nil`。在主循环中操作窗口，用 `:hide()` 和 `:show()` 暂时切换可见性，结束时调用 `:destroy()`。
- `ui.layout.new({ mode = "float", panes = { { name = "items" }, { name = "detail" } } })` 构造布局，也可使用 `mode = "split"`。接受一至两个具名窗格，`layout:open()` 返回布尔值。通过 `layout:pane(name)` 挂载控件。自动方向依据尺寸与断点在 `horizontal`、`vertical`、`single` 之间切换，单窗格模式支持 `:switch_pane(name)` 和 `:cycle_pane()`。
- `on_pane_rebind(name, winid)` 的窗口 ID 在窗格隐藏时可为 `nil`。内部重排保留过滤框和数据。外部关闭须清理兄弟窗格与监听器。`layout:close()` 允许再次打开，`layout:destroy()` 释放布局。
- `ui.actions.attach(bufnr, specs, opts?)`（别名 `ui.help.attach`）返回带 `:open_help()`、`:detach()` 的句柄。布局为展示窗格提供紧凑提示和 `g?` 帮助，保留 `?`。动作键不使用 `<leader>`、`<SID>`，普通、可视和操作符等待模式下不使用以 `?` 开头的键。代码窗格默认保留原生按键。
- 宿主在保存会话前于主循环调用已加载 Devon 的 `ui.close_all()`，清理拥有临时缓冲区的实例。若某客户端还需清理自己的借入视图，可用 `ui.close_all({ client = name })`。调用方保留借入缓冲区的所有权，进度按自身到期时间清理。

### 5.5 数据视图与交互控件契约

- **表格与树**。分别使用 `ui.table.new({ columns = columns, show_header = true })` 和 `ui.tree.new(opts?)`。两者均提供 `:render()`、`:get(id)`、`:current_id(winid?)`、`:select_by_id(id, winid?)`、`:on("cursor", fn)` 和 `:selection_source()`。刷新、排序或重排时依赖稳定 ID。表格用 `:update_cell(id, col_id, cell)` 更新单元格，窄屏隐藏的原文仍可通过 `:get(id)` 获取。树通过 `:expand(id)`、`:collapse(id)`、`:toggle(id)` 管理展开状态。在三个 Neovim 版本上分别记录 500 行两列多语言表格的刷新耗时中位数和第 95 百分位数，作为后续性能比较的基线。v0.1 验收要求行内容和选中状态正确。
- **日志**。`ui.log.new(opts?)` 支持 `:append(chunks)`、`:clear()`、`:set_follow(bool)`。默认最多保留 2,000 行、队列 262,144 字节、未完成行 16,384 字节，每 50 ms 批量刷写待处理内容。换行结束记录，解析器剥离 ANSI 转义并处理回车覆盖。顶部裁剪时保护阅读位置，只有已开启跟随且位于末尾的窗口随日志滚动。
- **通用展示状态**。表、树、日志支持 `:mount(pane_or_winid)`、`:set_state(kind, msg?)` 和 `:destroy()`。状态可取 `ready`、`loading`、`empty`、`error`。
- **过滤框**。`ui.prompt(opts, done)` 在主循环同步返回句柄，调用 `handle:cancel()` 取消。可通过 `anchor = { layout = layout, pane = name }` 锚定浮窗，或用 `pane = layout:pane(name)` 嵌入。临时输入缓冲区使用 `filetype = "devon_prompt"`，关闭时销毁。`on_change` 在文本锁外合并派发，支持 `debounce_ms`。提交读取当前文本并处理待完成粘贴，多行默认用空格连接，保留首尾空白。补全菜单打开时回车先处理补全。默认 Esc、插入模式 Ctrl-C、普通模式 `q`、所有者关闭或主动取消均返回 `nil`，提交则返回字符串。清理并恢复有效焦点后仅调用一次 `done`。
- **终端内打开过滤框**。从内置终端输入模式（`t`）打开时，过滤框应自动进入插入模式（`i`），连续输入不丢字。提交和取消后均应回到原终端窗口与缓冲区，停留在终端普通模式（`nt`）。
- **确认框**。`ui.confirm({ title = title }, done)` 同步返回句柄，默认选择取消。显式确认才返回 `true`。取消、外部关闭、`handle:cancel()` 或 `bind = { widget = rows, id = id }` 对应记录消失均只调用一次 `done(false)`。若外部过滤会隐藏记录，可用后端控制的 `cancel_on` 令牌区分删除与隐藏。执行前由后端复核目标状态。Azalea v0.1 不传 `preview`、`arm_delay_ms` 或 `on_regenerate`。

### 5.6 并发进度槽、通知委托与安全复制

- `ui.notify(text, level?, opts?)` 在没有 `key` 时委托给 `notify_sink` 或当前的 `vim.notify`。带非空字符串 `key` 时更新进程内共享进度。同键覆盖旧值，`source` 不参与键的区分。
- `ui.status_items()` 按最近更新顺序返回独立快照。`percent` 可以省略或取 0 至 100 的整数，达到 100 不自动完成。设置 `done = true` 或终态 `status`（`success`、`failed`、`cancel`）后默认保留 3,000 ms，可用 `clear_after_ms` 调整。终态警告和错误另发一次通知。
- `ui.status(opts?)` 返回单行最近进度，空间足够时附加其他条目数量 `(+N)`，默认上限 48 个显示格，空闲返回空串。拼接 `mini.statusline` 格式串时传 `escape_statusline = true` 只转义一次百分号。普通状态栏表达式直接使用原文。Devon 合并刷新请求并通过 `on_status_change` 和 `User DevonStatus` 通知变更。
- `ui.yank(text, opts?)` 默认向无名寄存器写入字符型原文。只有显式指定目标寄存器（如 `{ register = "+" }`）才直接写入相应剪贴板，不读取剪贴板。

---

## 6. 宿主与独立客户端集成约定（遵循主流开源 UI 插件惯例）

采用与主流 Neovim 模块化插件（如 `snacks.nvim`、`mini.nvim`）一致的**单一进程单例 + 零重复通道**模式：

1. **编辑器宿主侧（如 `azalea.nvim`）**：
   - `azalea.nvim` 的 `README`、`PRD`、`ROADMAP`、`CONTRIBUTING`（中英文配对）和 `AGENTS.md` 已采用 `poryatlas/devon.nvim` 作为 Core 的 Base UI 依赖，并将 `nui.nvim` 移至 Tier 3。`lazy-lock.json` 使用文首所列的完整提交 SHA。
   - 宿主启动时**仅调用一次 `require("devon").setup({ ... })`**，注入主题高亮令牌映射（例如深色真彩调色板与内置 `default` 回落）、图标风格、默认边框与状态栏进度刷新桥接；
   - 宿主独自管理全局 `vim.ui.input`（如 [`mini.input`](https://github.com/nvim-mini/mini.nvim/blob/1345d191bb3da9c7b0e977f4387c5761f9bff68d/lua/mini/input.lua#L578-L585)）、全局 `vim.ui.select`（如 [`fzf-lua` `ui_select`](https://github.com/ibhagwan/fzf-lua/blob/a3b5e6bebcc604d0286fffa1c4eb05b066a2a198/lua/fzf-lua/providers/ui_select.lua#L190-L212)）及原有全局交互注册开关。
2. **独立外部工具客户端侧**：
   - 插件规格只需声明唯一 UI 依赖 `dependencies = { "poryatlas/devon.nvim" }`；
   - 客户端代码**直接 `require("devon")`** 并使用其控件与样式，**禁止调用 `devon.setup()`** 以免覆盖宿主全局主题；
   - 客户端在初始化时通过 `devon.api_level` 与 `devon.has(...)` 检查所需能力，若不满足则输出明确升级提示而不崩溃；
   - 多客户端状态栏进度通过带命名空间的 `key` 隔离（如 `"<client>:probe"`、`"<client>:sync"`），无需宿主为每个客户端逐一注入组件工厂函数。

宿主示例使用精简的主题链接。正式接入时，启动和健康检查共用 [Azalea 兼容性检查](../specs/001-v01-foundation/contracts/base-ui-api.md)及其能力列表。

```lua
local ok, devon = pcall(require, "devon")
local features = { "layout", "tree", "table", "log", "prompt", "confirm", "actions", "status", "buf" }
if not ok or type(devon) ~= "table" or type(devon.api_level) ~= "number"
  or devon.api_level < 1 or type(devon.has) ~= "function" then
  vim.notify("Restore the pinned poryatlas/devon.nvim (API level 1 or higher).", vim.log.levels.ERROR)
  return
end
for _, name in ipairs(features) do
  if not devon.has(name) then
    vim.notify("Restore the pinned devon.nvim commit. Missing " .. name, vim.log.levels.ERROR)
    return
  end
end
devon.setup({
  border = "rounded",
  help_key = "g?",
  icons = { preset = "ascii" },
  highlights = { DevonAccent = "Special" },
  on_status_change = function() vim.cmd.redrawstatus() end,
})
```

独立客户端按需检查自己使用的能力。下面的示例只发布进度，在没有 Azalea 的环境中也能执行。

```lua
local ok, devon = pcall(require, "devon")
if not ok or type(devon) ~= "table" or type(devon.api_level) ~= "number"
  or devon.api_level < 1 or type(devon.has) ~= "function" or not devon.has("status") then
  vim.notify("Install devon.nvim with API level 1 or higher and status support.", vim.log.levels.ERROR)
  return
end
devon.notify("Ready", vim.log.levels.INFO, { key = "client:probe", done = true })
```

---

## 7. 命名说明（`devon.nvim`）

- **仓库与模块名**：`devon.nvim` · `require("devon")`
- **命名寓意**：取自宝可梦丰缘地区的精密仪器制造商 **Devon Corp.（得文制造）**——以克制、可靠、可组合的原生工程原语（窗口、布局、表格、树、日志、过滤框与确认流）服务多类终端控制前端；5 字母小写 ASCII 简短干练，对外阅读像经典工程库、对同好保留清晰彩蛋。
- **重名核查（2026-12-02）**：已核查 GitHub 公开仓库索引，未发现同名 `.nvim` 插件冲突。
