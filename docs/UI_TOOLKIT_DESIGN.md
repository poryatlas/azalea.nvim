# `devon.nvim` — 独立原生 Neovim UI 组件库需求与接口期待文档

> **文档归属与用途**：本文档归属于 `azalea.nvim` 仓库，作为下游消费方（`azalea.nvim` 编辑器宿主、外部守护进程/配置控制类前端与差异评审工作台类前端）对独立原生 Neovim UI 组件库 **`devon.nvim`**（`require("devon")`）的**顶层需求、功能范畴与通用接口期待说明书**。未来新建独立仓库 `devon.nvim` 时，将以本文档作为需求与接口参考构建其正式设计与实现；本文档聚焦需求与行为契约，不规定 `devon.nvim` 的内部版本分期、发布节奏或测试验收矩阵。

---

## 1. 背景、定位与核心边界

### 1.1 为什么要独立建设原生 UI 组件库

编辑器宿主与多类面向 CLI / 守护进程 / 配置控制面 / 代码评审的 Neovim 前端，共同需要一套风格统一、纯键盘友好、行为可预测的轻量 UI 底座（窗口与布局、稳定 ID 树、多语言表格、流式日志、实时过滤框、带预览确认弹窗、多行批注输入与状态栏进度反馈）。经调研社区既有方案，直接绑定传统第三方 UI 包装库存在三类长期摩擦：

