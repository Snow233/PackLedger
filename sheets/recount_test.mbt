///|
test "a staged recount reports each issue once even when physical lines move" {
  let orders = orders_header +
    a +
    "B,v1,v2,3,10,3,4,cases,whole\nC,v1,v2,2,10,3,4,cases,whole\nD,v1,v2,1,10,3,4,cases,whole"
  let first = staged_header + "A,v1,20,0,0\nB,v2,3,0,0\nD,v2,1,0,0\nX,v1,1,0,0"
  let second = staged_header +
    "D,v2,1,0,0\nB,v2,2,0,0\nC,v2,0,8,0\n\nA,v2,20,0,0\nY,v2,1,0,0"
  guard @sheets.recheck_order(orders, first, second) is Ok(r) else {
    fail("valid readings")
  }
  assert_true(
    !r.clear &&
    r.kind == "order" &&
    r.previous_blocked == 3 &&
    r.current_blocked == 3,
  )
  assert_true(
    r.resolved == 1 && r.introduced == 2 && r.pending == 1 && r.removed == 1,
  )
  assert_true(
    r.rows.map(row => row.state) ==
    ["resolved", "introduced", "pending", "removed", "introduced"],
  )
  assert_true(
    r.rows[0].previous is Some({ code: "revision", actual: None, .. }),
  )
  guard r.rows[0].current is Some(item) else { fail("corrected item") }
  assert_true(
    item.sku == "A" && item.actual == Some(240) && item.refs[1].line == 6,
  )
  assert_true(r.rows[1].previous is Some({ code: "ok", .. }))
  assert_true(
    r.rows[2].previous is Some({ code: "missing", .. }) &&
    r.rows[2].current is Some({ code: "packaging", delta: Some(0), .. }),
  )
  assert_true(r.rows[3].current == None && r.rows[4].previous == None)
  let csv = r.csv()
  assert_true(
    csv.contains("本轮未列") &&
    csv.contains("staged#6") &&
    csv.contains("新增差异"),
  )
}

///|
test "disappearing extra goods are not sufficient evidence for release" {
  let order = orders_header + a
  let clean = staged_header + "A,v2,20,0,0\n"
  let extra = clean + "=EXTRA,v2,1,0,0"
  guard @sheets.recheck_order(order, extra, clean) is Ok(r) else {
    fail("recheck")
  }
  assert_true(
    r.current_blocked == 0 && !r.clear && r.removed == 1 && r.resolved == 0,
  )
  assert_true(r.csv().contains("'=EXTRA"))
  guard @sheets.recheck_order(order, staged_header, clean) is Ok(done) else {
    fail("complete")
  }
  assert_true(done.clear && done.resolved == 1 && done.current_blocked == 0)
  guard @sheets.recheck_order(order, clean, clean) is Ok(no_changes) else {
    fail("equal")
  }
  assert_true(no_changes.rows.is_empty() && no_changes.clear)
}

///|
test "recount separates stock by both location and revision and compares explicit zero" {
  let source = bins + "N,A,v1,1,0,0\nN,A,v2,1,0,0\nS,A,v2,1,0,0"
  let first = bins + "N,A,v1,0,0,10\nN,A,v2,0,0,9\nW,A,v1,0,0,1"
  let second = bins + "S,A,v2,0,0,0\nN,A,v2,0,4,0\nN,A,v1,0,0,8"
  guard @sheets.recheck_inventory(specs, source, first, second) is Ok(r) else {
    fail("book")
  }
  assert_true(
    r.kind == "inventory" &&
    r.resolved == 1 &&
    r.introduced == 1 &&
    r.pending == 1 &&
    r.removed == 1,
  )
  assert_true(
    r.rows.map(row => row.state) ==
    ["introduced", "resolved", "pending", "removed"],
  )
  assert_true(
    r.rows[1].current
    is Some({ location: "N", revision: "v2", actual: Some(12), .. }),
  )
  assert_true(
    r.rows[2].previous is Some({ code: "uncounted", actual: None, .. }),
  )
  assert_true(r.rows[2].current is Some({ code: "short", actual: Some(0), .. }))
  assert_true(r.csv().contains("实物件数") && r.csv().contains("counted#2"))
}

///|
test "diagnostics name the relevant reading and retain shared baseline labels" {
  let current = staged_header + "A,v2,20,0,0"
  for
    check in [
      (@sheets.recheck_order(orders_header + a, "", current), "previous_staged"),
      (@sheets.recheck_order(orders_header + a, current, ""), "staged"),
      (@sheets.recheck_order("", current, current), "orders"),
      (
        @sheets.recheck_inventory(specs, bins + "N,A,v2,0,0,0", "", bins),
        "previous_counted",
      ),
      (
        @sheets.recheck_inventory(specs, bins + "N,A,v2,0,0,0", bins, ""),
        "counted",
      ),
    ] {
    let (result, role) = check
    guard result is Err([issue]) else { fail(role) }
    assert_true(issue.source == role && issue.line == 1)
  }
}
