///|
test "available packaging overrides the unrestricted greedy split" {
  let spec = sample().target
  let goods = manifest("A", [
    q("case", 2),
    q("tray", 1),
    q("piece", 2),
    q("tray", 1),
  ])
  let caps = manifest("A", [q("tray", 7), q("piece", 2), q("case", 1)])
  let expected = manifest("A", [q("case", 1), q("tray", 6), q("piece", 2)])
  assert_true(@packledger.repack(spec, goods, caps) == Ok(expected))
  assert_true(@packledger.repack(spec, expected, caps) == Ok(expected))
  let whole = manifest("A", [q("case", 2147483647)])
  let best = manifest("A", [q("case", 2)])
  assert_true(
    @packledger.repack(spec, goods, whole) == Err(Unassigned(best, 8)),
  )
  assert_true(
    @packledger.repack(spec, goods, manifest("A", [q("pallet", 1)])) ==
    Err(Unassigned(manifest("A", []), 32)),
  )
}

///|
test "inventory limits cannot silently change the SKU or revision" {
  let s = sample().target
  let g = manifest("A", [q("case", 2)])
  assert_true(
    @packledger.repack(s, g, { ..g, sku: "B", }) ==
    Err(InvalidLimits(SkuMismatch("A", "B"))),
  )
  assert_true(
    @packledger.repack(s, g, { ..g, revision: "r0", }) ==
    Err(InvalidLimits(RevisionMismatch("r2", "r0"))),
  )
  assert_true(
    @packledger.repack(s, g, manifest("A", [])) == Err(InvalidLimits(EmptyLot)),
  )
  assert_true(
    @packledger.repack(s, g, manifest("A", [q("case", 1), q("case", 2)])) ==
    Err(InvalidLimits(DuplicateUnit("case"))),
  )
  assert_true(
    @packledger.repack(s, g, manifest("A", [q("tray", -1)])) ==
    Err(InvalidLimits(NegativeAmount("tray", -1))),
  )
  assert_true(
    @packledger.repack(s, g, manifest("A", [q("bundle", 0)])) ==
    Err(InvalidLimits(UnknownUnit("bundle"))),
  )
  assert_true(
    @packledger.repack(s, manifest("A", [q("case", 2147483647)]), g) ==
    Err(InvalidGoods(Overflow("case"))),
  )
  assert_true(
    @packledger.repack(s, manifest("A", [q("piece", 0)]), g) ==
    Ok(manifest("A", [q("case", 0)])),
  )
}

///|
test "bounded repacking agrees with brute-force enumeration for 3,328 cap and demand combinations" {
  let s = sample().target
  for cases = 0; cases < 4; cases = cases + 1 {
    for trays = 0; trays < 4; trays = trays + 1 {
      for loose = 0; loose < 4; loose = loose + 1 {
        let caps = manifest("A", [
          q("tray", trays),
          q("piece", loose),
          q("case", cases),
        ])
        for n = 0; n < 52; n = n + 1 {
          let mut best = 0
          for a = 0; a <= cases; a = a + 1 {
            for b = 0; b <= trays; b = b + 1 {
              for c = 0; c <= loose; c = c + 1 {
                let size = 12 * a + 3 * b + c
                if size <= n && size > best {
                  best = size
                }
              }
            }
          }
          let request = manifest("A", [q("piece", n)])
          match @packledger.repack(s, request, caps) {
            Ok(p) => {
              assert_true(best == n)
              assert_true(@packledger.pieces(s, p) == Ok(n))
            }
            Err(Unassigned(part, rest)) => {
              assert_true(best < n && rest == n - best)
              if best > 0 {
                assert_true(@packledger.pieces(s, part) == Ok(best))
              }
            }
            Err(_) => fail("valid caps were rejected")
          }
        }
      }
    }
  }
}
