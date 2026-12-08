# MoonMinutes — 会议纪要结构化提取库

MoonMinutes 是一个纯 MoonBit 实现、零外部依赖的会议纪要解析库。它把中文 / 英文
Markdown 或纯文本会议记录，确定性地提取为结构化数据：会议标题、日期、参会人、
行动项（负责人 / 截止日期 / 优先级 / 完成状态）、决议、风险与阻塞，并可渲染为
Markdown 摘要或 JSON，还提供逾期查询、完成率、负责人负载等统计方法。

它不调用 LLM、不联网、不用正则表达式，同一份输入永远得到同一份输出，适合嵌入
自动化流程、机器人、CI 检查或本地工具中。

## 功能

- **元信息**：`# 标题`、`主题：` / `Subject:`、`日期：2026-12-09` / `Date:`、
`参会人：张三、李四` / `Attendees:`。
- **行动项**：从复选框 `- []` / `- [x]`、行动项章节下的列表项、
`TODO:` / `待办：` 前缀行中提取。
- 负责人写法：`@zhangsan`、`（负责人：李四）`、`由王五负责`、`owner: Alice`。
- 截止日期：`2026-12-20`、`2026/12/20`、`12月20日前完成`（用会议年份补全）；
非法日期（如 `2026-02-30`）不会被误认。
- 优先级：`[P0]`–`[P3]`、``、``、`urgent`、`asap` 等。
- 自动去重；Markdown 代码块内的内容会被忽略。
- **决议与风险**：决议 / 结论 / 风险 / 阻塞章节下的列表项，以及
`决定：`、`阻塞：`、`Decision:`、`Risk:` 前缀行。
- **查询统计**：未完成 / 已完成列表、完成率、逾期项、未来 N 天到期项、
按负责人统计的待办负载。
- **渲染**：Markdown 摘要表格、JSON 字符串（带正确的字符串转义）。

## 快速开始

需要先安装 [MoonBit 工具链](https://www.moonbitlang.com/download)
（`moon` 命令）。克隆本仓库后：

```bash
moon test # 运行全部单元测试
moon run cmd/main # 运行示例程序
```

示例程序会解析一份内置的会议纪要并打印 Markdown 摘要、逾期项和 JSON，
输出形如：

```text
# 产品评审会

- 日期：2026-12-09
- 参会人：张三、李四、王五
- 行动项：3（已完成 1）

## 行动项

| 状态 | 事项 | 负责人 | 截止 | 优先级 |
| --- | --- | --- | --- | --- |
| ⬜ | 完成接口联调 | 张三 | 2026-12-08 | 紧急 |
| ⬜ | 准备演示材料 | 李四 | 2026-12-12 | 普通 |
| ✅ | 更新需求文档 | 王五 | - | 普通 |
...
```

## 作为库使用

在本模块内或通过本地路径依赖引用根包后：

```moonbit
let minutes = @moon_minutes.parse_minutes(notes)
println(minutes.render_markdown())
let overdue = minutes.overdue_actions("2026-12-09")
let rate = minutes.completion_rate()
let workload = minutes.owner_workload()
let json = minutes.to_json()
```

## 输入格式说明

一份典型的输入：

```markdown
# 产品评审会
日期：2026-12-09
参会人：张三、李四、王五

## 行动项
- [] 完成接口联调 @张三 截止 2026-12-08 [P0]
- [] 准备演示材料（负责人：李四）12月12日前完成
- [x] 更新需求文档 @王五

## 决议
- 采用方案 B，下周冻结需求

## 风险
- 第三方接口可能延期
```

识别规则要点：

| 内容 | 识别方式 |
| --- | --- |
| 标题 | 首个 `# 标题`，或 `主题：` / `Subject:` 行 |
| 日期 | `日期：` / `时间：` / `Date:` 行中的 ISO 日期 |
| 参会人 | `参会人：` / `Attendees:` 行，按 `、` `,` `;` 等分隔 |
| 行动项 | 复选框行、行动项/待办/TODO 章节下的列表项、`TODO:` 前缀行 |
| 决议 | 决议/结论/Decision 章节下的列表项、`决定：` 前缀行 |
| 风险 | 风险/阻塞/Risk 章节下的列表项、`阻塞：` 前缀行 |

章节标题既可以是 Markdown 标题（`## 行动项`），也可以是单独一行
`行动项：`。每条提取结果都保留 `source_line`（原文行号），便于回溯。

## API 一览

类型：

- `Priority`：`Low` / `Normal` / `High` / `Urgent`，含 `label()`、`rank()`。
- `ActionItem`：`title`、`owner`、`due`、`priority`、`done`、`source_line`。
- `NoteItem`：`text`、`source_line`（决议与风险共用）。
- `Minutes`：`title`、`date`、`attendees`、`actions`、`decisions`、`risks`。

函数与方法：

- `parse_minutes(text: String) -> Minutes`
- `Minutes::open_actions()` / `done_actions()`
- `Minutes::completion_rate() -> Double`
- `Minutes::overdue_actions(today: String)`
- `Minutes::due_within(today: String, days: Int)`
- `Minutes::owner_workload() -> Array[(String, Int)]`
- `Minutes::render_markdown() -> String`
- `Minutes::to_json() -> String`

## 项目结构

```text
.
├── moon.mod # 模块元信息
├── moon.pkg # 根包（库）
├── minutes.mbt # 全部库实现
├── minutes_test.mbt # 单元测试
└── cmd/main/ # 可运行示例
├── main.mbt
└── moon.pkg
```

## 已知限制

- 规则式提取：只识别上文列出的常见写法，不理解自由散文中的隐含任务。
- `12月20日` 形式的截止日期需要纪要中先有会议日期来补全年份。
- 负责人姓名按分隔符切分，英文全名请用 `owner: Alice Smith` 写法
（`@alice` 只取单个词元）。

## 许可证

本项目为原创实现，采用 [MIT License](LICENSE)。
