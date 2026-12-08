///|
/// Runnable demo: parse a sample meeting note and print the summary.
fn main {
  let notes =
    #|# 产品评审会
    #|日期：2026-12-09
    #|参会人：张三、李四、王五
    #|
    #|## 行动项
    #|- [ ] 完成接口联调 @张三 截止 2026-12-08 [P0]
    #|- [ ] 准备演示材料（负责人：李四）12月12日前完成
    #|- [x] 更新需求文档 @王五
    #|
    #|## 决议
    #|- 采用方案 B，下周冻结需求
    #|
    #|## 风险
    #|- 第三方接口可能延期
  let minutes = @minutes.parse_minutes(notes)
  println(minutes.render_markdown())
  println("截至 2026-12-09 已逾期的行动项：")
  for item in minutes.overdue_actions("2026-12-09") {
    println(
      "- " +
      item.title +
      "（负责人：" +
      item.owner.unwrap_or("未分配") +
      "，截止 " +
      item.due.unwrap_or("-") +
      "）",
    )
  }
  println("")
  println("JSON:")
  println(minutes.to_json())
}
