# wxMoments 聊天记录导出：原生增量补丁式集成技术报告（深化修订版）

> **文档性质**：仅针对 wxMoments 当前代码库的原生功能补丁设计、接口契约及回归验收；不是第二个聊天导出项目的嵌入、移植或重构提案。

## 0. 总规范：这是 wxMoments 的一个功能补丁，不是第二套产品

### 0.1 一句话定义以及最严格的边界

**交付物必须是原来的 wxMoments，只是顶部多了一个「聊天记录导出」选项，调用同一个后端、同一个任务浮窗、同一个账号与密钥获取工作流，并且看起来、用起来、导出结果的组织方式都与原有朋友圈/公众号/好友导出一致。**

Moect 的用途仅有三种：核查微信聊天库字段的实际布局；识别解析复杂消息与多分片的可行算法；用其边界测试启发新的合成测试。不得参考它的 UI 组织来重新设计 wxMoments，**不得把 Moect 当作一套可嵌入的前端/后端“子系统”**。专用聊天代码是新增业务实现，不应产生 `Moect` 前缀、二级应用名称、独立页面路由、第二个服务、第二个任务中心或第二个运行器。

严格区分两种“改动量”——原项目已有功能的改动应当**极小**；支持微信聊天真实数据所需要的新解析代码可以有必要的复杂度，不能为了凑少量行数牺牲正确性。因此正确指标不是“仓库总共增加不到 N 行”，而是**旧函数的行为不改变、旧业务状态不被借用、重复基础设施的数量为零**。

### 0.2 必须继承的 wxMoments 交互语法

下表的左栏均是当前固定提交中实际存在的代码。右栏是聊天功能唯一认可的对应实现，**不是美术参考**。

| 既有 wxMoments 机制（实际源码） | 聊天功能如何复用 | 绝对禁止 |
|---|---|---|
| `index.html` 的 `nav.tabs`、`.tab`、`section.panel` | 原位增加 `tab-chat`、`panel-chat`；使用原 `.tab.active` | 新的顶栏、侧边栏、独立 `/chat` 页面、不同 UI 框架 |
| `app.js::switchTab()` 的 `show()` 和 `.active` | 仅增 1 个显示条件与 1 个点击绑定 | 复制整个 `switchTab` 或改掉公众号 `stopWatch()` |
| `.moments-head` + `.m-body` | 原类名直接作为聊天标题和内容容器 | 新造 `.chat-app-shell` 及另一套卡片变量 |
| `.m-tools`, `.m-filter-btn`, `.list`, `.row`, `.pager` | 聊天会话列表套用既有工具条、行、分页视觉 | 引入 QQ/IM 桌面客户端的三栏 UI |
| `.overlay`, `.filter-modal`, `.fm-head`, `.fm-tabs`, `.fm-foot` | 聊天筛选单独的 ID、共享类名和交互；好友/群聊/标签语义按聊天适配 | 直接改写朋友圈的 `m-filter-overlay` 或共享 `mState.picked` |
| `openPostDetail()` 的 `.pd-modal` / `.pd-body` | 聊天预览也是“行内预览按钮 → 同款弹窗 → 内容按需加载” | 大窗口即时通信界面、独立 WebView2 预览程序 |
| `renderPager()` | 会话列表直接复用；消息详情的高吞吐加载保留同款按钮风格、但采用游标 | 把全部消息装入浏览器再用数组 `slice()` |
| `api()`, `notify()`, `askConfirm()` | 原函数调用、原错误文案层级、原确认操作 | 新写 fetch 客户端/Toast/弹窗库 |
| `startJob()`, `floating.js`, `Job/start_job()` | 刷新和导出复用原任务 ID、进度、取消、日志 | 聊天专用进度条、WebSocket/轮询器、队列管理器 |
| `_moments_acquire_key()`, `AccountInfo`, `wechat_labels.py` | 同一账号证据、同一密钥工作流；标签仅复用“成员集合” | 复制密钥扫描器或复制标签数据库 |
| `wechat_decrypt_tool/modules/media_decrypt.py` 及现有缓存 | 将聊天消息解析为媒体线索后调用既有解码能力 | 直接移植 Moect 的 `MediaCodec` |
| `src/wechat_download/exporter.py`、朋友圈导出 | **沿用“下载 → HTML/Markdown 文件 + 关联媒体”体验与目录模式**，底层另写聊天流式序列化 | 新增一个令人困惑的“聊天归档管理中心” |

不同 Tab 的业务数据可以独立，但**公共产品行为必须共享同一实现**。尤其不能因为聊天解析更复杂，就把 `wxMoments` 演变成“朋友圈界面 + Moect 界面”的拼接站。

### 0.3 只准做小切口：推荐真正的最小文件差异

**第一版的明确首选是 4 个已有文件的小规模修改 + 3 个新增文件；高容量快照接口如确有必要，再向现有解密模块追加一个不影响旧调用者的新入口。**

```text
现有文件，小幅增量：
  src/web/index.html                 + 1 个 tab、1 个 panel、2 个弹层、1 行 script 引用
  src/web/app.js                    + switchTab 的 chat 分支、全局 Esc 的 chat 关闭钩子
  src/server.py                     + 少量 /api/chat/* 门面路由、/api/export 的 chat 分支
  src/web/style.css                 + 仅增加 .chat-* 差异样式与四 tab 窄屏规则

新业务文件，不是平行平台：
  src/web/chat.js                   + 只负责聊天 tab 的状态与 DOM 操作；调用既有 api/startJob/renderPager
  src/wxchat.py                     + 账号适配、快照工作流、搜索筛选、导出编排；调用现有 Job 和密钥工作流
  src/wechat_decrypt_tool/modules/chat_reader.py
                                    + 真实微信聊天 schema 适配、消息规范化、引用/转发和消息资源映射

必要时的增量扩展（须证明新业务确实阻塞）：
  src/wxmoments.py                  + 极小的“无 sns.db 也可发现账号”的账号适配函数
  src/wechat_decrypt_tool/modules/wechat_decrypt.py
                                    + 流式快照接口，旧 decrypt_database() 行为保持不变
  config/requirements.txt          + 仅缺少实际必需的依赖时增加

禁止新增：
  chat_export/ 整套平行框架、chat.css、ChatService 第二服务、第二个媒体解码器、
  React/Tailwind/PySide/WebView2 外壳、单独 run-chat.bat、另一套 Job/Toast/Router。
```

这里并非强制把全部复杂业务挤进一个千行文件：**当 `wxchat.py` 或 `chat_reader.py` 经实测已过大，允许在原 `wechat_decrypt_tool/modules/` 中按已有代码风格抽出单一职责的 `chat_resources.py` 或 `chat_exporter.py`**，但不得直接按 Moect 的模块树复制文件夹、函数名、数据结构和 UI。此处“3 个新增文件”是默认可审查起点，不是最终正确性的硬上限。

**实际提交的旧文件差异应可在几分钟内人工审完**：如果 `src/server.py` 出现几百行消息 XML/资源恢复代码，或者 `app.js` 新增一套聊天页面状态机与 HTML 渲染器，说明边界错了；复杂实现应留在上述少数新业务文件，旧文件只做入口接线。

### 0.4 视觉与信息密度——“同一页面的第四个选项”

**聊天主页面沿用朋友圈模板，不模仿 Moect：**

```text
微信数据导出工具                         [查看日志] [打开输出目录]

[朋友圈导出] [公众号导出] [好友列表导出] [聊天记录导出]

┌ 聊天记录导出                共 N 个会话     [刷新] [下载] ┐
└────────────────────────────────────────────────────┘
┌ [筛选  全部时间 · 全部会话] [全选]    已选择 x 个          ┐
│ 会话 / 联系人             最近消息             最近时间   │
│ □ 张三                   明天见               10:20    预览 │
│ □ 群聊 A                 [图片]               昨天     预览 │
│ □ 订阅/服务号（如适用）    [分享链接]           ...      预览 │
│                                                           │
│           ‹ 上一页       第 1 / n 页       下一页 ›         │
└────────────────────────────────────────────────────┘
```

- 标题依旧使用 `.moments-head`，状态句式采用既有 `共计 N 条` / `刷新中…`；操作按钮仍是绿色 `primary` 和透明 `ghost`。菜单文案统一叫“刷新”“下载”“筛选”“全选”“预览”，而非“连接数据库”“任务管理”“导出中心”等 Moect 风格术语。
- 列表继续是 wxMoments 单列紧凑表格，行样式沿用 `.row`，复用 `.t` 勾选与 `.d` 次要文本；表头/分栏使用少量 `.chat-row` 自己的 `grid-template-columns`，**不改旧 `.mrow` 或公众号 `.row` 的宽度**。
- 聊天详情在同款 `.pd-modal` 中预览；按会话时间线展示消息，内容丰富但字体、外边距、背景、关闭按钮、空状态沿用朋友圈预览；不要新设计微信聊天客户端式的左右气泡、复杂皮肤切换或动态主题管理。需要区别发送者时，用左右对齐或浅色背景的轻微视觉提示即可。
- 筛选窗从 `m-filter-overlay` 的 DOM 结构复刻交互**而不是复刻其代码/ID/状态**：单独 `chat-filter-overlay`，共享 `.overlay/.filter-modal/.fm-*` CSS。筛选字段为会话关键词、私聊/群聊、时间、微信标签/已有自定义分组、按需消息类型；各字段必须能真实作用到后端。
- 预览时采用现有行内问号式 `.qbtn` 或同尺寸 `ghost` 预览动作，避免“打开会话/进入聊天室”之类新导航层级。预览数据按需加载，不能一次性读取海量完整聊天。
- 浏览器和离线 HTML 的视觉均采用 wxMoments 的现有微信绿色、中文字体、轻重主题设置，而不是 Moect 的紫色、React 组件或窗口控件。**离线 HTML 只是下载产物，不是一个嵌入在 wxMoments 中的新应用。**

**必须保留三处必要的语义差异**：聊天首次打开不自动勾选全部会话（避免 GB 级意外导出）；超长消息预览采用服务端分页而不是朋友圈全量前端分页；聊天按会话/消息两层筛选，不把单条消息当作主列表的一行。三处均为正确性差异，不能为了“看起来一致”而错误复用数据处理方式。

### 0.5 非侵入式开发必须遵循的三条优先级

1. **调用已有的，而不是包装出一个假公共框架。** 例如新页面直接 `api('/api/chat/sessions', ...)`、`startJob(...)`；无需引入 `ApiClient`、`TaskManager`、`ChatApplication`、`BaseTabController`。既有全局函数作为稳定契约即可。
2. **在已有业务模块里补洞，而不是另外维护一套底层代码。** 解密、媒体格式转换、账号保存、标签成员都已有实现；聊天只新增确实不存在的“消息 schema 和消息—资源关联”。必须保持旧函数签名，新增可选能力最好通过旁路的新函数实现。
3. **先完成原生 UI，再分级增加复杂消息。** 先让同款的聊天列表、筛选、预览和 TXT/MD 导出正常运作；后续逐个支持图片、语音、引用、转发、离线 HTML。每完成一级都对旧三个 Tab 回归，不能以“最终一次大合并”方式交付。

---

## 1. 实际源码现状：wxMoments 不是一张空白画布

### 1.1 现有前端是原生 JS 的「三个静态 Panel + 统一事件」模式

具体证据：

