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
/// Repack mixed quantities within one revision, respecting a per-unit budget.
/// Each entry of limits is a maximum number of packages, not a piece total.
/// Omitted units cannot be used; specify piece explicitly to allow loose pieces.
/// Larger units have priority, independent of the order of the budget rows.
pub fn repack(spec : Spec, goods : Lot, limits : Lot) -> Result[Lot, FitError] {
  let s = match scale(spec) {
    Err(e) => return Err(InvalidGoods(e))
    Ok(value) => value
  }
  let mut remaining = match s.sum(goods) {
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
  let output : Array[Quantity] = []
  for i = s.factors.length() - 1; i >= 0; i = i - 1 {
    let f = s.factors[i]
    guard caps.get(f.unit) is Some(cap) else { continue }
    // Divide first: even a limit of MAX_VALUE large cartons is safe.
    let fit = remaining / f.count
    let n = if cap < fit { cap } else { fit }
    if n > 0 || (remaining == 0 && output.is_empty()) {
      output.push({ unit: f.unit, count: n, })
    }
    remaining = remaining - n * f.count
  }
  let packed : Lot = { sku: s.sku, revision: s.revision, amounts: output, }
  if remaining == 0 {
    Ok(packed)
  } else {
    Err(Unassigned(packed, remaining))
  }
}
