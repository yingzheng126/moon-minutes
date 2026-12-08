///|
/// MoonMinutes: extract structured information from meeting notes.
///
/// The parser is intentionally rule-based and deterministic. It understands
/// common Chinese and English Markdown/plain-text conventions used in meeting
/// notes, without calling an LLM or any network service.

///|
/// Priority of an action item.
#derive(Eq, Debug)
pub(all) enum Priority {
  Low
  Normal
  High
  Urgent
}

///|
/// Human-readable Chinese label for a priority.
pub fn Priority::label(self : Priority) -> String {
  match self {
    Low => "低"
    Normal => "普通"
    High => "高"
    Urgent => "紧急"
  }
}

///|
/// Numeric rank used for ordering; larger means more urgent.
pub fn Priority::rank(self : Priority) -> Int32 {
  match self {
    Low => 0
    Normal => 1
    High => 2
    Urgent => 3
  }
}

///|
/// One actionable task extracted from the notes.
#derive(Eq, Debug)
pub(all) struct ActionItem {
  title : String
  owner : String?
  due : String?
  priority : Priority
  done : Bool
  source_line : Int32
}

///|
/// A decision or a risk/blocker. Both share the same shape, so one type is
/// reused for the two lists in `Minutes`.
#derive(Eq, Debug)
pub(all) struct NoteItem {
  text : String
  source_line : Int32
}

///|
/// Structured result of parsing one meeting note.
#derive(Eq, Debug)
pub(all) struct Minutes {
  title : String?
  date : String?
  attendees : Array[String]
  actions : Array[ActionItem]
  decisions : Array[NoteItem]
  risks : Array[NoteItem]
}

// ---------------------------------------------------------------------------
// Small text helpers (character based, so Chinese text is handled safely).
// ---------------------------------------------------------------------------

///|
fn is_space(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == '　'
}

///|
fn trim_str(s : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end && is_space(chars[start]) {
    start += 1
  }
  while end > start && is_space(chars[end - 1]) {
    end -= 1
  }
  from_chars(chars, start, end)
}

///|
fn from_chars(chars : Array[Char], start : Int32, end : Int32) -> String {
  let sb = StringBuilder()
  let mut i = start
  while i < end {
    sb.write_char(chars[i])
    i += 1
  }
  sb.to_string()
}

///|
fn char_in(c : Char, set : String) -> Bool {
  for x in set {
    if x == c {
      return true
    }
  }
  false
}

///|
/// Trim spaces plus any character contained in `extra` from both ends.
fn trim_chars(s : String, extra : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end && (is_space(chars[start]) || char_in(chars[start], extra)) {
    start += 1
  }
  while end > start &&
        (is_space(chars[end - 1]) || char_in(chars[end - 1], extra)) {
    end -= 1
  }
  from_chars(chars, start, end)
}

///|
fn split_lines(text : String) -> Array[String] {
  let lines : Array[String] = []
  let sb = StringBuilder()
  for c in text {
    if c == '\n' {
      lines.push(sb.to_string())
      sb.reset()
    } else if c != '\r' {
      sb.write_char(c)
    }
  }
  lines.push(sb.to_string())
  lines
}

