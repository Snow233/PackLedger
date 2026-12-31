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
/// The effect of one event. A zero-quantity send still has kind Shipped.
/// Exact retries never change the balance, even after a reversal.
#derive(Eq)
pub(all) enum Movement {
  Shipped
  Reversed
  Replay
}

///|
/// Signed piece delta and cumulative effective piece count after this event.
/// Steps retain the input order, including all retries.
#derive(Eq)
pub(all) struct DispatchStep {
  id : String
  kind : Movement
  delta : Int32
  sent : Int32
}

///|
/// The final order balance and the steps that explain it.
#derive(Eq)
pub(all) struct Trace {
  progress : Progress
  steps : Array[DispatchStep]
}

///|
/// The zero-based event index is absent only when the order itself is invalid.
/// An invalid log never returns a seemingly usable prefix.
#derive(Eq)
pub(all) struct TraceError {
  index : Int32?
  issue : DispatchError
}

///|
/// Explain a failed shipment or reversal to the operator.
pub fn DispatchError::explain(self : DispatchError) -> String {
  match self {
    BadOrder(e) => e.explain()
    InvalidId(i) =>
      "第 \{i+1} 条记录的出库单号为空或两端有空格"
    ConflictingRecord(id) =>
      "单号 \{id} 已用过，两笔发货的明细不同。更正时请冲销原单，另开新单"
    UnknownRecord(id) =>
      "找不到单号 \{id} 先前的发货记录，请查单号和日志顺序"
    BadLot(id, e) => "单号 \{id} 有误。" + e.explain()
    BadUnit(id, u) => {
      let label = if u == "piece" { "散件" } else { u }
      "单号 \{id} 记了「\{label}」，订单不允许这样发货"
    }
    RunningTotalOverflow(id) =>
      "计入单号 \{id} 后，累计发货会超过 2147483647 件"
  }
}

///|
/// Replay events in order without retaining a per-event history.
pub fn dispatch_progress(
  change : Change,
  events : Array[Dispatch],
) -> Result[Progress, DispatchError] {
  match replay(change, events, None) {
    Err(e) => Err(e.issue)
    Ok(p) => Ok(p)
  }
}

///|
/// Audit every event in a single pass. This is equivalent to dispatch_progress
/// plus the signed movement and running total for each input event.
pub fn dispatch_trace(
  change : Change,
  events : Array[Dispatch],
) -> Result[Trace, TraceError] {
  let steps = []
  match replay(change, events, Some(steps)) {
    Err(e) => Err(e)
    Ok(progress) => Ok({ progress, steps, })
  }
}

///|
/// Both APIs share the same state machine. A reused ID must be byte-for-byte
/// equivalent at the Lot level, including unit order, even if it was voided.
fn replay(
  change : Change,
  events : Array[Dispatch],
  steps : Array[DispatchStep]?,
) -> Result[Progress, TraceError] {
  let ready = match prepare(change) {
    Ok(ready) => ready
    Err(e) => return Err({ index: None, issue: BadOrder(e), })
  }
  let p = ready.plan
  let s = ready.target
  let level = ready.ship
  let sent_by_id : Map[String, (Lot, Int32)] = Map([])
  let canceled : Map[String, Bool] = Map([])
  let original_ids : Array[String] = []
  let voided : Array[String] = []
  let ignored_replays : Array[String] = []
  let mut sent = 0
  for i, event in events {
    fn invalid(issue : DispatchError) -> TraceError {
      { index: Some(i), issue, }
    }
    let id = match event {
      Send(id, _) | Void(id) => id
    }
    if !valid_name(id) {
      return Err(invalid(InvalidId(i)))
    }
    let (kind, delta) : (Movement, Int32) = match event {
      Send(_, lot) =>
        match sent_by_id.get(id) {
          Some((previous, _)) => {
            if previous != lot {
              return Err(invalid(ConflictingRecord(id)))
            }
            (Replay, 0)
          }
          None => {
            let n = match s.sum(lot) {
              Ok(n) => n
              Err(issue) => return Err(invalid(BadLot(id, issue)))
            }
            if s.incompatible(lot, level, change.policy) is Some(unit) {
              return Err(invalid(BadUnit(id, unit)))
            }
            if n > LIMIT - sent {
              return Err(invalid(RunningTotalOverflow(id)))
            }
            sent_by_id[id] = (lot, n)
            original_ids.push(id)
            (Shipped, n)
          }
        }
      Void(_) => {
        guard sent_by_id.get(id) is Some((_, n)) else {
          return Err(invalid(UnknownRecord(id)))
        }
        if canceled.contains(id) {
          (Replay, 0)
        } else {
          canceled[id] = true
          voided.push(id)
          (Reversed, -n)
        }
      }
    }
    if kind == Replay {
      ignored_replays.push(id)
    }
    sent = sent + delta
    if steps is Some(log) {
      log.push({ id, kind, delta, sent, })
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
