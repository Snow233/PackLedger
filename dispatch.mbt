///|
/// A shipment ID is stable across retries and may never be recycled.
/// Void reverses the recorded shipment once. Corrected stock uses a new ID.
#derive(Eq)
pub(all) enum Dispatch {
  Send(String, Lot)
  Void(String)
}

///|
#derive(Eq)
pub(all) enum DispatchError {
  BadOrder(Issue)
  InvalidId(Int32)
  ConflictingRecord(String)
  UnknownRecord(String)
  BadLot(String, Issue)
  BadUnit(String, String)
  RunningTotalOverflow(String)
}

///|
/// Progress for one order and one SKU. Outstanding is a packing suggestion
/// for the unmet part of the order; excess is never subtracted from another SKU.
#derive(Eq)
pub(all) struct Progress {
  expected : Plan
  sent : Int32
  remaining : Int32
  excess : Int32
  outstanding : Lot
  active : Array[String]
  voided : Array[String]
  ignored_replays : Array[String]
}

///|
/// Replay events in order. The first malformed event invalidates the report.
/// Exact duplicate sends and repeated voids are noted but have no quantity effect.
pub fn dispatch_progress(
  change : Change,
  events : Array[Dispatch],
) -> Result[Progress, DispatchError] {
  let p = match plan(change) {
    Ok(p) => p
    Err(e) => return Err(BadOrder(e))
  }
  let s = match scale(change.target) {
    Ok(s) => s
    Err(e) => return Err(BadOrder(e))
  }
  guard s.index(change.ship_unit) is Some(level) else {
    return Err(BadOrder(UnknownUnit(change.ship_unit)))
  }
  let sent_by_id : Map[String, (Lot, Int32)] = Map([])
  let canceled : Map[String, Bool] = Map([])
  let original_ids : Array[String] = []
  let voided : Array[String] = []
  let ignored_replays : Array[String] = []
  let mut sent = 0
  for i, event in events {
    let id = match event {
      Send(id, _) | Void(id) => id
    }
    if !valid_name(id) {
      return Err(InvalidId(i))
    }
    match event {
      Send(_, lot) => {
        if sent_by_id.get(id) is Some((previous, _)) {
          if previous != lot {
            return Err(ConflictingRecord(id))
          }
          ignored_replays.push(id)
          continue
        }
        let n = match s.sum(lot) {
          Ok(n) => n
          Err(issue) => return Err(BadLot(id, issue))
        }
        if s.incompatible(lot, level, change.policy) is Some(unit) {
          return Err(BadUnit(id, unit))
        }
        if n > LIMIT - sent {
          return Err(RunningTotalOverflow(id))
        }
        sent_by_id[id] = (lot, n)
        original_ids.push(id)
        sent = sent + n
      }
      Void(_) => {
        guard sent_by_id.get(id) is Some((_, n)) else {
          return Err(UnknownRecord(id))
        }
        if canceled.contains(id) {
          ignored_replays.push(id)
          continue
        }
        canceled[id] = true
        voided.push(id)
        sent = sent - n
      }
    }
  }
  let remaining = if p.after > sent { p.after - sent } else { 0 }
  let excess = if p.after < sent { sent - p.after } else { 0 }
  let active : Array[String] = []
  for id in original_ids {
    if !canceled.contains(id) {
      active.push(id)
    }
  }
  Ok({
    expected: p,
    sent,
    remaining,
    excess,
    outstanding: s.pack(level, remaining),
    active,
    voided,
    ignored_replays,
  })
}