///|
fn lower_ascii(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    if 'A' <= c && c <= 'Z' {
      sb.write_char((c.to_int() + 32).unsafe_to_char())
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn contains_sub(s : String, sub : String) -> Bool {
  s.contains(sub)
}

///|
fn contains_ci(s : String, sub : String) -> Bool {
  lower_ascii(s).contains(lower_ascii(sub))
}

///|
/// Character index of the first occurrence of `sub` in `s`, or -1.
fn find_sub(s : String, sub : String) -> Int32 {
  let a = s.to_array()
  let b = sub.to_array()
  if b.length() == 0 {
    return 0
  }
  let mut i = 0
  while i + b.length() <= a.length() {
    let mut ok = true
    let mut j = 0
    while j < b.length() {
      if a[i + j] != b[j] {
        ok = false
        break
      }
      j += 1
    }
    if ok {
      return i
    }
    i += 1
  }
  -1
}

///|
fn replace_all_str(s : String, old : String, new : String) -> String {
  if old == "" {
    return s
  }
  let chars = s.to_array()
  let old_chars = old.to_array()
  let sb = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    let mut matched = i + old_chars.length() <= chars.length()
    if matched {
      let mut j = 0
      while j < old_chars.length() {
        if chars[i + j] != old_chars[j] {
          matched = false
          break
        }
        j += 1
      }
    }
    if matched {
      sb.write_string(new)
      i += old_chars.length()
    } else {
      sb.write_char(chars[i])
      i += 1
    }
  }
  sb.to_string()
}

///|
fn is_digit(c : Char) -> Bool {
  '0' <= c && c <= '9'
}

///|
fn digits_to_int(chars : Array[Char], start : Int32, count : Int32) -> Int32 {
  let mut value = 0
  let mut i = 0
  while i < count {
    value = value * 10 + (chars[start + i].to_int() - '0'.to_int())
    i += 1
  }
  value
}

///|
fn pad2(n : Int32) -> String {
  if n < 10 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
fn valid_date(year : Int32, month : Int32, day : Int32) -> Bool {
  if year < 1900 || year > 2999 || month < 1 || month > 12 || day < 1 {
    return false
  }
  let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
  let days = match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if leap { 29 } else { 28 }
    _ => 0
  }
  day <= days
}

///|
/// Find the first `yyyy-mm-dd` or `yyyy/mm/dd` date in `s`.
/// Returns the normalized ISO date and its character range [start, end).
fn find_iso_date(s : String) -> (String, Int32, Int32)? {
  let chars = s.to_array()
  let mut i = 0
  while i + 10 <= chars.length() {
    let sep1 = chars[i + 4]
    let sep2 = chars[i + 7]
    if is_digit(chars[i]) &&
      is_digit(chars[i + 1]) &&
      is_digit(chars[i + 2]) &&
      is_digit(chars[i + 3]) &&
      (sep1 == '-' || sep1 == '/') &&
      sep1 == sep2 &&
      is_digit(chars[i + 5]) &&
      is_digit(chars[i + 6]) &&
      is_digit(chars[i + 8]) &&
      is_digit(chars[i + 9]) {
      let year = digits_to_int(chars, i, 4)
      let month = digits_to_int(chars, i + 5, 2)
      let day = digits_to_int(chars, i + 8, 2)
      if valid_date(year, month, day) {
        let iso = year.to_string() + "-" + pad2(month) + "-" + pad2(day)
        return Some((iso, i, i + 10))
      }
    }
    i += 1
  }
  None
}

///|
/// Value after the first ':' or '：' in a `key: value` line, if present.
fn value_after_colon(s : String) -> String? {
  let chars = s.to_array()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == ':' || chars[i] == '：' {
      let value = trim_str(from_chars(chars, i + 1, chars.length()))
      if value == "" {
        return None
      }
      return Some(value)
    }
    i += 1
  }
  None
}

///|
fn split_people(s : String) -> Array[String] {
  let people : Array[String] = []
  let sb = StringBuilder()
  let flush = fn() {
    let name = trim_chars(sb.to_string(), "。")
    if name != "" && !people.contains(name) {
      people.push(name)
    }
    sb.reset()
  }
  for c in s {
    if char_in(c, "、,，;；/") {
      flush()
    } else {
      sb.write_char(c)
    }
  }
  flush()
  people
}

// ---------------------------------------------------------------------------
// Action-item extraction.
// ---------------------------------------------------------------------------

///|
fn remove_range(s : String, start : Int32, end : Int32) -> String {
  let chars = s.to_array()
  from_chars(chars, 0, start) + from_chars(chars, end, chars.length())
}