1. **上游维护滞后与回归冻结风险**：例如 [`MunifTanjim/nui.nvim`](https://github.com/MunifTanjim/nui.nvim) 自 `0.4.0` 后转为低频维护，主干引入的树行号回归（[`#421`](https://github.com/MunifTanjim/nui.nvim/issues/421)，修复 [`#422`](https://github.com/MunifTanjim/nui.nvim/pull/422) 截至 2026-12-02 仍未合入）迫使消费方停留在旧版本，无法同时获得后续边框与窗口保护修复。
2. **多字节文本、输入文本锁与全局选项冲突**：部分现成表格组件在 CJK、组合音标与 emoji 局部更新时错位并损坏边框；部分输入框在 `on_lines` 文本锁（textlock）内同步回调 `on_change` 导致跨缓冲写入触发 `E565`（参见 [`nui.nvim` `input/init.lua`](https://github.com/MunifTanjim/nui.nvim/blob/f535005e6ad1016383f24e39559833759453564e/lua/nui/input/init.lua#L82-L93) 与 Neovim [textlock 文档](https://github.com/neovim/neovim/blob/v0.11.0/runtime/doc/api.txt#L367-L377)）；另有部分组件在快速连打时丢字，或修改全局 `mousemoveevent`、残留全局 `vim.on_key`。
3. **跨项目独立演进与复用需求**：将 UI 底座抽离为独立插件仓库 `devon.nvim` 后，`azalea.nvim` 与多个独立外部工具前端只需以常规插件方式声明依赖，既能统一交互体验与视觉语义，又避免让外部工具反向耦合任何特定编辑器配置。

### 1.2 最低 Neovim 版本要求（`>= 0.11.0`）

`devon.nvim` 的最低运行版本要求为 **Neovim `>= 0.11.0`**（参考运行环境覆盖 `0.11.x` 与 `0.12.x`，如 `0.11.2`、`0.12.0`、`0.12.6`）：

- **告别旧版本兼容包袱**：可直接依赖 `0.11+` 稳定的 `vim.hl`、新版 `vim.validate`、`vim.str_utfindex` / `vim.str_byteindex`、`extmark` 的 `hl_group` 数组、原生 `nvim_open_win`（`split`、`title`、`footer`、`hide`）、`winfixbuf`、`vim.system` 以及原生 `'winborder'` 语义，无需维护 `0.10` 兼容层。
- **全局 `'winborder'` 隔离原则**：虽然 `0.11+` 引入了全局 `'winborder'`（参见 [Neovim 0.11 `'winborder'`](https://github.com/neovim/neovim/blob/v0.11.0/runtime/doc/options.txt#L7153-L7165)），但部分第三方插件的全屏遮罩浮窗（如 [`lazy.nvim` `lazy_backdrop`](https://github.com/folke/lazy.nvim/blob/v11.17.5/lua/lazy/view/float.lua#L143)）未显式设置 `border = "none"`，全局设为非空会导致遮罩缩框。因此 `devon.nvim` **绝不修改全局 `vim.o.winborder`**，同时为自身创建的**每一个浮窗显式传入 `border`**（可见浮窗使用配置边框，结构透明浮窗显式传 `"none"`）。当浮窗 `border == "none"` 时，`title`/`footer` 不可见，须自动回落至 `winbar` 显示标题与提示。
- **可移植事件写法**：缓冲局部自动命令一律使用 `buffer` 字段（而非仅更高版本支持的 `buf` 别名），且 `buffer` 绝不与 `pattern` 混用。
- **Unicode 与显示格宽纪律**：布局列宽与截断严格依据当前运行态 Neovim 的 `strdisplaywidth()`，高亮与行内局部编辑严格依据最终文本行的 UTF-8 字节偏移，始终保留原始字节。

### 1.3 核心约束与显式非目标

**必须遵守的硬性约束**：
- **零运行时外部依赖与惰性初始化**：仅依赖 Neovim 内置 Lua / Vim API，不依赖任何第三方库或特定插件管理器；仓库不提供 `plugin/` 目录，确保仅加载或 `require("devon")` 时零副作用。若调用方未显式调用 `setup()`，则在**首次调用任一会产生高亮的公共 API（如创建控件、渲染，或调用 `kv.format` / `text.compile`）时**惰性定义 `default = true` 的 `Devon*` 高亮组并注册 `ColorScheme` augroup。
- **纯键盘 SSH 优先与剪贴板隔离**：全程在 `mouse = ""` 下完整可用；零空闲重绘、控制 SSH 输出字节开销；`devon.nvim` 不修改用户的 `'clipboard'` 选项，自身**永不隐式写入或查询 `+/*`**；底层原始值的显式复制统一经 `ui.yank()` 完成。
- **零全局 UI 劫持、可清理事件与离线安全**：不发起网络 I/O、不修改全局 `vim.o.mouse` / `vim.o.winborder`、不覆写全局 `vim.ui.input` / `vim.ui.select` / `vim.notify`、不绑定 `<leader>` 键位。
  - **自动命令边界**：唯一常驻的全局自动命令组是惰性创建的 `ColorScheme` augroup（用于在 `:hi clear` 后重连 `Devon*` 高亮组）；其余 `VimResized`、`WinClosed`、`TabClosed`、`VimLeavePre` 均按实例创建，并随 `destroy()` 立即销毁。
  - **定时器边界**：不启动后台轮询定时器；仅允许由显式交互/数据事件触发且随清理释放的一次性定时器（如 `on_status_change` 节流、`prompt` 的 `debounce_ms`、日志 `flush_ms`、进度 `clear_after_ms`、`confirm` 的 `arm_delay_ms`）。
- **仅借鉴行为模式，不复制第三方源码**：本文引用的开源项目包含 MIT 与 Apache-2.0 等不同许可证，均仅作为交互与架构经验参考，`devon.nvim` 须以洁净室方式独立实现并采用明确开源许可证（建议 MIT）。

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
| **P3** | **显式缓冲所有权与幂等拆卸** | [`snacks.nvim` `win.lua`](https://github.com/folke/snacks.nvim/blob/882c996cf28183f4d63640de0b4c02ec886d01f2/lua/snacks/win.lua#L541-L581) · [`codediff.nvim` `ui/lib/split.lua`](https://github.com/esmuellert/codediff.nvim/blob/d72a1ece94826ca3e46744b5d76b44306038ff7c/lua/codediff/ui/lib/split.lua#L56-L106) | 严格区分**自有 scratch 缓冲**（`buflisted=false`, `buftype="nofile"`, `bufhidden="hide"`, `swapfile=false`, `modifiable=false`，命名空间化 `filetype="devon_<role>"` 与唯一缓冲名 `devon://...#n` 防 `E95`）与**借入缓冲**（销毁时仅清本组件命名空间下的 `extmarks`、映射与 `autocmd`，绝不删除借入缓冲或破坏外部标记）。清晰区分 `hide()`、`show()` 与幂等 `destroy()`。 |
| **P4** | **生产者取消、代次守卫与 fast-event 安全** | [`grug-far.nvim` `tasks.lua`](https://github.com/MagicDuck/grug-far.nvim/blob/91b7e58b6ffc6ddad5acb7a7c1df21257724449e/lua/grug-far/tasks.lua#L84-L123) | 独立刷新/过滤持有递增 `generation` 与取消钩子；**所有公共变更 API 在 `vim.in_fast_event()` 上下文下自动 `vim.schedule`**，并在调度入口复检 `generation`、挂载态与目标句柄有效性，安全对接 `vim.system` / `vim.uv` 回调。 |
| **P5** | **流式批量刷写与阅读位置保护** | [`grug-far.nvim` 更新队列](https://github.com/MagicDuck/grug-far.nvim/blob/91b7e58b6ffc6ddad5acb7a7c1df21257724449e/lua/grug-far/actions/search.lua#L133-L158) · [`kubectl.nvim` 日志会话](https://github.com/ramilito/kubectl.nvim/blob/e60cadd8845cced40b9feb1f996faf576a5f6ea8/lua/kubectl/views/logs/session.lua#L139-L185) | 日志缓冲设 `undolevels = -1` 防撤销历史无限增长；内置半行拼接、有界批量刷写与顶部裁剪（裁剪时同步修正读者光标与 `topline`）；按窗口判断是否处于末尾，仅开启跟随且位于末尾时自动滚底。 |
| **P6** | **单根布局接管缩放、内外部关闭分离与焦点保护** | [`snacks.nvim` `layout.lua`](https://github.com/folke/snacks.nvim/blob/882c996cf28183f4d63640de0b4c02ec886d01f2/lua/snacks/layout.lua#L112-L164) | 每个已挂载控制台仅注册一个可销毁 `augroup` 监听全局 `VimResized`。严格区分**布局内部重排/隐藏**与**外部关闭（`q`/`:close`/`:only`/`:tabclose`）**，防止窄屏切单窗时误触发全布局拆卸或误取消已打开的过滤框。 |
| **P7** | **输入框单一完成路径与防文本锁** | [`snacks.nvim` `input.lua`](https://github.com/folke/snacks.nvim/blob/882c996cf28183f4d63640de0b4c02ec886d01f2/lua/snacks/input.lua#L122-L135) · [反例：`nui.nvim` `input`](https://github.com/MunifTanjim/nui.nvim/blob/f535005e6ad1016383f24e39559833759453564e/lua/nui/input/init.lua#L82-L93) | 过滤框监听 `TextChangedI`/`TextChanged`/`TextChangedP`，单待发合并去重后经 `vim.schedule` 派发 `on_change`；普通非 `expr` `<CR>` 直接读取当前缓冲全部文本（含多行粘贴归一）避免快打丢字；严格按 `stopinsert → 关闭窗口 → 恢复焦点 → done` 顺序且仅回调一次。 |
| **P8** | **单一动作表驱动映射、页脚 / `winbar` 与 `g?` 速查** | [`snacks.nvim` 页脚生成](https://github.com/folke/snacks.nvim/blob/882c996cf28183f4d63640de0b4c02ec886d01f2/lua/snacks/win.lua#L843-L861) · [`mason.nvim` 头部组件](https://github.com/mason-org/mason.nvim/blob/2a6940af80375532e5e9e7c1f2fc6319a1b7a69d/lua/mason/ui/components/header.lua#L23-L31) | 缓冲局部动作在一张动作表中声明一次，自动完成键位绑定、浮窗 `footer`（分屏或无边框浮窗自动改用 **`winbar`**，绝不占用缓冲首行污染 `/` 或 `id -> row`）与默认 **`g?`** 呼出的快捷键速查浮窗（不覆盖原生反向搜索 `?`，且允许覆写；在借入可编辑代码缓冲中默认不自动绑定 `g?`，防止遮蔽原生 `g?`/`g??` 操作符）。 |

### 2.2 明确禁止的反模式

1. **禁止用虚拟文本覆盖空行承载数据内容**（破坏 `/`、`yy` 与视觉选择）。
2. **禁止在 `on_lines` 回调中同步调用用户 `on_change`**（跨缓冲写入触发 textlock `E565`）。
3. **禁止用 `on_change` 缓存值充当 `<CR>` 提交值**（SSH 粘包与快打合并时必然丢字）。
4. **禁止在分屏提示栏中修改缓冲首行**（污染搜索、复制与行号映射，并破坏借入缓冲；必须使用 `winbar`）。
5. **禁止把非原生嵌套配置直接透传给 `nvim_open_win()`，或将 `border`/`title`/`footer` 传入分屏配置**。

---

## 3. 四类消费场景与顶层需求抽象

本文档覆盖 **1 类编辑器宿主（场景 A）+ 2 类外部控制面前端（场景 B/C）+ 1 类差异评审工作台前端（场景 D）**，共四类领域无关消费场景：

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
    DATA["基础数据视图：table · tree · log · kv"]
    INPUT["交互与决策：prompt · confirm（含预览确认）· select · composer"]
  end

  subgraph L1["Layer 1 · 窗口与布局编排层"]
    WIN["popup · split · layout（2–3 窗格宽窄响应式）"]
    CHROME["tabs（视图切换）· help（动作表 + winbar/footer + g? 速查）"]
  end

  subgraph L0["Layer 0 · 渲染与生命周期内核"]
    THEME["theme · 语义高亮令牌与 ColorScheme 重连"]
    STYLE["style · popup_opts / split_opts 原生配置构造"]
    TEXT["text · 片段行编译 / strdisplaywidth / UTF-8 字节区间"]
    BUF["buf · 自有/借入缓冲卫生与命名空间隔离"]
    GUARD["guard · generation 代次守卫、fast-event 调度与幂等拆卸"]
  end

  L3 --> L0
  L2 --> L1
  L2 --> L0
  L1 --> L0
```

### 4.2 能力分层清单（按需求紧迫度归类）

1. **基础必备能力（满足编辑器宿主基础 UI 与最小多窗格控制台）**：
   - `setup` / `api_level` / `has` / `close_all` / `:checkhealth devon`、`theme`、`style`（`popup_opts` / `split_opts`）、`text`、`buf`、`guard`、`yank`
   - `popup`、`split`、`layout`（两窗格响应式 + 窄屏单窗切换 + 内外部关闭分离）、`help`（单动作表 + `footer`/`winbar` + 默认 `g?` 速查）
   - `table`（多语言、稳定 ID、`update_cell`、三态 `set_state`、`on_cursor`）、`tree`（稳定 ID、展开持久化、祖先回退、三态 `set_state`）、`log`（有界追加、尾随保护、ANSI/`\r` 剥离、`undolevels=-1`）、`prompt`（单行实时过滤、无 textlock、无快打丢字、立即可取消）、`confirm`（Cancel 默认、支持绑定记录失效自动取消）、`notify`/`status`/`status_items`
2. **进阶控制台能力（满足多视图守护进程与分层配置控制面）**：
   - `layout` 三窗格编排、`tabs` 键盘视图切换头栏
   - `tree:update_node(id, patch)`、树表混合右对齐真实文本列、懒展开 `on_expand(id, done)`
   - `table` / `tree` 排序、过滤与多选批量动作（`toggle_mark`、`marked_ids`、`ids_in_range`、Visual `mode = "x"`）
   - `kv` 结构化摘要与状态徽标格式化、`select` 控制台局部轻量选择器、`log` 暂停/恢复与未读/截断提示
   - `confirm` 扩展：附带可滚动只读差异/计划预览窗格、`<C-d>/<C-u>` 滚动、`mark_stale(reason)`、`on_regenerate`（`r`）及可选防误触（`arm_delay_ms` / `require_text`）
3. **差异评审工作台能力（满足交互式代码差异批注前端）**：
   - 多行 `composer` 浮窗（草稿跨窗格保留、`VimLeavePre` 同步持久化回调、三态退出：`submitted` / `cancelled` / `closed`）
   - 批注锚定导航（跳前写 `m'`）与借入文件缓冲上的非侵入式命名空间装饰（不修改 `diff`/`scrollbind`）

### 4.3 目标仓库参考结构（不含 `plugin/`）

```text
devon.nvim/
├── lua/devon/
│   ├── init.lua          # 单例入口：setup / api_level / has / 惰性子模块导出
│   ├── health.lua        # :checkhealth devon（版本、依赖隔离与配置诊断）
│   ├── types.lua         # 完整 LuaCATS ---@class 公共类型定义
│   ├── theme.lua         # Layer 0：default=true 的 Devon* 高亮组 + 惰性 ColorScheme augroup
│   ├── style.lua         # Layer 0：popup_opts / split_opts 合法原生配置与基线选项
│   ├── text.lua          # Layer 0：片段行编译、strdisplaywidth 对齐、安全截断与字节区间
│   ├── buf.lua           # Layer 0：scratch/borrowed 缓冲卫生、命名空间隔离与 yank()
│   ├── guard.lua         # Layer 0：generation、cancel 链、in_fast_event 自动调度
│   ├── popup.lua         # Layer 1：原生浮窗句柄
│   ├── split.lua         # Layer 1：原生分屏句柄（winfixbuf、基线选项重施）
│   ├── layout.lua        # Layer 1：响应式多窗格布局、内外部关闭分离、pane_rebind
│   ├── help.lua          # Layer 1：动作表 -> 映射绑定、footer/winbar 与 g? 速查
│   ├── tabs.lua          # Layer 1：键盘视图切换头栏
│   ├── table.lua         # Layer 2：多语言稳定 ID 数据表
│   ├── tree.lua          # Layer 2：稳定 ID 折叠树 / 树表混合视图
│   ├── log.lua           # Layer 2：有界流式日志缓冲
│   ├── kv.lua            # Layer 2：结构化摘要与文本徽标格式化器
│   ├── prompt.lua        # Layer 2：单行实时过滤框
│   ├── confirm.lua       # Layer 2：默认取消确认与预览确认
│   ├── select.lua        # Layer 2：控制台局部选择器
│   ├── composer.lua      # Layer 2：多行批注编辑器
│   └── status.lua        # Layer 3：并发多 key 进度槽、User DevonStatus 与 notify 委托
└── doc/devon.txt         # Neovim :help 文档
```

---

## 5. 通用数据结构与接口需求契约

> 以下为 `devon.nvim` 的**公共数据结构与接口需求候选契约**；具体实现时应以完整 LuaCATS（`---@class`）注解固化类型，并通过 `devon.api_level` 与 `devon.has(feature)` 向下游暴露演进能力。以下示例中统一约定 `local ui = require("devon")`。

### 5.1 核心共享类型约定

```lua
---@alias DevonFragment string | { [1]: string, [2]?: string } -- { text, hl_group? }
---@alias DevonCellSpec string | { text: string, hl?: string }
---@alias DevonStateKind "ready" | "loading" | "empty" | "error"
---@alias DevonOwnerRef { layout: table, pane: string }

---@class DevonColumnSpec
---@field id string
---@field title string
---@field width? integer          -- 固定显示格宽；省略时自动计算并受 max_width 约束
---@field max_width? integer      -- 自动列宽上限
---@field align? "left" | "right" -- 默认 "left"

---@class DevonRowSpec
---@field id string                        -- 表内唯一稳定后端 ID（重复报错）
---@field cells table<string, DevonCellSpec>
---@field hl? string                       -- 可选整行默认语义高亮
---@field group? string                    -- 可选逻辑分组标识

---@class DevonTreeNode
---@field id string               -- 整棵树唯一稳定 ID（同一实体跨分组时推荐 "group/node"）
---@field label string            -- 主显示文本
---@field children? DevonTreeNode[]
---@field has_children? boolean   -- 配合 on_expand 支持懒加载子节点
---@field expanded? boolean       -- 仅首次出现时的初始展开态（默认 false）
---@field columns? table<string, DevonCellSpec> -- 可选右对齐附加列（写入真实文本，重排时对齐）
---@field hl? string
---@field data? any               -- 调用方透传载荷，devon 不解释

---@class DevonTreeNodePatch
---@field label? string
---@field columns? table<string, DevonCellSpec>
---@field hl? string
---@field data? any

---@class DevonActionSpec
---@field key string
---@field mode? string | string[] -- 默认 "n"；批量动作可声明 "x"
---@field desc string
---@field fn fun(ctx: { id?: string, ids?: string[], pane?: string, bufnr: integer, winid: integer })
---@field nowait? boolean         -- 默认 true
---@field visible? boolean        -- 是否在紧凑 footer/winbar 中展示，默认 true

---@class DevonWinOpts
---@field role? "panel" | "detail" | "prompt" | "confirm" | "select" | "help" | "composer" -- 浮窗角色
---@field position? "left" | "right" | "above" | "below" -- 分屏方向
---@field bufnr? integer          -- 省略时创建并持有 scratch 缓冲
---@field title? string
---@field width? integer
---@field height? integer
---@field enter? boolean          -- 打开时是否聚焦，默认 true
---@field border? string | table  -- 仅浮窗有效
---@field owner? DevonOwnerRef
---@field owner_win? integer
---@field on_close? fun()

---@class DevonPaneSpec
---@field name string
---@field kind? "primary" | "detail" | "log" | "custom"
---@field size? number | integer  -- 小于 1 为比例（如 0.4），>= 1 为固定列/行数
---@field bufnr? integer          -- 省略时由布局创建并持有 scratch 缓冲
---@field title? string
---@field actions? DevonActionSpec[]

---@class DevonLayoutSpec
---@field mode "float" | "split"
---@field panes DevonPaneSpec[]
---@field min_side_by_side_cols? integer -- 默认 96
---@field min_cols? integer              -- 默认 60
---@field min_lines? integer             -- 默认 20
---@field close_keys? string[]           -- 默认 { "q" }
---@field on_pane_rebind? fun(pane: string, winid: integer)
---@field on_close? fun()

---@class DevonPromptOpts
---@field prompt? string
---@field default? string
---@field owner? DevonOwnerRef
---@field owner_win? integer
---@field on_change? fun(val: string)
---@field debounce_ms? integer
---@field esc_behavior? "cancel" | "normal" -- 默认 "cancel"
---@field title? string
---@field width? integer

---@class DevonConfirmPreview
---@field lines? string[]
---@field bufnr? integer
---@field filetype? string        -- 例如 "diff"

---@class DevonConfirmOpts
---@field title string
---@field message? string
---@field confirm_label? string
---@field cancel_label? string
---@field owner? DevonOwnerRef
---@field owner_win? integer
---@field bind? { widget: table, id: string } -- 绑定记录在刷新中消失时自动触发 done(false)
---@field preview? DevonConfirmPreview
---@field arm_delay_ms? integer   -- 可选防误按延迟
---@field require_text? string    -- 可选危险操作确认词
---@field on_regenerate? fun(handle: table)

---@class DevonStatusItem
---@field key string
---@field text string
---@field level integer
---@field done boolean
---@field updated_at integer      -- 单调时间戳（ms）

---@class DevonKvItem
---@field label string
---@field value string | DevonFragment[]
---@field badge? { text: string, hl?: string } -- 文本+颜色双编码徽标，如 { text = "[stale]", hl = "DevonStale" }

---@class DevonSelectItem
---@field id string
---@field label string | DevonFragment[]
---@field desc? string
---@field disabled? boolean

---@class DevonTabSpec
---@field id string
---@field label string
---@field key? string

---@class DevonComposerOpts
---@field title? string
---@field default? string
---@field anchor? { id?: string, path?: string, side?: "old" | "new", start_line?: integer, end_line?: integer }
---@field owner? DevonOwnerRef
---@field owner_win? integer
---@field on_persist? fun(text: string) -- 切换窗格或 VimLeavePre 时同步保存草稿，不触发 done
```

### 5.2 初始化、主题令牌与能力协商

- **`ui.api_level`（正整数）** 与 **`ui.has(feature: string) -> boolean`**
  - 供独立客户端在启动时检查所需特性（如 `ui.has("tree.update_node")`、`ui.has("confirm.preview")`），不满足时给出清晰可执行的升级/降级提示。
- **`ui.setup(opts?) -> nil`**
  - 幂等，仅推荐由编辑器宿主在初始化时调用一次；未调用 `setup()` 时，在首次调用任一会产生高亮的公共 API（如创建控件、渲染，或调用 `kv.format` / `text.compile`）时自动惰性初始化默认配置与高亮组。
  - 可配置项：
    - `border`：默认 `"rounded"`；
    - `help_key`：默认 `"g?"`（不覆盖原生反向搜索 `?`）；
    - `icons`：默认纯 ASCII（如折叠 `>`/`v`、溢出 `>`、选中 `*`），允许覆写为 Nerd Font 符号；
    - `highlights`：语义高亮组覆写表。所有实际注册的高亮组均使用 **`Devon` 前缀**——`DevonNormal`、`DevonBorder`、`DevonTitle`、`DevonFooter`、`DevonCursorLine`、`DevonHeader`、`DevonAccent`、`DevonOk`、`DevonWarn`、`DevonError`、`DevonInfo`、`DevonMuted`、`DevonStale`、`DevonUnknown`、`DevonEstimated`、`DevonMark`——默认均以 `default = true` 链接到 Neovim 标准高亮组，保证真彩深色主题与内置 `default` 均清晰可读，并在惰性 `ColorScheme` augroup 内自动重连。**任何状态徽标必须使用“文本 + 颜色”双编码**（如 `[stale]`、`[unknown]`、`[est]`），绝不单靠颜色传递语义；
    - `notify_sink`：可选一次性通知回调；未配置时**在每次调用时动态解析当前 `vim.notify`**（避免因宿主后续替换通知后端而失效）；
    - `on_status_change`：可选状态栏刷新回调（内置节流，如至多每 100 ms 触发一次）。

### 5.3 样式构造、窗口层级与窗口卫生

- **`ui.style.popup_opts(role, opts?) -> { fits: boolean, win_config: table, win_opts: table }`**
  - `role` 取值 `"panel" | "detail" | "prompt" | "confirm" | "select" | "help" | "composer"`。
  - 每次返回全新深拷贝；`win_config` 包含默认居中计算的合法原生几何字段（`relative = "editor"` 及 `width`/`height`/`row`/`col`，扣除 `cmdheight` [含 `0`]、`laststatus`、`showtabline` 及有边框时的 `2` 列/`2` 行边框占格，并支持 `opts` 覆写）。若扣除后可用内容宽或高 `< 1`，返回 `fits = false`（调用方与 `popup.new` 在 `fits == false` 时不得调用 `nvim_open_win`）；当 `fits == true` 时，`win_config` 可直接传入 `nvim_open_win()`。
  - 始终显式写入 `border`（结构透明浮窗显式 `"none"`）；固定合理的 `zindex` 层级序：**`layout < prompt < confirm / select < help`**（`composer` 高于 `layout`）。
- **`ui.style.split_opts(position, opts?) -> { win_config: table, win_opts: table }`**
  - `position` 取值 `"left" | "right" | "above" | "below"`；`win_config` 绝不含 `border`/`title`/`footer`。
  - `win_opts` 定义显式基线选项（`winfixbuf = true`、`winhighlight`、`wrap`、`cursorline`、`number = false`、`relativenumber = false`、`signcolumn = "no"`、`foldcolumn = "0"`、`statuscolumn = ""`、`list = false`、`spell = false`、`winbar = ""`），防止继承来源窗口选项。当 `devon` 自身需要切换该窗口的缓冲时，必须严格按 **临时 `winfixbuf = false` → `nvim_win_set_buf` → 恢复 `winfixbuf = true` → 重新施加基线 `win_opts` → 通知已挂载的 `help`/`tabs` 回写其 `winbar`** 执行，避免触发 `E1513` 或冲掉提示栏。
- **`ui.text.compile(fragments: DevonFragment[]) -> { text: string, spans: table[] }`**
  - 将片段序列编译为单行真实 UTF-8 字符串及其 `[start_byte, end_byte)` 高亮区间（Layer 0 公共编译原语，供自定义详情缓冲及上层控件复用）。

### 5.4 窗口句柄、响应式布局、视图头与帮助绑定

- **`ui.popup.new(opts: DevonWinOpts)` / `ui.split.new(opts: DevonWinOpts)`**
  - 提供 `open()`、`hide()`、`show()`、`update(cfg)`、`focus()`、`is_open()`、`bufnr()`、`winid()`、`destroy()`（全部幂等）。
  - 浮窗与分屏模式之间若需切换，采用重建窗口而非直接通过 `nvim_win_set_config` 跨类型转换，确保行为稳定。
  - 与 `:mksession` 协作：自有 `nofile` 窗格不应被持久会话还原成空废窗，暴露 `ui.close_all()` 供宿主在保存会话前拆卸。
- **`ui.layout.new(spec: DevonLayoutSpec)`**
  - **窄终端分级退化**：宽度 `< min_side_by_side_cols` 时切入单窗格切换模式（保留 `switch_pane(name)` / `cycle_pane()`，不重建数据缓冲）；终端极端狭窄（`< min_cols` 或 `< min_lines`）时退化为全屏单窗、页脚压缩为 `g? help`、标题按 `strdisplaywidth` 截断。
  - **内外部关闭严格分离（关键契约）**：
    - 布局内部因重排/隐藏而关闭或重建窗格窗口前，必须置 `closing_internal = true` 使 `WinClosed` 忽略该事件，并在窗口句柄更新后向关联控件派发 `pane_rebind(pane_name, new_winid)`，确保聚焦在过滤框时触发窄屏重排**绝不误拆控制台或误取消过滤框**；
    - 外部关闭（`q`、`:close`、`:only`、`:tabclose`）经 `vim.schedule` 执行幂等整组拆卸，显式关闭全部兄弟窗格（不依赖嵌套 `WinClosed`）；若即将关闭当前标签页最后一个窗口，先补一个空白窗口避免 `E444`；**仅当被关闭窗口是当前聚焦窗口时才恢复来源焦点**（关闭后台窗格绝不抢焦点）。
- **`ui.tabs.new({ tabs: DevonTabSpec[], active?: string, on_switch: fun(id: string) })`**
  - 提供纯键盘视图切换（快捷键/数字或循环切换）、`:set_active(id)`、`:render_fragments() -> DevonFragment[]` 与 `:render_winbar() -> string`，供控制台顶部 `winbar` 或标题栏复用。
- **`ui.help.attach(bufnr, actions: DevonActionSpec[], opts?) -> detach`**
  - 同一动作表出现重复 `(mode, key)` 立即报错；借入缓冲上被覆盖的原有映射通过 `maparg`/`mapset` 暂存，并记录被改写的窗口 `winbar`，在 `detach()` 时一并无损还原。
  - 浮窗有边框时自动写入紧凑 `footer`；分屏或 `border == "none"` 的浮窗改写 **`winbar`**；自有控制台缓冲默认按 `help_key`（`g?`）打开/关闭纯键盘速查浮窗，借入的可编辑代码缓冲默认不自动绑定 `help_key`（仅在显式配置开启时绑定）。

### 5.5 数据视图与交互控件契约

- **通用约定（`table` / `tree` / `log`）**：
  - 所有变更 API 满足 `vim.in_fast_event()` 自动调度与代次校验；
  - 统一提供 `:set_state(state: DevonStateKind, message?: string)`，以真实文本 + 语义高亮展示 `loading` / `empty` / `error` 状态行（不绑定任何 `item_id`）；
  - `table` 与 `tree` 统一支持合并去重后的 `on_cursor(id | nil)` 回调（驱动详情窗跟随）与 `winsaveview()` 视口偏移保持，以及多选批量接口 `:toggle_mark(id)`、`:marked_ids() -> string[]`、`:ids_in_range(l1, l2) -> string[]`（`l1`/`l2` 为 **1-based 闭区间**行号）；在 Visual 动作（`mode = "x"`）触发时，由映射执行瞬间用 `line("v")` 与 `line(".")` 计算选区并填充 `ctx.ids`（不依赖尚未更新的 `'<`/`'>`），Normal 模式下若存在已标记项则回落填充 `marked_ids()`。
- **`ui.table.new({ columns: DevonColumnSpec[], bufnr?, name?, header?: boolean | fun(cols: DevonColumnSpec[]): DevonFragment[], on_cursor? })`**
  - 方法：`:render(rows: DevonRowSpec[])`、`:update_cell(id, col_id, cell: DevonCellSpec, opts?)`、`:current_id(winid?)`、`:select_by_id(id)`、`:set_state(...)`、`:toggle_mark(id)`、`:marked_ids()`、`:ids_in_range(l1, l2)`、`:bufnr()`、`:destroy()`。
  - 重复行 `id` 立即报错；单元格内制表符与换行规范化为单行；列宽自动计算受 `max_width` 限制，超出时在显示格边界截断并附截断标记（ASCII `>`，明确约定**全文在详情窗内供完整搜索与复制**）；`update_cell` 默认在当前列宽内局部重编译该行所有字节区间而不触发整表重排（仅显式 `relayout = true` 或 `:render()` 重排）；选中行消失时回落至最近有效相邻行；借入缓冲默认采用与窗口宽度无关的列宽策略。
  - **性能期待**：500 行两列常规刷新应维持亚毫秒到低毫秒级（以原生文本缓冲为基线，支持按行差分避免无谓全量重写）。
- **`ui.tree.new({ bufnr?, indent?, columns?: DevonColumnSpec[], format_node?: fun(node: DevonTreeNode, state: { depth: integer, expanded: boolean, marked: boolean }): DevonFragment[], on_expand?: fun(id: string, done: fun(children?: DevonTreeNode[], err?: string)), on_cursor? })`**
  - 方法：`:render(nodes: DevonTreeNode[])`、`:update_node(id: string, patch: DevonTreeNodePatch)`、`:toggle(id?)`、`:expand(id)`、`:collapse(id)`、`:current_id(winid?)`、`:select_by_id(id)`、`:set_state(...)`、`:toggle_mark(id)`、`:marked_ids()`、`:ids_in_range(l1, l2)`、`:bufnr()`、`:destroy()`。
  - 重复 `id` 立即报错；新节点默认折叠（除非 `expanded = true`）；已删除节点自动从展开集合清理；选中子节点被折叠隐藏时焦点回退至其最近可见祖先；`columns` 右对齐附加列按当前窗宽以 `strdisplaywidth` 渲染进**真实缓冲文本**（窗口缩放时重排），保证 `/` 搜索与 `yy` 有效；`on_expand(id, done)` 执行期间展示 loading 占位节点，并受代次守卫保护。
- **`ui.log.new({ bufnr?, max_lines?, follow?, flush_ms?, strip_ansi? })`**
  - 方法：`:append(chunks: string | string[])`、`:clear()`、`:set_follow(bool)`、`:pause()` / `:resume()`（暂停期间累计未读数与截断提示）、`:set_state(...)`、`:bufnr()`、`:destroy()`。
  - 默认剥离 ANSI 转义码与 `\r` 覆盖控制符；设置 `undolevels = -1`；`max_lines` 顶部裁剪时同步修正读者光标与 `topline`；`destroy()` 后静默忽略迟到追加。
- **`ui.kv.format(items: DevonKvItem[], opts?: { width?: integer, indent?: integer }) -> { lines: string[], spans: table[] }`**
  - 将结构化键值摘要、状态指标与文本+颜色双编码徽标编译为真实文本行及 UTF-8 字节高亮区间，可直接写入原生详情/摘要缓冲或与 `ui.text` 组合渲染，无需独立窗口类。
- **`ui.prompt(opts: DevonPromptOpts, done: fun(val: string | nil)) -> cancel`**
  - 立即返回 `cancel()`；缓冲固定 `filetype = "devon_prompt"`（便于宿主排除补全与自动配对插件）；同时监听 `TextChangedI`/`TextChanged`/`TextChangedP`；`on_change` 采用**单待发合并 + 同值去重**（避免 SSH 粘贴触发风暴），并支持可选 `debounce_ms`。
  - `default` 预填时以 `startinsert!` 将光标置于行尾且不触发初始 `on_change`；多行粘贴在提交前归一拼接为单行；保留纯空白原样提交（不隐式 trim）。
  - 键位明确分离：`i_<Esc>` 默认取消（可经 `esc_behavior = "normal"` 切回 Normal 模式）、`n_<Esc>` 与 `n_q` 取消、**显式映射 `i_<C-c>`**（因 `<C-c>` 不触发 `InsertLeave`）；绑定 `owner = { layout, pane }` 时监听 `pane_rebind` 跟随而不误取消。
  - 严格执行顺序：**`stopinsert → 关闭窗口 → 恢复有效焦点 → 恰好一次调用 done(val | nil)`**；支持在 `on_change` 中安全调用 `cancel()`，以及在 `done` 回调中打开新的 `prompt`。
- **`ui.confirm(opts: DevonConfirmOpts, done: fun(confirmed: boolean)) -> handle`**
  - 初始光标固定停在 Cancel；仅显式确认返回 `true`，其余路径（Cancel、`<Esc>`、`q`、外部关闭、`handle:cancel()`、或 `bind = { widget, id }` 所绑定记录在刷新中消失）均触发 `done(false)` 恰好一次。
  - 附带 `preview`（`lines` 或只读 `bufnr` + `filetype`，如 `"diff"`）时，焦点留在菜单即可用 `<C-d>/<C-u>` 滚动预览；`handle:mark_stale(reason)` 调用后立即禁用确认项并提示按 `r` 触发 `on_regenerate`（明确声明：UI 过期保护仅作体验防护，权威状态复核由后端执行期保证）。
- **`ui.select(items: DevonSelectItem[], opts?: { title?: string, owner?: DevonOwnerRef, owner_win?: integer }, done: fun(item: DevonSelectItem | nil, idx: integer | nil)) -> cancel`**
  - 面向控制台局部动作选择的纯键盘轻量浮窗列表（不劫持全局 `vim.ui.select`），支持 `j`/`k`/`<CR>`/`<Esc>`/`q`，禁用项不可选，回调恰好触发一次并恢复有效焦点。
- **`ui.composer(opts: DevonComposerOpts, done: fun(result: { status: "submitted" | "cancelled" | "closed", text?: string })) -> cancel`**
  - 多行批注/评论编辑浮窗；切换窗格或独立 Neovim 进程退出触发 `VimLeavePre` 时**仅同步调用 `opts.on_persist(text)` 保存草稿，绝不触发 `done`**；正常交互退出时明确区分 `{ status = "submitted", text = ... }`、`{ status = "cancelled" }` 与 `{ status = "closed" }`（未提交关闭）。

### 5.6 并发进度槽、通知委托与安全复制

- **`ui.notify(text, level?, opts?: { key?: string, done?: boolean, clear_after_ms?: integer }) -> nil`**、**`ui.status(opts?: { max_width?: integer, escape_statusline?: boolean }) -> string`**、**`ui.status_items() -> DevonStatusItem[]`**
  - 不带 `opts.key`：直接委托 `notify_sink`（运行时动态解析 `vim.notify`）。
  - 带 `opts.key`：维护按“最近更新（MRU）”排序的活跃表，单行槽位展示最近更新项并在多任务并发时附 `(+N)` 计数；某 key 收到 `done = true` 后展示终态 `clear_after_ms`（默认 `3000` ms，清理定时器须同时校验 `key` 与 `generation`）并自动回落到剩余最近活跃 key；若终态 `level >= vim.log.levels.WARN`，同时额外经 `notify_sink` 发送一条持久提示防止被后续进度冲掉。
  - `ui.status(opts?)` 清洗 `\r`/`\n` 并按 `max_width`（默认 `48` 格，可覆写）安全截断，空闲返回 `""`；传 `{ escape_statusline = true }` 时在状态栏边界精确将字面 `%` 转义为 `%%` 一次。每次槽位变化除触发节流后的 `on_status_change` 外，额外派发 `User DevonStatus` 事件以支持多监听者。
- **`ui.yank(text: string, opts?: { register?: string }) -> nil`**
  - 提供底层原始值复制辅助（解决原生 `yy` 复制整行带边框/填充文本的问题）；默认写入 `"` 寄存器（是否镜像到系统剪贴板遵循用户既有 `'clipboard'` 选项，`devon` 不干预），仅在用户显式指定（如 `register = "+"`）时直接写入系统剪贴板，绝不读取剪贴板。

---

## 6. 宿主与独立客户端集成约定（遵循主流开源 UI 插件惯例）

采用与主流 Neovim 模块化插件（如 `snacks.nvim`、`mini.nvim`）一致的**单一进程单例 + 零重复通道**模式：

1. **编辑器宿主侧（如 `azalea.nvim`）**：
   - `azalea.nvim` 的 `README`、`PRD`、`ROADMAP`、`CONTRIBUTING`（中英文配对）和 `AGENTS.md` 已采用 `poryatlas/devon.nvim` 作为 Core 的 Base UI 依赖，并将 `nui.nvim` 移至 Tier 3。待 `devon.nvim` 首次发布 `v0.1.0` 后，将标签解引用得到的提交 SHA 写入 `lazy-lock.json`。
   - 宿主启动时**仅调用一次 `require("devon").setup({ ... })`**，注入主题高亮令牌映射（例如深色真彩调色板与内置 `default` 回落）、图标风格、默认边框与状态栏进度刷新桥接；
   - 宿主独自管理全局 `vim.ui.input`（如 [`mini.input`](https://github.com/nvim-mini/mini.nvim/blob/e20f228837f8c18e5df54305f801d85f18142b73/lua/mini/input.lua#L560-L576)）、全局 `vim.ui.select`（如 [`fzf-lua` `ui_select`](https://github.com/ibhagwan/fzf-lua/blob/a3b5e6bebcc604d0286fffa1c4eb05b066a2a198/lua/fzf-lua/providers/ui_select.lua#L190-L212)）及原有全局交互注册开关。
2. **独立外部工具客户端侧**：
   - 插件规格只需声明唯一 UI 依赖 `dependencies = { "poryatlas/devon.nvim" }`；
   - 客户端代码**直接 `require("devon")`** 并使用其控件与样式，**禁止调用 `devon.setup()`** 以免覆盖宿主全局主题；
   - 客户端在初始化时通过 `devon.api_level` 与 `devon.has(...)` 检查所需能力，若不满足则输出明确升级提示而不崩溃；
   - 多客户端状态栏进度通过带命名空间的 `key` 隔离（如 `"<client>:probe"`、`"<client>:sync"`），无需宿主为每个客户端逐一注入组件工厂函数。

```lua
-- 编辑器宿主（如 azalea.nvim）：全局配置一次
require("devon").setup({
  border = "rounded",
  help_key = "g?",
  icons = host_icons,
  highlights = host_theme_links,
  on_status_change = redraw_statusline,
})

-- 独立外部工具客户端：直接 require("devon")，零宿主耦合，零重复注入
local devon = require("devon")
local required_features = { "layout", "tree", "table", "log", "prompt", "confirm", "status" }
local missing = {}
for _, feat in ipairs(required_features) do
  if type(devon.has) ~= "function" or not devon.has(feat) then
    table.insert(missing, feat)
  end
end
if (devon.api_level or 0) < 1 or #missing > 0 then
  vim.notify(
    "This plugin requires a newer poryatlas/devon.nvim (api_level >= 1; missing: "
      .. table.concat(missing, ", ")
      .. ").",
    vim.log.levels.ERROR
  )
  return
end
devon.notify("Probing endpoints...", vim.log.levels.INFO, { key = "client:probe" })
```

---

## 7. 命名说明（`devon.nvim`）

- **仓库与模块名**：`devon.nvim` · `require("devon")`
- **命名寓意**：取自宝可梦丰缘地区的精密仪器制造商 **Devon Corp.（得文制造）**——以克制、可靠、可组合的原生工程原语（窗口、布局、表格、树、日志、过滤框与确认流）服务多类终端控制前端；5 字母小写 ASCII 简短干练，对外阅读像经典工程库、对同好保留清晰彩蛋。
- **重名核查（2026-12-02）**：已核查 GitHub 公开仓库索引，未发现同名 `.nvim` 插件冲突。
