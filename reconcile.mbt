///|
/// One decision per SKU. Differences use staged minus expected (negative = short).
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
#derive(Eq)
pub(all) struct Review {
  sku : String
  outcome : Outcome
}

///|
#derive(Eq)
pub(all) struct Report {
  rows : Array[Review]
}

///|
/// A missing manifest is never an automatic pass, even for an empty order.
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
fn compare(change : Change, expected : Plan, lot : Lot) -> Outcome {
  let target = match scale(change.target) {
    Err(issue) => return InvalidChange(issue)
    Ok(s) => s
  }
  let actual = match target.sum(lot) {
    Err(issue) => return InvalidShipment(issue)
    Ok(n) => n
  }
  if actual != expected.after {
    return Difference(expected, actual, actual - expected.after)
  }
  let max_index = match target.index(change.ship_unit) {
    Some(i) => i
    None => return InvalidChange(UnknownUnit(change.ship_unit))
  }
  match target.incompatible(lot, max_index, change.policy) {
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
  match plan(change) {
    Err(issue) => InvalidChange(issue)
    Ok(p) =>
      match shipments {
        Some([lot]) => compare(change, p, lot)
        _ => MissingShipment(p)
      }
  }
}

///|
/// Match unique SKUs within one order. Repeated quantities within a Lot add up;
/// repeated Lots require manual consolidation. Output follows the order first,
/// then extra shipment SKUs in first-seen order. Inputs remain unchanged.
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
