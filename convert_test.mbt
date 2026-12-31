///|
fn q(unit : String, count : Int32) -> @packledger.Quantity {
  { unit, count, }
}

///|
fn sample() -> @packledger.Change {
  {
    previous: { sku: "A", revision: "r1", layers: [q("case", 10)], },
    target: {
      sku: "A",
      revision: "r2",
      layers: [q("tray", 3), q("case", 4), q("pallet", 5)],
    },
    order: { sku: "A", revision: "r1", amounts: [q("case", 20)], },
    instructions: [KeepCount("case")],
    ship_unit: "case",
    policy: WholeOnly,
  }
}

///|
test "A. keeping 20 cases increases the order by 40 pieces" {
  let change = sample()
  guard @packledger.plan(change) is Ok(p) else { fail("expected a case plan") }
  assert_true(p.before == 200 && p.after == 240 && p.delta == 40)
  assert_true(p.old_factor == 10 && p.new_factor == 12 && p.ship_factor == 12)
  assert_true(p.kept == q("case", 20))
  assert_true(p.proposal.amounts == [q("case", 20)])
  assert_true(@packledger.pieces(change.target, p.proposal) == Ok(240))
}

///|
test "B. keep 200 pieces; keep pallets out of a case shipment" {
  let change : @packledger.Change = {
    ..sample(),
    instructions: [KeepPieces],
    policy: AllowLoose,
  }
  guard @packledger.plan(change) is Ok(p) else { fail("expected a mixed plan") }
  assert_true(p.after == 200 && p.delta == 0)
  assert_true(
    p.proposal.amounts == [q("case", 16), q("tray", 2), q("piece", 2)],
  )
  assert_true(@packledger.pieces(change.target, p.proposal) == Ok(200))
}

///|
test "C. no silent rounding with whole cases" {
  let change : @packledger.Change = { ..sample(), instructions: [KeepPieces], }
  assert_true(@packledger.plan(change) == Err(SplitRequired("case", 8, 4)))
}

///|
test "D. keeping cases when source contains a loose piece needs clarification" {
  let c = sample()
  c.order.amounts.push(q("piece", 1))
  assert_true(@packledger.plan(c) == Err(InexactSource("case", 1)))
}

///|
test "G. reject scale multiplication, quantity summation and repack overflow" {
  let c = sample()
  let huge : @packledger.Spec = {
    ..c.target,
    layers: [q("tray", 65536), q("case", 65536)],
  }
  assert_true(@packledger.plan({ ..c, target: huge, }) == Err(Overflow("case")))
  let max_lot : @packledger.Lot = {
    ..c.order,
    amounts: [q("piece", 2147483647)],
  }
  assert_true(@packledger.pieces(c.previous, max_lot) == Ok(2147483647))
  max_lot.amounts.push(q("piece", 1))
  assert_true(@packledger.pieces(c.previous, max_lot) == Err(Overflow("piece")))
  c.order.amounts[0] = q("case", 200000000)
  assert_true(@packledger.plan(c) == Err(Overflow("case")))
  c.order.amounts[0] = q("case", 214748365)
  assert_true(@packledger.plan(c) == Err(Overflow("case")))
}

///|
test "H. a version number alone is not an identity" {
  let c = sample()
  assert_true(
    @packledger.plan({ ..c, target: { ..c.target, sku: "B", }, }) ==
    Err(SkuMismatch("A", "B")),
  )
  assert_true(
    @packledger.plan({ ..c, order: { ..c.order, sku: "B", }, }) ==
    Err(SkuMismatch("A", "B")),
  )
  assert_true(
    @packledger.plan({ ..c, order: { ..c.order, revision: "r0", }, }) ==
    Err(RevisionMismatch("r1", "r0")),
  )
  assert_true(
    @packledger.plan({ ..c, target: { ..c.target, revision: "r1", }, }) ==
    Err(RevisedInPlace("r1")),
  )
}

///|
test "empty means missing, zero is measurable" {
  let c = sample()
  assert_true(
    @packledger.plan({ ..c, order: { ..c.order, amounts: [], }, }) ==
    Err(EmptyLot),
  )
  c.order.amounts[0] = q("case", 0)
  guard @packledger.plan(c) is Ok(p) else { fail("zero should be valid") }
  assert_true(p.proposal.amounts == [q("case", 0)])
  assert_true(@packledger.pieces(c.target, p.proposal) == Ok(0))
  c.order.amounts[0] = q("case", -1)
  assert_true(@packledger.plan(c) == Err(NegativeAmount("case", -1)))
}

///|
test "the caller must supply exactly one unambiguous instruction" {
  let c = sample()
  assert_true(
    @packledger.plan({ ..c, instructions: [], }) == Err(UnknownInstruction),
  )
  assert_true(
    @packledger.plan({ ..c, instructions: [KeepPieces, KeepCount("case")], }) ==
    Err(ConflictingInstructions),
  )
  assert_true(
    @packledger.plan({ ..c, instructions: [KeepCount("tray")], }) ==
    Err(UnknownUnit("tray")),
  )
  assert_true(
    @packledger.plan({ ..c, ship_unit: "袋", }) == Err(UnknownUnit("袋")),
  )
  c.order.amounts[0] = q("袋", 4)
  assert_true(@packledger.plan(c) == Err(UnknownUnit("袋")))
}

