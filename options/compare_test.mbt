///|
fn original() -> @packledger.Spec {
  { sku: "A", revision: "v1", layers: [{ unit: "箱", count: 10, }], }
}

///|
fn order(n : Int32) -> @packledger.Lot {
  { sku: "A", revision: "v1", amounts: [{ unit: "piece", count: n, }], }
}

///|
fn target(version : String, size : Int32) -> @packledger.Spec {
  { sku: "A", revision: version, layers: [{ unit: "箱", count: size, }], }
}

///|
fn compare_one(
  n : Int32,
  size : Int32,
) -> Result[@options.Comparison, @options.InputError] {
  @options.compare(original(), order(n), [target("v2", size)], "箱", {
    short: 8,
    extra: 4,
  })
}

///|
test "a mixed order compared with two new revisions stays unchanged" {
  let req : @packledger.Lot = {
    ..order(0),
    amounts: [{ unit: "箱", count: 19, }, { unit: "piece", count: 10, }],
  }
  let layered : @packledger.Spec = {
    ..original(),
    revision: "v2",
    layers: [
      { unit: "盒", count: 3, },
      { unit: "箱", count: 4, },
      { unit: "托", count: 9, },
    ],
  }
  let versions = [layered, target("v3", 20)]
  let result = @options.compare(original(), req, versions, "箱", {
    short: 7,
    extra: 4,
  })
  guard result is Ok(c) else { fail("expected alternatives") }
  assert_true(c.sku == "A" && c.requested == 200 && c.versions.length() == 2)
  let v2 = c.versions[0]
  assert_true(
    v2.pack_size == 12 && v2.revision == "v2" && v2.overflow_gap == None,
  )
  assert_true(
    v2.choices ==
    [
      { packs: 16, pieces: 192, delta: -8, decision: OutsideTolerance, },
      { packs: 17, pieces: 204, delta: 4, decision: Confirm, },
    ],
  )
  assert_true(
    c.versions[1].choices ==
    [{ packs: 10, pieces: 200, delta: 0, decision: Exact, }],
  )
  assert_true(req.amounts[0].count == 19 && req.amounts[1].count == 10)
  assert_true(versions[0].layers[1].count == 4)
  let summary = c.summary()
  assert_true(summary.contains("少 8 件，超出允许范围"))
  assert_true(
    summary.contains("多 4 件，在允许范围内，须先问客户"),
  )
  assert_true(summary.contains("件数正好，请确认包装版本"))
}

///|
test "zero, exact, sub-carton and tied boundaries" {
  guard compare_one(0, 12) is Ok(z) else { fail("zero") }
  assert_true(
    z.versions[0].choices ==
    [{ packs: 0, pieces: 0, delta: 0, decision: Exact, }],
  )
  guard compare_one(8, 12) is Ok(s) else { fail("sub-carton") }
  assert_true(
    s.versions[0].choices ==
    [
      { packs: 0, pieces: 0, delta: -8, decision: Confirm, },
      { packs: 1, pieces: 12, delta: 4, decision: Confirm, },
    ],
  )
  guard compare_one(18, 12) is Ok(t) else { fail("tie") }
  assert_true(t.versions[0].choices[0].decision == Confirm)
  assert_true(t.versions[0].choices[1].decision == OutsideTolerance)
}

///|
test "the upper suggestion cannot wrap past Int32; an exact maximum remains legal" {
  guard compare_one(2147483647, 2) is Ok(c) else { fail("upper overflow") }
  assert_true(
    c.versions[0].choices ==
    [{ packs: 1073741823, pieces: 2147483646, delta: -1, decision: Confirm, }],
  )
  assert_true(c.versions[0].overflow_gap == Some(1))
  assert_true(c.summary().contains("超出计数上限"))
  guard compare_one(2147483647, 1) is Ok(full) else { fail("maximum") }
  assert_true(
    full.versions[0].choices ==
    [{ packs: 2147483647, pieces: 2147483647, delta: 0, decision: Exact, }],
  )
  guard compare_one(1, 2147483647) is Ok(just) else { fail("upper boundary") }
  assert_true(just.versions[0].choices[1].pieces == 2147483647)
}

///|
test "invalid alternatives are never silently skipped" {
  let s = original()
  let lot = order(1)
  let zero : @options.Tolerance = { short: 0, extra: 0, }
  let a = target("v2", 12)
  assert_true(@options.compare(s, lot, [], "箱", zero) == Err(NoAlternatives))
  assert_true(
    @options.compare(s, lot, [a, a], "箱", zero) ==
    Err(DuplicateRevision("v2")),
  )
  assert_true(
    @options.compare(s, lot, [s], "箱", zero) == Err(DuplicateRevision("v1")),
  )
  assert_true(
    @options.compare(s, lot, [target("v1", 9)], "箱", zero) ==
    Err(BadTarget(0, RevisedInPlace("v1"))),
  )
  assert_true(
    @options.compare(
      s,
      lot,
      [a, { ..a, sku: "B", revision: "v3", }],
      "箱",
      zero,
    ) ==
    Err(BadTarget(1, SkuMismatch("A", "B"))),
  )
  assert_true(@options.compare(s, lot, [a], "piece", zero) == Err(BaseUnit))
  assert_true(
    @options.compare(s, lot, [a], "托", zero) ==
    Err(BadTarget(0, UnknownUnit("托"))),
  )
  assert_true(
    @options.compare(s, { ..lot, revision: "stale", }, [a], "箱", zero) ==
    Err(BadOrder(RevisionMismatch("v1", "stale"))),
  )
  assert_true(compare_one(3, 0) == Err(BadTarget(0, InvalidFactor("箱", 0))))
  assert_true(compare_one(-1, 5) == Err(BadOrder(NegativeAmount("piece", -1))))
  let overflow : @packledger.Spec = {
    ..a,
    layers: [{ unit: "盒", count: 65536, }, { unit: "箱", count: 65536, }],
  }
  assert_true(
    @options.compare(s, lot, [overflow], "箱", zero) ==
    Err(BadTarget(0, Overflow("箱"))),
  )
  let tolerances : Array[@options.Tolerance] = [
    { short: -1, extra: 0, },
    { short: 0, extra: -1, },
  ]
  for tol in tolerances {
    assert_true(
      @options.compare(s, lot, [a], "箱", tol) == Err(InvalidTolerance(tol)),
    )
  }
}

///|
test "780 orders and sizes agree with independent enumeration of pack counts" {
  for n = 0; n <= 64; n = n + 1 {
    for size = 1; size <= 12; size = size + 1 {
      let mut lo = 0
      let mut hi = 0
      for k = 0; k <= 65; k = k + 1 {
        if k * size <= n {
          lo = k
        }
        if k * size >= n {
          hi = k
          break
        }
      }
      guard compare_one(n, size) is Ok(c) else { fail("enumerated case") }
      let choices = c.versions[0].choices
      assert_true(
        choices[0].packs == lo && choices[choices.length() - 1].packs == hi,
      )
      assert_true(choices.length() == (if lo == hi { 1 } else { 2 }))
      for candidate in choices {
        let value = candidate.packs * size
        assert_true(candidate.pieces == value && candidate.delta == value - n)
        if value == n {
          assert_true(candidate.decision == Exact)
        } else if value + 8 >= n && value <= n + 4 {
          assert_true(candidate.decision == Confirm)
        } else {
          assert_true(candidate.decision == OutsideTolerance)
        }
      }
    }
  }
}
