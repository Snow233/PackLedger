///|
test "quoted CSV protects labels but preserves signed numeric deltas" {
  let order = orders_header + "\"=x,\"\"y\"\"\",v1,@v2,20,10,3,4,cases,whole"
  let staged = staged_header + "\"=x,\"\"y\"\"\",@v2,19,0,0"
  guard @sheets.check_order(order, staged) is Ok(r) else { fail("read") }
  let output = r.csv()
  assert_true(output.has_prefix("\uFEFF") && output.has_suffix("\r\n"))
  assert_true(output.contains("\"'=x,\"\"y\"\"\",\"'@v2\""))
  assert_true(output.contains(",200,240,228,-12,"))
  assert_true(output.contains("orders#2 staged#2"))
  assert_true(r.rows[0].sku == "=x,\"y\"")
}

///|
test "unmeasured stock has empty quantities, explicit zero is numeric" {
  let src = bins + "N,A,v1,1,0,0\nS,A,v1,1,0,0"
  guard @sheets.check_inventory(specs, src, bins + "S,A,v1,0,0,0") is Ok(r) else {
    fail("inventory")
  }
  let output = r.csv()
  assert_true(output.contains("\"uncounted\",,10,,,"))
  assert_true(output.contains("\"short\",,10,0,-10,"))
}

///|
test "journal exports a closing balance even with no tickets" {
  guard @sheets.check_dispatch(orders_header + a, tickets) is Ok(r) else {
    fail("no tickets")
  }
  assert_true(r.csv().contains("期末,欠发,,,0,240,240,0,"))
  guard @sheets.check_dispatch(
      orders_header + a,
      tickets + "send,＋1,A,v2,21,0,0",
    )
    is Ok(over) else {
    fail("extra")
  }
  assert_true(over.csv().contains("期末,超发,,,252,240,0,12,"))
  assert_true(over.csv().contains("\"'＋1\""))
}
