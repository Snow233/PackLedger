///|
let event_fields : ReadOnlyArray[String] = [
  "action", "id", "sku", "revision", "cases", "boxes", "pieces",
]

///|
/// A single event in source order. Action is "send" or "void"; effect is
/// "shipped", "reversed" or "replay". The latter always has a zero delta.
#derive(Eq, ToJson)
pub(all) struct Ticket {
  line : Int32
  id : String
  action : String
  effect : String
  packing : String
  delta : Int32
  sent : Int32
}

///|
/// Complete history for one order row. Remaining and excess are distinct
/// non-negative quantities. Outstanding only describes undelivered goods.
#derive(Eq, ToJson)
pub(all) struct Journal {
  sku : String
  revision : String
  clear : Bool
  expected : Int32
  sent : Int32
  remaining : Int32
  excess : Int32
  outstanding : String
  active : Array[String]
  voided : Array[String]
  replays : Int32
  steps : Array[Ticket]
}

///|
fn event(row : Record) -> @packledger.Dispatch raise Invalid {
  let id = row.name("id")
  match row.raw("action") {
    "send" => Send(id, lot(row))
    "void" => {
      for key in staged_fields {
        if !row.raw(key).is_empty() {
          raise row.problem(
            key, "void_payload", "冲销时只填 void 和原单号，其余格子留空，别填 0",
          )
        }
      }
      Void(id)
    }
    _ =>
      raise row.problem(
        "action", "invalid_action", "登记发货用 send，冲销整笔用 void",
      )
  }
}

///|
fn[T] locate(
  row : Located[T],
  source : String,
  field : String,
  code : String,
  message : String,
) -> Diagnostic {
  let column = if row.columns.get(field) is Some(i) { i + 1 } else { 1 }
  { source, line: row.line, column, field, code, message, }
}

///|
fn event_failure(
  e : @packledger.TraceError,
  order : Located[@packledger.Change],
  log : Array[Located[@packledger.Dispatch]],
) -> Diagnostic {
  let message = e.issue.explain()
  guard e.index is Some(i) else {
    let (field, code) = match e.issue {
      BadOrder(SplitRequired(_, _, _)) => ("policy", "split")
      BadOrder(RevisedInPlace(_)) => ("to", "revision_reused")
      _ => ("", "invalid_order")
    }
    return locate(order, "orders", field, code, message)
  }
  let (field, code) = match e.issue {
    InvalidId(_) => ("id", "invalid_id")
    ConflictingRecord(_) => ("id", "conflict")
    UnknownRecord(_) => ("id", "unknown_record")
    BadLot(_, SkuMismatch(_, _)) => ("sku", "sku")
    BadLot(_, RevisionMismatch(_, _)) => ("revision", "revision")
    BadLot(_, _) => ("", "invalid_lot")
    BadUnit(_, unit) =>
      (if unit == "piece" { "pieces" } else { "boxes" }, "packaging")
    RunningTotalOverflow(_) => ("", "overflow")
    BadOrder(_) => ("", "invalid_order")
  }
  locate(log[i], "events", field, code, message)
}

///|
/// Replay one order row and any number of events. Exact retries are visible;
/// conflicting IDs, invalid shipments and unknown reversals return the actual
/// source line and no partial running balance.
pub fn check_dispatch(
  orders : String,
  events : String,
) -> Result[Journal, Array[Diagnostic]] {
  let issues = []
  let requests = read(orders, "orders", order_fields, change, issues)
  let log = read(events, "events", event_fields, event, issues)
  if !issues.is_empty() {
    return Err(issues)
  }
  guard requests is [order] else {
    if requests.is_empty() {
      return Err([
        need_rows(
          "orders", "缺少订单，请在表头下填一行商品和包装信息",
        ),
      ])
    }
    return Err([
      locate(
        requests[1],
        "orders",
        "sku",
        "multiple_orders",
        "这份日志只能核对一行订单。请把其他订单和对应的日志分开",
      ),
    ])
  }
  let trace = match
    @packledger.dispatch_trace(order.value, log.map(r => r.value)) {
    Err(e) => return Err([event_failure(e, order, log)])
    Ok(t) => t
  }
  let p = trace.progress
  let steps : Array[Ticket] = []
  for i, step in trace.steps {
    let row = log[i]
    let (action, packing) = match row.value {
      Send(_, lot) => ("send", describe(lot))
      Void(_) => ("void", "")
    }
    let effect = match step.kind {
      Shipped => "shipped"
      Reversed => "reversed"
      Replay => "replay"
    }
    steps.push({
      line: row.line,
      id: step.id,
      action,
      effect,
      packing,
      delta: step.delta,
      sent: step.sent,
    })
  }
  Ok({
    sku: order.value.target.sku,
    revision: order.value.target.revision,
    clear: p.excess == 0 && p.remaining == 0,
    expected: p.expected.after,
    sent: p.sent,
    remaining: p.remaining,
    excess: p.excess,
    outstanding: describe(p.outstanding),
    active: p.active,
    voided: p.voided,
    replays: p.ignored_replays.length(),
    steps,
  })
}
