///|
test "parse metadata in Chinese" {
  let m = @moon_minutes.parse_minutes(
    "# 产品评审会\n日期：2026/12/09\n参会人：张三、李四, Wang Wu\n",
  )
  assert_eq(m.title, Some("产品评审会"))
  assert_eq(m.date, Some("2026-12-09"))
  assert_eq(m.attendees, ["张三", "李四", "Wang Wu"])
}

///|
test "parse metadata in English" {
  let m = @moon_minutes.parse_minutes(
    "Subject: Weekly sync\nDate: 2026-12-10\nAttendees: Alice; Bob\n",
  )
  assert_eq(m.title, Some("Weekly sync"))
  assert_eq(m.date, Some("2026-12-10"))
  assert_eq(m.attendees, ["Alice", "Bob"])
}

///|
test "empty input yields empty minutes" {
  let m = @moon_minutes.parse_minutes("")
  assert_eq(m.title, None)
  assert_eq(m.actions.length(), 0)
}

///|
test "priority labels and ranks" {
  assert_eq(@moon_minutes.Priority::Urgent.label(), "紧急")
  assert_true(
    @moon_minutes.Priority::High.rank() > @moon_minutes.Priority::Normal.rank(),
  )
}

///|
test "checkbox actions with owner, due date and priority" {
  let m = @moon_minutes.parse_minutes(
    "# 周会\n日期：2026-12-09\n- [ ] 完成接口联调 @zhangsan 截止 2026-12-12 [P0]\n- [x] 更新文档（负责人：李四）\n",
  )
  assert_eq(m.actions.length(), 2)
  assert_eq(m.actions[0].title, "完成接口联调")
  assert_eq(m.actions[0].owner, Some("zhangsan"))
  assert_eq(m.actions[0].due, Some("2026-12-12"))
  assert_eq(m.actions[0].priority, @moon_minutes.Priority::Urgent)
  assert_eq(m.actions[0].done, false)
  assert_eq(m.actions[1].title, "更新文档")
  assert_eq(m.actions[1].owner, Some("李四"))
  assert_eq(m.actions[1].done, true)
}

///|
test "actions under a heading, Chinese due date" {
  let m = @moon_minutes.parse_minutes(
    "日期：2026-12-09\n## 行动项\n- 由王五负责准备演示材料，12月20日前完成\n- 整理客户反馈 owner: Alice 【重要】\n## 讨论\n- 这行不是行动项\n",
  )
  assert_eq(m.actions.length(), 2)
  assert_eq(m.actions[0].owner, Some("王五"))
  assert_eq(m.actions[0].due, Some("2026-12-20"))
  assert_eq(m.actions[1].owner, Some("Alice"))
  assert_eq(m.actions[1].priority, @moon_minutes.Priority::High)
}

///|
test "TODO prefix and numbered list" {
  let m = @moon_minutes.parse_minutes(
    "TODO: 修复登录闪退 P1\n## 待办事项\n1. 补齐单元测试\n2、发布预发环境\n",
  )
  assert_eq(m.actions.length(), 3)
  assert_eq(m.actions[0].title, "修复登录闪退")
  assert_eq(m.actions[0].priority, @moon_minutes.Priority::High)
  assert_eq(m.actions[1].title, "补齐单元测试")
  assert_eq(m.actions[2].title, "发布预发环境")
}

///|
test "code fences are ignored" {
  let m = @moon_minutes.parse_minutes(
    "```\n- [ ] 代码块里的假任务\n```\n- [ ] 真任务\n",
  )
  assert_eq(m.actions.length(), 1)
  assert_eq(m.actions[0].title, "真任务")
}

///|
test "invalid dates are not treated as due dates" {
  let m = @moon_minutes.parse_minutes("- [ ] 检查 2026-02-30 这个日期\n")
  assert_eq(m.actions.length(), 1)
  assert_eq(m.actions[0].due, None)
}

///|
test "decisions and risks from sections and prefixes" {
  let m = @moon_minutes.parse_minutes(
    "## 决议\n- 采用方案 B\n- 采用方案 B\n决定：下周冻结需求\n## 风险\n- 第三方接口可能延期\n阻塞：测试环境未就绪\n",
  )
  assert_eq(m.decisions.length(), 2)
  assert_eq(m.decisions[0].text, "采用方案 B")
  assert_eq(m.decisions[1].text, "下周冻结需求")
  assert_eq(m.risks.length(), 2)
  assert_eq(m.risks[1].text, "测试环境未就绪")
}

///|
test "duplicate actions are removed" {
  let m = @moon_minutes.parse_minutes(
    "- [ ] 写周报 @alice\n- [ ] 写周报 @alice\n",
  )
  assert_eq(m.actions.length(), 1)
}

///|
test "queries: open, done, overdue, due within, workload" {
  let m = @moon_minutes.parse_minutes(
    "- [x] 已完成事项 @alice 2026-12-01\n- [ ] 逾期事项 @alice 2026-12-05\n- [ ] 近期事项 @bob 2026-12-11\n- [ ] 无负责人事项 2026-12-20\n",
  )
  assert_eq(m.open_actions().length(), 3)
  assert_eq(m.done_actions().length(), 1)
  assert_eq(m.completion_rate(), 0.25)
  let overdue = m.overdue_actions("2026-12-09")
  assert_eq(overdue.length(), 1)
  assert_eq(overdue[0].title, "逾期事项")
  assert_eq(m.due_within("2026-12-09", 3).length(), 1)
  assert_eq(m.owner_workload(), [("alice", 1), ("bob", 1), ("未分配", 1)])
}

///|
test "overdue with invalid today returns empty" {
  let m = @moon_minutes.parse_minutes("- [ ] 事项 2026-12-01\n")
  assert_eq(m.overdue_actions("not-a-date").length(), 0)
}

///|
test "render markdown summary" {
  let m = @moon_minutes.parse_minutes(
    "# 周会\n日期：2026-12-09\n参会人：张三、李四\n- [ ] 联调接口 @张三 2026-12-12 [P0]\n## 决议\n- 采用方案 B\n## 风险\n- 接口可能延期\n",
  )
  let md = m.render_markdown()
  assert_true(md.contains("# 周会"))
  assert_true(
    md.contains("| ⬜ | 联调接口 | 张三 | 2026-12-12 | 紧急 |"),
  )
  assert_true(md.contains("- 采用方案 B"))
  assert_true(md.contains("- 接口可能延期"))
}

///|
test "serialize to json with escaping" {
  let m = @moon_minutes.parse_minutes("# 会议 \"A\"\n- [x] 完成\\检查\n")
  let json = m.to_json()
  assert_true(json.contains("\"title\":\"会议 \\\"A\\\"\""))
  assert_true(json.contains("\"done\":true"))
  assert_true(json.contains("\"owner\":null"))
}

///|
test "chinese due date phrase is removed from title" {
  let m = @moon_minutes.parse_minutes(
    "日期：2026-12-09\n- [ ] 准备演示材料（负责人：李四）12月12日前完成\n",
  )
  assert_eq(m.actions[0].title, "准备演示材料")
  assert_eq(m.actions[0].due, Some("2026-12-12"))
}