///|
test "bad layer definitions and malformed identifiers" {
  let c = sample()
  let s = c.previous
  assert_true(
    @packledger.pieces({ ..s, sku: "　", }, c.order) == Err(InvalidName("SKU")),
  )
  assert_true(
    @packledger.pieces({ ..s, revision: "r1 ", }, c.order) ==
    Err(InvalidName("版本")),
  )
  assert_true(
    @packledger.pieces({ ..s, layers: [q("", 1)], }, c.order) ==
    Err(InvalidName("单位")),
  )
  assert_true(
    @packledger.pieces({ ..s, layers: [q("piece", 1)], }, c.order) ==
    Err(DuplicateUnit("piece")),
  )
  assert_true(
    @packledger.pieces({ ..s, layers: [q("case", 0)], }, c.order) ==
    Err(InvalidFactor("case", 0)),
  )
  assert_true(
    @packledger.pieces({ ..s, layers: [q("case", -3)], }, c.order) ==
    Err(InvalidFactor("case", -3)),
  )
  s.layers.push(q("case", 8))
  assert_true(@packledger.pieces(s, c.order) == Err(DuplicateUnit("case")))
}

///|
test "8,320 base cases: conservation, exactness, bounds and round trip" {
  let original = sample()
  let mut trials = 0
  for previous_size = 1; previous_size <= 16; previous_size = previous_size + 1 {
    for trays = 1; trays <= 8; trays = trays + 1 {
      let target_size = 3 * trays
      for n = 0; n <= 64; n = n + 1 {
        let prior = n * previous_size
        let c : @packledger.Change = {
          ..original,
          previous: { ..original.previous, layers: [q("case", previous_size)], },
          target: {
            ..original.target,
            layers: [q("tray", 3), q("case", trays)],
          },
          order: { ..original.order, amounts: [q("case", n)], },
        }
        guard @packledger.plan(c) is Ok(per_case) else { fail("case count") }
        assert_true(
          per_case.before == prior && per_case.after == n * target_size,
        )
        assert_true(per_case.delta == n * (target_size - previous_size))
        let by_piece : @packledger.Change = {
          ..c,
          instructions: [KeepPieces],
          policy: AllowLoose,
        }
        guard @packledger.plan(by_piece) is Ok(p) else { fail("piece count") }
        assert_true(p.after == prior && p.delta == 0)
        let mut independent_total = 0
        for a in p.proposal.amounts {
          match a.unit {
            "case" =>
              independent_total = independent_total + a.count * target_size
            "tray" => {
              assert_true(a.count < trays)
              independent_total = independent_total + a.count * 3
            }
            "piece" => {
              assert_true(a.count < 3)
              independent_total = independent_total + a.count
            }
            _ => fail("unexpected unit")
          }
        }
        assert_true(independent_total == prior)
        let whole = @packledger.plan({ ..by_piece, policy: WholeOnly, })
        let remainder = prior % target_size
        if remainder == 0 {
          assert_true(whole == Ok(p))
        } else {
          assert_true(
            whole ==
            Err(SplitRequired("case", remainder, target_size - remainder)),
          )
        }
        let back : @packledger.Change = {
          ..by_piece,
          previous: c.target,
          target: c.previous,
          order: p.proposal,
          policy: WholeOnly,
        }
        guard @packledger.plan(back) is Ok(reversed) else { fail("round trip") }
        assert_true(reversed.proposal == c.order)
        trials = trials + 1
      }
    }
  }
  assert_true(trials == 8320)
}

///|
test "operator diagnostics retain the information needed to fix an order" {
  let examples : Array[(@packledger.Issue, Array[String])] = [
    (InvalidName("SKU"), ["SKU"]),
    (DuplicateUnit("pack"), ["重复", "pack"]),
    (InvalidFactor("crate", -4), ["crate", "-4"]),
    (UnknownUnit("bundle"), ["bundle"]),
    (UnknownInstruction, ["确认", "总件数"]),
    (ConflictingInstructions, ["多条", "只留一条"]),
    (SkuMismatch("blue", "red"), ["blue", "red"]),
    (RevisionMismatch("v13", "v2"), ["v13", "v2"]),
    (RevisedInPlace("rev4"), ["rev4", "新版本"]),
    (EmptyLot, ["缺少", "0 件"]),
    (NegativeAmount("carton", -3), ["carton", "-3"]),
    (Overflow("pallet"), ["pallet", "2147483647"]),
    (InexactSource("case", 17), ["case", "余 17 件"]),
    (SplitRequired("case", 8, 4), ["case", "余 8 件", "再加 4 件"]),
  ]
  for item in examples {
    let (issue, details) = item
    let message = issue.explain()
    for detail in details {
      assert_true(message.contains(detail))
    }
  }
}
