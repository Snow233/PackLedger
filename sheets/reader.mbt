///|
/// Physical line and field column start at 1. A syntax error has no field name.
/// The source is a role (orders, staged, catalog, book, counted or events),
/// never a local path. Diagnostics do not echo cell values.
#derive(Eq, ToJson)
pub(all) struct Diagnostic {
  source : String
  line : Int32
  column : Int32
  field : String
  code : String
  message : String
}

///|
priv suberror Invalid {
  Problem(Diagnostic)
}

///|
priv struct Record {
  source : String
  line : Int32
  columns : Map[String, Int32]
  cells : Array[String]
}

///|
priv struct Located[T] {
  columns : Map[String, Int32]
  line : Int32
  value : T
}

///|
fn Record::problem(
  self : Record,
  field : String,
  code : String,
  message : String,
) -> Invalid {
  let column = if self.columns.get(field) is Some(i) { i + 1 } else { 1 }
  Problem({
    source: self.source,
    line: self.line,
    column,
    field,
    code,
    message,
  })
}

///|
/// One physical row per record. Empty and quoted fields are both retained.
/// Newlines are not legal identifiers, so an open quote at EOL is an error.
/// Limit the number of cells before an accidentally wrong delimiter can allocate
/// an unbounded set of columns.
fn tokenize(
  text : StringView,
  delimiter : Char,
  width : Int32,
  source : String,
  line : Int32,
) -> Array[String] raise Invalid {
  let cells = []
  fn bad(code : String, message : String) -> Invalid {
    Problem({
      source,
      line,
      column: cells.length() + 1,
      field: "",
      code,
      message,
    })
  }
  let cell = StringBuilder()
  let mut quoted = false
  let mut closed = false
  for c in text {
    if quoted {
      if c == '"' {
        quoted = false
        closed = true
      } else {
        cell.write_char(c)
      }
    } else if c == delimiter {
      cells.push(cell.to_string())
      if cells.length() >= width {
        raise bad(
          "extra_column", "这一行的列太多。请查多余的分隔符，字段里有分隔符时用双引号括起来",
        )
      }
      cell.reset()
      closed = false
    } else if c == '"' {
      if closed {
        cell.write_char('"')
        closed = false
        quoted = true
      } else if cell.is_empty() {
        quoted = true
      } else {
        raise bad(
          "stray_quote", "双引号要放在这一格的开头。内容里的双引号要连写两次",
        )
      }
    } else if closed {
      raise bad(
        "after_quote", "右引号后多了字符。字段结束后直接分列或换行",
      )
    } else {
      cell.write_char(c)
    }
  }
  if quoted {
    raise bad(
      "open_quote", "少了右引号。请把整条记录写在同一行",
    )
  }
  cells.push(cell.to_string())
  cells
}

///|
fn header(
  fields : Array[String],
  required : ReadOnlyArray[String],
  source : String,
  line : Int32,
) -> Map[String, Int32] raise Invalid {
  let columns : Map[String, Int32] = Map([])
  for i, name in fields {
    if !required.contains(name) {
      raise Problem({
        source,
        line,
        column: i + 1,
        field: "",
        code: "unknown_header",
        message: "列名和模板对不上。这张表需要这些列 " +
        required.join(", "),
      })
    }
    if columns.contains(name) {
      raise Problem({
        source,
        line,
        column: i + 1,
        field: name,
        code: "duplicate_header",
        message: "这一列重名了，请对照模板改表头",
      })
    }
    columns[name] = i
  }
  for name in required {
    if !columns.contains(name) {
      raise Problem({
        source,
        line,
        column: fields.length() + 1,
        field: name,
        code: "missing_header",
        message: "表头少了这一列 " + name,
      })
    }
  }
  columns
}

///|
/// Use the header to fix one delimiter for the whole sheet. Collect at most one
/// error per physical data row. A failed header makes subsequent rows ambiguous.
fn[T] read(
  text : String,
  source : String,
  required : ReadOnlyArray[String],
  decode : (Record) -> T raise Invalid,
  issues : Array[Diagnostic],
) -> Array[Located[T]] {
  let rows = []
  let data = if text.has_prefix("\uFEFF") { text[1:].to_owned() } else { text }
  let normalized = data
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
  let mut columns = None
  let mut delimiter = ','
  let mut line = 0
  for content in normalized.split("\n") {
    line += 1
    if content.is_empty() {
      continue
    }
    if columns is None && content.contains("\t") {
      delimiter = '\t'
    }
    let cells = tokenize(content, delimiter, required.length(), source, line) catch {
      Problem(d) => {
        issues.push(d)
        if columns is None {
          return rows
        }
        continue
      }
    }
    match columns {
      None => {
        let map = header(cells, required, source, line) catch {
          Problem(d) => {
            issues.push(d)
            return rows
          }
        }
        columns = Some(map)
      }
      Some(cols) => {
        if cells.length() != required.length() {
          issues.push({
            source,
            line,
            column: cells.length() + 1,
            field: "",
            code: "short_row",
            message: "这一行只有 \{cells.length()} 列，表头有 \{required.length()} 列。请补齐缺的格子",
          })
          continue
        }
        let row : Record = { source, line, columns: cols, cells, }
        let value = decode(row) catch {
          Problem(d) => {
            issues.push(d)
            continue
          }
        }
        rows.push({ line, value, columns: cols, })
      }
    }
  }
  if columns is None {
    issues.push({
      source,
      line: 1,
      column: 1,
      field: "",
      code: "empty_sheet",
      message: "表格为空，请先填表头 " + required.join(","),
    })
  }
  rows
}

///|
/// Every field access goes through a verified schema. No trim, float conversion
/// or implicit treatment of an empty cell as zero is allowed.
fn Record::raw(self : Record, field : String) -> String {
  self.cells[self.columns[field]]
}

///|
fn Record::name(self : Record, field : String) -> String raise Invalid {
  let text = self.raw(field)
  if text.is_empty() || text.trim().length() != text.length() {
    raise self.problem(
      field, "invalid_name", "请填好这一格，并去掉首尾的空白",
    )
  }
  for c in text {
    if c.is_control() || c == '\uFEFF' || c == '\u2028' || c == '\u2029' {
      raise self.problem(
        field, "invalid_name", "这一格有隐藏字符或换行，请重新输入",
      )
    }
  }
  text
}

///|
fn Record::number(
  self : Record,
  field : String,
  min~ : Int32 = 0,
) -> Int32 raise Invalid {
  let text = self.raw(field)
  fn minimum_hint() -> String {
    let name = match field {
      "old" => "原包装每箱件数"
      "inner" => "每盒件数"
      "boxes" => "每箱盒数"
      _ => "包装倍率"
    }
    "\{name}至少填 \{min}"
  }
  if text.is_empty() {
    let hint = if min == 0 {
      "数量漏填了。确定为零时请填 0"
    } else {
      minimum_hint()
    }
    raise self.problem(field, "empty_quantity", hint)
  }
  for c in text {
    if !c.is_ascii_digit() {
      raise self.problem(
        field, "invalid_integer", "只填数字 0 到 9，不带空格、符号、小数点或千位分隔符",
      )
    }
  }
  let n = @string.parse_int(text, radix=10) catch {
    _ =>
      raise self.problem(
        field, "range", "数值太大，最多可填 2147483647",
      )
  }
  if n < min {
    raise self.problem(field, "range", minimum_hint())
  }
  n
}