///|
fn collapse_spaces(s : String) -> String {
  let sb = StringBuilder()
  let mut last_space = true
  for c in s {
    if is_space(c) {
      if !last_space {
        sb.write_char(' ')
        last_space = true
      }
    } else {
      sb.write_char(c)
      last_space = false
    }
  }
  trim_str(sb.to_string())
}

///|
fn clean_title(s : String) -> String {
  let mut t = s
  for
    label in [
      "截止日期：", "截止日期:", "截止：", "截止:", "期限：", "期限:",
      "due:", "Due:", "DDL:", "ddl:", "deadline:", "Deadline:", "截止日期", "截止",
      "期限", "之前完成", "前完成", "之前交付", "前交付",
    ] {
    t = replace_all_str(t, label, " ")
  }
  for empty in ["（）", "()", "[]", "【】", "［］"] {
    t = replace_all_str(t, empty, " ")
  }
  trim_chars(collapse_spaces(t), "，,；;。:：-—·")
}

///|
/// Strip a Markdown bullet / number / checkbox prefix.
/// Returns (rest, was_bullet, checkbox_state) where checkbox_state is
/// Some(true) for `- [x]`, Some(false) for `- [ ]`, None otherwise.
fn strip_bullet(line : String) -> (String, Bool, Bool?) {
  let t = trim_str(line)
  for prefix in ["- [ ]", "* [ ]", "+ [ ]", "[ ]"] {
    if t.has_prefix(prefix) {
      return (
        trim_str(remove_range(t, 0, prefix.to_array().length())),
        true,
        Some(false),
      )
    }
  }
  for
    prefix in [
      "- [x]", "- [X]", "* [x]", "* [X]", "+ [x]", "+ [X]", "[x]", "[X]",
    ] {
    if t.has_prefix(prefix) {
      return (
        trim_str(remove_range(t, 0, prefix.to_array().length())),
        true,
        Some(true),
      )
    }
  }
  for prefix in ["- ", "* ", "+ ", "• ", "· "] {
    if t.has_prefix(prefix) {
      return (
        trim_str(remove_range(t, 0, prefix.to_array().length())),
        true,
        None,
      )
    }
  }
  // Numbered list: `1. `, `2、`, `3) `
  let chars = t.to_array()
  let mut i = 0
  while i < chars.length() && is_digit(chars[i]) {
    i += 1
  }
  if i > 0 && i < chars.length() && char_in(chars[i], ".、)）") {
    return (trim_str(from_chars(chars, i + 1, chars.length())), true, None)
  }
  (t, false, None)
}

///|
fn is_name_char(c : Char) -> Bool {
  !is_space(c) &&
  !char_in(c, "，,；;：:（）()[]【】<>《》\"'。！？!?、/\\|")
}

