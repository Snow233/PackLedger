///|
/// One adapter for both the CLI and the offline page. The typed library
/// stays independent of command flags, the DOM and file descriptors.
fn invalid(issues : Array[@sheets.Diagnostic]) -> (String, Int32) {
  let value : Json = { "errors": @json.to_json(issues) }
  (value.stringify(), 2)
}

///|
fn render(
  result : Result[@sheets.Review, Array[@sheets.Diagnostic]],
  csv : Bool,
) -> (String, Int32) {
  match result {
    Err(issues) => invalid(issues)
    Ok(r) =>
      (
        if csv {
          r.csv()
        } else {
          @json.to_json(r).stringify()
        },
        if r.clear {
          0
        } else {
          1
        },
      )
  }
}

///|
fn render_recount(
  result : Result[@sheets.Recount, Array[@sheets.Diagnostic]],
  csv : Bool,
) -> (String, Int32) {
  match result {
    Err(issues) => invalid(issues)
    Ok(r) =>
      (
        if csv {
          r.csv()
        } else {
          @json.to_json(r).stringify()
        },
        if r.clear {
          0
        } else {
          1
        },
      )
  }
}

///|
/// 每种命令需要几张表。未知命令返回 0。
pub fn arity(kind : String) -> Int32 {
  match kind {
    "order" | "dispatch" => 2
    "inventory" | "recheck-order" => 3
    "recheck-inventory" => 4
    _ => 0
  }
}

///|
/// 处理命令行和工作台共用的表格输入。返回报告文本和退出码。
/// 0 表示相符，1 表示有报告且仍需复核，2 表示无法生成报告。
pub fn run(
  kind : String,
  sources : Array[String],
  csv : Bool,
) -> (String, Int32) {
  match (kind, sources) {
    ("order", [a, b]) => render(@sheets.check_order(a, b), csv)
    ("inventory", [a, b, c]) => render(@sheets.check_inventory(a, b, c), csv)
    ("recheck-order", [a, b, c]) =>
      render_recount(@sheets.recheck_order(a, b, c), csv)
    ("recheck-inventory", [a, b, c, d]) =>
      render_recount(@sheets.recheck_inventory(a, b, c, d), csv)
    ("dispatch", [a, b]) =>
      match @sheets.check_dispatch(a, b) {
        Err(issues) => invalid(issues)
        Ok(r) =>
          (
            if csv {
              r.csv()
            } else {
              @json.to_json(r).stringify()
            },
            if r.clear {
              0
            } else {
              1
            },
          )
      }
    _ =>
      invalid([
        {
          source: "input",
          line: 1,
          column: 1,
          field: "",
          code: "usage",
          message: "表格数量或命令名有误，用 --help 查看每条命令需要的表格",
        },
      ])
  }
}
