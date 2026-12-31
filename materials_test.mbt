///|
test "200 pieces, three separate remedies, or an unfixable remainder" {
  let spec = sample().target
  let order = manifest("A", [q("case", 16), q("tray", 2), q("piece", 2)])
  let caps = manifest("A", [q("tray", 4), q("case", 15), q("piece", 2)])
  guard @packledger.material_plan(spec, order, caps) is Ok(p) else {
    fail("valid material budget")
  }
  assert_true(p.requested == 200 && p.unassigned == 6)
  assert_true(
    p.allocated.amounts == [q("case", 15), q("tray", 4), q("piece", 2)],
  )
  assert_true(
    p.alternatives ==
    [
      { extra: q("case", 1), new_limit: 16, replacement: order, },
      {
        extra: q("tray", 2),
        new_limit: 6,
        replacement: manifest("A", [q("case", 15), q("tray", 6), q("piece", 2)]),
      },
      {
        extra: q("piece", 6),
        new_limit: 8,
        replacement: manifest("A", [q("case", 15), q("tray", 4), q("piece", 8)]),
      },
    ],
  )
  // Omitting piece forbids the last two singles. More cases cannot fix that.
  let whole = manifest("A", [q("tray", 0), q("case", 0)])
  guard @packledger.material_plan(spec, order, whole) is Ok(w) else {
    fail("valid empty stock")
  }
  assert_true(w.unassigned == 200 && w.alternatives.is_empty())
  assert_true(caps.amounts == [q("tray", 4), q("case", 15), q("piece", 2)])
}

///|
test "capacity ceilings, exact zero and invalid limits" {
  let s = sample().target
  let max = 2147483647
  let empty = manifest("A", [q("piece", 0)])
  let full = manifest("A", [q("piece", max)])
  guard @packledger.material_plan(s, full, empty) is Ok(p) else {
    fail("largest representable replenishment")
  }
  assert_true(
    p.alternatives ==
    [{ extra: q("piece", max), new_limit: max, replacement: full, }],
  )
  let caps = manifest("A", [q("case", max), q("tray", max), q("piece", 0)])
  guard @packledger.material_plan(s, full, caps) is Ok(t) else { fail("valid") }
  assert_true(
    t.alternatives.length() == 1 && t.alternatives[0].extra == q("piece", 1),
  )
  guard @packledger.material_plan(s, empty, full) is Ok(z) else { fail("zero") }
  assert_true(
    z.requested == 0 &&
    z.unassigned == 0 &&
    z.allocated == empty &&
    z.alternatives.is_empty(),
  )
  assert_true(
    @packledger.material_plan(s, empty, manifest("A", [])) ==
    Err(InvalidLimits(EmptyLot)),
  )
  assert_true(
    @packledger.material_plan(s, { ..full, sku: "X", }, caps) ==
    Err(InvalidGoods(SkuMismatch("A", "X"))),
  )
}

///|
/// Independent enumeration. -1 means omitted, 0 means allowed but out of
/// stock. Select one level to relax, try every *other* package count, and
/// solve the last count by exact division. No greedy pass or lower bound here.
fn brute_extra(
  n : Int32,
  f : Array[Int32],
  caps : Array[Int32],
  i : Int32,
) -> Int32? {
  if caps[i] < 0 {
    return None
  }
  let j = (i + 1) % 3
  let k = (i + 2) % 3
  let mut best = n + 1
  for a = 0; a <= (if caps[j] < 0 { 0 } else { caps[j] }); a = a + 1 {
    for b = 0; b <= (if caps[k] < 0 { 0 } else { caps[k] }); b = b + 1 {
      let left = n - a * f[j] - b * f[k]
      if left >= 0 && left % f[i] == 0 {
        let add = left / f[i] - caps[i]
        if add < best {
          best = add
        }
      }
    }
  }
  if best > 0 && best <= n {
    Some(best)
  } else {
    None
  }
}

///|
test "all minimum one-tier remedies agree with enumeration, including equal scales and forbidden units" {
  let names = ["case", "tray", "piece"]
  let mut rows = 0
  for inner = 1; inner <= 3; inner = inner + 1 {
    for outer = 1; outer <= 4; outer = outer + 1 {
      let s = {
        ..sample().target,
        layers: [q("tray", inner), q("case", outer)],
      }
      let f = [inner * outer, inner, 1]
      for code = 1; code < 64; code = code + 1 {
        let caps = [code / 16 - 1, code / 4 % 4 - 1, code % 4 - 1]
        let enabled : Array[@packledger.Quantity] = []
        for i, cap in caps {
          if cap >= 0 {
            enabled.push(q(names[i], cap))
          }
        }
        let limits = manifest("A", enabled)
        for n = 0; n <= 36; n = n + 1 {
          let goods = manifest("A", [q("piece", n)])
          guard @packledger.material_plan(s, goods, limits) is Ok(p) else {
            fail("valid")
          }
          let mut found = 0
          for i, name in names {
            if brute_extra(n, f, caps, i) is Some(add) {
              assert_true(found < p.alternatives.length())
              let choice = p.alternatives[found]
              assert_true(
                choice.extra == q(name, add) &&
                choice.new_limit == caps[i] + add,
              )
              assert_true(@packledger.pieces(s, choice.replacement) == Ok(n))
              for used in choice.replacement.amounts {
                for j, unit in names {
                  if unit == used.unit {
                    let allowed = if j == i {
                      choice.new_limit
                    } else {
                      caps[j]
                    }
                    assert_true(used.count <= allowed)
                  }
                }
              }
              found = found + 1
            }
          }
          assert_true(found == p.alternatives.length())
          rows = rows + 1
        }
      }
    }
  }
  assert_true(rows == 27972)
}