///|
/// Extract the owner from patterns such as `负责人：张三`, `@zhangsan`,
/// `由李四负责`, `owner: Alice`. Returns (owner, text without the pattern).
fn extract_owner(s : String) -> (String?, String) {
  // 负责人：张三 / 负责人 张三
  let label_at = find_sub(s, "负责人")
  let label_chars = s.to_array()
  if label_at >= 0 &&
    label_at + 3 < label_chars.length() &&
    (
      is_space(label_chars[label_at + 3]) ||
      char_in(label_chars[label_at + 3], ":：")
    ) {
    let chars = s.to_array()
    let mut i = label_at + 3
    while i < chars.length() &&
          (is_space(chars[i]) || char_in(chars[i], ":：")) {
      i += 1
    }
    let start = i
    while i < chars.length() && is_name_char(chars[i]) {
      i += 1
    }
    if i > start {
      let name = from_chars(chars, start, i)
      return (Some(name), remove_range(s, label_at, i))
    }
  }
  // owner: Alice / assignee: Alice
  for label in ["owner:", "assignee:", "Owner:", "Assignee:"] {
    let at = find_sub(s, label)
    if at >= 0 {
      let chars = s.to_array()
      let mut i = at + label.to_array().length()
      while i < chars.length() && is_space(chars[i]) {
        i += 1
      }
      let start = i
      while i < chars.length() && !char_in(chars[i], "，,；;）)]】[【（(") {
        i += 1
      }
      let name = trim_str(from_chars(chars, start, i))
      if name != "" {
        return (Some(name), remove_range(s, at, i))
      }
    }
  }
  // 由张三负责
  let you_at = find_sub(s, "由")
  if you_at >= 0 {
    let rest = remove_range(s, 0, you_at + 1)
    let fu_at = find_sub(rest, "负责")
    if fu_at > 0 && fu_at <= 12 {
      let name = trim_str(remove_range(rest, fu_at, rest.to_array().length()))
      let mut ok = name != ""
      for c in name {
        if !is_name_char(c) {
          ok = false
        }
      }
      if ok {
        return (Some(name), remove_range(s, you_at, you_at + 1 + fu_at + 2))
      }
    }
  }
  // @name
  let chars = s.to_array()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '@' && i + 1 < chars.length() && is_name_char(chars[i + 1]) {
      let mut j = i + 1
      while j < chars.length() && is_name_char(chars[j]) {
        j += 1
      }
      let name = from_chars(chars, i + 1, j)
      return (Some(name), remove_range(s, i, j))
    }
    i += 1
  }
  (None, s)
}

///|
/// Extract a due date: ISO `2026-12-20` / `2026/12/20`, or Chinese
/// `12月20日` (the meeting year is used when known).
fn extract_due(s : String, meeting_year : Int32?) -> (String?, String) {
  match find_iso_date(s) {
    Some((iso, start, end)) => return (Some(iso), remove_range(s, start, end))
    None => ()
  }
  let chars = s.to_array()
  let mut i = 0
  while i < chars.length() {
    if is_digit(chars[i]) {
      let start = i
      while i < chars.length() && is_digit(chars[i]) {
        i += 1
      }
      let month_len = i - start
      if month_len <= 2 && i < chars.length() && chars[i] == '月' {
        let month = digits_to_int(chars, start, month_len)
        let day_start = i + 1
        let mut j = day_start
        while j < chars.length() && is_digit(chars[j]) {
          j += 1
        }
        let day_len = j - day_start
        if day_len >= 1 &&
          day_len <= 2 &&
          j < chars.length() &&
          chars[j] == '日' {
          let day = digits_to_int(chars, day_start, day_len)
          match meeting_year {
            Some(year) =>
              if valid_date(year, month, day) {
                let iso = year.to_string() + "-" + pad2(month) + "-" + pad2(day)
                return (Some(iso), remove_range(s, start, j + 1))
              }
            None => ()
          }
        }
      }
    } else {
      i += 1
    }
  }
  (None, s)
}

///|
fn extract_priority(s : String) -> (Priority, String) {
  let lower = lower_ascii(s)
  let mut priority = Priority::Normal
  if contains_sub(s, "紧急") ||
    contains_sub(lower, "urgent") ||
    contains_sub(lower, "asap") ||
    contains_sub(lower, "p0") {
    priority = Priority::Urgent
  } else if contains_sub(s, "重要") ||
    contains_sub(lower, "high priority") ||
    contains_sub(lower, "p1") {
    priority = Priority::High
  } else if contains_sub(s, "低优先级") ||
    contains_sub(lower, "low priority") ||
    contains_sub(lower, "p3") {
    priority = Priority::Low
  }
  let mut t = s
  for
    tag in [
      "[P0]", "(P0)", "【P0】", "[P1]", "(P1)", "【P1】", "[P2]", "(P2)", "【P2】",
      "[P3]", "(P3)", "【P3】", "[紧急]", "【紧急】", "[重要]", "【重要】",
      "[低优先级]", "【低优先级】", " P0", " P1", " P2", " P3", " p0",
      " p1", " p2", " p3",
    ] {
    t = replace_all_str(t, tag, " ")
  }
  (priority, t)
}

