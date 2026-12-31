///|
let specs = "sku,revision,inner,boxes\nA,v1,2,5\nA,v2,3,4\nB,v1,1,10\n"

///|
let bins = "location,sku,revision,cases,boxes,pieces\n"

///|
test "inventory separates mixed revisions, variances, missing counts and extra bins" {
  let book = bins +
    "北区,A,v1,1,0,0\n北区,A,v2,1,0,0\n南区,A,v2,1,0,0\n南区,B,v1,1,0,0"
  let seen = bins +
    "南区,A,v2,0,0,14\n北区,A,v1,0,0,8\n北区,A,v2,0,4,0\n北区,B,v1,0,0,0"
  guard @sheets.check_inventory(specs, book, seen) is Ok(r) else {
    fail("inventory")
  }
  assert_true(r.matched == 1 && r.blocked == 4 && !r.clear)
  assert_true(
    r.rows.map(row => row.code) ==
    ["short", "ok", "extra", "uncounted", "unexpected"],
  )
  assert_true(
    r.rows.map(row => row.delta) == [Some(-2), Some(0), Some(2), None, None],
  )
  assert_true(r.rows[3].actual == None && r.rows[4].actual == Some(0))
  assert_true(
    r.rows[1].refs ==
    [
      { source: "book", line: 3, },
      { source: "counted", line: 4, },
      { source: "catalog", line: 3, },
    ],
  )
}

///|
test "inventory reports repeated keys, absent definitions and real zero differently" {
  let source = "N,A,v2,2,0,0\n"
  let tests = [
    (specs, bins + source, bins + "N,A,v2,0,0,0", "short"),
    (specs, bins + source, bins, "uncounted"),
    (specs, bins, bins + source, "unexpected"),
    (specs, bins + source + source, bins + source, "duplicate_book"),
    (specs, bins + source, bins + source + source, "duplicate_count"),
    (specs + "A,v2,3,4", bins + source, bins, "duplicate_spec"),
    ("sku,revision,inner,boxes\n", bins + source, bins, "no_spec"),
    (
      "sku,revision,inner,boxes\nA,v2,2147483647,2",
      bins + source,
      bins,
      "invalid_spec",
    ),
    (specs, bins + source, bins + source, "ok"),
  ]
  for input in tests {
    let (catalog, book, seen, code) = input
    guard @sheets.check_inventory(catalog, book, seen) is Ok(report) else {
      fail(code)
    }
    assert_true(report.rows[0].code == code && report.clear == (code == "ok"))
  }
  assert_true(@sheets.check_inventory(specs, bins, bins) is Err(_))
}

///|
test "literal delimiters in SKU, location and revision form distinct inventory keys" {
  let catalog = "sku,revision,inner,boxes\nA,B:C,1,12\nA:B,C,1,10"
  let book = bins + "D,A:B,C,1,0,0\nD,A,B:C,1,0,0"
  guard @sheets.check_inventory(catalog, book, book) is Ok(r) else {
    fail("tuple")
  }
  assert_true(r.clear && r.rows.map(x => x.expected) == [Some(10), Some(12)])
}
