///|
/// `InvalidGoods` 指向货品或箱规，`InvalidLimits` 指向可用包装数量。
/// `Unassigned(packed, rest)` 保留尽可能多装货后的明细和未装件数。
#derive(Eq)
pub(all) enum FitError {
  InvalidGoods(Issue)
  InvalidLimits(Issue)
  Unassigned(Lot, Int32)
}

///|
/// 单独补一种包装就能装完的方案。`extra` 是最少补几个，`new_limit` 是补完的上限，
/// `replacement` 是整批货按新上限重新分装的结果。
#derive(Eq)
pub(all) struct TopUp {
  extra : Quantity
  new_limit : Int32
  replacement : Lot
}

///|
/// `allocated` 是手头的包装能装下的部分。只有 `unassigned == 0` 才表示当下够用。
/// `alternatives` 里的每一条都能单独装完，任选其一即可。
#derive(Eq)
pub(all) struct MaterialPlan {
  requested : Int32
  allocated : Lot
  unassigned : Int32
  alternatives : Array[TopUp]
}

///|
priv struct Budget {
  scale : Scale
  demand : Int32
  caps : Map[String, Int32]
}

///|
fn budget(spec : Spec, goods : Lot, limits : Lot) -> Result[Budget, FitError] {
  let s = match scale(spec) {
    Err(e) => return Err(InvalidGoods(e))
    Ok(value) => value
  }
  let demand = match s.sum(goods) {
    Err(e) => return Err(InvalidGoods(e))
    Ok(n) => n
  }
  if limits.sku != s.sku {
    return Err(InvalidLimits(SkuMismatch(s.sku, limits.sku)))
  }
  if limits.revision != s.revision {
    return Err(InvalidLimits(RevisionMismatch(s.revision, limits.revision)))
  }
  if limits.amounts.is_empty() {
    return Err(InvalidLimits(EmptyLot))
  }
  let caps : Map[String, Int32] = Map([])
  for q in limits.amounts {
    if s.index(q.unit) is None {
      return Err(InvalidLimits(UnknownUnit(q.unit)))
    }
    if q.count < 0 {
      return Err(InvalidLimits(NegativeAmount(q.unit, q.count)))
    }
    if caps.contains(q.unit) {
      return Err(InvalidLimits(DuplicateUnit(q.unit)))
    }
    caps[q.unit] = q.count
  }
  Ok({ scale: s, demand, caps, })
}

///|
/// An override only changes the capacity of one enabled tier. No input or
/// previously returned candidate is mutated during what-if calculations.
fn Budget::allocate(self : Budget, substitute : Quantity?) -> (Lot, Int32) {
  let s = self.scale
  let mut remaining = self.demand
  let output : Array[Quantity] = []
  for i = s.factors.length() - 1; i >= 0; i = i - 1 {
    let f = s.factors[i]
    guard self.caps.get(f.unit) is Some(original) else { continue }
    let cap = match substitute {
      Some(q) if q.unit == f.unit => q.count
      _ => original
    }
    // Divide first: even a limit of MAX_VALUE large cartons is safe.
    let fit = remaining / f.count
    let n = if cap < fit { cap } else { fit }
    if n > 0 || (remaining == 0 && output.is_empty()) {
      output.push({ unit: f.unit, count: n, })
    }
    remaining = remaining - n * f.count
  }
  ({ sku: s.sku, revision: s.revision, amounts: output, }, remaining)
}

///|
/// 在同一包装版本内从大到小分装，装不完时返回 `Err(Unassigned(...))`。
/// `limits` 逐项写最多能用几个包。省略某个单位就禁用它，允许散件时要列出 `piece`。
pub fn repack(spec : Spec, goods : Lot, limits : Lot) -> Result[Lot, FitError] {
  let b = match budget(spec, goods, limits) {
    Err(e) => return Err(e)
    Ok(value) => value
  }
  let (packed, remaining) = b.allocate(None)
  if remaining == 0 {
    Ok(packed)
  } else {
    Err(Unassigned(packed, remaining))
  }
}

///|
/// 先算现有包装能装几件，再逐项试算仅补一种包装时最少要补几个。
/// 上限填 0 仍可补货，省略该级就不会建议补它。计算依据见仓库里的 `docs/materials.md`。
pub fn material_plan(
  spec : Spec,
  goods : Lot,
  limits : Lot,
) -> Result[MaterialPlan, FitError] {
  let b = match budget(spec, goods, limits) {
    Err(e) => return Err(e)
    Ok(value) => value
  }
  let (allocated, unassigned) = b.allocate(None)
  let alternatives : Array[TopUp] = []
  if unassigned > 0 {
    for i = b.scale.factors.length() - 1; i >= 0; i = i - 1 {
      let f = b.scale.factors[i]
      guard b.caps.get(f.unit) is Some(cap) else { continue }
      // Removing k extra packages from a solution leaves a feasible old
      // allocation. Thus k >= ceil(unassigned / factor). Avoid sum overflow.
      let add = 1 + (unassigned - 1) / f.count
      if cap > b.demand / f.count - add {
        continue
      }
      let new_limit = cap + add
      let (replacement, rest) = b.allocate(
        Some({ unit: f.unit, count: new_limit, }),
      )
      if rest == 0 {
        alternatives.push({
          extra: { unit: f.unit, count: add, },
          new_limit,
          replacement,
        })
      }
    }
  }
  Ok({ requested: b.demand, allocated, unassigned, alternatives, })
}