///|
fn strip_action_prefix(s : String) -> String {
  for
    prefix in [
      "TODO:", "TODO：", "Todo:", "待办：", "待办:", "行动项：", "行动项:",
      "Action:", "action:",
    ] {
    if s.has_prefix(prefix) {
      return trim_str(remove_range(s, 0, prefix.to_array().length()))
    }
  }
  s
}

///|
fn make_action(
  raw : String,
  done : Bool,
  source_line : Int32,
  meeting_year : Int32?,
) -> ActionItem? {
  let text = strip_action_prefix(trim_str(raw))
  let (owner, t1) = extract_owner(text)
  let (due, t2) = extract_due(t1, meeting_year)
  let (priority, t3) = extract_priority(t2)
  let title = clean_title(t3)
  if title == "" {
    return None
  }
  Some({ title, owner, due, priority, done, source_line, })
}

///|
/// Section kinds: 0 = none, 1 = actions, 2 = decisions, 3 = risks.
fn section_of(heading : String) -> Int32 {
  let h = lower_ascii(heading)
  if contains_sub(heading, "行动项") ||
    contains_sub(heading, "待办") ||
    contains_sub(heading, "任务") ||
    contains_sub(h, "action") ||
    contains_sub(h, "todo") {
    1
  } else if contains_sub(heading, "决定") ||
    contains_sub(heading, "决议") ||
    contains_sub(heading, "结论") ||
    contains_sub(h, "decision") {
    2
  } else if contains_sub(heading, "风险") ||
    contains_sub(heading, "阻塞") ||
    contains_sub(h, "risk") ||
    contains_sub(h, "blocker") {
    3
  } else {
    0
  }
}

///|
fn heading_text(line : String) -> String? {
  let t = trim_str(line)
  if t.has_prefix("#") {
    let stripped = trim_chars(t, "#")
    if stripped != "" {
      return Some(stripped)
    }
    return None
  }
  // A short line ending with a colon can also introduce a section,
  // e.g. `行动项：` or `Risks:`.
  if (t.has_suffix("：") || t.has_suffix(":")) &&
    t.to_array().length() <= 20 &&
    section_of(t) != 0 {
    return Some(t)
  }
  None
}

