///|
test "partial shipments, a replay and an exact final dispatch" {
  let c = sample()
  let first : @packledger.Dispatch = Send("d1", manifest("A", [q("case", 7)]))
  let second : @packledger.Dispatch = Send("d2", manifest("A", [q("case", 5)]))
  guard @packledger.dispatch_progress(c, [first, second, first]) is Ok(p) else {
    fail("partial")
  }
  assert_true(p.sent == 144 && p.remaining == 96 && p.excess == 0)
  assert_true(p.outstanding == manifest("A", [q("case", 8)]))
  assert_true(p.active == ["d1", "d2"] && p.ignored_replays == ["d1"])
  guard @packledger.dispatch_progress(c, [
      first,
      second,
      Send("d3", p.outstanding),
    ])
    is Ok(done) else {
    fail("final")
  }
  assert_true(done.sent == 240 && done.remaining == 0 && done.excess == 0)
}

///|
test "an idempotent void cannot accidentally resurrect a shipment" {
  let first : @packledger.Dispatch = Send("x", manifest("A", [q("case", 21)]))
  let c = sample()
  guard @packledger.dispatch_progress(c, [first]) is Ok(over) else {
    fail("over")
  }
  assert_true(over.sent == 252 && over.remaining == 0 && over.excess == 12)
  let replacement : @packledger.Dispatch = Send(
    "y",
    manifest("A", [q("case", 20)]),
  )
  guard @packledger.dispatch_progress(c, [
      first,
      Void("x"),
      Void("x"),
      first,
      replacement,
    ])
    is Ok(p) else {
    fail("void")
  }
  assert_true(p.sent == 240 && p.active == ["y"] && p.voided == ["x"])
  assert_true(p.ignored_replays == ["x", "x"])
  assert_true(
    @packledger.dispatch_progress(c, [
      first,
      Void("x"),
      Send("x", p.expected.proposal),
    ]) ==
    Err(ConflictingRecord("x")),
  )
}

///|
test "a bad row prevents a misleading partial balance" {
  let c = sample()
  assert_true(
    @packledger.dispatch_progress(c, [Void("missing")]) ==
    Err(UnknownRecord("missing")),
  )
  assert_true(
    @packledger.dispatch_progress(c, [Void(" ")]) == Err(InvalidId(0)),
  )
  assert_true(
    @packledger.dispatch_progress(c, [Send("old", c.order)]) ==
    Err(BadLot("old", RevisionMismatch("r2", "r1"))),
  )
  assert_true(
    @packledger.dispatch_progress(c, [
      Send("loose", manifest("A", [q("piece", 12)])),
    ]) ==
    Err(BadUnit("loose", "piece")),
  )
  assert_true(
    @packledger.dispatch_progress({ ..c, instructions: [], }, []) ==
    Err(BadOrder(UnknownInstruction)),
  )
  let lot = manifest("A", [q("piece", 2147483647)])
  let loose : @packledger.Change = { ..c, policy: AllowLoose, }
  let plus : @packledger.Dispatch = Send("p", manifest("A", [q("piece", 1)]))
  assert_true(
    @packledger.dispatch_progress(loose, [Send("m", lot), plus]) ==
    Err(RunningTotalOverflow("p")),
  )
  guard @packledger.dispatch_progress(loose, [Send("m", lot), Void("m"), plus])
    is Ok(p) else {
    fail("reset")
  }
  assert_true(p.sent == 1 && p.remaining == 239)
  assert_true(
    p.outstanding.amounts == [q("case", 19), q("tray", 3), q("piece", 2)],
  )
}

///|
test "every split and replay of a 20-case shipment conserves quantities" {
  let c = sample()
  for n = 0; n <= 20; n = n + 1 {
    let a : @packledger.Dispatch = Send("one", manifest("A", [q("case", n)]))
    let b : @packledger.Dispatch = Send(
      "two",
      manifest("A", [q("case", 20 - n)]),
    )
    guard @packledger.dispatch_progress(c, [a, a, b, b]) is Ok(p) else {
      fail("partition")
    }
    assert_true(p.sent == 240 && p.remaining == 0 && p.excess == 0)
    guard @packledger.dispatch_progress(c, [a, b, Void("one")]) is Ok(rev) else {
      fail("reversal")
    }
    assert_true(rev.remaining == 12 * n)
  }
}
