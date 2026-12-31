///|
let tickets = "action,id,sku,revision,cases,boxes,pieces\n"

///|
test "replay provides exact line numbers, signed changes, short and excess balances" {
  let order = orders_header + a
  let first = "send,D-1,A,v2,7,0,0\n"
  let second = "send,D-2,A,v2,5,0,0\n"
  let log = tickets + first + "\n" + second + first + "void,D-2,,,,,\n"
  guard @sheets.check_dispatch(order, log) is Ok(r) else { fail("journal") }
  assert_true(!r.clear && r.sent == 84 && r.remaining == 156 && r.excess == 0)
  assert_true(r.outstanding == "13 箱" && r.replays == 1)
  assert_true(r.steps.map(row => row.line) == [2, 4, 5, 6])
  assert_true(r.steps.map(row => row.delta) == [84, 60, 0, -60])
  assert_true(
    r.steps.map(row => row.effect) ==
    ["shipped", "shipped", "replay", "reversed"],
  )
  guard @sheets.check_dispatch(order, log + "send,D-3,A,v2,13,0,0") is Ok(done) else {
    fail("complete")
  }
  assert_true(done.clear && done.sent == 240 && done.outstanding == "0 件")
  guard @sheets.check_dispatch(order, log + "send,D-3,A,v2,14,0,0") is Ok(extra) else {
    fail("excess")
  }
  assert_true(!extra.clear && extra.excess == 12 && extra.remaining == 0)
}

///|
test "conflicting or inconsistent records invalidate the whole ledger" {
  let order = orders_header + a
  let log = tickets + "send,x,A,v2,1,0,0\n\n"
  let bad = [
    ("send,x,A,v2,2,0,0", "conflict", "id"),
    ("void,y,,,,,", "unknown_record", "id"),
    ("void,x,A,v2,1,0,0", "void_payload", "sku"),
    ("send,z,B,v2,1,0,0", "sku", "sku"),
    ("send,z,A,v1,1,0,0", "revision", "revision"),
    ("send,z,A,v2,0,4,0", "packaging", "boxes"),
    ("send,z,A,v2,0,0,12", "packaging", "pieces"),
    ("return,x,,,,,", "invalid_action", "action"),
  ]
  for item in bad {
    let (row, code, field) = item
    guard @sheets.check_dispatch(order, log + row) is Err([d]) else {
      fail(code)
    }
    assert_true(
      d.line == 4 && d.source == "events" && d.code == code && d.field == field,
    )
  }
  guard @sheets.check_dispatch(
      order, "revision,cases,id,boxes,sku,pieces,action\nv1,1,X,0,A,0,send",
    )
    is Err([e]) else {
    fail("columns")
  }
  assert_true(e.line == 2 && e.column == 1 && e.field == "revision")
}

///|
test "dispatch requires one order row, allows empty history and loose remainders" {
  assert_true(@sheets.check_dispatch(orders_header, tickets) is Err(_))
  assert_true(@sheets.check_dispatch(orders_header + a + a, tickets) is Err(_))
  let change = orders_header + "A,v1,v2,20,10,3,4,pieces,"
  guard @sheets.check_dispatch(change + "whole", tickets) is Err([d]) else {
    fail("split")
  }
  assert_true(d.source == "orders" && d.code == "split" && d.column == 9)
  guard @sheets.check_dispatch(change + "loose", tickets) is Ok(r) else {
    fail("empty history")
  }
  assert_true(
    !r.clear && r.steps.is_empty() && r.outstanding == "16 箱 + 2 盒 + 2 件",
  )
  guard @sheets.check_dispatch(change + "loose", tickets + "send,V,A,v2,16,2,2")
    is Ok(done) else {
    fail("loose")
  }
  assert_true(done.clear && done.sent == 200)
}