///|
/// Parse meeting notes into structured minutes.
///
/// Recognized metadata lines include `# 标题`, `主题：…`, `日期：2026-12-09`
/// and `参会人：张三、李四` (English equivalents are also accepted).
/// Action items are collected from checkbox lines anywhere in the note,
/// from bullet lines under an action-items heading, and from lines starting
/// with `TODO:` / `待办：`.
pub fn parse_minutes(text : String) -> Minutes {
  let lines = split_lines(text)
  // First pass: metadata, so the meeting year is known for `12月20日` dates.
  let mut title : String? = None
  let mut date : String? = None
  let mut attendees : Array[String] = []
  let mut in_code = false
  for raw in lines {
    let line = trim_str(raw)
    if line.has_prefix("```") {
      in_code = !in_code
      continue
    }
    if in_code || line == "" {
      continue
    }
    if title is None && line.has_prefix("# ") {
      title = Some(trim_chars(line, "#"))
      continue
    }
    if title is None &&
      (
        line.has_prefix("主题") ||
        line.has_prefix("会议主题") ||
        contains_ci(line, "subject:")
      ) {
      match value_after_colon(line) {
        Some(v) => title = Some(v)
        None => ()
      }
      continue
    }
    if date is None &&
      (
        line.has_prefix("日期") ||
        line.has_prefix("时间") ||
        contains_ci(line, "date:")
      ) {
      match find_iso_date(line) {
        Some((iso, _, _)) => date = Some(iso)
        None => ()
      }
      continue
    }
    if line.has_prefix("参会人") ||
      line.has_prefix("参会人员") ||
      line.has_prefix("出席") ||
      contains_ci(line, "attendees:") {
      match value_after_colon(line) {
        Some(v) => attendees = split_people(v)
        None => ()
      }
      continue
    }
  }
  let meeting_year : Int32? = match date {
    Some(d) => Some(digits_to_int(d.to_array(), 0, 4))
    None => None
  }
  // Second pass: action items, decisions and risks.
  let actions : Array[ActionItem] = []
  let decisions : Array[NoteItem] = []
  let risks : Array[NoteItem] = []
  let mut section = 0
  in_code = false
  let mut line_no = 0
  for raw in lines {
    line_no += 1
    let line = trim_str(raw)
    if line.has_prefix("```") {
      in_code = !in_code
      continue
    }
    if in_code || line == "" {
      continue
    }
    match heading_text(line) {
      Some(h) => {
        section = section_of(h)
        continue
      }
      None => ()
    }
    let (rest, is_bullet, checkbox) = strip_bullet(line)
    let done = match checkbox {
      Some(d) => d
      None => false
    }
    let is_action = checkbox is Some(_) ||
      (section == 1 && is_bullet) ||
      rest.has_prefix("TODO") ||
      rest.has_prefix("待办") ||
      rest.has_prefix("行动项") ||
      contains_ci(rest, "action:")
    if is_action {
      match make_action(rest, done, line_no, meeting_year) {
        Some(item) => {
          let mut duplicate = false
          for existing in actions {
            if existing.title == item.title &&
              existing.owner == item.owner &&
              existing.due == item.due &&
              existing.done == item.done {
              duplicate = true
            }
          }
          if !duplicate {
            actions.push(item)
          }
        }
        None => ()
      }
      continue
    }
    let decision_text = strip_note_prefix(rest, [
      "决定：", "决定:", "决议：", "决议:", "结论：", "结论:", "Decision:",
      "decision:",
    ])
    if (section == 2 && is_bullet) || decision_text is Some(_) {
      let text = clean_title(
        match decision_text {
          Some(t) => t
          None => rest
        },
      )
      if text != "" && !decisions.any(fn(d) { d.text == text }) {
        decisions.push({ text, source_line: line_no, })
      }
      continue
    }
    let risk_text = strip_note_prefix(rest, [
      "风险：", "风险:", "阻塞：", "阻塞:", "Risk:", "risk:", "Blocker:",
      "blocker:",
    ])
    if (section == 3 && is_bullet) || risk_text is Some(_) {
      let text = clean_title(
        match risk_text {
          Some(t) => t
          None => rest
        },
      )
      if text != "" && !risks.any(fn(r) { r.text == text }) {
        risks.push({ text, source_line: line_no, })
      }
    }
  }
  { title, date, attendees, actions, decisions, risks, }
}

///|
fn strip_note_prefix(s : String, prefixes : Array[String]) -> String? {
  for prefix in prefixes {
    if s.has_prefix(prefix) {
      return Some(trim_str(remove_range(s, 0, prefix.to_array().length())))
    }
  }
  None
}

// ---------------------------------------------------------------------------
// Queries over parsed minutes.
// ---------------------------------------------------------------------------

///|
/// Action items that are not done yet, in source order.
pub fn Minutes::open_actions(self : Minutes) -> Array[ActionItem] {
  self.actions.filter(fn(a) { !a.done })
}

///|
/// Action items already marked done.
pub fn Minutes::done_actions(self : Minutes) -> Array[ActionItem] {
  self.actions.filter(fn(a) { a.done })
}

///|
/// Fraction of action items done, in [0.0, 1.0]. Empty minutes return 0.0.
pub fn Minutes::completion_rate(self : Minutes) -> Double {
  if self.actions.length() == 0 {
    0.0
  } else {
    self.done_actions().length().to_double() / self.actions.length().to_double()
  }
}

