///|
fn bin(location : String, lot : @packledger.Lot) -> @packledger.Bin {
  { location, lot, }
}

///|
test "equal totals can hide a swap across revisions and bins" {
  let c = sample()
  let old : @packledger.Lot = { ..c.order, amounts: [q("case", 1)], }
  let current = manifest("A", [q("case", 1)])
  let book = [bin("N", old), bin("N", current), bin("S", current)]
  let counted = [
    bin("S", manifest("A", [q("piece", 14)])),
    bin("N", { ..old, amounts: [q("piece", 8)], }),
    bin("N", manifest("A", [q("tray", 4)])),
  ]
  let rows = @packledger.stocktake([c.previous, c.target], book, counted)
  assert_true(rows.length() == 3)
  assert_true(
    rows[0].revision == "r1" && rows[0].finding == Variance(10, 8, -2),
  )
  assert_true(rows[1].revision == "r2" && rows[1].finding == Balanced(12))
  assert_true(rows[2].location == "S" && rows[2].finding == Variance(12, 14, 2))
}

///|
test "missing observations are different from actual zero" {
  let s = sample().target
  let lot = manifest("A", [q("case", 2)])
  let book = [bin("1", lot), bin("2", lot)]
  let seen = [bin("2", manifest("A", [q("piece", 0)])), bin("3", lot)]
  let events = @packledger.stocktake([s], book, seen)
  assert_true(events[0].finding == Uncounted(24))
  assert_true(events[1].finding == Variance(24, 0, -24))
  assert_true(events[2].finding == UnexpectedStock(24))
}

///|
test "ambiguous rows and unknown catalog versions stay visible" {
  let c = sample()
  let entry = bin("1", c.order)
  let s = c.previous
  assert_true(
    @packledger.stocktake([s, s], [entry], [entry])[0].finding == AmbiguousSpec,
  )
  assert_true(
    @packledger.stocktake([c.target], [entry], [entry])[0].finding ==
    MissingSpec,
  )
  assert_true(
    @packledger.stocktake([s], [entry, entry], [entry])[0].finding ==
    DuplicateBook,
  )
  assert_true(
    @packledger.stocktake([s], [entry], [entry, entry])[0].finding ==
    DuplicateCount,
  )
  let invalid = bin("1", { ..c.order, amounts: [q("case", -2)], })
  assert_true(
    @packledger.stocktake([s], [invalid], [entry])[0].finding ==
    BadBook(NegativeAmount("case", -2)),
  )
  assert_true(
    @packledger.stocktake([s], [entry], [invalid])[0].finding ==
    BadCount(NegativeAmount("case", -2)),
  )
  assert_true(
    @packledger.stocktake([s], [bin(" ", c.order)], [])[0].finding ==
    InvalidLocation,
  )
  assert_true(
    @packledger.stocktake([{ ..s, layers: [q("case", 0)], }], [entry], [])[0].finding ==
    InvalidSpec(InvalidFactor("case", 0)),
  )
}

///|
test "tuple keys remain separate when identifiers contain punctuation" {
  let s = sample().target
  let a : @packledger.Spec = { ..s, sku: "X:Y", revision: "Z", }
  let b : @packledger.Spec = {
    sku: "X",
    revision: "Y:Z",
    layers: [q("case", 5)],
  }
  let la = bin("A", {
    sku: a.sku,
    revision: a.revision,
    amounts: [q("case", 1)],
  })
  let lb = bin("A", {
    sku: b.sku,
    revision: b.revision,
    amounts: [q("case", 1)],
  })
  let rows = @packledger.stocktake([a, b], [la, lb], [lb, la])
  assert_true(rows.length() == 2)
  assert_true(rows[0].finding == Balanced(12) && rows[1].finding == Balanced(5))
}
