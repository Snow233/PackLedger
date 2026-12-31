///|
/// Partial fits are errors. The diagnostic lists the best available allocation
/// and the count still unassigned, never a rounded shipment.
#derive(Eq)
pub(all) enum FitError {
  InvalidGoods(Issue)
  InvalidLimits(Issue)
  Unassigned(Lot, Int32)
}

///|
/// One independent alternative, never a shopping list to combine.
/// The increment is in packages of this unit. The replacement lot fits exactly.
#derive(Eq)
pub(all) struct TopUp {
  extra : Quantity
  new_limit : Int32
  replacement : Lot
}

///|
/// A materials estimate is NOT a shipping instruction. A nonzero remainder
/// means the current allocation is incomplete, even when remedies exist.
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
/// Repack mixed quantities within one revision, respecting a per-unit budget.
/// Each entry of limits is a maximum number of packages, not a piece total.
/// Omitted units cannot be used; specify piece explicitly to allow loose pieces.
/// Larger units have priority, independent of the order of the budget rows.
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
/// Compute the smallest increase to each individual, explicitly enabled limit
/// that would fit all goods. Zero enables a tier with no stock. Omission forbids it.
/// See docs/materials.md for the lower bound and the divisibility argument.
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