///|
fn iso_to_days(iso : String) -> Int32? {
  match find_iso_date(iso) {
    Some((normalized, start, _)) =>
      if start != 0 {
        None
      } else {
        let chars = normalized.to_array()
        let year = digits_to_int(chars, 0, 4)
        let month = digits_to_int(chars, 5, 2)
        let day = digits_to_int(chars, 8, 2)
        // Days-from-civil algorithm (Howard Hinnant), epoch 1970-01-01.
        let y = if month <= 2 { year - 1 } else { year }
        let era = if y >= 0 { y / 400 } else { (y - 399) / 400 }
        let yoe = y - era * 400
        let mp = if month > 2 { month - 3 } else { month + 9 }
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        Some(era * 146097 + doe - 719468)
      }
    None => None
  }
}

///|
/// Open action items whose due date is before `today` (`yyyy-mm-dd`).
pub fn Minutes::overdue_actions(
  self : Minutes,
  today : String,
) -> Array[ActionItem] {
  match iso_to_days(today) {
    Some(today_days) =>
      self
      .open_actions()
      .filter(fn(a) {
        match a.due {
          Some(due) =>
            match iso_to_days(due) {
              Some(due_days) => due_days < today_days
              None => false
            }
          None => false
        }
      })
    None => []
  }
}

///|
/// Open action items due within the next `days` days, including today.
pub fn Minutes::due_within(
  self : Minutes,
  today : String,
  days : Int32,
) -> Array[ActionItem] {
  match iso_to_days(today) {
    Some(today_days) =>
      self
      .open_actions()
      .filter(fn(a) {
        match a.due {
          Some(due) =>
            match iso_to_days(due) {
              Some(due_days) =>
                due_days >= today_days && due_days <= today_days + days
              None => false
            }
          None => false
        }
      })
    None => []
  }
}

///|
/// Lexicographic comparison by character code.
/// (MoonBit's built-in String ordering compares length first.)
fn compare_str(a : String, b : String) -> Int32 {
  let ac = a.to_array()
  let bc = b.to_array()
  let n = if ac.length() < bc.length() { ac.length() } else { bc.length() }
  let mut i = 0
  while i < n {
    if ac[i] != bc[i] {
      return ac[i].to_int() - bc[i].to_int()
    }
    i += 1
  }
  ac.length() - bc.length()
}

///|
/// Open action counts grouped by owner, most loaded first.
/// Unassigned items are grouped under `未分配`.
pub fn Minutes::owner_workload(self : Minutes) -> Array[(String, Int32)] {
  let counts : Array[(String, Int32)] = []
  for item in self.open_actions() {
    let owner = match item.owner {
      Some(name) => name
      None => "未分配"
    }
    let mut found = false
    let mut i = 0
    while i < counts.length() {
      if counts[i].0 == owner {
        counts[i] = (owner, counts[i].1 + 1)
        found = true
      }
      i += 1
    }
    if !found {
      counts.push((owner, 1))
    }
  }
  // Insertion sort: count descending, then owner name ascending.
  let mut i = 1
  while i < counts.length() {
    let key = counts[i]
    let mut j = i - 1
    while j >= 0 &&
          (
            counts[j].1 < key.1 ||
            (counts[j].1 == key.1 && compare_str(counts[j].0, key.0) > 0)
          ) {
      counts[j + 1] = counts[j]
      j -= 1
    }
    counts[j + 1] = key
    i += 1
  }
  counts
}

// ---------------------------------------------------------------------------
// Rendering.
// ---------------------------------------------------------------------------

///|
fn opt_or(value : String?, fallback : String) -> String {
  match value {
    Some(v) => v
    None => fallback
  }
}

