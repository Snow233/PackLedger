///|
let orders_header = "sku,from,to,cases,old,inner,boxes,keep,policy\n"

///|
let staged_header = "sku,revision,cases,boxes,pieces\n"

///|
let a = "A,v1,v2,20,10,3,4,cases,whole\n"

///|
test "equal totals cannot hide an offsetting shortage, overage or wrong unit" {
  let order = orders_header +
    a +
    "B,v1,v2,20,10,3,4,cases,whole\nC,v1,v2,2,12,3,4,cases,whole"
  let staged = staged_header + "B,v2,21,0,0\nC,v2,0,8,0\nA,v2,19,0,0"
  guard @sheets.check_order(order, staged) is Ok(r) else { fail("parse") }
  assert_true(!r.clear && r.matched == 0 && r.blocked == 3)
  assert_true(r.rows.map(row => row.sku) == ["A", "B", "C"])
  assert_true(r.rows.map(row => row.code) == ["short", "extra", "packaging"])
  assert_true(r.rows.map(row => row.delta) == [Some(-12), Some(12), Some(0)])
  assert_true(r.rows[0].expected == Some(240) && r.rows[0].actual == Some(228))
  assert_true(r.rows[0].before == Some(200))
  assert_true(
    r.rows[0].refs ==
    [{ source: "orders", line: 2, }, { source: "staged", line: 4, }],
  )
  assert_true(r.rows[0].proposed == "20 箱" && r.rows[2].observed == "8 盒")
  assert_true(
    r.rows[2].detail.contains("2 箱") && r.rows[2].detail.contains("8 盒"),
  )
  assert_true(r.rows[0].detail.contains("少了 12 件"))
  assert_true(r.rows[1].detail.contains("多了 12 件"))
}

///|
test "CSV quotation, escaped double quotes, BOM, empty lines and reordered tab columns" {
  let order = "\uFEFF" +
    orders_header +
    "\n\"瓶装,\"\"原味\"\"🍊\",v1,v2,20,10,3,4,pieces,loose\r\n"
  let staged = "revision\tpieces\tboxes\tsku\tcases\r\nv2\t2\t2\t\"瓶装,\"\"原味\"\"🍊\"\t16\r"
  guard @sheets.check_order(order, staged) is Ok(r) else { fail("quoted") }
  assert_true(r.clear && r.rows[0].sku == "瓶装,\"原味\"🍊")
  assert_true(r.rows[0].refs[0].line == 3 && r.rows[0].refs[1].line == 2)
  assert_true(r.rows[0].proposed == "16 箱 + 2 盒 + 2 件")
}

///|
test "absence, duplicate rows, unknown products and explicit zero remain distinct" {
  let empty = "Z,v1,v2,0,10,3,4,cases,whole"
  let order = orders_header +
    a +
    a +
    "B,v1,v2,4,10,3,4,cases,whole\nC,v1,v2,1,10,3,4,cases,whole\n" +
    empty
  let staged = staged_header + "Z,v2,0,0,0\nB,v2,2,0,0\nB,v2,2,0,0\nX,v1,1,0,0"
  guard @sheets.check_order(order, staged) is Ok(r) else { fail("data") }
  assert_true(
    r.rows.map(row => row.code) ==
    ["duplicate_order", "duplicate_lot", "missing", "ok", "unexpected"],
  )
  assert_true(r.rows[0].refs.length() == 2 && r.rows[1].refs.length() == 3)
  assert_true(r.rows[2].expected == Some(12) && r.rows[2].actual == None)
  assert_true(r.rows[3].actual == Some(0) && r.matched == 1)
  guard @sheets.check_order(orders_header + empty, staged_header) is Ok(no_scan) else {
    fail("header only")
  }
  assert_true(!no_scan.clear && no_scan.rows[0].code == "missing")
  assert_true(@sheets.check_order(orders_header, staged_header) is Err(_))
}

