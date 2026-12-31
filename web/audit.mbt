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
