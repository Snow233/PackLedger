///|
test "help and operand validation do not require file access" {
  assert_true(command(["-h"]) == (help(), 0))
  for
    args in [
      [],
      ["x"],
      ["order", "one"],
      ["inventory", "one", "two"],
      ["--csv", "--csv", "order", "one", "two"],
      ["dispatch", "one", "two", "three"],
    ] {
    let (text, status) = command(args)
    assert_true(status == 2 && text.contains("usage"))
  }
}

///|
test "inline arguments distinguish a usable discrepancy report from parse failure" {
  let order = "sku,from,to,cases,old,inner,boxes,keep,policy\nA,v1,v2,2,10,3,4,cases,whole"
  let staged = "sku,revision,cases,boxes,pieces\n"
  let (valid, ok) = command(["--text", "order", order, staged + "A,v2,2,0,0"])
  assert_true(ok == 0 && valid.contains("\"clear\":true"))
  let (missing, status) = command(["--csv", "--text", "order", order, staged])
  assert_true(status == 1 && missing.contains("missing"))
  let (bad, blocked) = command([
    "--text",
    "--csv",
    "order",
    order,
    staged + "A,v2,,0,0",
  ])
  assert_true(blocked == 2 && bad.contains("empty_quantity"))
}
