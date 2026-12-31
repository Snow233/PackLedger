///|
/// Text is quoted with escaped quotes, and risky spreadsheet prefixes are
/// neutralized. The original values remain available in the typed/JSON view.
/// Derived quantities use a separate numeric writer so negative deltas remain
/// signed numbers when the report is opened in a spreadsheet.
fn cell(text : String) -> String {
  let raw = text.trim_start()
  let marker = match raw.get_char(0) {
    Some('=' | '+' | '-' | '@' | '＝' | '＋' | '－' | '＠') => "'"
    _ => ""
  }
  "\"" + marker + text.replace_all(old="\"", new="\"\"") + "\""
}

///|
fn number(n : Int32?) -> String {
  if n is Some(value) {
    value.to_string()
  } else {
    ""
  }
}

///|
fn line(out : StringBuilder, values : Array[String]) -> Unit {
  out.write_string(values.join(","))
  out.write_string("\r\n")
}

///|
/// A UTF-8 spreadsheet report with a BOM and CRLF. Missing quantities are blank.
/// This export is a report, not a replacement for a verified input manifest.
pub fn Review::csv(self : Review) -> String {
  let out = StringBuilder()
  let inventory = self.kind == "inventory"
  out.write_string("\uFEFF")
  line(out, [
    "商品编码",
    if inventory {
      "盘点版本"
    } else {
      "目标版本"
    },
    "实物版本",
    "库位",
    "结果",
    "结果码",
    "原单件数",
    if inventory {
      "账面件数"
    } else {
      "应发件数"
    },
    if inventory {
      "实盘件数"
    } else {
      "已备件数"
    },
    "差额件数",
    if inventory {
      "账面包装"
    } else {
      "建议包装"
    },
    if inventory {
      "实盘包装"
    } else {
      "实际包装"
    },
    "说明",
    "来源行",
  ])
  for r in self.rows {
    let refs = r.refs.map(pos => "\{pos.source}#\{pos.line}").join(" ")
    line(out, [
      cell(r.sku),
      cell(r.revision),
      cell(r.observed_revision),
      cell(r.location),
      cell(r.title),
      cell(r.code),
      number(r.before),
      number(r.expected),
      number(r.actual),
      number(r.delta),
      cell(r.proposed),
      cell(r.observed),
      cell(r.detail),
      cell(refs),
    ])
  }
  out.to_string()
}

///|
/// All event rows are included, followed by one explicit closing balance.
/// A header-only event log still has a balance; excess and shortage never share
/// one unsigned column.
pub fn Journal::csv(self : Journal) -> String {
  let out = StringBuilder()
  out.write_string("\uFEFF")
  line(out, [
    "商品编码", "版本", "来源行", "出库单号", "操作", "处理结果",
    "登记包装", "变化件数", "有效已发", "应发件数", "欠发件数",
    "超发件数", "待发包装",
  ])
  for step in self.steps {
    line(out, [
      cell(self.sku),
      cell(self.revision),
      step.line.to_string(),
      cell(step.id),
      cell(step.action),
      cell(step.effect),
      cell(step.packing),
      step.delta.to_string(),
      step.sent.to_string(),
      "",
      "",
      "",
      "",
    ])
  }
  line(out, [
    cell(self.sku),
    cell(self.revision),
    "",
    "",
    "期末",
    if self.clear {
      "已发足"
    } else if self.excess > 0 {
      "超发"
    } else {
      "欠发"
    },
    "",
    "",
    self.sent.to_string(),
    self.expected.to_string(),
    self.remaining.to_string(),
    self.excess.to_string(),
    cell(self.outstanding),
  ])
  out.to_string()
}

///|
fn reading_columns(value : Check?) -> Array[String] {
  match value {
    None => ["", "", "", "", "", "", "", "", "", ""]
    Some(item) =>
      [
        cell(item.revision),
        cell(item.observed_revision),
        cell(item.title),
        cell(item.code),
        number(item.expected),
        number(item.actual),
        number(item.delta),
        cell(item.observed),
        cell(item.detail),
        cell(item.refs.map(pos => "\{pos.source}#\{pos.line}").join(" ")),
      ]
  }
}

///|
/// The CSV contains all issue transitions and both sets of source references.
/// Untouched matching rows are omitted. A missing reading has blank cells.
pub fn Recount::csv(self : Recount) -> String {
  let out = StringBuilder()
  out.write_string("\uFEFF")
  let header = ["商品编码", "库位", "复点结果", "复点码"]
  for side in ["上轮", "本轮"] {
    for
      field in [
        "版本", "实物版本", "结论", "结果码", "目标件数", "实物件数",
        "差额件数", "实物包装", "说明", "来源行",
      ] {
      header.push(side + field)
    }
  }
  line(out, header)
  for row in self.rows {
    let subject = match (row.current, row.previous) {
      (Some(item), _) | (_, Some(item)) => item
      _ => continue
    }
    let status = match row.state {
      "resolved" => "已解决"
      "introduced" => "新增差异"
      "pending" => "仍待复核"
      "removed" => "本轮未列"
      _ => "待核实"
    }
    let fields = [
      cell(subject.sku),
      cell(subject.location),
      cell(status),
      cell(row.state),
    ]
    fields.append(reading_columns(row.previous))
    fields.append(reading_columns(row.current))
    line(out, fields)
  }
  out.to_string()
}
