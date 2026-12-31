///|
test "trace retains retries, reversals and reissues as ordered movements" {
  let c = sample()
  let first : @packledger.Dispatch = Send("A1", manifest("A", [q("case", 7)]))
  let second : @packledger.Dispatch = Send("A2", manifest("A", [q("case", 5)]))
  let events : Array[@packledger.Dispatch] = [
    first,
    second,
    first,
    Void("A2"),
    Void("A2"),
    second,
    Send("A3", manifest("A", [q("case", 13)])),
  ]
  guard @packledger.dispatch_trace(c, events) is Ok(t) else { fail("trace") }
  assert_true(t.steps.map(s => s.delta) == [84, 60, 0, -60, 0, 0, 156])
  assert_true(t.steps.map(s => s.sent) == [84, 144, 144, 84, 84, 84, 240])
  assert_true(
    t.steps.map(s => s.kind) ==
    [Shipped, Shipped, Replay, Reversed, Replay, Replay, Shipped],
  )
  assert_true(t.progress.active == ["A1", "A3"])
  assert_true(t.progress.voided == ["A2"])
  assert_true(t.progress.ignored_replays == ["A1", "A2", "A2"])
  assert_true(t.progress == @packledger.dispatch_progress(c, events).unwrap())
}

///|
test "trace rejects a stale or reused ticket at its exact offset" {
  let c = sample()
  let first : @packledger.Dispatch = Send("d", manifest("A", [q("case", 0)]))
  let events : Array[@packledger.Dispatch] = [first, Void("d"), first]
  guard @packledger.dispatch_trace(c, events) is Ok(trace) else { fail("zero") }
  assert_true(trace.steps[0].kind == Shipped && trace.steps[0].delta == 0)
  assert_true(trace.steps[1].kind == Reversed && trace.steps[1].delta == 0)
  let bad : Array[(@packledger.Dispatch, @packledger.DispatchError)] = [
    (Send("d", manifest("A", [q("case", 1)])), ConflictingRecord("d")),
    (Void("not-sent"), UnknownRecord("not-sent")),
    (Void(" "), InvalidId(3)),
    (Send("other", c.order), BadLot("other", RevisionMismatch("r2", "r1"))),
    (Send("extra", manifest("A", [q("piece", 12)])), BadUnit("extra", "piece")),
  ]
  for pair in bad {
    let (event, issue) = pair
    events.push(event)
    assert_true(
      @packledger.dispatch_trace(c, events) == Err({ index: Some(3), issue, }),
    )
    assert_true(@packledger.dispatch_progress(c, events) == Err(issue))
    assert_true(!issue.explain().is_empty())
    ignore(events.pop())
  }
  assert_true(
    @packledger.dispatch_trace({ ..c, instructions: [], }, events) ==
    Err({ index: None, issue: BadOrder(UnknownInstruction), }),
  )
}

///|
/// Independent model with two tickets, three states per ticket and no maps.
/// Every 6-event word over {send A, send B, void A, void B} is exercised.
test "all 4096 six-event histories match a two-ticket oracle" {
  let c = sample()
  let alphabet : Array[@packledger.Dispatch] = [
    Send("a", manifest("A", [q("case", 15)])),
    Send("b", manifest("A", [q("case", 9)])),
    Void("a"),
    Void("b"),
  ]
  for word = 0; word < 4096; word = word + 1 {
    let events = []
    let codes = []
    let mut value = word
    for _i = 0; _i < 6; _i = _i + 1 {
      codes.push(value % 4)
      events.push(alphabet[value % 4])
      value = value / 4
    }
    let state = [0, 0]
    let balances = []
    let mut error = None
    for i, code in codes {
      let k = code % 2
      if code < 2 {
        if state[k] == 0 {
          state[k] = 1
        }
      } else if state[k] == 0 {
        error = Some(i)
        break
      } else {
        state[k] = 2
      }
      let a = if state[0] == 1 { 180 } else { 0 }
      let b = if state[1] == 1 { 108 } else { 0 }
      balances.push(a + b)
    }
    match @packledger.dispatch_trace(c, events) {
      Err(failure) => {
        assert_true(error is Some(_) && failure.index == error)
        assert_true(failure.issue is UnknownRecord(_))
      }
      Ok(t) => {
        assert_true(error is None)
        assert_true(t.steps.map(s => s.sent) == balances)
        let mut prev = 0
        for step in t.steps {
          assert_true(step.delta == step.sent - prev)
          prev = step.sent
        }
        assert_true(t.progress.sent == prev)
        assert_true(t.progress.remaining - t.progress.excess == 240 - prev)
      }
    }
  }
}

///|
test "trace rejects an overflowing prefix, even before a later reversal" {
  let c : @packledger.Change = { ..sample(), policy: AllowLoose, }
  let max = manifest("A", [q("piece", 2147483647)])
  let one = manifest("A", [q("piece", 1)])
  guard @packledger.dispatch_trace(c, [
      Send("a", max),
      Send("b", one),
      Void("a"),
    ])
    is Err(e) else {
    fail("overflow")
  }
  assert_true(e.index == Some(1) && e.issue == RunningTotalOverflow("b"))
  guard @packledger.dispatch_trace(c, [
      Send("a", max),
      Void("a"),
      Send("b", one),
    ])
    is Ok(t) else {
    fail("reversed")
  }
  assert_true(t.steps[1].delta == -2147483647 && t.steps[2].sent == 1)
}
