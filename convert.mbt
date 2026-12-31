///|
const LIMIT : Int32 = 2147483647

///|
/// The first entry always describes a single piece.
priv struct Scale {
  sku : String
  revision : String
  factors : Array[Quantity]
  positions : Map[String, Int32]
}

///|
fn valid_name(s : String) -> Bool {
  s != "" && s.trim(chars="\t\r\n 　").to_owned() == s
}

///|
/// Build factors once per conversion. No intermediate is allowed to overflow.
fn scale(spec : Spec) -> Result[Scale, Issue] {
  if !valid_name(spec.sku) {
    return Err(InvalidName("SKU"))
  }
  if !valid_name(spec.revision) {
    return Err(InvalidName("版本"))
  }
  let factors : Array[Quantity] = [{ unit: "piece", count: 1, }]
  let positions : Map[String, Int32] = { "piece": 0 }
  let mut factor = 1
  for layer in spec.layers {
    if !valid_name(layer.unit) {
      return Err(InvalidName("单位"))
    }
    if positions.contains(layer.unit) {
      return Err(DuplicateUnit(layer.unit))
    }
    if layer.count <= 0 {
      return Err(InvalidFactor(layer.unit, layer.count))
    }
    if factor > LIMIT / layer.count {
      return Err(Overflow(layer.unit))
    }
    factor = factor * layer.count
    positions[layer.unit] = factors.length()
    factors.push({ unit: layer.unit, count: factor, })
  }
  Ok({ sku: spec.sku, revision: spec.revision, factors, positions, })
}

///|
fn Scale::index(self : Scale, unit : String) -> Int32? {
  self.positions.get(unit)
}

///|
fn Scale::sum(self : Scale, lot : Lot) -> Result[Int32, Issue] {
  if self.sku != lot.sku {
    return Err(SkuMismatch(self.sku, lot.sku))
  }
  if self.revision != lot.revision {
    return Err(RevisionMismatch(self.revision, lot.revision))
  }
  if lot.amounts.is_empty() {
    return Err(EmptyLot)
  }
  let mut total = 0
  for q in lot.amounts {
    if q.count < 0 {
      return Err(NegativeAmount(q.unit, q.count))
    }
    let index = match self.index(q.unit) {
      Some(i) => i
      None => return Err(UnknownUnit(q.unit))
    }
    let factor = self.factors[index].count
    if q.count > (LIMIT - total) / factor {
      return Err(Overflow(q.unit))
    }
    total = total + q.count * factor
  }
  Ok(total)
}

///|
/// 按 `spec` 将一份货的所有数量行折成件。同名单位的多行数量会相加。
/// 商品或版本不符、倍率无效、件数超出 32 位有符号整数上限时，返回对应的 `Issue`。
pub fn pieces(spec : Spec, lot : Lot) -> Result[Int32, Issue] {
  match scale(spec) {
    Err(issue) => Err(issue)
    Ok(s) => s.sum(lot)
  }
}

///|
/// Canonical packing starts at the requested shipping level. Even for zero
/// units a measured zero is retained so it cannot be confused with missing data.
fn Scale::pack(self : Scale, start : Int32, count : Int32) -> Lot {
  let amounts : Array[Quantity] = []
  let mut remaining = count
  for i = start; i >= 0; i = i - 1 {
    let f = self.factors[i]
    let n = remaining / f.count
    if n > 0 || (i == start && count == 0) {
      amounts.push({ unit: f.unit, count: n, })
    }
    remaining = remaining % f.count
  }
  { sku: self.sku, revision: self.revision, amounts, }
}

///|
/// 先按旧包装计算原单件数，再按客户确认的条件给出新装法。
/// 例如旧单共 200 件，换成每箱 12 件且只收整箱，保留件数时返回 `SplitRequired("箱", 8, 4)`。
pub fn plan(change : Change) -> Result[Plan, Issue] {
  match prepare(change) {
    Ok(ready) => Ok(ready.plan)
    Err(issue) => Err(issue)
  }
}

///|
/// Keep the validated scale with its shipping index. A staged lot and all
/// dispatches for this change must use the same interpretation of a unit.
priv struct Prepared {
  plan : Plan
  target : Scale
  ship : Int32
}

///|
fn prepare(change : Change) -> Result[Prepared, Issue] {
  if change.previous.sku != change.target.sku {
    return Err(SkuMismatch(change.previous.sku, change.target.sku))
  }
  if change.previous.revision == change.target.revision &&
    change.previous.layers != change.target.layers {
    return Err(RevisedInPlace(change.previous.revision))
  }
  let old = match scale(change.previous) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let next = match scale(change.target) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let before = match old.sum(change.order) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let kept_unit = match change.instructions {
    [] => return Err(UnknownInstruction)
    [KeepPieces] => "piece"
    [KeepCount(unit)] => unit
    _ => return Err(ConflictingInstructions)
  }
  let old_factor = match old.index(kept_unit) {
    Some(i) => old.factors[i].count
    None => return Err(UnknownUnit(kept_unit))
  }
  let new_factor = match next.index(kept_unit) {
    Some(i) => next.factors[i].count
    None => return Err(UnknownUnit(kept_unit))
  }
  let ship = match next.index(change.ship_unit) {
    Some(i) => i
    None => return Err(UnknownUnit(change.ship_unit))
  }
  let ship_factor = next.factors[ship].count
  let tail = before % old_factor
  if tail != 0 {
    return Err(InexactSource(kept_unit, tail))
  }
  let kept_count = before / old_factor
  if kept_count > LIMIT / new_factor {
    return Err(Overflow(kept_unit))
  }
  let after = kept_count * new_factor
  let remainder = after % ship_factor
  if change.policy == WholeOnly && remainder != 0 {
    return Err(
      SplitRequired(change.ship_unit, remainder, ship_factor - remainder),
    )
  }
  let plan : Plan = {
    before,
    after,
    delta: after - before,
    kept: { unit: kept_unit, count: kept_count, },
    old_factor,
    new_factor,
    ship_factor,
    proposal: next.pack(ship, after),
  }
  Ok({ plan, target: next, ship, })
}
