///|
test "invalid order decisions stay with the reordered input column" {
  let head = "policy,keep,boxes,inner,old,cases,to,from,sku\r\n"
  let body = "\r\nwhole,count,4,3,10,20,v2,v1,A\r\nhalf,cases,4,3,10,20,v2,v1,B"
  guard @sheets.check_order(head + body, staged_header) is Err([first, second]) else {
    fail("do not substitute defaults for missing instructions")
  }
  assert_true(
    first.code == "invalid_keep" && first.column == 2 && first.line == 3,
  )
  assert_true(
    second.code == "invalid_policy" && second.column == 1 && second.line == 4,
  )
  let malformed = "\uFEFF\n\"sku,revision,cases,boxes,pieces\nA,v2,0,0,0"
  guard @sheets.check_order(orders_header + a, malformed) is Err([issue]) else {
    fail("invalid header must invalidate the entire manifest")
  }
  assert_true(
    issue.code == "open_quote" && issue.line == 2 && issue.column == 1,
  )
}

///|
test "the first two conflicting definitions bound references at every location" {
  let catalog = "sku,revision,inner,boxes\nA,v2,3,4\nA,v2,2,6\nA,v2,4,2"
  let book = bins + "N,A,v2,1,0,0\nS,A,v2,1,0,0"
  guard @sheets.check_inventory(catalog, book, book) is Ok(r) else {
    fail("three valid but conflicting definitions")
  }
  assert_true(r.blocked == 2 && !r.clear)
  for item in r.rows {
    assert_true(item.code == "duplicate_spec" && item.delta == None)
    let lines = item.refs
      .filter(pos => pos.source == "catalog")
      .map(pos => pos.line)
    assert_true(lines == [2, 3])
  }
}

///|
test "stock with invalid quantities is never compared as a real zero" {
  let oversized = bins + "N,A,v2,2147483647,0,0"
  let zero = bins + "N,A,v2,0,0,0"
  for
    entry in [
      (oversized, zero, "invalid_book"),
      (zero, oversized, "invalid_count"),
    ] {
    let (book, counted, code) = entry
    guard @sheets.check_inventory(specs, book, counted) is Ok(r) else {
      fail(code)
    }
    assert_true(!r.clear && r.rows[0].code == code && r.rows[0].delta == None)
  }
  guard @sheets.check_inventory(
      specs,
      bins + "N,A,v2,0,0,",
      bins + ",A,v2,0,0,0",
    )
    is Err([x, y]) else {
    fail("report both input files before constructing any balances")
  }
  assert_true(x.source == "book" && x.column == 6 && x.code == "empty_quantity")
  assert_true(
    y.source == "counted" && y.column == 1 && y.code == "invalid_name",
  )
}

///|
test "distinguish a single shipment overflow from a running ledger overflow" {
  let max = "2147483647"
  let order = orders_header + "A,v1,v2,1,1,1,1,cases,whole"
  let first = "send,X,A,v2,\{max},0,0\n"
  let last = "send,Y,A,v2,1,0,0"
  guard @sheets.check_dispatch(order, tickets + first + "\n" + last)
    is Err([bad]) else {
    fail("running sum must not wrap")
  }
  assert_true(
    bad.line == 4 && bad.code == "overflow" && bad.message.contains("Y"),
  )
  guard @sheets.check_dispatch(orders_header + a, tickets + first)
    is Err([invalid]) else {
    fail("this single shipment is too large for a 12-piece case")
  }
  assert_true(invalid.line == 2 && invalid.code == "invalid_lot")
  let corrected = tickets + first + "void,X,,,,,\n" + last
  guard @sheets.check_dispatch(order, corrected) is Ok(r) else {
    fail("capacity was released")
  }
  assert_true(r.sent == 1 && r.clear && r.csv().contains("已发足"))
  let reused = orders_header + "A,v1,v1,1,10,3,4,cases,whole"
  guard @sheets.check_dispatch(reused, tickets) is Err([problem]) else {
    fail("revision reused")
  }
  assert_true(
    problem.source == "orders" &&
    problem.field == "to" &&
    problem.code == "revision_reused",
  )
}

///|
test "a blank pack size needs a positive factor, but a measured count can be zero" {
  for
    item in [
      ("A,v1,v2,20,,3,4,cases,whole", "old", "原包装每箱件数"),
      ("A,v1,v2,20,10,,4,cases,whole", "inner", "每盒件数"),
      ("A,v1,v2,20,10,3,,cases,whole", "boxes", "每箱盒数"),
    ] {
    let (row, field, label) = item
    guard @sheets.check_order(orders_header + row, staged_header) is Err([d]) else {
      fail("missing factor")
    }
    assert_true(d.code == "empty_quantity" && d.field == field)
    assert_true(
      d.message.contains(label + "至少填 1") && !d.message.contains("填 0"),
    )
  }
  guard @sheets.check_order(orders_header + a, staged_header + "A,v2,19,,0")
    is Err([d]) else {
    fail("missing loose box count")
  }
  assert_true(d.field == "boxes" && d.message.contains("填 0"))
  guard @sheets.check_order(
      orders_header + "A,v1,v2,20,10,3,0,cases,whole",
      staged_header,
    )
    is Err([d]) else {
    fail("zero pack size")
  }
  assert_true(
    d.code == "range" &&
    d.field == "boxes" &&
    d.message.contains("每箱盒数至少填 1"),
  )
}
