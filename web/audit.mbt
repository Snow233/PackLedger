///|
/// Forward raw sheet text, never JavaScript-coerced values, to the same
/// implementation used by cmd/audit. The third sheet is only for inventory.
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
/// Compare two complete readings with one shared order or stock book.
/// Re-parse the original sources; never accept old conclusions as evidence.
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
