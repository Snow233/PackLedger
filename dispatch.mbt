///|
/// `Send(id, lot)` 记一笔发货，`Void(id)` 冲销整笔。重复传原单只算一次。
/// 更正已冲销的记录时，要为新记录另取单号。
#derive(Eq)
pub(all) enum Dispatch {
  Send(String, Lot)
  Void(String)
}

///|
/// 发货或冲销无法入账的原因。`ConflictingRecord` 表示单号已用过，明细却不同。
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
/// 一笔订单的出库进度。`sent` 已扣除冲销，`remaining` 和 `excess` 分别为欠发和超发件数。
/// `outstanding` 给出欠发部分的装法。`active` 和 `voided` 分开列出有效单号和已冲销单号。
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
/// 逐笔区分发货、冲销和原样重传。首次发出 0 件仍是 `Shipped`，重传才是 `Replay`。
#derive(Eq)
pub(all) enum Movement {
  Shipped
  Reversed
  Replay
}

///|
/// `delta` 是本笔计入的件数，冲销时为负或零。`sent` 是本笔之后的累计已发件数。
#derive(Eq)
pub(all) struct DispatchStep {
  id : String
  kind : Movement
  delta : Int32
  sent : Int32
}

///|
/// `steps` 和输入日志一一对应，包括重复记录。`progress` 是读完全部日志后的出库进度。
#derive(Eq)
pub(all) struct Trace {
  progress : Progress
  steps : Array[DispatchStep]
}

///|
/// `index` 从 0 开始，指向第一笔无效记录。订单本身出错时为 `None`。
/// 出现错误时整次计算失败，不会把之前几笔的累计数当成最终结果。
#derive(Eq)
pub(all) struct TraceError {
  index : Int32?
  issue : DispatchError
}

///|
/// 给出出错的单号或位置，并说明原因。程序处理时可直接匹配 `DispatchError`。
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
/// 按传入顺序计算一行订单的发货余额。每次传完整日志，函数不保存上次的结果。
/// 同单号重传时，`Lot` 的商品、版本、数量和单位顺序都要和原单一致。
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
/// 在返回最终余额的同时列出每笔变动。用 `steps[i]` 可以查到第 i 笔重传或冲销对累计件数的影响。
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
