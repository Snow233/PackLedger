///|
/// 把 CSV 或 TSV 原文交给与 `cmd/audit` 相同的读表程序。只有盘点用到第三张表，其他情况传空串。
#export_name("audit")
pub fn audit(
  kind : String,
  a : String,
  b : String,
  c : String,
  format : String,
) -> String {
  let inputs = if kind == "inventory" || c != "" { [a, b, c] } else { [a, b] }
  let (output, _) = @report.run(kind, inputs, format == "csv")
  output
}

///|
/// 从两份清单重新算复点差异。核对订单时 `base` 传订单，`book` 传空串。
/// 盘点时 `base` 和 `book` 分别传规格与账面。
#export_name("recheck")
pub fn recheck(
  kind : String,
  base : String,
  book : String,
  previous : String,
  current : String,
  format : String,
) -> String {
  let inputs = if kind == "inventory" || book != "" {
    [base, book, previous, current]
  } else {
    [base, previous, current]
  }
  let (output, _) = @report.run("recheck-" + kind, inputs, format == "csv")
  output
}