- [`src/web/index.html#L32-L38`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/index.html#L32-L38) 顶部 `.tabs` 含 `tab-moments`、`tab-wechat`、`tab-contacts`。
- [`src/web/index.html#L38-L68`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/index.html#L38-L68)：朋友圈 `.moments-head` + `.m-body`，有刷新、下载、筛选、全选、列表和分页。
- [`src/web/index.html#L69-L110`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/index.html#L69-L110)：公众号 `.bar` / `.article` / `.author`、列表、批量选择与下载。
- [`src/web/index.html#L112-L141`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/index.html#L112-L141)：好友 `.moments-head` / `.m-body`、刷新、可选列、搜索和表格分页。
- [`src/web/app.js#L323-L336`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/app.js#L323-L336) 的 `switchTab(which)` 直接用 `show()` 切换三个 Panel、更新 `.active`，并在离开公众号页时调用 `stopWatch()`。

**准确的注入方式**：

- 在 `index.html` 的第三个 `.tab` 之后加 `tab-chat`；在三个 `<section class="panel">` 之后、覆盖层之前加 `<section id="panel-chat" class="panel" hidden>`。
- 修改 `switchTab(which)` **仅添加** `show($("panel-chat"), which === "chat")`、`tab-chat` 的 `.active` 变化与必要的 `window.chatView.enter()`；保留公众号 `stopWatch()` 和好友的懒加载判断。
- 不新增路由页面、不修改 `<body>` 层级、不引入 iframe，也不把 `mState` / `cState` / 公众号 `state` 混成单一巨型状态机。
- 新聊天逻辑可在 `src/web/chat.js` 封装 `window.chatView` 小型入口，外层仍调用现有 `api()`、`notify()`、`show()`、`renderPager()`、`startJob()`（通过明确的模块接口或现有页面作用域提供，不复制它们）。可把 `chat.js` 放在 `app.js` 后作为普通脚本；需要确认函数初始化/加载顺序，避免顶层调用尚未定义的全局名。

**注意：全局快捷键不是自动兼容。** [`app.js#L1706-L1719`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/app.js#L1706-L1719) 附近的 `Ctrl+A` 处理目前仅区分公众号和朋友圈；聊天需要在焦点处于会话列表时处理，否则 `Ctrl+A` 应遵守浏览器默认选择文本行为。`Escape` 目前关闭朋友圈筛选、朋友圈详情和日志等旧弹层（`app.js` 末尾），需同时纳入聊天浮层，防止新增弹层无法键盘关闭。

### 1.2 既有样式的精确约束：不得自创新品牌

源码位置：[`src/web/style.css`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/style.css)。

| 维度 | 当前实际值/规则 | 聊天 Tab 必须怎么做 |
|---|---|---|
| 页面宽度 | `.app { max-width: 920px; ... }`（L55） | 保持父容器，不自建 1200px 的「聊天管理系统」 |
| 主题色 | `--brand: #07c160`；`--brand-grad` 微信绿（L1–27） | 按 CSS 变量使用；不引入 Moect 紫色主题或硬编码新强调色 |
| 浅色/深色 | `prefers-color-scheme: dark` 覆盖背景、卡片、文字、阴影（L29–46） | 聊天气泡、引文、附件卡都用变量派生；兼容系统深色模式 |
| 字体 | 系统字体栈 `-apple-system, BlinkMacSystemFont, PingFang SC, Microsoft YaHei, Segoe UI`（L49–54） | 不额外打包鸿蒙字体、不出现 UI 中英文字体割裂 |
| Tab | `.tabs` + 圆形胶囊 `.tab`，激活时绿色渐变（L100–110） | 添加同级按钮，直接继承 `.tab` |
| 内容卡 | `.moments-head` / `.m-body`：白/暗卡片、14px 圆角、边框和阴影（L191–201） | 直接使用相同结构，仅新增聊天专用内层布局 |
| 行列表 | `.list` / `.row`：最大高 480px、9px×10px 内距、hover/focus（L162–177） | 会话列表应继承，不另造大尺寸会话卡墙 |
| 统一分页 | `.pager` 与 `renderPager()`（CSS L180–189，JS L92–107） | 会话分页复用，消息长列表可使用独立游标但视觉需同款 |
| 筛选弹层 | `.overlay` / `.filter-modal` / `.fm-head` / `.fm-tabs`（L241–290） | 新聊天筛选弹层继续沿用 CSS 类，但使用聊天专属 DOM ID |
| 详情弹层 | `.pd-modal` / `.pd-body` / `.pd-*`（L334–353） | 消息预览视觉沿用圆角、字号、间距和媒体网格样式；需独立类避免影响朋友圈详情 |
| 手机/窄屏 | 640px 媒体查询收缩 Tab/列宽/浮层（L483–508） | 第四个 Tab 必须在窄屏换行或均分；会话摘要列按断点隐藏 |
| 提示/任务 | `.floating-windows` / `.floating-window`，不是右下角随意 toast（L424–450） | 复用已有 `floating`，不增加第二个消息通知框架 |

**最小 CSS 策略**：保留现有 `style.css` 全局令牌，在 `src/web/style.css` 末尾的局部 `.chat-*` 样式 中只新增 `#panel-chat`、`.chat-*` 范围内的布局和预览表现。优先使用 `.row/.list/.pager/.m-tools/.moments-head/.m-body/.overlay/.fm-head/.fm-close`。不修改旧类的基础规则；有差异时选择作用域覆盖 `#panel-chat .chat-list ...`，避免改变朋友圈/公众号布局。

具体要避免两种不一致：**外表统一但交互不同**（例如会话行点击既预览又选择），以及**交互统一但查询语义不同**（例如筛选框的“日期”被偷偷解释为导出后结果而非服务端消息范围）。

### 1.3 现有列表、筛选、预览、通知的真实实现

| 现成实现 | 具体源函数 | 应复用的行为 | 不能直接照搬的部分 |
|---|---|---|---|
| 前端 HTTP | `api(path, body, silent)`，`app.js#L16-L43` | JSON 请求、统一错误提示、60s 请求超时 | 解密/大导出必须提交后台 `job`，不能用一个长 POST 等待完成 |
| 页面显示 | `show(el,on)`，L45 | 通过 `hidden` 切换，无路由跳转 | 聊天初始化不得重置其它 Tab 状态 |
| 确认弹窗 | `askConfirm()`，L53–91 | 缺失资源/不完整归档需确认时沿用同款 | 不滥用高风险红色按钮；普通选择不弹确认 |
| 分页 | `renderPager()`，L92–107 | 统一上一页、页码、下一页 | 该函数需要 `total`，不能为每次聊天全文搜索强制全表计数 |
| 任务 | `startJob()` / `renderJob()` / `pollJob()`，L131–260 | 相同浮窗、进度、取消、日志和完成提示 | 有限条数任务与未知总量阶段不能伪报准确百分比 |
| 朋友圈筛选 | `openFilter()`、`switchFilterTab()`，L522–552 | 同款好友/分组切换、日期输入、确认/关闭 | 原 `m-filter-overlay` 绑死朋友圈状态，聊天应有专用弹窗而非复用 DOM |
| 好友选择 | `renderFriends()`、`updateFriendCount()`，L438–488 | 搜索备注/昵称/wxid、勾选和全选/清空 | 会话还包括群、服务号以及最近消息；不能把 `mState.picked` 当作会话选择 |
| 微信标签 | `loadGroups()` / `groupRow()`、L554–760 | 使用已有账号内标签、分组与同步状态 | 不复制一份标签库，也不通过朋友圈“动态条数”统计聊天条数 |
| 朋友圈列表 | `renderTimeline()`，L1055–1115 | 按行显示、选中、焦点、分页，200 字内摘要 | 服务端当前返回完整 posts 数组，不能用于百万消息列表 |
| 朋友圈详情 | `openPostDetail()`，L1116–1155 | 点击单独预览、懒加载正文/媒体、`pd-modal` 风格 | 消息预览不是朋友圈详情：需按会话多条消息排序且消息结构更多 |
| 公众号列表 | `renderList()`，L1586–1638 | 行内下载按钮、标题/时间列、选中与下载分离 | 聊天默认应是会话级导出，而非每行代表一条消息 |
| 统一消息通知 | `floating.js` 的 `floating.open/finish/pin/message` | 顶层统一浮窗、悬停暂停关闭、日志 | 不加第二个 Toast 库或重复 `setInterval` 轮询 |

**设计上的一个有意差异**：朋友圈列表 `refreshTimeline()` (`app.js#L1023–1053`) 刷新后把所有帖子默认选中；聊天会话可能多达数千个、每个会话可能 GB 级，首次进入聊天不宜自动全选、也不自动下载媒体。新 Tab 显示“未选中 0 个会话”，用户可明确点击“全选”，这是为资源安全做出的少数合理交互差异；视觉和操作模式仍应完全一致。

---

## 2. 现有后端运行链路与可直接对接的位置

### 2.1 Web 服务和任务约定已经成熟

[`src/server.py#L27-L58`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/server.py#L27-L58) 创建同一个 FastAPI `app`，把运行时目录设置到 `runtime/`，注册 `/static`、`/api/moments/*`、`/api/contacts/*`、`/api/export` 和 `/api/job/*`；[`src/wechat_download/config.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_download/config.py) 中 `HOST=127.0.0.1`、`PORT=8756`、默认 `OUTPUT_DIR=<project>/output`。浏览器仍由既有启动器打开。**无需新增端口、服务、登录机制或进程。**

[`src/web_runtime.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web_runtime.py) 维护 `JOBS` 字典、`Job` 的 `done/total/status/message/log/results/canceled`、`start_job()` 的后台线程及取消标志；`server.py#L1357-L1374` 已提供 `/api/job/{job_id}` 和 `/api/job/{job_id}/cancel`。聊天任务必须产生相同的数据结构，可直接被 `app.js` 的 `startJob()` 处理。唯一应改变的是在新工作阶段中**足够频繁**检查 `job.check_canceled()`，并在取消/失败时移除 `.partial-*` 临时输出。

[`server.py#L157-L169`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/server.py#L157-L169) 当前的通用 `/api/export` 以 `type=article/author/moments/moments_group` 分派任务。聊天导出应通过同一个端点新加 `type="chat"`，不要并行创造一个同类的第二套导出任务 API。会话查询、消息分页、预览详情则由新 `/api/chat/...` 路由负责。

**应注意服务器路由既有响应风格**：成功 `{"ok":true,...}`，业务失败 `{"ok":false,"msg":"..."}`；不能不经协商把新功能改成仅使用 HTTP 422、另一个错误键 `error_detail` 或 WebSocket 推送。内部可用明确的异常类型，外部仍转换成一致的简体中文错误和状态。

### 2.2 当前账号体系尚不是真正跨业务通用的 AccountService

已验证的调用链：

```text
app.js: initMoments()/restoreMoments()
        ↓ POST /api/moments/init
server.py: _run_moments_init(job)
        ↓ wxmoments.find_account(config)
        ↓ _moments_acquire_key(account_info)
        ↓ wxmoments.decrypt_databases(account_info, key)
             └── _decrypt_selected(..., {sns.db, contact.db})
        ↓ wxmoments.load_timeline(account_dir)
        ↓ wxmoments.load_contact_entries(account_dir)
        ↓ _MOMENTS = { account_info, account_dir, posts, contacts, ... }
        ↓ _refresh_label_definitions(...)
```

关键文件：[`server.py#L618-L725`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/server.py#L618-L725)、[`wxmoments.py#L319-L465`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wxmoments.py#L319-L465)。

三个真实限制：

1. `find_account()` 是围绕 `sns.db` 的发现实现：`iter_account_candidates()` 及 `_iter_sns_db_paths()` 寻找朋友圈库，候选账号还按 SNS 文件大小选取（`wxmoments.py#L206–347`）。**因此不能用“调用 `find_account()` 找不到 = 没有聊天记录”**；只有本地聊天 DB、却暂时没有 `sns.db` 的账号不应被挡在聊天 Tab 外。
2. `_MOMENTS` 是朋友圈页面的服务端全局上下文（`server.py#L687-L689`），不是独立的通用账户仓库；`_moments_ready()` (`server.py#L725`) 用它判断联系人准备状态。**不能把聊天 Tab 的可用性绑定到 `_MOMENTS["posts"]` 或 `mState.inited`**。
3. 解密函数当前只选择 `sns.db` 与 `contact.db`；聊天需要 `session.db`、消息分片与媒体资源相关库。应让新聊天能力按需建立自己的**会话快照**，但复用已有账号选择、密钥提取和验证逻辑。用小型的 `AccountContext` 适配器暴露 `account_id`、`wxid_dir`、`db_storage_dir` 即可，不必在第一版把朋友圈代码全部重构成平台框架。

建议将此问题拆为两个层级：

```text
共享、轻量：AccountContext(account_id, wxid_dir, db_storage_dir, key_ref)
业务上下文：MomentsState(posts, contacts, coverage, ...)
           ChatState(snapshot_id, sessions_index, supported_features, ...)
```

共享账号 ID 与联系人快照；朋友圈动态计数、聊天消息总数、聊天状态和刷新任务互不干扰。一个有效账号应能在已知路径下独立进入聊天 Tab，且**首次进入聊天不自动触发全量数据扫描**。

### 2.3 输出目录并没有在现有代码中完全统一

- 公众号依靠 `wechat_download/config.py::OUTPUT_DIR`，默认 `<project>/output`。
- 朋友圈在 `server.py::_output_root()` 读取 `config/config.json` 的 `output_root`，为空时回退 `<project>/output`（`server.py#L470-L476`）。
- 顶部 `btn-output` 点击时发送 `/api/reveal` 的空 `path`（`app.js#L262`），而 `api_reveal()` 的空值回退到 **公众号的 `OUTPUT_DIR`**（`server.py#L111-L120`）。所以配置了另一个 `output_root` 时，顶部按钮未必打开朋友圈输出位置。

聊天不能继续制造第三种路径惯例。推荐**所有聊天产物位于 `configured_output_root / 聊天记录 / <account> / <export_id>`**；提交任务返回**实际导出目录**，任务浮窗显示路径并可打开。顶部“打开输出目录”若要在四个 Tab 通用，则需让它打开用户配置的输出根目录而非写死公众号路径；若出于最小改动不立即统一，必须在聊天结果中增加明确的“打开该目录”入口。**不允许导出成功却只显示一个用户找不到的硬盘路径。**

`/api/reveal` 当前允许按请求给定路径交给 Explorer；新增聊天接口不应据此扩展到任意浏览/读取文件。优先限定聊天产物的资源读取与打开路径属于该次导出根目录。


## 3. 对 Moect 的取舍审查：借鉴哪些算法，明确不借鉴哪些架构

Moect 的数据逻辑至少分为 `wx4/`（加解密与消息数据）、`core/data.py`（分页读取）、`core/resources.py` + `core/media_codec.py`（资源还原）、`wx4/forward.py`（合并转发）、`core/exporting.py`（流式导出）、`core/service.py`（产品业务与任务）、React/TypeScript 前端以及桌面宿主。注意 [`docs/build.md`](https://github.com/mofan6/Moect/blob/ae5a344ac41dc1ac46bf6bfe0b8f8341487a7835/docs/build.md)：当前发行入口是 `edge_app.py`，仓库 `app.py` 是保留的旧 Qt 宿主；不能以 `app.py` 的存在推断正式包运行时一定是 QtWebEngine。

以下取舍是按源码分析得出，而非通用的“这两个项目可以整合”口号。

| Moect 代码 / 方法 | 实际解决的问题 | wxMoments 现有对应代码 | 建议 | 禁止的误用 |
|---|---|---|---|---|
| `wx4/key.py`：进程密钥扫描与 per-db 验证 | 找到并验证微信 4.x 数据库密钥 | `key_service.py`、`key_v4.py`、`wechat_decrypt.py::_resolve_page1_key_material` | **只借鉴候选验证原则**；仍走 wxMoments 已有凭据渠道 | 同时启动两次内存扫描、重复缓存原始密钥 |
| `wx4/decrypt.py`：快照、逐页解密、WAL 合并 | 从活库得到 SQLite 快照 | `wechat_decrypt.py::decrypt_wechat_databases` | **修补旧引擎的流式/路径/严格校验**；不要移植整模块 | 以“消息能打开”代替完整性验证 |
| `wx4/reader.py::msg_table_for` | 会话 UID → 对应消息表 | wxMoments 尚无聊天表映射 | **用作某类 schema 的插件**，独立实现 | 默认所有微信 4.x 都有相同表名 |
| `wx4/reader.py::decode_content` / `_describe_appmsg` | ZSTD、XML、子消息类型 | `sns_reader.py`、`account_helpers.py` 有部分基础解压/文本处理 | **复用已有 ZSTD、XML 工具理念，新增聊天语义解析** | 把朋友圈 XML 解析器直接当完整聊天协议解析器 |
| `core/data.py::_raw` / `page` | 多消息库有序读取、游标分页 | 朋友圈服务端总体一次构造 posts 列表 | **重点借鉴 k-way merge 与 seek cursor** | 全量传消息到浏览器，再前端切片 |
| `wx4/forward.py::build_forward` | 解析 `recordinfo/dataitem`，递归转发 | 无对应完整模型 | **重点借鉴数据结构、层数和容量上限** | 对任意 XML 无限制递归、生成无来源的“转发对话” |
| `core/resources.py::ResourceStore` | 通过消息及资源库寻找附件，区分缺失原因 | `media_cache.py` / `media_decrypt.py` / `sns_media.py` | **仅补充消息→资源的关联层；底层解码器尽量共享** | 无差别扫描并导出账号所有媒体文件 |
| `core/media_codec.py` | DAT、WXGF、FFmpeg、SILK 等 | `media_decrypt.py` 已有 DAT/WXGF、SILK 转换逻辑 | **对照测试再统一能力接口** | 突然把微信图片密钥视作数据库密钥 |
| `core/exporting.py::export_session` | 流式写盘、多格式、HTML 消息分片 | 朋友圈 Markdown/HTML/PDF 输出 | **设计可借鉴，但全新实现以保持 MIT 边界** | 用内存累积几十万条消息构造大 JSON |
| `ui/viewer.html` | 离线 HTML 对话阅读、筛选和页码 | 在线 `pd-modal` 和现有 CSS 设计令牌 | **只参考离线技术手段，不沿用 Moect 的紫色 HTML/CSS** | 将 Moect 现成 HTML 页面直接嵌套于聊天 Tab |
| `core/service.py` + React `frontend/` | 桌面端业务、任务、窗口/主题 | `server.py` + `web_runtime.py` + 原生 JS | **不迁移** | 新建 React/Vite 子项目、第二任务调度器 |
| Moect 朋友圈、表情包、公告/更新 | Moect 自己产品的附属功能 | wxMoments 已有朋友圈、好友标签、公众号 | **不迁移** | 因加入聊天而重做已稳定的三个 Tab |

### 3.1 Moect 并非每个实现都应原样继承

尤其有四处值得保留批判性判断：

1. **读消息层存在两种不同的时间与复杂度行为。** `wx4/reader.py::messages()` 会在各分片执行 `fetchall()`，最后整体排序；`core/data.py::_raw()` 才是按各库有序游标、`heapq.merge()` 的流式方案。新代码应采用后一种思路，不要因为两个文件都叫 `messages` 而复制错主路径。
2. **某些查询存在 O(N) 分页扫描。** `core/data.py::numbered_page()` 对带关键字/类型过滤的情况，会遍历全部匹配源以取得页和总数；无筛选场景使用 `itertools.islice(...,offset,offset+limit)`，深页也需要跳过前面记录。wxMoments 不应对大型聊天精确复制这种深翻页策略；需要游标和可选的异步搜索索引。
3. **Moect 的会话 ID → 表名是 schema 相关规则。** `Msg_ + md5(username)` 来自 `wx4/reader.py#L462–463`，对某些 4.x 分片有效；`wxMoments/key_service.py` 自身又优先检测 `msg0.db` 等名称。两个工程处理的命名族并不完全一致，必须先探测源库和表结构再选择适配器。
4. **媒体资源处理通常不是“成功/失败”二元结果。** `core/resources.py` 有 `available / missing / encrypted / unsupported / corrupt / skipped`，还区分 `thumbnail / main / original`；这对可信归档很有意义。但其资源目录扫描、下载 URL 白名单、格式探测与转码均不能无审查直接搬来，尤其要尊重 wxMoments 当前的本地数据/远端下载策略。

Moect 的许可证见 [`LICENSE`](https://github.com/mofan6/Moect/blob/ae5a344ac41dc1ac46bf6bfe0b8f8341487a7835/LICENSE) 和 [`THIRD_PARTY_NOTICES.md`](https://github.com/mofan6/Moect/blob/ae5a344ac41dc1ac46bf6bfe0b8f8341487a7835/THIRD_PARTY_NOTICES.md)。其代码还包含从 WeChatMsg / QQ Chat Exporter 衍生的 GPL 代码；wxMoments 自身为 MIT。**直接复制、翻译或紧密改写受版权保护的实现**可能触发 GPL 义务，不能凭“换个 Python 文件名”“改掉 UI”来规避。这里提出的是技术事实与开发约束，不是替代专业法律意见；独立实现应从协议、可观察行为和独立测试出发，并保留引用来源。

---

## 4. 聊天数据底层：不能只加 `session.db` 就认为全部接通

### 4.1 实际文件发现机制的两层适配

**当前 wxMoments**：`wechat_decrypt_tool/modules/wechat_decrypt.py::scan_account_databases_from_path()` 递归 `os.walk(db_storage)` 收集 `.db`，`database_filters.py` 排除 `key_info.db`、搜索索引等。`decrypt_wechat_databases(..., database_names=set)` 支持按**文件名**选择。其输出文件用 `account_output_dir / db_name`（[`wechat_decrypt.py#L1260–1270`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_decrypt_tool/modules/wechat_decrypt.py#L1260-L1270)）。

这意味着若两个不同源目录都含同名 `*.db`，输出可能覆盖；而且输出会丢失目录层级。对于聊天，不能仅靠 `database_names={"message_0.db",...}` 或 basename 来绑定原文件及 WAL。**建议在聊天快照层使用源 `relative_path` 作为主键，并保留其相对目录，所有生成的加密/解密快照均绑定原始路径。** 原有朋友圈导出仍可使用旧返回路径，避免无关重构。

**Moect 某 schema**：[`wx4/reader.py#L1–13`](https://github.com/mofan6/Moect/blob/ae5a344ac41dc1ac46bf6bfe0b8f8341487a7835/wx4/reader.py#L1-L13) 描述 `session.db → SessionTable`、`contact.db`、`message_N.db → Msg_<md5(session)>`、`biz_message_N.db`、`media_N.db → VoiceInfo` 和 `message_resource.db`。[`wx4/reader.py#L277–319`](https://github.com/mofan6/Moect/blob/ae5a344ac41dc1ac46bf6bfe0b8f8341487a7835/wx4/reader.py#L277-L319) 扫描这些数据库并只读打开。新引擎的适配层应采用：

```text
发现源 DB（完整相对路径）
  → 验证文件属于当前账号
  → 读取解密后的 sqlite_master / PRAGMA table_info
  → 按表结构判定 session / message / contact / media / resource
  → 加载对应 SchemaAdapter
  → 显示实际支持的能力、缺失项与警告
```

**不要凭文件名直接决定数据库结构。** 最小接口：

```python
class ChatSchemaAdapter(Protocol):
    def probe(self, catalog: DatabaseCatalog) -> ProbeReport: ...
    def read_sessions(self, ctx: ChatSnapshot) -> Iterable[SessionRecord]: ...
    def shards_for(self, session_id: str) -> Iterable[MessageShard]: ...
    def message_columns(self, shard: MessageShard) -> MessageColumns: ...
    def sender_lookup(self, shard: MessageShard) -> Mapping[str, str]: ...
    def resource_joins(self, message: ChatMessage) -> Iterable[ResourceHint]: ...
```

第一版可优先实现**已证实的 `SessionTable` + `Msg_<MD5>` schema**；如果本地用户实际数据库是 `msg0.db` 等其它布局，必须明确报“当前消息模式未适配”，而不是成功返回空列表。为其它 schema 增加独立适配器，不把多种无关表名塞进一个巨大的 `if/else`。

### 4.2 会话与发送者身份：四种 ID 必须分清

`wx4/reader.py#L462–555` 中，消息表由会话 UID 计算：

```text
TableName = 'Msg_' + md5(UTF8(conversation_uid)).hexdigest()
```

消息行示例列有 `local_id`、`server_id`、`local_type`、`sort_seq`、`real_sender_id`、`create_time`、`message_content`、`compress_content`、`packed_info_data`。此外 `Name2Id` 将**本消息库内部的整数 ID**转为 `user_name`。在资源库中则还可能存在**独立**的 `ChatName2Id` 映射（`core/resources.py#L115–150`）。因此绝不能把 `real_sender_id`、会话 ID、资源库的 `chat_name_id`、服务器消息 ID 混用。

建议设计不可混淆的逻辑标识：

```text
AccountID         当前微信账号的稳定内部标识
ConversationID    私聊/群聊的 username，保存完整原始值
MessageID         {snapshot_id, shard_relpath, message_table, local_id_as_text}
ServerMessageID   微信服务器标识，作为附加索引，始终按字符串传输
SenderID          经过本 shard Name2Id 映射得到的 username
ResourceRef       {source_db_relpath, resource_table, source_row_id / digest}
```

**不要把 SQLite 64 位整数直接交给 JS Number。** Moect 的 `wx4/reader.py::_build_msg()` 已将 `server_id` 字符串化；新实现还应把会影响精确身份的 `local_id`、`sort_seq` 和不透明游标统一序列化为十进制字符串或后端签发的不透明字符串。渲染时间可以转换为数字秒，但不能用时间戳作为唯一主键；同一秒可能有多条消息。

### 4.3 会话列表来源与缺失情形

主路径：从经过 schema 验证的 `SessionTable` 得到会话 UID、最后一条消息摘要、排序时间和未读计数；再通过 `contact.db` 的联系人、`chat_room`/`chatroom_member` 获取显示名和群成员。`wx4/reader.py#L350–461` 已覆盖这一思路。显示名优先级可沿用 wxMoments 的联系人设计：备注 → 昵称 → UID；群聊若没有可读群名，显示可识别的成员摘要或原 UID。

必须区分：

- **活跃会话**：`SessionTable` 中仍有对应会话。
- **有消息但已不在会话列表**：相关 `Msg_...` 表可能仍存在，但主会话条目已经消失。是否展示，需通过合成数据和真实版本确认，并在 UI 中单独提示“可恢复的历史会话”；不能假设 `SessionTable` 永远包含所有可导出的聊天。
- **没有消息库 / 不支持 schema**：属于不支持或不完整，不应显示“共 0 条消息”而掩盖问题。
- **好友、群聊、公众号**：是否包含公众号历史消息应受选项限制，避免与 wxMoments 的“公众号文章导出”发生语义混淆。默认聊天页面优先好友和群聊，服务号聊天记录视 schema 支持作为可选类型。

### 4.4 全局排序、稳定分页与成本

Moect [`core/data.py#L38–100`](https://github.com/mofan6/Moect/blob/ae5a344ac41dc1ac46bf6bfe0b8f8341487a7835/core/data.py#L38-L100) 的算法：对同一会话在 K 份消息库中发起已排序查询，使用 `heapq.merge()` 合并；以 `(create_time, shard_index, local_id)` 作为排序键，按边界取最多 `limit+1` 条。若每个输入真正按键有序，归并总复杂度约为 `O(N log K)`，应用层额外空间约为 `O(K + page_size)`；但**SQLite 底层若没有匹配索引，可能自己排序并占用额外内存/磁盘**，不能将“使用生成器”误写为整个流程严格常数内存。

本项目要在现有平台上新增：

```text
messages(session, filter, cursor=None, limit=60):
    assert session belongs to active account and snapshot
    validate schema and indexed/ordered access for all shards
    for each shard: run parameterized seek query bounded by cursor and date
    merge sorted shard iterators with stable tuple key
    decode only rows needed for this page (and permitted metadata)
    return {messages, next_cursor, has_more, snapshot_id}
```

游标应绑定：`snapshot_id`、`conversation_id`、排序方向、时间、分片稳定 ID、局部 ID，并做严格解析；数据集刷新后，旧游标必须返回 `stale_snapshot`，不要在新旧库之间跳页、重复或错配。注意不要把 `shard_index` 当长期稳定 ID——扫描目录顺序可能随数据库增减而改变，应保存归档快照内的**有序相对路径**对应的固定索引。

**现有 `renderPager()` 必须知道 total**，所以用于“会话列表分页”合适；长聊天消息预览宜改用同款按钮视觉的“加载更早消息 / 返回最近消息”，由 `has_more` 控制，无需为每次搜索强制精确 `COUNT(*)`。如果产品必须提供数字页码，则应在后台建立索引及稳定的页基准，而非每次 O(N) 跳页。

### 4.5 时间、编码、压缩与二进制字段

- wxMoments `wxmoments.py::parse_datetime()` 支持多种本地字符串格式且返回**无时区的 `datetime`**；Moect `core/service.py::options_from()` 将筛选日期显式按 UTC+8 计算。不要静默混用二者。聊天 API 用明确的 `timezone="Asia/Shanghai"` 或用户指定时区，把前端的日期含义写在接口契约中；服务端统一转 Unix 时间戳查询，导出 manifest 记录时区。
- `wx4/reader.py::normalize_local_type()` 处理可能包含高 32 位子类型的 64 位整型消息类型。需要保留 `raw_type` 和 `normalized_type`，不能仅以 `raw_type == 49` 判定全部应用消息。
- 正文可能在 `message_content`、`compress_content` 中，是明文、ZSTD 压缩、XML、或含二进制标识。`wx4/reader.py::sqlite_text` 遇到 UTF-8 解码失败会保留原字节；wxMoments `account_helpers.py::_decode_sqlite_text` 某些路径采用 `errors="ignore"`。**聊天解析不能直接套用会丢失二进制摘要的宽松解码器**，应保留原始 bytes，到消息类型确定后再解压/解码。
- 先检查 ZSTD magic 并做有界解压；再按消息类型解析 XML；Protobuf 只解析已知字段、保留未识别字段的长度/存在性，不把任意二进制强行输出为 UTF-8 字符串。应限制单条字段大小、解压比、XML 节点数、转发递归层数，以防畸形数据导致拒绝服务。

以上属于必须尊重的微信数据约束，而不是 Moect 的用户界面设计。

---

## 5. 消息语义和内容预览：遵守 wxMoments 风格，同时忠实于聊天结构

### 5.1 明确区分三层结构，避免 parser 与 UI 耦合

```text
RawMessage：数据库行与来源信息；仅后端可见
    ↓ parse_message(raw, schema_adapter)
ChatMessage：标准化语义、发送者、时间、原始子类型、附件线索
    ↓ resolve_resources / make_preview
ChatPreview：脱敏的前端展示对象，携带安全缩略图、语义标签、预览摘要
    ↓ export_adapter
JSON/HTML/Markdown/TXT/CSV 等持久化表示
```

建议内部标准模型至少包括：

```python
@dataclass(frozen=True)
class ChatMessage:
    message_id: str             # 精确、稳定、可用于引用
    server_id: str | None
    conversation_id: str
    sender_id: str | None
    sender_display: str
    timestamp: int
    raw_type: str
    kind: str                   # text/image/voice/video/file/link/quote/forward/...
    text: str
    extra: dict                 # 受控、版本化的结构化字段
    resource_hints: tuple
    quote_id: str | None
    source_shard: str
    status: str                 # parsed / partial / unknown / malformed
```

此处是**建议的独立模型**，不是声称 wxMoments 已有这些类。API 不能暴露原始密钥、`packed_info_data` 全量二进制、可操作的转账票据或未经筛选的带凭据 CDN URL。

### 5.2 类型体系从 Moect 取方法，不取排版

[`wx4/reader.py#L557–725`](https://github.com/mofan6/Moect/blob/ae5a344ac41dc1ac46bf6bfe0b8f8341487a7835/wx4/reader.py#L557-L725) 对基础类型和 `appmsg` 子类型进行分类：文字、图片、语音、视频、动态表情、名片、地理位置、音视频通话、系统消息、引用、合并转发、文件、链接、小程序、直播、群公告、历史转账/红包等。聊天预览遵循以下统一规则：

| 消息语义 | 列表摘要 | 详情内预览 | 导出要求 |
|---|---|---|---|
| 文字 | 首行安全截断 | 保留换行、表情与原文 | 原始可读文本、发送时间与身份 |
| 图片 | `[图片]` 或文字配图 | 本机缩略图，清楚标记“原图已得/仅缩略图” | 可用时原文件另存；不可用时明确原因 |
| GIF / 表情 | `[表情]` | 可播放的本地动画；不可用显示占位 | 动画不要降格为静态首帧却声称成功 |
| 语音 | `[语音 XX 秒]` | 已有资源时可播放 WAV/MP3，失败占位 | 尽量保留源 SILK 与转换结果，记录转码结果 |
| 视频 | `[视频]` | 可用海报帧/视频，缺失提示 | 保留源文件；必要时另存浏览器兼容版 |
| 文件 | `[文件] 文件名` | 名称、大小、状态、打开/下载 | 文件名路径安全、原文件哈希 |
| 链接 / 小程序 | `[链接] 标题` | 紧凑卡片：标题、说明、站点/小程序名 | 保留合法的静态元数据；不模拟交互功能 |
| 名片 / 位置 | `[名片]`、`[位置]` | 姓名/标题/地址，必要时小卡片 | 静态元数据、原始消息的可解析摘要 |
| 引用回复 | 本条正文 + 引用标记 | 正文气泡下方嵌套简洁引文；能跳转则跳转 | 引用对象的精确 ID；原消息缺失则展示摘要 |
| 合并转发 | `[聊天记录] 标题` | 点击后打开嵌套转发详情 | 保留每条内部消息、发送人/时间、嵌套层数 |
| 系统/撤回 | `[系统消息]`、撤回提示 | 居中小字、无普通气泡 | 不推断或恢复数据库没有的已撤回内容 |
| 红包 / 转账 | `[红包]`、`[转账]` | 仅静态可显示的金额/状态，不显示支付入口 | 不保留可用于再次发起操作的敏感 token |
| 未知/损坏类型 | `[暂不支持类型]` | 显示结构化诊断与原始类型号 | 保留类型号、记录存在性与解析状态 |

预览 UI 既要**视觉上像 wxMoments**，也要**结构上像聊天记录**：相同的 16px 左右标题与 13–14px 元信息，使用 `.overlay` 的半透明背景和 `.pd-modal` 的圆角/阴影，消息正文允许换行；发送/接收气泡可以采用主题绿的浅色背景与 `var(--card)`，但**不能硬拷 Moect 的紫色聊天主题**。列表中的附件状态用简洁灰色副文本，只有真正错误才触发 warning。

### 5.3 引用与合并转发：最容易“看起来成功却不完整”的部分

Moect `wx4/reader.py::_describe_appmsg` 中，引用回复通常解析 `refermsg`，包含被引用者、原始内容、消息标识。若同一快照仍保存原消息，详情应使用明确 ID 定位；如已无原消息，只显示引用 payload 内已有的摘要，**不伪造完整原文**。

Moect [`wx4/forward.py`](https://github.com/mofan6/Moect/blob/ae5a344ac41dc1ac46bf6bfe0b8f8341487a7835/wx4/forward.py) 读取 `recordinfo/dataitem` 并将内部成员转换成消息结构，其代码采取递归深度最多 6、总处理条数预算以及 16 MiB XML 尺寸上限。适合借鉴**有界递归和保留 `truncated` 的原则**。新代码实现应明确：

- 转发作为一条**父消息**，内部是一棵包含子消息的树，而不是拉平成同一个会话的普通时间线。
- `forward.total`（解析声明/发现的总条数）与 `forward.parsed_count`（实际成功还原条数）分开；达到上限必须 `truncated=true` 和显式备注，不能静默少导。
- 转发中的图片/文件要通过自己的资源线索匹配；不能因为找到了一个文件名近似的全局附件就标记“已恢复”。
- 若原始 XML 不完整，必须保存父消息和能解析的文本摘要，状态标记 `partial`，不能删除整条消息。
- JSON 格式优先保留嵌套树；Markdown/TXT 可缩进展示；HTML 通过可展开面板而不是在列表中直接铺满数千条转发消息。

---

## 6. 资源恢复：把 wxMoments 已有解码能力接到聊天消息上，而非复制一套

### 6.1 现状与真正缺口

wxMoments [`src/wechat_decrypt_tool/modules/media_decrypt.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_decrypt_tool/modules/media_decrypt.py) 已有多类 DAT 图片解码、WXGF 解码、表情资源处理、SILK 转浏览器音频等路径；[`media_cache.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_decrypt_tool/modules/media_cache.py) 及 [`sns_media.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_decrypt_tool/modules/sns_media.py) 负责本地与 SNS 资源。新模块最主要的缺口不是重写 AES，而是**给定某条聊天消息，可靠定位该消息对应的本地文件/语音块/远端元数据**。

Moect `core/resources.py` 通过：消息本身的 XML/Protobuf 线索、`MessageResourceInfo` 类资源表、`ChatName2Id`、`Name2Id`、`server_id`、`local_id+type+time` 等多条件交叉匹配、账号和会话附件目录索引，最后才进入 DAT/AES/SILK 解码。尤其 [`core/resources.py#L115–196`](https://github.com/mofan6/Moect/blob/ae5a344ac41dc1ac46bf6bfe0b8f8341487a7835/core/resources.py#L115-L196) 明确指出：**资源库的 `ChatName2Id` 与消息库的 `Name2Id` 不是同一 ID 空间**。这不是可有可无的小细节；混用会把别的消息资源错误附到当前聊天。

### 6.2 应新增 `ChatResourceResolver`，不新增第二个 `MediaDecryptor`

推荐逻辑：

```text
ChatMessage / ResourceHint
    ↓ 找服务器消息 ID、局部消息 ID、消息日期、会话 UID
资源库的严格关联（含独立 ID 映射）
    ↓ 找消息显式 MD5 / URL / 文件名 / 附件相对路径
会话内附件索引优先（仅当前账号、当前会话）
    ↓ 文件存在、路径边界与文件头验证
共享媒体解密与格式识别函数（wxMoments 现有实现）
    ↓ 返回本地资源的原图、缩略图、转换版本与真实性标签
仅导出此消息所引用的文件，生成资源清单
```

资源解析应按身份置信度排序：精确源 ID/资源表关联 > 消息内摘要/明确附件路径 > 同会话文件名与时间联合匹配 > 仅文件名。最后一级若存在歧义，**报告 unresolved，不猜**。即便同文件名有多个路径也不能简单选“离消息最近的一个”。不使用跨账号全盘模糊扫描，也不按导出时间将“未明确引用的所有附件”顺手备份。

应有一个共享、薄的媒体适配层：

```python
@dataclass(frozen=True)
class MediaResult:
    status: Literal["available", "thumbnail_only", "missing",
                    "encrypted", "unsupported", "corrupt", "skipped"]
    original_path: Path | None
    preview_path: Path | None
    kind: str
    mime_type: str | None
    sha256: str | None
    provenance: dict
```

**原件与预览是不同对象。** 例如 GIF 动图、WXGF 原图、编码不兼容的 MP4，有时候只能生成可播放的转换版。建议如有原件则保留原始字节（独立 hash），另建 `preview`；若只得到缩略图就标记 `thumbnail_only`，不能作为 original。

### 6.3 网络策略必须与本项目一致，而不是套 Moect 的下载选项

Moect 有白名单 CDN 下载及失败诊断（`core/resources.py::_download/_network`），wxMoments 朋友圈导出也存在“尝试补充下载”的路径。但聊天记录用户可能更关心离线归档与隐私。推荐：

- **预览默认仅使用本地缓存**，避免滚动查看就触发远端资源请求、额外占网或改变缓存状态。
- 导出选项明确列出“仅保存本机已有资源”（默认）和“尝试补充可访问的远端媒体”（用户显式选择）。两者的后端日志与缺失统计必须不同。
- 若涉及 CDN URL，使用既有鉴权链路与受控域名规则，防止 SSRF、跨账号凭据滥用、未授权重定向、URL 中敏感 token 泄漏。
- 图片/表情缺失必须显示是**未缓存、密钥无效、仅缩略图、格式不支持、校验失败、用户选择跳过**中的哪种；不同状态在导出报告中可机器读取。
- 不能假设微信本地所有附件必然完整；用户在微信已删除/清理缓存时，尊重真实缺失。

### 6.4 资源回归必须同时保护朋友圈

若为复用聊天引入底层媒体函数重构，必须对 wxMoments 现有 `sns_media.py` / `media_decrypt.py` 做回归测试：同一组原始 DAT、WXGF、SILK、微信评论表情等，原先能够恢复的资源不能退化。**优先编写聊天侧 Adapter 调用现有函数；只有测试证明必要时，才把两边共有能力抽成公共服务。** 否则“抽象更漂亮”的改造可能无意破坏朋友圈导出。


## 7. 交互与视觉规范：每一步与现有三个 Tab 对齐

这里严格区分**会话选择**与**消息筛选**：用户勾选的是要导出的聊天会话，筛选条件决定导出这些会话内的哪些消息。不能把“勾选会话”与“选中某条消息”做成同一套索引选择状态。

### 7.1 页面生命周期：进入 Tab 不等于开始解密

| 页面状态 | 实际表现 | 用户操作 | 后端行为 |
|---|---|---|---|
| 未检测账号 | `.moments-head` 标题“聊天记录导出”，次要文字“未连接微信” | 点击“刷新” | 寻找账号，检测所需数据库；不遍历全部消息 |
| 检测到账号但聊天库未就绪 | 标题与同款说明提示“需要整理本机聊天缓存” | 点击“刷新” | 后台建立聊天快照，复用账号密钥工作流 |
| 正在刷新 | 刷新按钮“刷新中…”、按钮 disabled，使用现有 `startJob()` 浮窗 | 可切换其它 Tab | 后台工作不因切换页面而丢失；取消只停止当前聊天刷新 |
| 准备完成 | 会话列表、数量、搜索和分页出现；没有自动全选 | 搜索/筛选/预览/勾选 | 每页只读取所需会话摘要 |
| 部分数据可用 | 仍展示已验证的会话，页首简洁警告 + 详情 | 查看失败明细或重试 | 标记未成功的库和功能；不谎称完整 |
| 不支持版本 | 卡片内显示“未能识别当前消息数据库结构”，不以 0 条冒充 | 打开诊断日志 | 保存只含结构/路径/错误码的诊断（不含聊天正文/密钥） |

不必为新功能增设“首次欢迎向导”“独立首页”“设备选择器”之类在 wxMoments 中不存在的冗余 UI。若找到多个账号而无法合理确定，应列出**简洁账号选择框**并记住上次选择，而不是以最大 SNS 数据库自动选到另一个账号。用户已在朋友圈中确认账号时，聊天默认沿用，但聊天仍能处理不存在 SNS 的账号。

### 7.2 会话主列表：视觉直接继承 `.row`，数据独立

推荐栏位：`勾选框 + 会话名`、`最近消息摘要`、`最近时间`、`预览按钮`。头像不是必须；若可用可在会话名旁放小圆形图片，否则显示统一文字首字母/默认头像。避免把头像从公网逐行抓取当作主列表加载前提。

- 列表容器：`class="list"`，行元素：`class="row chat-row"`；借用 `.row .t`、`.row .d`、`.muted`、`.pager`，仅定义 `grid-template-columns` 的聊天专属覆盖。
- `row.onclick`：点击文字/非按钮区域可切换选中，行为对应朋友圈 `m-list` 的 `toggleM`；单独的“预览”图标按钮 `stopPropagation()`，**仅打开详情**。按住 Shift 进行范围选择；空格勾选；上下方向键移动焦点，保持 `:focus-visible`。
- 默认排序：最近活跃（与会话的用户预期一致）。可选“名称”与“最近活跃”即可，第一版无需建立 Moect 的复杂“导出频次/群成员数/ID 多维排序”。
- 搜索：同时匹配备注、昵称、UID、可用群名（前端过滤已加载的会话元信息，或由后端安全搜索）。不要每输入一个字符就解密并扫描所有聊天全文。
- “全选”：必须明确作用范围（当前筛选后全部会话，而非仅当前 50 行），如果后端存在未加载的搜索结果，则用服务端条件令牌或先取得完整小型会话 ID 集。避免 `Set` 中只存当前页索引，翻页/排序后错选。
- 会话数量显示“符合条件 N 个 · 已选 M 个”，而不是把总消息数误写成会话数。无完整计数时显示“已加载 N 个”，不能伪造精确总量。

**明确不移植** Moect 的完整消息列表右侧栏、独立账号头像栏、桌面窗口顶栏。wxMoments 的主内容宽度及卡片密度更简单，专门为聊天再搞一个复杂多栏布局会破坏产品一致性。

### 7.3 筛选弹层：沿用朋友圈的结构，不共享 DOM 状态

已存在的朋友圈筛选层：`#m-filter-overlay`、`.filter-modal`、`.fm-head`、`.fm-tabs`、`#fm-pane-friends`、`#fm-pane-groups`、`.fm-dates`，见 `index.html#L143–190`。新聊天应该：

```text
<div id="chat-filter-overlay" class="overlay" hidden>
  <div class="filter-modal" role="dialog" aria-modal="true">
    <div class="fm-head">
      <strong>筛选聊天记录</strong>  [关闭]
    </div>
    <div class="fm-tabs">[会话] [分组]</div>
    <div class="fm-dates">
      开始 [日期]  结束 [日期]  [类型选项]
    </div>
    <div id="chat-filter-content">独立的好友/群聊选择或已有标签</div>
    <div class="fm-foot">[完成]</div>
  </div>
</div>
```

这段是**布局契约示例**，不是要求逐字替换原始 DOM。保留 `.filter-modal` 的尺寸、标签布局和 `.fm-foot`；新 ID 必须 `chat-*`，不要动 `m-start/m-end/m-friend-list`，否则朋友圈和聊天切换后筛选状态互相污染。

筛选能力应分三层：

1. **会话范围**：好友、群聊、可选公众号/特殊类型；按备注/昵称/UID 搜索；使用现有微信标签或自定义好友分组快速选择一组私聊会话。标签成员与对应会话取交集。
2. **消息范围**：开始/结束日期、关键词、消息类型（全部/文字/图片/视频/语音/文件等）；“关键词”的具体语义为消息正文或已解析的结构化标题，不包括私有二进制字节。仅浏览当前聊天时可筛选发送者；批量导出若选择发送者则需明确对哪种会话生效。
3. **导出资源选项**：包含系统消息、保存图片、保存视频、保存语音、保存文件、包含头像、仅本机资源、尝试补全远端。形式可为同一弹层的底部简洁开关；避免为每个文件类型另开独立菜单。**消息本体与资源分离：取消图片下载不等于删除该图片消息。**

日期规则必须一致：若只选日不选分钟，开始为当日 00:00:00，结束为当日 23:59:59（以声明的时区计算）；空日期为无限边界；结束早于开始立即用现有 `notify("结束日期需晚于开始日期", "warning")` 同款反馈。刷新之后保留已应用条件，直到用户明确清除。切换到朋友圈 Tab 不改变聊天的过滤器。

**微信标签是选择器，不是聊天消息源。** 当前 `server.py::_group_view()` 返回 `members=[{wxid,name}]`；`wechat_labels.py::label_records()` 的成员列表还带 `status/complete/unmatched/ambiguous` 之类状态。聊天可以读取现有 `moments_groups.json` / `moments_labels.json` 结果，不能另建一份“聊天标签”导致两边不一致。标签可能尚未同步、存在失配或被用户本地修改，应显示“部分成员未匹配”，并在导出前要求用户确认是否按已匹配成员继续。

**必须额外处理一个真实的后端耦合**：现有 `/api/moments/groups` 调用 `server.py::_group_records()`、`_group_view()` 和 `_label_views()`；它们依赖 `_current_account()`，而 `_current_account()` 又从 `_MOMENTS["account_info"]` 获取账号，`_group_view()` 还计算朋友圈 `total_posts`。因此**聊天 Tab 不能简单调用 `/api/moments/groups` 就声称标签已复用**，否则在朋友圈从未初始化时仍会失效。应从已经选定的聊天 `AccountContext.account_id` 出发，只读调用 `wxmoments.load_groups(_groups_path())` 按账号筛选自定义组、调用 `wechat_labels.load_store(_labels_path())` 与 `wechat_labels.label_records(store, account_id)` 取得标签成员及状态，输出聊天专属的精简 `ChatMemberGroup` 视图。该路径只复用同一份存储数据和现有标签算法，不通过朋友圈总帖数计算。若当前尚无已导入标签，仅显示“尚无可用微信标签；可先同步联系人/标签”，聊天的无标签普通导出仍必须可用。

**不建议**把朋友圈标签行的 `total_posts/new_posts/last_seen_posts` 直接带进聊天界面；它们统计的是朋友圈动态。聊天界面只显示“X 位好友 / Y 个可导出会话”等真实数据，默认也不承诺“新消息统计”——直到建立独立的会话快照变化逻辑后才可增加。

### 7.4 预览：用 wxMoments 的「详情浮层」，但显示多个消息

当前朋友圈的 [`openPostDetail()`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/app.js#L1116-L1155) 打开 `#pd-overlay`，展示标题、日期、正文、九宫格图片、点赞与评论；样式为 `#pd-modal`、`.pd-body`、`.pd-text`、`.pd-media`。聊天应该创建同构的 `#chat-preview-overlay`，使用同样的 `overlay` / `fm-head` / `fm-close` / `.pd-modal` 视觉，但**不能把多条消息塞入朋友圈那一条 post 的 DOM 或复用 `#pd-body`**。

建议聊天预览结构：

```text
┌──────────────────────────────────────────────┐
│ 与 Alice 的聊天                2022—2026  [✕] │
├──────────────────────────────────────────────┤
│ [消息关键词] [全部/图片/文件] [开始] [结束]   │
├──────────────────────────────────────────────┤
│              [加载更早消息]                  │
│  2026-10-01                                   │
│ Alice  09:30  [文字消息／图文／引用卡片]     │
│ 我     09:31        [回复消息]                │
│             系统消息/撤回提示                 │
├──────────────────────────────────────────────┤
│ 已加载 60 条 · 仅显示缓存内资源              │
└──────────────────────────────────────────────┘
```

这里不要求逐像素模仿微信聊天主窗口。通过 `var(--brand)`、`var(--card)`、`var(--muted)`、统一字号和间距建立产品一致性。时间分隔行/系统消息居中；发送者身份的显示须按真实账号和群聊成员解析，不能只根据 `sender == my_wxid` 猜测所有未知消息都来自“我”。

预览加载策略：首次仅请求最近 40–80 条，收到 `{messages, next_cursor, has_more}`；“加载更早消息”使用旧游标向上拉取，插入后保持当前 scroll anchor，避免视图跳跃。关键词/消息类型/日期改变时，重置游标并用新的筛选签名发请求；忽略过时响应。当前 `refreshTimeline()` 已使用 `timelineRequest` 序号避免异步竞态（`app.js#L1023–1053`），新聊天亦须保留类似保护。

预览媒体默认只呈现已缓存内容；详情中资源显示独立加载状态。点击合并转发进入同一弹层内可返回的“转发详情”子层，不新开复杂多窗口。点击引用若目标消息在归档快照中可定位则滚动到目标，不能定位则显示已有的引用摘要。用户点击“导出”后应能看到对应的任务进度，无需先关闭预览。

### 7.5 选中、导出、任务和反馈：对齐现有行为

当前朋友圈 [`m-export.onclick`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/app.js#L1258-L1272) 收集 `picked` 并调用 `/api/export`，接着 `startJob(res.job, ...)`；公众号同理。聊天应该：

1. 用户明确勾选会话，顶部 `导出` 按钮根据选中数量启用，按钮保持绿色 `primary` 样式；单会话也可以在行内放独立“导出”，但不应出现两套不同弹窗。
2. 提交 `POST /api/export {type:"chat", sessions:[...], filters:{...}, formats:["html","md"], media_options:{...}, snapshot_id:"..."}`；服务端校验会话确实属于当前账号和快照，不能仅相信前端字符串。
3. 后端立即返回 `{ok:true,job:<id>,dir:<path>}`，前端复用 `startJob()`，显示“聊天记录 · M 个会话”，并通过已有 `/api/job/<id>` 轮询进度。
4. 导出时禁止自动刷新底层快照；失败和取消只清除本次临时输出。若用户切换 Tab，导出继续执行，回来仍可查看任务。
5. 发生部分资源不可恢复时，若文本和元数据已可靠写盘，**任务可以完成并带 warnings**；前端明确区分“归档完成，但 XX 个资源未保存”和真正的“任务失败”。不能把所有警告都无条件显示为“操作失败”。

不要把聊天功能的日志、可取消任务、结果状态另写进新的 LocalStorage 任务面板。继续用现有 `floating.open`，其显示位置和停留时间都是项目统一的一部分。`web_runtime.start_job` 当前只将任务存于内存，重启后任务状态不能恢复：**第一版可以沿用此行为**，但不能声称已有任务永久保存；若需要断点续传，应另立需求，不在本次集成中临时发明复杂工作流。

---

## 8. 具体后端接口契约（与现有 FastAPI 对齐）

为了不干扰旧的 `/api/moments/*` 与 `/api/contacts/*`，推荐聊天读取接口采用 `/api/chat/*`；**导出仍走现有 `/api/export` 分发**。按现有工程风格，直接在 `server.py` 增加少量 `@app.get/@app.post` 门面函数，领域操作交由 `wxchat.py`；底层数据库与消息解析交给同一 `wechat_decrypt_tool/modules/` 目录中的 `chat_reader.py`。此阶段**不引入 APIRouter、另一个 server 入口或新的账户服务对象**。避免 `wxchat.py` 反向 `import server`，而是由路由将已解析的当前账号上下文、密钥获取回调及 Job 工厂传入业务函数。

| 路由 | 动作 | 请求 | 响应要点 |
|---|---|---|---|
| `GET /api/chat/status` | 页面恢复与就绪检查 | 无 | `ok,ready,account,snapshot_id,refresh_job,warnings,capabilities` |
| `POST /api/chat/init` | 与朋友圈“刷新”同名的聊天快照更新 | `{account?: string}` | `{ok,job}`，重用现有 job |
| `POST /api/chat/sessions` | 读取/筛选会话列表 | `{snapshot_id,query,scope,page,page_size}` | `{sessions,total,page,page_size,snapshot_id}`；会话信息少，可支持数字页码 |
| `POST /api/chat/messages` | 阅读一段对话 | `{snapshot_id,conversation_id,cursor?,limit?,filter?}` | `{messages,next_cursor,has_more,snapshot_id}` |
| `POST /api/chat/message_detail` | 获取引用、转发等较大的详情 | `{snapshot_id,conversation_id,message_id}` | `{detail,resource_summary,partial}` |
| `POST /api/export` `type=chat` | 导出聊天记录 | `{snapshot_id,sessions,filters,formats?,media_options?}`（默认格式为 HTML+MD） | `{ok,job,dir}`，任务明细沿用既有接口 |
| `GET /api/job/{job_id}` | 读任务进度 | 不新增 | 现成 `Job.to_dict()` |
| `POST /api/job/{job_id}/cancel` | 取消任务 | 不新增 | 现成取消标志 |

建议请求/响应示例（**设计契约，非当前已存在的路由**）：

```json
POST /api/chat/sessions
{
  "snapshot_id": "snap_20261103_abcd",
  "query": "实验室",
  "scope": "all",
  "page": 0,
  "page_size": 50
}
```

```json
{
  "ok": true,
  "snapshot_id": "snap_20261103_abcd",
  "sessions": [
    {
      "conversation_id": "example@chatroom",
      "display": "实验室讨论群",
      "kind": "group",
      "last_time": 1790000000,
      "last_summary": "[文件] 数据分析.pdf",
      "unread": 0,
      "has_messages": true
    }
  ],
  "page": 0,
  "page_size": 50,
  "total": 1
}
```

```json
POST /api/chat/messages
{
  "snapshot_id": "snap_20261103_abcd",
  "conversation_id": "example@chatroom",
  "cursor": null,
  "limit": 60,
  "filter": {
    "start_date": "2026-01-01",
    "end_date": "2026-10-31",
    "timezone": "Asia/Shanghai",
    "kind": "all",
    "keyword": "测量"
  }
}
```

```json
{
  "ok": true,
  "snapshot_id": "snap_20261103_abcd",
  "messages": [
    {
      "message_id": "opaque-message-id",
      "server_id": "9876543210987654321",
      "conversation_id": "example@chatroom",
      "sender_id": "wxid_example",
      "sender_display": "某成员",
      "create_time": 1780000000,
      "kind": "text",
      "text": "一次测量记录",
      "extra": {},
      "resources": [],
      "parse_status": "parsed"
    }
  ],
  "next_cursor": "opaque-cursor-token",
  "has_more": true
}
```

这些值均为**虚构接口示例**，不能混同 GitHub 源码已有能力。严格约定：

- 业务参数不得直接成为 SQL 表名、绝对文件路径或命令行参数。会话 ID 只参与经过转义/白名单的表名生成及参数化 SQL 查询；用户传入的 `snapshot_id` 必须在当前账号已发布快照中校验。
- `page_size` / `limit` 有硬上限（建议会话页最多 100、消息页最多 100）；搜索关键词有长度上限；所有日期必须校验；`start <= end`。
- `get_status()` 不扫描整库，必须快速返回已知状态；刷新与导出各自异步。前端 `api()` 的超时为 60 秒（`app.js#L16–43`），同步大查询必然是错误用法。
- 未找到消息、没有该会话、旧快照、缺文件、未支持 schema 分别给不同错误码/状态；保持外层 `ok/msg` 一致，并为程序补充机器可读 `code`（可选）。
- 若将来前端需要媒体实时预览，应新增只读受限资源路由或返回安全 data URI；**绝不能由浏览器提交任意本地文件路径，然后后端直接 `FileResponse` 打开**。

### 8.1 `chat/status` 的恢复与同步策略

`restoreMoments()`（`app.js#L353–376`）会在加载页面时向 `/api/moments/status` 恢复已就绪状态。聊天应在切到 `chat` Tab 时调用一次 `/api/chat/status`，并用独立 `chatState.loaded/refreshing/snapshotId` 进行状态判断；如正有 `refresh_job`，可直接调用现有 `startJob` 恢复浮窗；如有快照，加载会话首页。不强迫刷新 SNS；不因朋友圈 `mState.inited=false` 清空聊天页。

**不能把成功提示写成“已读取全部历史记录”。** status 只能表明当前快照已发布且可用；覆盖范围需由 `capabilities/coverage/warnings` 呈现，如：`2/3 消息分片通过校验`，而不是 `ready=true` 就意味着全量。

### 8.2 唯一推荐的最小实现形态（纠正“独立 chat_export 包”的过度设计）

经对照 `src/server.py` 的实际职责，**不推荐第一版创建 `wxchat.py` 与 `wechat_decrypt_tool/modules/chat_reader.py` 七个文件**。这虽然模块化，却易在心理和代码结构上形成一个与现有 wxMoments 并行的新服务。应该沿用项目已经采用的“顶层业务编排文件 + `wechat_decrypt_tool/modules/` 底层能力”模式：

| 文件 | 单一职责 | 复用的现有实现 |
|---|---|---|
| `src/wxchat.py`（新） | 聊天专属业务逻辑：扫描当前账号、会话筛选、消息分页、导出、缓存版本；不是新的 App/Server | `wxmoments.AccountInfo`、`wxmoments.load_config()`、`wechat_labels.label_records()`、`wxmoments.sanitize_folder_name()`、`Job` |
| `src/wechat_decrypt_tool/modules/chat_reader.py`（新） | 从已验证的 SQLite 快照解析会话/消息、ZSTD、复杂 XML、资源候选及校验状态；按实际 schema 拆分内部函数 | 同目录的 `account_helpers.py`、现有媒体/解密模块及其工具 |
| `src/web/chat.js`（新） | 只存 `chatState`、聊天 tab DOM、筛选、预览、下载触发；通过 `window.chatView` 暴露极少入口 | 既有 `api()`、`notify()`、`show()`、`renderPager()`、`startJob()`、`askConfirm()` |
| `src/server.py`（旧） | 注册少量 `/api/chat/*` 端点、`/api/export` 新分支；重业务转给 `wxchat` | 同一个 FastAPI 实例、统一 Job routes |
| `src/web/index.html`（旧） | 增加 tab、panel、弹层、chat.js script | 现有 HTML 组件结构 |
| `src/web/app.js`（旧） | 只修改 `switchTab`、Tab 点击事件及 Esc 钩子 | 其余 `mState` / `cState` / `state` 不动 |
| `src/web/style.css`（旧） | 最后一组 `.chat-*` 差异样式，窄屏四 Tab 布局 | **同一个** `:root`、同一个暗色媒体查询，不新增 chat.css |

**按行为而非预想职责拆分：**只有当聊天资源定位、离线导出自身复杂到难以单测时，才在 `wechat_decrypt_tool/modules/` 下追加 `chat_resources.py` / `chat_exporter.py`；其功能边界是“聊天新增数据逻辑”，不能复制 `wechat_decrypt_tool/modules/media_decrypt.py` 已有的算法和系统环境。

#### 建议的入口伪补丁——对现有代码的实际插入点

`src/web/index.html` 的既有 `nav.tabs` 只加第四项，第三个 panel 之后加聊天 panel；底部的 `app.js` 后加一行 `chat.js`。`src/web/app.js` 的 `switchTab` 中只加：

```js
show($("panel-chat"), which === "chat");
$("tab-chat").classList.toggle("active", which === "chat");
if (which === "chat") window.chatView?.enter();
// 既有 if (which !== "wechat") stopWatch(); 等分支保留原样
```

并添加一个点击绑定：

```js
$("tab-chat").onclick = () => switchTab("chat");
```

这不是要求 Agent 把其他页面逻辑重新排版为 Tab 配置表。不要因出现第四个选项就重构 `switchTab`、重写 `stopWatch()` 或抽象出动态路由管理器。为处理 Escape 键，可在已有全局按键处理器最后增 `window.chatView?.closeTransient?.()`，并确保仅在聊天弹层显示时响应；聊天列表的 `Ctrl+A` 可在 `chat.js` 内对焦点和容器限定，不需影响全局列表。

`src/server.py` 继续用现有 `@app.get` / `@app.post` 模式：

```python
# 下列是“放在哪里”的示意，不是已经存在的函数或可直接执行的补丁。
@app.get("/api/chat/status")
async def api_chat_status():
    return wxchat.status()

@app.post("/api/chat/init")
async def api_chat_init(payload: dict):
    return wxchat.start_refresh(payload, start_job=start_job, acquire_key=_moments_acquire_key)

@app.post("/api/chat/sessions")
async def api_chat_sessions(payload: dict):
    return await run_in_threadpool(wxchat.sessions, payload)

@app.post("/api/chat/messages")
async def api_chat_messages(payload: dict):
    return await run_in_threadpool(wxchat.messages, payload)

@app.post("/api/chat/message_detail")
async def api_chat_message_detail(payload: dict):
    return await run_in_threadpool(wxchat.message_detail, payload)
```

`api_export()` 的既有分派末尾再加一个 `type == 'chat'` 分支，调用 `wxchat.start_export(...)`，返回 `{"ok":True,"job":id,"dir":...}`。**不要额外实现聊天专用 Job 查询/取消端点。** `wxchat.start_refresh/start_export` 内部负责账号级锁、任务检查和 snapshot 一致性，仍使用现有 `Job.check_canceled()` 和 `job.finish()`。

**关键数据接口**：`wxchat` 将前端 `session_id`（稳定、服务器内部验证的会话 ID）、`filters`、`snapshot_id` 转成 reader 的迭代器；后端不能把 `db_path`、SQL 表名、账号任意路径暴露给前端作为可控参数。底层 `chat_reader` 只能打开已登记的账户快照和已发现表；所有变量 SQL 取参数绑定，动态表名必须由已验证的 schema 自动产生并安全引用。

### 8.3 账号与状态：避免伪装成“两套微信实例”

聊天操作必须使用 `wxmoments.AccountInfo(account, wxid_dir, db_storage_dir)` 的同一账号身份定义。`server.py::_moments_acquire_key()` 已完成配置 → 已保存密钥 → 微信进程扫描的优先级流程，**聊天不再另写密钥获取模块**；由于现有 `wxmoments.find_account()` 以 SNS 为前提，允许通过增量 `find_chat_account()` 提供聊天数据库存在时的候选发现，但应复用根路径、账号命名、配置优先级及账号绑定规则。

后端可以有一个**小而必要**的 `_CHAT` 状态（当前账号 ID、快照引用、已确认 schema、就绪/告警），但它不负责重新管理微信进程、标签存储、媒体密钥或全局配置；只相当于现有 `_MOMENTS` 的聊天业务缓存。即便 SNS 和 chat 各有就绪标志，**同一源账号定位必须一致**；若账号配置或自动发现发生变化，页面应清晰提示切换，不能默默把 A 的联系人配到 B 的聊天内容。

聊天底层可以保有专属**不可变的解密快照**，这是为防止现有朋友圈刷新覆盖数据库文件和长导出读取不一致而必要的技术隔离；但这个快照必须存在既有 `runtime/` 内，**不能发展成持久运行的第二个数据库管理产品**。启动和清理都使用 wxMoments 当前工具的生命周期；不会出现“先连接 Moect 再连接 wxMoments”的任何用户步骤。

---

## 9. 大规模聊天的工程约束：当前旧解密器不能原样承担全部负载

### 9.1 当前真实瓶颈已经能从源码确认

[`wechat_decrypt.py::WeChatDatabaseDecryptor.decrypt_database`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_decrypt_tool/modules/wechat_decrypt.py#L687-L735) 在方法内部：

- `encrypted_data = f.read()`：把整个加密库读进内存（L839–850 左右）。
- `decrypted_data = bytearray()`：又积累整份明文数据库（L917 左右）。
- `_parse_sqlcipher_wal_frames()` 使用 `wal_path.read_bytes()`（L289–332），`_merge_sqlcipher_wal_into_decrypted()` 构造页面字典并 `bytearray()` 重新组装（L360–426）。
- 解密主循环出现 HMAC 不匹配时记录告警并仍尝试解密（L944–973），AES 解密失败时填零页并继续（L990–1035），最终存在 `_finalize(True)` 的路径（L1120 附近）。这符合某种“尽可能恢复”的容错意图，但**不能让聊天模块把该结果理解为完全、逐页验证的有效原始数据库**。
- 最终输出目录使用 `account_output_dir / db_name`；同名源库失去相对路径区分。

朋友圈已能工作的解密函数，不意味着把十几个多 GB 的聊天消息库放进去仍能稳定运行。不能把“新加聊天 UI”评为低风险任务，数据层是本次集成最大工作量。

### 9.2 必须引入严格的 `SnapshotResult` 状态，而非只返回一个路径

新聊天数据层应对每个 DB 记录：

```python
class SnapshotResult:
    source_relpath: str
    destination_relpath: str
    source_bytes: int
    page_count: int
    hmac_warnings: int
    failed_pages: int
    wal_found: bool
    wal_committed: bool | None
    integrity: str                # ok / warning / failed / not_checked
    usable_for_messages: bool
    diagnostics: list[str]
```

推荐完成定义：

- **完整成功**：所有承诺处理的数据页通过校验、WAL 合并到已确认提交边界、最终 SQLite 完整性检查通过、数据库 schema 满足要求。
- **降级可读**：SQLite 能读，但有 WAL 未完全应用、HMAC 异常、部分消息库失败或有限支持的字段。UI 必须显示局部结果并报告具体缺失，禁止标注“完整备份”。
- **失败**：数据结构损坏、密钥不匹配、无法按规范生成可靠快照、账号与库不匹配等；不能直接用损坏文件生成看似正常的完整导出。

需要按数据页/固定块流式处理，而非仅把已有 `f.read()` 改成“分几次读”但最后仍将所有结果放入一个 `bytearray()`。WAL 必须按有效提交帧和 checksum 规则处理，不因某一帧解密失败就填 0 并仍宣称主库与 WAL 合并完整。临时文件写满或取消后必须删除临时产物，而不是覆盖上次成功的快照。

**补充语义**：即使各数据库本身都有一致快照，也不意味着不同 SQLite 文件拥有跨库原子事务一致性。必要时记录各库抓取区间、最后可读消息时间、源文件是否发生变更。勿承诺“精确实时全量”。

### 9.3 快照、任务与前端缓存的版本隔离

建议为每次刷新生成不可变 `snapshot_id` 并绑定当前 `account_id`、DB 清单与 schema 版本。流程：

```text
refresh 请求
  → 创建 job / 取得账号级 snapshot 锁
  → 从当前账号读取密钥凭据与 DB 清单
  → 生成临时快照目录，校验所有将使用的库
  → 建立会话索引与支持能力清单
  → 原子发布新 snapshot_id
  → 清理不再被任何活跃导出使用的旧临时快照
```

导出任务启动时固定 `snapshot_id`，直到完成都读同一份快照。若用户同时点击朋友圈刷新/标签同步、聊天刷新、聊天导出，必须划分“只读快照”与“会重写共享文件”的操作：

- 聊天快照正在发布时，不可覆盖被预览/导出使用的数据库文件。
- 既有朋友圈使用的 `runtime/output/databases/<account>` 是可变的解密结果目录（`wxmoments.py::_decrypt_selected`）；不要让聊天索引长期引用该路径并假设它永不改变。
- 第一版优先在聊天内部保存独立不可变快照，底层密钥提取按账号串行化，不强行修改朋友圈的工作流程。
- 前端的 `chatState.snapshotId` 改变后失效当前游标、缓存消息和媒体预览；旧 `selectedConversationIds` 与新会话列表重新取交集后再启用下载。
- 项目长期整理惯例是只保留完成的最新交付，但程序运行时对用户聊天数据的保留时间属于产品配置，不应擅自自动删除用户历史归档；只清理可再生成的 `.partial` 临时快照和退出引用的旧缓存。

### 9.4 SQL / 界面搜索的性能边界

时间范围属于可向数据库下推的条件；作者、类型、关键词可能需要解析后才能判定。不要在每次预览关键字搜索中全表扫描并重建上万条 XML 内容。如果数据库存在安全可用的现成搜索索引，可经验证后利用；否则第一版采取**后台有上限的文本索引**或分阶段扫描，在 UI 中显示“正在搜索”；不能声称 100 万条记录任意关键词搜索必然瞬间完成。

应用层 k-way merge 若每个分片能使用合适的索引，内存可以接近 `O(K+page_size)`；但底层 SQL 排序、跨分片 `Name2Id` 查询和资源全目录建索引可能引入额外成本。必须分别测量：快照阶段峰值 RSS、消息分页延迟、全文搜索耗时、媒体导出峰值 I/O 与磁盘消耗。**不要使用未测的固定性能数字宣传。**

---

## 10. 导出格式与离线查看：统一样式，但不继承 Moect HTML 皮肤

### 10.1 输出格式：优先延续现有“下载 HTML+Markdown”，其他作为高级能力

**之前按 Moect 的格式枚举先做 JSON/TXT/CSV、最后再做 HTML/Markdown 的开发顺序，容易让第四个 Tab 的最终产品行为与既有 wxMoments 不一致。此处明确修正：**公众号的 [`src/wechat_download/exporter.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_download/exporter.py) 一次导出 HTML 和 Markdown，朋友圈导出也有 MD/HTML/PDF；聊天的默认“下载”应首先生成**可阅读的 HTML + Markdown**，而不是优先呈现一堆结构化格式按钮。

| 格式 | 定位 | 真实功能要求 | 顺序 |
|---|---|---|---|
| HTML | 默认离线浏览 | P0 纯文字及时间/发送者可直接在断网时打开；P1 再加入资源播放、引用/转发层级、按需分片和索引 | **P0 必须** |
| Markdown | 默认可编辑/归档 | 每会话一份 `.md`，文件链接相对路径、引用和发送者清晰；未知类型保留显式占位 | **P0 必须** |
| JSONL | 程序化流式数据备份 | 一行一条消息，巨大归档的增量读取与校验友好 | P1 |
| JSON | 结构化存档与核验 | 分离消息、元数据、引用/转发结构及资源状态，64 位 ID 字符串化 | P1 |
| TXT | 轻量文本迁移 | 时间、发送人、正文、缺失资源标记 | P1 |
| CSV | 数据分析 | 扁平字段/一条消息一行、CSV 公式注入防护、UTF-8 BOM 兼容 | P1 |
| PDF | 极长聊天不适合作为默认格式 | 仅在可分页数据、字体和媒体语义可控制后再评估 | 可选以后 |

**交互设计**：主按钮只叫“下载”，按选中的会话与当前筛选生成默认 HTML+MD；如果后续增加可选格式，通过同款筛选窗的“导出选项”小区域或一个简短选项控件实现，绝不能出现三层“格式管理 / 队列管理 / 存储设置”的导出中心。资源完整与否是明确的导出结果状态，不是格式选项偷偷决定的。输出路径调用现有 `_output_root()` 并清晰返回 `dir`，不要新增聊天独立输出配置。

**离线 HTML 要求**：P0 的 HTML 不依赖 `/api/chat/*` 或 `localhost:8756`，可移动且能显示文字；P1 需要支持媒体和大规模分片，也仍然只是一个下载文件夹内的静态阅读页，不是一个新的 wxMoments 网页入口。使用现有 CSS 设计变量、字号和中文排版，允许仅离线档案内所需的轻量 CSS，禁止移植 Moect `viewer.html`。

### 10.2 Moect 的 HTML 设计真正值得借鉴的是可离线分片

[`core/exporting.py#L130–220`](https://github.com/mofan6/Moect/blob/ae5a344ac41dc1ac46bf6bfe0b8f8341487a7835/core/exporting.py#L130-L220) 对每条记录边读取边输出，HTML 导出把消息切到多个 `c000001.js` 之类数据分片中，每批约 500 条或 4 MiB 触发 flush。`ui/viewer.html` 以 manifest 存在分片清单，通过 `<script>` 加载消息并做小型缓存，这样用户以 `file://` 打开本地 HTML 时可以绕开直接 `fetch(file://...)` 通常会遭遇的浏览器跨源限制。

这属于**技术路径**，不是要求照抄其 `window.__wxChunk` 协议/代码。wxMoments 可独立设计：

```text
output/聊天记录/<account>/<export_id>/
├── index.html                    # 独立离线入口，使用 wxMoments 样式
├── manifest.json                 # 显示总数、快照、资源统计和时区
├── data/
│   ├── messages-000001.js        # 只含本次导出的脱敏消息记录
│   ├── messages-000002.js
│   └── ...
├── resources/
│   ├── image/
│   ├── audio/
│   ├── video/
│   └── file/
└── resource-report.jsonl         # 可逐项审计
```

`index.html` 可以直接内嵌由本次 manifest 导出的必要字段；`manifest.json` 作为机器可读副本，而浏览器不必在 `file://` 下单独去 fetch 它。数据片用**严格 JSON 安全转义**生成受控的 JS 数据载荷，严禁把原始聊天文本拼入脚本模板导致 `</script>` 结束标签注入。对于复杂文本、原始 URL、图片路径必须分别做 DOM 文本转义、URL 验证与路径约束。

离线阅读界面应采用项目一致的微信绿 `--brand`、系统字体、紧凑列表和浅/深色适配。此 HTML 是**用户导出的静态文件**，不需要运行 wxMoments 服务、连接微信、调用 `127.0.0.1:8756` 或注入密钥；移动时保留整个文件夹即可阅读。若文件太多，可另支持生成 `.zip` 打包，但不应把“压缩包”作为唯一阅读方式。

### 10.3 不把消息预览与最终 HTML 查看器做成两套完全不同的产品

目标一致性不是写同一份 UI 代码在两个环境勉强运行，而是共享可描述的**展示数据契约 + CSS 风格令牌**：

- 浏览器 Tab 在线预览只加载最近消息，局部资源可以走受控的本地 API；离线 HTML 使用随导出包保存的资源相对路径。
- 两者使用相同的 `kind` 标签、时间格式、未知类型占位、媒体状态提示、引用/转发展开逻辑和消息摘要算法。
- 视觉上的颜色、字号、边框、行间距、日期分隔和卡片不应一边是 wxMoments 绿色、另一边是 Moect 紫色。最终查看器的 CSS 可以从 wxMoments 定义令牌构建独立静态样式文件，不直接引用运行中的 `/static/style.css` 路径。
- 离线 HTML 不应尝试连接外网获取头像或远程 CDN；缺失的图片使用局部占位；确保断网、没有运行 wxMoments 服务时仍能完整展示已存数据。

### 10.4 每次导出至少附带可审计的 manifest

建议包含：

```json
{
  "application": "wxMoments",
  "schema_version": 1,
  "account": "<account-id>",
  "snapshot_id": "<snapshot-id>",
  "created_at": "2026-11-03T19:00:00+08:00",
  "time_zone": "Asia/Shanghai",
  "format": "html",
  "sessions_requested": 3,
  "sessions_exported": 3,
  "messages_exported": 12000,
  "messages_unknown_type": 7,
  "resources": {
    "available": 100,
    "thumbnail_only": 3,
    "missing": 5,
    "encrypted": 1,
    "unsupported": 2,
    "corrupt": 0,
    "skipped": 18
  },
  "warnings": ["部分附件仅存在缩略图"],
  "files": ["index.html", "resource-report.jsonl"]
}
```

**以上是示例字段，不是实际统计。** `messages_exported` 必须以成功写入的行数为准，`messages_unknown_type` 应被纳入消息总数；不要默认总数等于 `SessionTable` 声称的计数。资源报告应含原始文件摘要、导出后内容哈希、资源来源、转换状态；但不含密钥、敏感 token 或个人隐私日志。CSV 应预防 `= + - @` 开头的公式注入（Moect `core/exporting.py::csv_cell` 有相应处理思路）；面向 Excel 的 UTF-8 BOM 需求可由现有导出惯例决定。


---

## 11. 必须审查的错误模式与安全边界

### 11.1 当前代码中的具体风险与本次应对

| 风险 | 实际代码证据 / 触发条件 | 聊天模块必须采取的处理 |
|---|---|---|
| 朋友圈账号识别绑 SNS | `wxmoments.py::find_account` 按 `sns.db` 寻找、排序候选 | 聊天支持按账号 `db_storage` 独立发现；若账号已选则沿用 |
| 同名库覆盖 | `wechat_decrypt.py` 解密输出 `account_output_dir / db_name` | 聊天快照保留相对路径并建立源清单；不得使用 basename 当唯一身份 |
| 全库内存读入 | `decrypt_database` 的 `f.read()` + `bytearray()` | 真正流式处理 pages/WAL，避免放大峰值内存 |
| 部分校验警告仍成功 | 后续页 HMAC 异常继续尝试解密、AES 失败可填零 | 把 degraded 与 complete 分开；完整归档禁止吞掉数据页失败 |
| `Name2Id` 跨库误用 | Moect 按各分片 `Name2Id`，资源库 `ChatName2Id` 独立 | 每 DB 映射独立命名空间，资源匹配需交叉验证 |
| 时间戳重复 | 多条消息可同秒、同会话、同发送者 | `(time, shard, local_id)` 稳定次序 + 精确 MessageID |
| JavaScript 大整数 | 64 位消息 ID 可能超过 2^53 | 身份字段用字符串或不透明 token，拒绝 Number 精度损失 |
| 搜索 O(N) | Moect 的条件 `numbered_page` 可能遍历全文；朋友圈返回完整 posts | 聊天分页游标 + 有界异步搜索；不在浏览器中装载所有消息 |
| 选择索引错位 | 朋友圈 `mState.selected` 以索引保存，刷新后重置 | 聊天使用稳定 `conversation_id` 作为选择键，排序/翻页不丢失 |
| UI 状态互相污染 | `app.js::switchTab`、多个全局 State、`m-filter-overlay` | 每个聊天表单拥有 `chat-*` ID 与 `window.chatView` 状态，不修改 `mState` |
| 标签结果不完整 | `wechat_labels.py` 有 `status/complete/unmatched/ambiguous` | UI 显示真实标签同步状态，不承诺该标签全员全部聊天可读 |
| 预览远端资源泄漏 | 可能存在 CDN URL、用户头像 URL | 默认仅本地预览，网络回源显式选择；脱敏输出 |
| 导出 HTML XSS | 消息内容可能含 `</script>`、HTML、恶意 URL | 严格结构化序列化、文本转义、资源路径验证、静态 CSP 能力评估 |
| CSV 公式注入 | 聊天文本可由任意发送者控制 | 对 `= + - @` 开头的单元格做安全处理 |
| 文件名路径穿越 | 文件名和内嵌路径来自消息/外部文件 | 始终以输出根目录为边界，过滤绝对路径、`..`、符号链接 |
| 本地服务被外部网页滥用 | FastAPI 监听 `127.0.0.1`，但浏览器可以访问本地站点 | 对敏感 POST 验证 Origin/Host，限制请求 Content-Type；不启用泛 CORS，不创建任意文件读取 API |
| 项目许可证冲突 | wxMoments MIT、Moect GPL-3.0 及其派生代码 | 按协议独立实现，记录技术参考和许可来源；不直接复制 Moect 的代码文件 |

### 11.2 资源与隐私：支持“自己的本地聊天归档”而非后台监控

用户明确操作刷新/导出时才读取本地数据。程序不得为了“实时更新”安装持久化监控服务，不主动截获聊天、自动发送消息或向第三方上传数据库。密钥只留在受限后端内存/现有受保护存储；新日志不可输出密钥、会话正文、敏感 URL 参数。可在导出报告里展示必要的来源类型、文件校验状态、错误码，但默认不记录姓名与聊天片段。对用户来说“本地工具”不仅意味着没有云服务器，还意味着不会在未知情况下扫描其它账号或联网。

**不要为了集成而顺带删除项目中已有的原始数据/配置、改变系统代理、修改微信源数据库。** 所有源库读取都应明确只读，解密结果在程序自己的 `runtime/` 快照目录，不对微信原始文件写入任何字节。

---

## 12. 精确的补丁边界：保留原结构，拒绝平行实现

下列 diff 预算按**已有源码的改动面积**估算，不是强制行数；一旦真实实现发现超出预算，先说明为什么不能调用旧接口，再决定是否扩展。要求 Agent 在 PR 中提供旧函数行为变化摘要，而不能只报“新增了聊天模块”。

| 修改对象 | 默认允许的变更 | 可以检验的禁止事项 | 预计旧代码侵入 |
|---|---|---|---|
| `src/web/index.html` | 现有 `nav` 插入 `tab-chat`；追加 `panel-chat`、聊天筛选/预览弹层；增加 `chat.js` 引用 | 旧 DOM ID / 事件名不改；不得另开一个 `chat.html` | 小 |
| `src/web/app.js` | `switchTab()` 增 chat 显示/激活，绑定按钮，Esc 与 Tab 焦点管理一个钩子 | 不能重写公众号监听、朋友圈筛选、列表渲染、任务状态机制 | **极小** |
| `src/web/style.css` | 在末尾添加少量 `.chat-*` 差异布局与四 Tab 窄屏规则 | 不新增主题变量、第二套 `:root`、不全面更改 `.row`, `.mrow`, `.pd-modal` | 小 |
| `src/web/floating.js` | **不改** | 不准为聊天写平行通知组件 | 0 |
| `src/web_runtime.py` | **原则上不改**；发现通用任务 Bug 时另开独立修复 | 不准新建聊天任务框架或第二套进度轮询 | 0 |
| `src/server.py` | 少量门面路由、`/api/export` 类型分派、使用既有 `start_job` 和密钥获取 | 不放 XML 解析、SQLCipher 页面解密、HTML 渲染长代码 | 小 |
| `src/wxmoments.py` | 仅在无 `sns.db` 账号发现确有需要时增量加入聊天候选发现方法 | 不更改旧 `find_account` 优先级、不重排 SNS 解析逻辑 | 0/小 |
| `src/wechat_decrypt_tool/modules/wechat_decrypt.py` | 追加通用高容量、严格校验的快照入口，**旧方法原样可用**；放在 P0 数据层验证环节 | 不覆盖旧解密路径语义，不把“损坏补零”静默定义为完整 | 追加式 |
| `src/wechat_decrypt_tool/modules/key_service.py` | **不改** | 禁止复制 Moect `wx4/key.py` | 0 |
| `src/wechat_decrypt_tool/modules/media_decrypt.py` | **优先不改**；仅需要统一调用适配时增加兼容入口 | 不复制第二套 DAT/WXGF/SILK 算法 | 0/小 |
| `src/wechat_labels.py` | **优先不改**，从已有 store 只读成员和匹配状态 | 不变更 SNS 标签/分组计数或同步机制 | 0 |
| `src/wechat_download/exporter.py` | **不改**：借鉴输出组织语义，聊天自己序列化 | 不让聊天内容误用公众号文章模型 | 0 |
| `run.bat`, `launch.ps1` | **不改** | 不安装 Node、不创建第二个进程或端口 | 0 |
| `README.md` | 在现有功能说明追加聊天 Tab、覆盖范围、资源限制和隐私说明 | 不替换原 README 结构 | 小 |

**新增文件建议以 3 个为起点**：`src/web/chat.js`、`src/wxchat.py`、`src/wechat_decrypt_tool/modules/chat_reader.py`。测试应在项目现有测试机制中增量添加；截至审查提交仓库中并无独立 `tests/` 目录，新增测试目录是合理的，但不能随新 Tab 引进一套不相干的构建系统。

**不推荐的旧方案，明确废弃**：创建 `src/wxchat.py` + `wechat_decrypt_tool/modules/chat_reader.py` 七模块独立框架、`src/web/style.css` 末尾的局部 `.chat-*` 样式 独立样式包、`src/chat_api.py` 独立 server 入口、单独配置文件、单独启动器、Moect 风格 HTML 归档查看器。即使技术上能跑，也不符合“原项目增量补丁”的验收定义。

**前端新业务脚本 `chat.js` 的性质**：它是 `app.js` 的一个普通附属脚本，依赖原始页面已声明的 `api()/startJob()/renderPager()/floating`；没有打包、没有路由、没有样式管理、没有专属通知中心、没有 DOM 根应用挂载。只通过 `window.chatView = {enter, closeTransient}` 暴露极少桥接点，让旧 `app.js` 不知道聊天具体消息是什么。

**后端新业务 `wxchat.py` 的性质**：它与 `wxmoments.py`、`wechat_download/` 平级，是针对“聊天会话”的域逻辑；其代码不应包含底层 AES、Windows 进程注入、音视频编解码。真正微信协议字段的解析放进既有工具模块目录下的 `chat_reader.py`，所有调用继续被 `server.py` 路由和 `web_runtime.py` Job 所约束。

### 12.1 页面与 API 事件图

```text
用户点击 [聊天记录导出]
   → app.js:switchTab('chat')
   → window.chatView.enter() /api/chat/status
      ├─ ready=false   → 卡片提示，用户点击[刷新]
      │                    → /api/chat/init
      │                    → startJob() /api/job/{id}（现有）
      │                    → 刷新完成 → window.chatView.loadSessions()
      └─ ready=true    → /api/chat/sessions（分页、会话元数据）

用户在会话列表勾选                用户点[预览]
   → chatState.selectedSessionIds             → /api/chat/messages
   → 搜索/筛选/分组                     → 局部消息 UI + 游标
   → [导出]                              → [消息详情] /api/chat/message-detail
   → POST /api/export type='chat'
   → startJob() /api/job/{id}（现有）
   → 导出包 + resource-report.jsonl
```

这一图最重要的是**向现有方法靠拢**：浏览器统一请求封装、任务中心、状态变更后重新加载、账号级已有标签。唯一新的核心是聊天领域模型、消息读取、特定资源关联和导出逻辑。

---

## 13. 分阶段实施与明确验收标准

### P0：真正接通聊天 Tab 与可靠文字导出

实施内容：固定源码基线，不新建平行代码包；只新增少量聊天业务文件；`index.html` 增第四 Tab，`app.js` 接入切换及恢复；在不改动朋友圈工作流下实现聊天候选账号发现/页级流式快照（未通过完整性校验则禁用或显式降级）；实现至少一种经真实 DB schema 验证的会话/消息读取适配；实现列表、搜索会话、按时间查询、跨分片游标读取；HTML/Markdown 两种默认导出，并视进度提供 TXT/JSONL 等高级结构化格式；统一 `Job` / 取消；严禁破坏旧的三个 Tab。

**P0 通过条件**：

- 用户用原来的 `run.bat` 启动后，四个 Tab 并列；聊天页面使用同样的 CSS 变量、按钮、标题卡片、列表、日志与进度浮窗。
- 聊天能独立刷新，不强制已有朋友圈 `ready`，也不导致另一个账号被静默选中。
- 私聊/群聊 UID 和备注名正确；同一会话跨至少两份消息 DB 的时间线严格有序，重复时间戳不跳不重；分页游标在重载后按快照契约稳定。
- 文本、ZSTD 压缩文本和带特殊字符的内容可读；未知类型**占一条记录**并标明状态，不丢失计数。
- HTML/Markdown 至少保留会话、时间、发送者、原始类型与可追溯的源消息 ID；若新增 JSON/CSV/TXT，必须保持相同的数据完整性，JSON 身份字段不丢失 64 位整数精度。
- 解密和快照以页级有界内存工作，源路径与目标路径关系保持；取消导出时停止写入并清理未完成输出，不删除之前成功归档；任何部分解密不能被标记“完整成功”。
- 原朋友圈、公众号、好友列表与标签同步在页面切换、刷新、下载、深色模式下回归正常。

### P1：媒体、复杂消息与增强的离线 HTML

实施内容：资源库字段映射、按消息 ID 关联 DAT/语音/文件，复用现有媒体转换；引文、合并转发、系统消息、链接卡片、小程序；完善同款聊天浮层的复杂消息预览；给 P0 的纯文本离线 HTML 增强资源播放、按需分片与索引；增加 JSONL/JSON/CSV/TXT 等高级选项；资源报告及缺失统计；批量按微信标签选择会话。

**P1 通过条件**：

- 引文正确指向原消息，原消息缺失时保留已有摘要；合并转发嵌套并有有界解析状态。
- 一个资源只有缩略图时，在 UI、manifest、报告中均标为“仅缩略图”，不能计作原件；用户主动跳过下载时保留消息和资源跳过状态。
- 多个会话并行选择后，以每会话独立内容导出，不把好友消息混成同一条时间线；按标签选择仅采用已匹配成员，未匹配和冲突必须提示。
- 导出 `index.html` 在电脑断网、没有运行 wxMoments 服务的情况下可打开，普通文本、图片、音频与转发链接可用；移动整个目录后相对链接仍正确。
- 已有 SNS 图片/视频/评论表情的恢复能力没有因共享媒体函数而退化。

### P2：版本兼容、性能与边界审计

实施内容：补充其它经样本确认的微信 4.x schema 适配器；复查 P0 已具备的页级流式快照、严格 WAL 校验和故障恢复，在大文件上压测与优化；搜索性能改善；复杂资源歧义检测；账号与任务并发压力测试；用户文档和测试覆盖。

**P2 通过条件**：

- 记录“实际验证成功的微信版本 × 数据布局 × 功能矩阵”，不泛称“支持所有 4.x”。
- 用合成分片模拟 10、100、1000、100000、1000000 条消息（这些是测试规模，不是承诺实际速度）；跨库数量、消息顺序、导出计数、峰值 RSS/磁盘空间均经过记录。
- 校验错误密钥、同名库、WAL 未提交帧、源库变化、HMAC 异常、半途取消、磁盘写满、坏 XML、重复 ID、超大压缩负载、长文件名路径穿越等失败情形。
- 用户已完成的旧归档不会被新的刷新/异常清理删除；新接口只处理当前账号允许的资源。

### 13.1 合成测试矩阵（要求独立的、可复现的 fixtures）

| 编号 | 输入条件 | 关键断言 |
|---|---|---|
| T01 | `SessionTable` 存在，1 个 `Msg_<md5>` 表 | 会话可见，条数正确 |
| T02 | 同会话在 2–5 个分片，每片时间有重叠 | 全局顺序稳定、无漏行/重复 |
| T03 | 相同 `create_time` 和相同 `local_id` 出现在不同分片 | 使用 shard ID 区分，游标不丢失 |
| T04 | `server_id` 大于 JS 安全整数范围 | 前端到 JSON 回传精确不变 |
| T05 | `message_content` 与 `compress_content` 中分别有 ZSTD | 正确还原、不会丢二进制引用 |
| T06 | `real_sender_id` 在不同分片代表不同联系人 | 每分片单独映射，绝不串人 |
| T07 | 资源库与消息库有不同 `Name2Id/ChatName2Id` | 关联到正确附件，歧义标 unresolved |
| T08 | 同个 UID 下有纯文本、图片、语音、GIF、视频、文件 | 每种类型的消息和资源状态正确 |
| T09 | 缺原图但有缩略图 / 原图加密密钥不可用 | `thumbnail_only` / `encrypted` 分开 |
| T10 | 引用消息指向存在/不存在的原消息 | 可跳转或降级摘要，不假造原文 |
| T11 | 递归转发深度或总条数超限 | 安全截断，`truncated=true` 明确告警 |
| T12 | `sns.db` 不存在，但有效聊天 DB 存在 | 聊天 Tab 可以独立发现账号或明确说明 schema |
| T13 | 用户刷新聊天时，朋友圈导出仍在运行 | 快照不被覆盖、原页面不中断 |
| T14 | 输入错误密钥、部分损坏页面或 WAL 不完整 | 不出现“完整成功”假阳性 |
| T15 | 两个源目录均有 `message_0.db` | 不覆盖源身份或输出文件 |
| T16 | 恶意 `<script>`、`</script>`、`../`、奇异 Unicode、CSV 公式 | HTML/CSV/路径安全，文本可读 |
| T17 | 导出中取消、磁盘不足、原资源丢失 | 没有伪造完整输出，临时文件受控 |
| T18 | 朋友圈/公众号/通讯录/聊天多轮 Tab 切换 | 滤镜、勾选、预览、日志相互隔离 |
| T19 | 微信标签未同步/部分失配/本地改动 | 不静默将错误成员计入聊天导出 |
| T20 | HTML 离线、换目录、断网、浅深色模式 | 所有已存相对链接与展示可用 |

该测试矩阵允许先使用完全虚构的数据库和媒体来验证数据逻辑，不需要把真实用户聊天提交到仓库。**但合成测试不能替代最终在获授权的真实 Windows 微信环境中进行的兼容性验收**。可把已脱敏的 schema 描述与失败诊断回传给开发者，避免收集真实聊天正文。

### 13.2 UI 回归矩阵：不能只看“第四个 Tab 能点开”

必须逐项比较变更前后的行为：

- **朋友圈**：刷新、按好友/标签分组过滤、筛选时间、点赞评论、图片预览、选择与批量下载、缺失覆盖提示。
- **公众号**：单篇解析、已缓存文章列表、整篇/多篇导出、原有“关于作者”及其 watch 状态。
- **好友列表**：刷新、选择导出列、搜索、跨页浏览、CSV 导出和复制头像链接。
- **通用外观**：微信绿主题、系统深色模式、920px 内容宽度、窄屏四 Tab 布局、所有浮层 Esc/背景点击关闭、键盘焦点与选中状态、`floating.js` 提示不重叠。
- **通用运行时**：`run.bat` 一键启动、静态资源路径、`/api/diagnostics`、任务取消、输出目录、启动后恢复/刷新行为。

---

## 14. 可直接交给实现 Agent 的严格指令（原生补丁优先）

### 14.1 改动原则：禁止借题发挥

实现功能时必须以 [`claudemt/wxMoments@14eb05d649aef43927116291eba5d818023aca30`](https://github.com/claudemt/wxMoments/tree/14eb05d649aef43927116291eba5d818023aca30) 为母工程；Moect 仅作数据格式和算法参考。**所有新 API/UI/状态必须挂靠现有 FastAPI、静态 Panel、Web Runtime、账号识别、已有数据库密钥和媒体/标签实现**。不新建任何独立产品外壳，不复制任何 Moect GPL 代码。用户看到的应当只是原程序的第四个 Tab。

**先提交一个小而完整的纯界面接线变更**：第四个 Tab 可以切换，标题、筛选、会话列表、预览弹层呈现与现有页面一致，已有三个 Tab 全部仍然可正常工作；再增加聊天读取与导出，避免一次大改无法定位问题。对用户可见的每次开发成果均保留 `run.bat` 的一键启动方式，不增加新入口。

### 14.2 必须遵守的文件实现契约

1. `index.html`：只按原 HTML Panel 模式添加聊天 DOM，新增控件使用 `chat-` ID 前缀；旧三个 Tab 的 DOM 节点、属性、文案保持不变。
2. `app.js`：只给 `switchTab()` 增加聊天分支；保留旧 `stopWatch()`/公众号行为。原 `api()`、`renderPager()`、`startJob()`、`notify()`、`askConfirm()` 不复制，聊天脚本只能调用它们。
3. `style.css`：继承现有 `--brand`、`--card`、`--text`、`--line`、浅深主题、`.moments-head`、`.m-body`、`.row`、`.overlay` 和 `.pd-modal`。新增样式局限 `.chat-*`，不得编写一个大规模全新 CSS 文件。
4. `server.py`：新 `/api/chat/*` 只做验证、响应包装、启动 Job，具体行为委托 `wxchat.py`；导出必须加在**现有** `/api/export` 的类型分派中；进度与取消必须复用**现有** `/api/job/{id}`。
5. `wxchat.py`：不自建密钥服务、标签存储、媒体解密器、任务轮询器。必须复用 `AccountInfo`、`_moments_acquire_key` 既有优先级、`start_job`、`wechat_labels`、现有输出配置；需独立可用的聊天就绪状态，但不是新的“微信连接实例”。
6. `wechat_decrypt_tool/modules/chat_reader.py`：只放新领域真正缺少的能力：会话表映射、多分片读取、消息类型解码与附件线索关联。按 schema 探测而不是按假定文件名工作；当前微信 4.x 格式测试不通过时明确不支持，不伪造成功。
7. 按需新增的流式快照接口：保持原解密器全部调用约定与朋友圈现有容错不变，严格检查 HMAC/WAL/SQLite 及源相对路径；在聊天归档中把错误和资源缺失显式报告。
8. 离线导出：同一“下载”动作默认产出 wxMoments 用户熟悉的 HTML + Markdown，并有相对路径的资源和资源状况清单；对于极大数据使用流式/分片算法，不能先把所有消息和媒体装进内存。结构化 JSON/JSONL/CSV/TXT 可作为高级选项或后续增量，不准额外设计导出中心。

### 14.3 同款 UI 的逐项验收——必须截图比对，而非只检查功能

| 视角 | 旧功能的对照对象 | 聊天 Tab 的明确通过标准 |
|---|---|---|
| 顶栏 | `index.html` 的 `nav.tabs` | 四项同高度、同字号、同圆角、同激活态、同响应式排布 |
| 标题卡片 | 朋友圈/好友 `moments-head` | 同留白、同字体尺寸、相同的“刷新/下载”主操作位置 |
| 信息工具条 | 朋友圈 `m-tools` | “筛选/全选/选中统计”同次序和按钮风格，不出现第二套工具条设计 |
| 列表 | `m-list` 与公众号 `list` | 勾选框、文字省略、时间样式、hover/focus 与分页外观一致；行数据语义是聊天会话 |
| 筛选 | `m-filter-overlay`、`fm-tabs` | 同遮罩、弹窗宽度、边框、标签切换、输入样式、Esc/点击遮罩关闭、完成按钮 |
| 详情 | `pd-overlay`, `pd-modal` | 同款弹出方式、标题、字体、媒体占位、关闭动作；聊天内部按需加载消息，不塞满主列表 |
| 进度 | `startJob()`、`floating` | 同一任务浮窗、可取消、错误日志和输出目录提示；不出现第二条聊天专用进度系统 |
| 颜色与窄屏 | CSS `:root`、`prefers-color-scheme:dark`、640px 媒体查询 | 浅深色均一致；四个 Tab 不挤压到文字重叠，不因聊天新增样式破坏其它列 |
| 产物 | 公众号 HTML/MD、朋友圈 HTML/MD/PDF | 目录整洁，文件可移动并离线查看；排版沿用 wxMoments 的中文阅读风格，归档没有 Moect 视觉标识 |

### 14.4 把“融合成功”变成不可回避的验收条件

新增聊天功能通过测试**并不充分**。必须保证对旧项目的回归通过：朋友圈刷新、SNS 标签同步和分组导出、公众号解析/作者监听/下载、通讯录列筛选与 CSV、查看日志、全局输出目录、原来的后台 Job、`run.bat` 启动。需提交变更前后同尺寸网页截图与差异说明，覆盖浅色/深色、正常宽度/640px 窄屏以及筛选/预览弹层。

每次提交必须给出 `git diff --stat`，按“旧文件”和“新业务文件”分别说明：修改旧函数的地方为何不能仅调用现有 API；新增函数是否复制了已有解密/媒体/任务/分组逻辑。**存在重复实现时一律视为未通过架构验收**。

### 14.5 质量与安全底线

聊天消息必须保留账户、会话、发送者、准确时间、类型、源消息身份及未知类型占位；跨分片稳定排序、游标无遗漏，消息和资源库的关联 ID 空间严格区分，64 位服务端消息 ID 以字符串入 JSON。引用与转发保留结构，缺失原图/只有缩略图/加密未解/用户跳过必须是不同状态。用户的本地原始 DB 只读；未获允许不联网拉取聊天媒体，不在日志写密钥与正文；中途取消不得发布不完整产物，更不能覆盖上次完成归档。

### 14.6 本报告不是“一次性全部实现”的强制路线

推荐采用四次逐步可回归的补丁：**A. 新 Tab 和同款空列表/弹层 → B. 真正可用的聊天账号/会话/文本预览 → C. 选中导出 HTML+MD、共用 Job → D. 媒体、复杂消息、微信标签选择和压力测试**。每次只改动必要文件，每次都证明原三个 Tab 没变。最终版本也只保留一个 wxMoments 产品及一套启动/配置/输出规则。

**本报告最终判定**：Moect 在此只提供“微信聊天数据如何读取”的技术启示；**产品结构、前端体验、账号配置、任务管理、解密与资源能力的所属者始终是 wxMoments**。新聊天业务是补齐 wxMoments 缺少的一块数据类型，而非向里面拼进一个已经成形的陌生应用。

---

## 附录 A. 本次实际审查的关键源码索引

以下均为固定提交链接，便于后续 Agent 在相同版本下逐行核对；不是泛化推断的外部参考文献。

### wxMoments（主工程）

| 源文件 | 核心审查定位 |
|---|---|
| [`src/web/index.html`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/index.html) | L32–141 三 Tab 与各自 Panel；L143–200 筛选与预览；L229–230 脚本装载顺序 |
| [`src/web/style.css`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/style.css) | L1–110 全局风格、L162–201 列表和卡片、L241–290 筛选、L334–353 详情、L483–508 响应式 |
| [`src/web/app.js`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/app.js) | L16–107 请求/对话/分页；L109–260 任务；L323–336 Tab；L438–552 好友筛选；L554–956 标签分组；L1023–1272 朋友圈预览与导出；L1276–1412 联系人；L1586–1768 公众号列表与批量 |
| [`src/web/floating.js`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web/floating.js) | 浮窗实例、定时自动关闭、暂停、任务日志区域 |
| [`src/server.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/server.py) | L1–120 FastAPI 与输出打开；L157–169 导出分发；L618–725 账号初始化；L757–807 状态与联系人；L1119–1259 分组/好友；L1259–1357 朋友圈详情；L1357–1374 Job |
| [`src/web_runtime.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/web_runtime.py) | `Job`、`start_job`、`diagnostics`、取消标志 |
| [`src/wxmoments.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wxmoments.py) | L143–347 账号与 SNS 文件发现；L365–465 密钥/解密；L649–690 SNS 全量载入；L977 起联系人 |
| [`src/wechat_labels.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_labels.py) | 标签账号隔离、成员记录、失配和同步状态 |
| [`wechat_decrypt_tool/modules/key_service.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_decrypt_tool/modules/key_service.py) | 当前密钥链和版本候选名族 |
| [`wechat_decrypt_tool/modules/wechat_decrypt.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_decrypt_tool/modules/wechat_decrypt.py) | L251–426 KDF/页校验/WAL、L556–673 扫描、L687–1127 解密、L1128–1345 批量 |
| [`wechat_decrypt_tool/modules/media_decrypt.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_decrypt_tool/modules/media_decrypt.py) | 图片/音频/视频缓存和解密工具 |
| [`src/wechat_download/config.py`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/src/wechat_download/config.py) | 输出目录、Web 静态目录、127.0.0.1:8756 |
| [`config/config.example.json`](https://github.com/claudemt/wxMoments/blob/14eb05d649aef43927116291eba5d818023aca30/config/config.example.json) | 当前账号、微信目录、输出根目录与标签配置 |

### Moect（参考工程，不移植代码）

参考实现已移除：原 Moect 参考工程未随本仓库保留，其本地文件索引不再提供；正文涉及的多分片读取、消息类型分类、资源关联、流式导出等算法思路与 GPL 合规约束见上文第 3、5、10 节。

## 附录 B. 本报告结论的证据级别

- **已由源码确认**：三个 Tab/对应 Panel 的 DOM、统一 CSS 变量和复用类名、`switchTab()` 的现有分支、任务浮窗/轮询、`_MOMENTS` 的 SNS 初始化依赖、解密入口只选择 SNS+contact、按 basename 输出解密 DB、全量 `f.read()`、已有微信标签与媒体解码模块；Moect 的多分片/消息类型/资源关联/流式导出方法与 GPL 衍生关系。
- **工程判断/建议**：聊天独立快照、游标签名、接口路径、局部 `chat.js`/`style.css` 中的 `.chat-*` 片段、默认不全选、按标签选择、资源状态模型和 HTML 风格重绘；这些是基于现有源码提出的设计，**尚未实现**。
- **必须真实验证**：不同微信 4.x 实际表结构、密钥能否用于每份库、WAL 完整性、媒体匹配准确率、长期大数据稳定性、真实语音/动图转码和 Windows 版本兼容性；不能通过静态审查替代测试。

---

## 附录 C. 面向开发者的“禁止平行实现”逐项检查清单

提交前执行如下可由代码审查查证的断言。此清单不是主观美学判断，而是防止项目缝合的技术契约：

- [ ] Git 变更中只有一份 `FastAPI` 实例；无 `chat_app = FastAPI()`、无新监听端口、无 `run-chat.bat`。
- [ ] 仍只有 `web_runtime.py::start_job` 为后台任务注册入口；聊天不维护第二个 Job 字典/事件轮询器。
- [ ] 聊天 `chat.js` 中没有新的 Toast/Popup/通用 HTTP 封装，直接调用现有 `api/notify/askConfirm/startJob/renderPager`。
- [ ] 新 CSS 不包含 `:root`、新的主题变量或大量重复 `.row`/`.tab` 声明；旧 tab 的浅深色样式没有数值回归。
- [ ] 没有引入 `React`、`Qt`、`WebView2`、`Tailwind`、`vite` 或新的前端构建步骤。
- [ ] 新 Python 代码无另一份进程密钥扫描器、联系人数据库复制器、标签持久化器或 DAT/WXGF/SILK 解密算法。
- [ ] 聊天从当前账号 `AccountInfo` 出发；无 SNS 时仍可独立读取有效聊天源，但不会静默切换另一账号。
- [ ] 新解密快照存于既有 `runtime`，保护原文件、保留源相对路径且不覆盖正在读取的缓存；旧 SNS 解密 API 完全兼容。
- [ ] 列表/预览不发送全部消息到浏览器；消息返回包含真实支持能力和缺失原因，不宣称“全量微信历史”。
- [ ] 导出只由原 `/api/export` 分发并返回 `job`；已有取消与日志接口完全有效。
- [ ] 默认“下载”一键生成 wxMoments 风格 HTML+MD；扩展格式在高级设置，不创造“导出中心”。
- [ ] 已有标签成员只读复用，不把 SNS 统计数当聊天数，也不让聊天操作擅自修改朋友圈标签。
- [ ] UI 截图对比通过：四 Tab/标题/工具条/列表/筛选/预览/进度/深浅色/640px；零布局重叠。
- [ ] 回归通过：公众号作者监听、朋友圈筛选/标签/图像/下载、好友导出、日志、`run.bat`，且全部与原有行为一致。
- [ ] 真实 Windows 微信 4.x 兼容性仅在已实测的版本和 schema 上声明；其余不凭合成测试推断成功。

**审核优先级**：任何“第二套框架”或旧功能回归失败 > 数据完整性虚假承诺 > UI 缝合感 > 新功能覆盖不足。后三者需要迭代，但前两者必须先阻断合并。
