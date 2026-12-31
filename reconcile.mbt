///|
/// 一种商品只给出一个结论。`Difference(plan, actual, gap)` 里的 `gap` 等于已备减应发。
/// 件数相同时还会查包装。`WrongPackaging` 的第二个参数是待发记录里不允许使用的单位。
#derive(Eq)
pub(all) enum Outcome {
  Matched(Plan)
  Difference(Plan, Int32, Int32)
  WrongPackaging(Plan, String)
  InvalidChange(Issue)
  InvalidShipment(Issue)
  MissingShipment(Plan)
  UnexpectedShipment
  DuplicateChange
  DuplicateShipment
}

///|
/// 订单或待发清单中的一个商品编码，以及本次核对的结论。
#derive(Eq)
pub(all) struct Review {
  sku : String
  outcome : Outcome
}

///|
/// 一张订单的核对结果。先列订单上的商品，再列只在待发表中出现的商品。
#derive(Eq)
pub(all) struct Report {
  rows : Array[Review]
}

///|
/// 至少有一行且每一行都是 `Matched` 才返回 `true`。
pub fn Report::is_clear(self : Report) -> Bool {
  if self.rows.is_empty() {
    return false
  }
  for row in self.rows {
    if !(row.outcome is Matched(_)) {
      return false
    }
  }
  true
}

///|
/// WholeOnly requires the named physical unit on the manifest. Loose units
/// must be smaller than the declared shipping level.
fn compare(ready : Prepared, policy : Policy, lot : Lot) -> Outcome {
  let expected = ready.plan
  let target = ready.target
  let actual = match target.sum(lot) {
    Err(issue) => return InvalidShipment(issue)
    Ok(n) => n
  }
  if actual != expected.after {
    return Difference(expected, actual, actual - expected.after)
  }
  match target.incompatible(lot, ready.ship, policy) {
    Some(unit) => WrongPackaging(expected, unit)
    None => Matched(expected)
  }
}

///|
/// Called after sum has validated all quantity lines and their identifiers.
fn Scale::incompatible(
  self : Scale,
  lot : Lot,
  ship : Int32,
  policy : Policy,
) -> String? {
  for q in lot.amounts {
    guard self.index(q.unit) is Some(i) else { return Some(q.unit) }
    if q.count > 0 && (i > ship || (policy == WholeOnly && i != ship)) {
      return Some(q.unit)
    }
  }
  None
}

///|
fn decide(changes : Array[Change]?, shipments : Array[Lot]?) -> Outcome {
  if changes is Some(v) && v.length() > 1 {
    return DuplicateChange
  }
  if shipments is Some(v) && v.length() > 1 {
    return DuplicateShipment
  }
  guard changes is Some([change]) else { return UnexpectedShipment }
  match prepare(change) {
    Err(issue) => InvalidChange(issue)
    Ok(ready) =>
      match shipments {
        Some([lot]) => compare(ready, change.policy, lot)
        _ => MissingShipment(ready.plan)
      }
  }
}

///|
/// 按商品编码核对订单和待发清单。两份输入的行序可以不同。
/// 同一商品的箱、盒、件写在一个 `Lot` 中。传入多个同商品的 `Lot` 会报 `DuplicateShipment`。
pub fn reconcile(changes : Array[Change], staged : Array[Lot]) -> Report {
  let by_order : Map[String, Array[Change]] = Map([])
  let by_shipment : Map[String, Array[Lot]] = Map([])
  let keys : Array[String] = []
  for c in changes {
    let sku = c.previous.sku
    match by_order.get(sku) {
      Some(group) => group.push(c)
      None => {
        by_order[sku] = [c]
        keys.push(sku)
      }
    }
  }
  for lot in staged {
    match by_shipment.get(lot.sku) {
      Some(group) => group.push(lot)
      None => {
        by_shipment[lot.sku] = [lot]
        if !by_order.contains(lot.sku) {
          keys.push(lot.sku)
        }
      }
    }
  }
  let rows : Array[Review] = []
  for sku in keys {
    let outcome = decide(by_order.get(sku), by_shipment.get(sku))
    rows.push({ sku, outcome, })
  }
  { rows, }
}
