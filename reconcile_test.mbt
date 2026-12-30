///|
fn manifest(
  sku : String,
  units : Array[@packledger.Quantity],
) -> @packledger.Lot {
  { sku, revision: "r2", amounts: units, }
}

///|
test "E. two discrepancies cancel only in aggregate" {
  let a = sample()
  let b : @packledger.Change = {
    ..a,
    previous: { ..a.previous, sku: "B", },
    target: { ..a.target, sku: "B", },
    order: { ..a.order, sku: "B", },
  }
  let result = @packledger.reconcile([a, b], [
    manifest("B", [q("piece", 280)]),
    manifest("A", [q("piece", 200)]),
  ])
  assert_true(!result.is_clear())
  assert_true(
    result.rows.length() == 2 &&
    result.rows[0].sku == "A" &&
    result.rows[1].sku == "B",
  )
  assert_true(result.rows[0].outcome is Difference(_, 200, -40))
  assert_true(result.rows[1].outcome is Difference(_, 280, 40))
}

///|
test "F. stale shipments trigger a version issue even with matching case counts" {
  let c = sample()
  let report = @packledger.reconcile([c], [c.order])
  assert_true(!report.is_clear())
  assert_true(
    report.rows[0].outcome == InvalidShipment(RevisionMismatch("r2", "r1")),
  )
}

///|
test "missing, duplicate and extra rows are visible in stable order" {
  let c = sample()
  let correct = manifest("A", [q("case", 20)])
  let extra = manifest("X", [q("case", 1)])
  assert_true(!@packledger.reconcile([], []).is_clear())
  let missing = @packledger.reconcile([c], [extra])
  assert_true(missing.rows[0].outcome is MissingShipment(_))
  assert_true(
    missing.rows[1].sku == "X" && missing.rows[1].outcome == UnexpectedShipment,
  )
  assert_true(
    @packledger.reconcile([c, c], [correct]).rows[0].outcome == DuplicateChange,
  )
  assert_true(
    @packledger.reconcile([c], [correct, correct]).rows[0].outcome ==
    DuplicateShipment,
  )
  assert_true(
    @packledger.reconcile([{ ..c, instructions: [], }], [correct]).rows[0].outcome ==
    InvalidChange(UnknownInstruction),
  )
}

///|
test "matching pieces do not override requested physical packaging" {
  let c = sample()
  let loose : @packledger.Change = { ..c, policy: AllowLoose, }
  let tray = manifest("A", [q("tray", 80)])
  let pallet = manifest("A", [q("pallet", 4)])
  assert_true(
    @packledger.reconcile([c], [tray]).rows[0].outcome
    is WrongPackaging(_, "tray"),
  )
  assert_true(@packledger.reconcile([loose], [tray]).is_clear())
  assert_true(
    @packledger.reconcile([loose], [pallet]).rows[0].outcome
    is WrongPackaging(_, "pallet"),
  )
  let correct = manifest("A", [q("case", 5), q("case", 15)])
  assert_true(@packledger.reconcile([c], [correct]).is_clear())
}