///|
test "do not invent a quantity for a wrong revision, split or overflow" {
  let order = orders_header +
    a +
    "B,v1,v2,20,10,3,4,pieces,whole\nC,r,s,1,1,65536,65536,cases,whole\nD,r,r,5,12,3,4,cases,whole"
  let staged = staged_header + "A,v1,20,0,0"
  guard @sheets.check_order(order, staged) is Ok(r) else { fail("mixed") }
  assert_true(
    r.rows.map(row => row.code) ==
    ["revision", "split", "overflow", "revision_reused"],
  )
  assert_true(r.rows[0].expected == Some(240) && r.rows[0].actual is None)
  assert_true(
    r.rows[1].expected is None && r.rows[1].detail.contains("余 8 件"),
  )
}

///|
test "one diagnostic per bad row, in input order, never a partial report" {
  let order = orders_header +
    a +
    "B,v1,v2, ,10,3,4,cases,whole\r\nC,v1,v2,1,0,3,4,cases,whole"
  let staged = staged_header + "A,v2,1,0,\nD,v2,1e2,0,1\nE,v2,1,2,2147483648"
  guard @sheets.check_order(order, staged) is Err(issues) else {
    fail("should block")
  }
  assert_true(issues.map(d => d.line) == [3, 4, 2, 3, 4])
  assert_true(issues.map(d => d.column) == [4, 5, 5, 3, 5])
  assert_true(
    issues.map(d => d.field) == ["cases", "old", "pieces", "cases", "pieces"],
  )
  assert_true(
    issues.map(d => d.code) ==
    ["invalid_integer", "range", "empty_quantity", "invalid_integer", "range"],
  )
  assert_true(issues[0].source == "orders" && issues[2].source == "staged")
}

///|
test "malformed documents and fields have actionable diagnostics" {
  let bad = [
    ("", "empty_sheet"),
    ("sku,revision,cases,boxes", "missing_header"),
    ("sku,revision,cases,boxes,sku", "duplicate_header"),
    ("sku,revision,cases,boxes,other", "unknown_header"),
    (staged_header + "A,v2,20,0", "short_row"),
    (staged_header + "A,v2,20,0,0,0", "extra_column"),
    (staged_header + "A\\\"X,v2,20,0,0", "stray_quote"),
    (staged_header + "\"A,v2,20,0,0", "open_quote"),
    (staged_header + "\"A\"x,v2,20,0,0", "after_quote"),
    (staged_header + " A,v2,20,0,0", "invalid_name"),
    (staged_header + "A,v\u0000x,20,0,0", "invalid_name"),
  ]
  for item in bad {
    let (source, code) = item
    guard @sheets.check_order(orders_header + a, source) is Err(issues) else {
      fail(code)
    }
    assert_true(issues[0].code == code && issues[0].source == "staged")
  }
}

///|
test "leading zero identifiers survive and numeric bounds remain exact" {
  let order = orders_header + "0007,r1,r2,2147483647,1,1,1,cases,whole"
  let staged = staged_header + "0007,r2,2147483647,0,0"
  guard @sheets.check_order(order, staged) is Ok(r) else { fail("maximum") }
  assert_true(
    r.clear && r.rows[0].sku == "0007" && r.rows[0].actual == Some(2147483647),
  )
  guard @sheets.check_order(order, staged_header + "0007,r2,2147483647,1,0")
    is Ok(bad) else {
    fail("overflow")
  }
  assert_true(
    !bad.clear && bad.rows[0].code == "overflow" && bad.rows[0].delta is None,
  )
}

///|
test "a target and the version found on the dock are separate evidence" {
  let order = orders_header + a + "B,v1,v2,1,10,3,4,cases,whole"
  let staged = staged_header + "C,v7,1,0,0\nA,v1,20,0,0"
  guard @sheets.check_order(order, staged) is Ok(r) else {
    fail("staged shipment")
  }
  assert_true(
    r.rows[0]
    is {
      revision: "v2",
      observed_revision: "v1",
      actual: None,
      code: "revision",
      ..
    },
  )
  assert_true(
    r.rows[1] is { revision: "v2", observed_revision: "", code: "missing", .. },
  )
  assert_true(
    r.rows[2]
    is { revision: "", observed_revision: "v7", code: "unexpected", .. },
  )
  let csv = r.csv()
  assert_true(
    csv.contains("\"A\",\"v2\",\"v1\"") && csv.contains("\"C\",\"\",\"v7\""),
  )
}