///|
/// Render a human-readable Markdown summary of the minutes.
pub fn Minutes::render_markdown(self : Minutes) -> String {
  let sb = StringBuilder()
  sb.write_string("# " + opt_or(self.title, "会议纪要") + "\n\n")
  match self.date {
    Some(d) => sb.write_string("- 日期：" + d + "\n")
    None => ()
  }
  if self.attendees.length() > 0 {
    sb.write_string("- 参会人：")
    let mut i = 0
    while i < self.attendees.length() {
      if i > 0 {
        sb.write_string("、")
      }
      sb.write_string(self.attendees[i])
      i += 1
    }
    sb.write_string("\n")
  }
  sb.write_string(
    "- 行动项：" +
    self.actions.length().to_string() +
    "（已完成 " +
    self.done_actions().length().to_string() +
    "）\n",
  )
  sb.write_string("\n## 行动项\n\n")
  if self.actions.length() == 0 {
    sb.write_string("（无）\n")
  } else {
    sb.write_string("| 状态 | 事项 | 负责人 | 截止 | 优先级 |\n")
    sb.write_string("| --- | --- | --- | --- | --- |\n")
    for a in self.actions {
      let status = if a.done { "✅" } else { "⬜" }
      sb.write_string(
        "| " +
        status +
        " | " +
        replace_all_str(a.title, "|", "\\|") +
        " | " +
        opt_or(a.owner, "-") +
        " | " +
        opt_or(a.due, "-") +
        " | " +
        a.priority.label() +
        " |\n",
      )
    }
  }
  sb.write_string("\n## 决议\n\n")
  if self.decisions.length() == 0 {
    sb.write_string("（无）\n")
  } else {
    for d in self.decisions {
      sb.write_string("- " + d.text + "\n")
    }
  }
  sb.write_string("\n## 风险与阻塞\n\n")
  if self.risks.length() == 0 {
    sb.write_string("（无）\n")
  } else {
    for r in self.risks {
      sb.write_string("- " + r.text + "\n")
    }
  }
  sb.to_string()
}

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    match c {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ =>
        if c.to_int() < 0x20 {
          let hex = "0123456789abcdef".to_array()
          sb.write_string("\\u00")
          sb.write_char(hex[c.to_int() / 16])
          sb.write_char(hex[c.to_int() % 16])
        } else {
          sb.write_char(c)
        }
    }
  }
  sb.to_string()
}

///|
fn json_string(value : String?) -> String {
  match value {
    Some(v) => "\"" + json_escape(v) + "\""
    None => "null"
  }
}

///|
/// Serialize the minutes as a JSON object string.
pub fn Minutes::to_json(self : Minutes) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"title\":")
  sb.write_string(json_string(self.title))
  sb.write_string(",\"date\":")
  sb.write_string(json_string(self.date))
  sb.write_string(",\"attendees\":[")
  let mut i = 0
  while i < self.attendees.length() {
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string(json_string(Some(self.attendees[i])))
    i += 1
  }
  sb.write_string("],\"actions\":[")
  i = 0
  while i < self.actions.length() {
    let a = self.actions[i]
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string("{\"title\":")
    sb.write_string(json_string(Some(a.title)))
    sb.write_string(",\"owner\":")
    sb.write_string(json_string(a.owner))
    sb.write_string(",\"due\":")
    sb.write_string(json_string(a.due))
    sb.write_string(",\"priority\":\"" + a.priority.label() + "\"")
    sb.write_string(",\"done\":" + a.done.to_string())
    sb.write_string(",\"source_line\":" + a.source_line.to_string() + "}")
    i += 1
  }
  sb.write_string("],\"decisions\":[")
  i = 0
  while i < self.decisions.length() {
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string(json_string(Some(self.decisions[i].text)))
    i += 1
  }
  sb.write_string("],\"risks\":[")
  i = 0
  while i < self.risks.length() {
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string(json_string(Some(self.risks[i].text)))
    i += 1
  }
  sb.write_string("]}")
  sb.to_string()
}
