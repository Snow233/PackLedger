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
          "extra_column", "列数过多，请核对分隔符和带逗号的字段",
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
        raise bad("stray_quote", "引号必须从字段开头开始")
      }
    } else if closed {
      raise bad("after_quote", "结束引号后只能紧跟分隔符或行尾")
    } else {
      cell.write_char(c)
    }
  }
  if quoted {
    raise bad(
      "open_quote", "缺少结束引号，每条记录须在同一行内",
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
        message: "不认识的列名，请按模板填写 " +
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
        message: "同一列名只能出现一次",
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
        message: "缺少必填列 " + name,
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
            message: "缺少列，数量为零时请明确填写 0",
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
      message: "请先提供表头 " + required.join(","),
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
      field, "invalid_name", "标识不能为空或含首尾空白",
    )
  }
  for c in text {
    if c.is_control() || c == '\uFEFF' || c == '\u2028' || c == '\u2029' {
      raise self.problem(
        field, "invalid_name", "标识含有控制字符或隐藏换行",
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
  if text.is_empty() {
    raise self.problem(
      field, "empty_quantity", "数量不能为空，确认为零时请填 0",
    )
  }
  for c in text {
    if !c.is_ascii_digit() {
      raise self.problem(
        field, "invalid_integer", "请使用十进制非负整数，不带空格、小数或千位分隔符",
      )
    }
  }
  let n = @string.parse_int(text, radix=10) catch {
    _ => raise self.problem(field, "range", "数量不得大于 2147483647")
  }
  if n < min {
    raise self.problem(field, "range", "包装倍率必须大于零")
  }
  n
}
