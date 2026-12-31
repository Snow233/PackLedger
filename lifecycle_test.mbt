///|
/// The same units must keep the same meaning at all hand-off points. Split a
/// shipment before, on and after a case boundary, then reverse and re-send it.
test "order, stock, packaging and dispatch agree on count and revision" {
  let change : @packledger.Change = {
    ..sample(),
    instructions: [KeepPieces],
    policy: AllowLoose,
  }
  for cases = 0; cases <= 24; cases = cases + 1 {
    let order : @packledger.Lot = {
      ..change.order,
      amounts: [q("case", cases)],
    }
    let c : @packledger.Change = { ..change, order, }
    let expected = 10 * cases
    guard @packledger.plan(c) is Ok(p) else { fail("planning") }
    assert_true(p.after == expected)
    assert_true(@packledger.reconcile([c], [p.proposal]).is_clear())
    let limits = manifest("A", [q("case", 2), q("tray", 80), q("piece", 2)])
    guard @packledger.repack(c.target, p.proposal, limits) is Ok(packed) else {
      fail("available packaging should suffice")
    }
    let location = "shelf 1"
    let stock = @packledger.stocktake(
      [c.previous, c.target],
      [bin(location, p.proposal)],
      [bin(location, packed)],
    )
    assert_true(stock.length() == 1 && stock[0].finding == Balanced(expected))
    for sent = 0; sent <= expected; sent = sent + 1 {
      let first : @packledger.Dispatch = Send(
        "first",
        manifest("A", [q("piece", sent)]),
      )
      guard @packledger.dispatch_progress(c, [first, first]) is Ok(open) else {
        fail("partial shipment")
      }
      assert_true(open.sent == sent && open.remaining == expected - sent)
      assert_true(
        @packledger.pieces(c.target, open.outstanding) == Ok(expected - sent),
      )
      let last : @packledger.Dispatch = Send("last", open.outstanding)
      guard @packledger.dispatch_progress(c, [
          first,
          last,
          Void("last"),
          last,
          Send("corrected", open.outstanding),
        ])
        is Ok(done) else {
        fail("replay and replacement")
      }
      assert_true(done.active == ["first", "corrected"])
      assert_true(done.ignored_replays == ["last"] && done.voided == ["last"])
      assert_true(
        done.sent == expected && done.remaining == 0 && done.excess == 0,
      )
    }
  }
}

///|
test "a removed unit blocks the whole workflow, even if its count is zero" {
  let c = sample()
  let target : @packledger.Spec = { ..c.target, layers: [q("tray", 12)], }
  let change : @packledger.Change = {
    ..c,
    target,
    ship_unit: "tray",
    order: { ..c.order, amounts: [q("case", 0)], },
  }
  let issue : @packledger.Issue = UnknownUnit("case")
  assert_true(@packledger.plan(change) == Err(issue))
  assert_true(
    @packledger.reconcile([change], []).rows[0].outcome == InvalidChange(issue),
  )
  assert_true(@packledger.dispatch_progress(change, []) == Err(BadOrder(issue)))
  let malformed : @packledger.Spec = { ..target, layers: [q("tray", 0)], }
  let goods = manifest("A", [q("tray", 0)])
  assert_true(
    @packledger.repack(malformed, goods, goods) ==
    Err(InvalidGoods(InvalidFactor("tray", 0))),
  )
}

///|
test "a shortage, invalid unit and invalid quantity have consistent priority" {
  let c = sample()
  let short = manifest("A", [q("piece", 11)])
  let wrong = manifest("A", [q("piece", 240)])
  let invalid = manifest("A", [q("piece", 11), q("tray", -1)])
  assert_true(
    @packledger.reconcile([c], [short]).rows[0].outcome
    is Difference(_, 11, -229),
  )
  assert_true(
    @packledger.reconcile([c], [wrong]).rows[0].outcome
    is WrongPackaging(_, "piece"),
  )
  assert_true(
    @packledger.reconcile([c], [invalid]).rows[0].outcome ==
    InvalidShipment(NegativeAmount("tray", -1)),
  )
  assert_true(
    @packledger.dispatch_progress(c, [Send("bad", invalid)]) ==
    Err(BadLot("bad", NegativeAmount("tray", -1))),
  )
}
