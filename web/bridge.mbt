///|
fn number_hint(name : String, text : String, positive : Bool) -> String {
  let low = if positive { 1 } else { 0 }
  if text.is_empty() {
    if positive {
      "请填写\{name}，至少填 1"
    } else {
      "请填写\{name}，数量为零时填 0"
    }
  } else {
    "\{name}只能填 \{low} 到 2147483647 之间的整数"
  }
}

///|
/// Accept decimal text so no JavaScript coercion can turn an empty, fractional
/// or out-of-range input into an apparently valid Int32.
fn decimal(s : String) -> Int32? {
  if s.is_empty() {
    return None
  }
  for ch in s {
    if ch < '0' || ch > '9' {
      return None
    }
  }
  let n = @string.parse_int(s, radix=10) catch { _ => return None }
  Some(n)
}

///|
fn problem(msg : String) -> String {
  let data : Json = { "error": @json.to_json(msg) }
  data.stringify()
}

///|
fn decision(change : @packledger.Change, staged : Int32) -> Json {
  match @packledger.plan(change) {
    Err(SplitRequired(_, rem, gap)) =>
      { "remainder": @json.to_json(rem), "shortfall": @json.to_json(gap) }
    Err(e) => { "error": @json.to_json(e.explain()) }
    Ok(p) => {
      let pack = packing(p.proposal)
      {
        "after": @json.to_json(p.after),
        "delta": @json.to_json(p.delta),
        "packed": @json.to_json(pack.label),
        "pack": @json.to_json(pack),
        "stagedDelta": @json.to_json(staged - p.after),
      }
    }
  }
}

///|
/// 同一份原单分别试算保留箱数、允许拆包和只收整箱三种发法。
/// `staged` 只有件数。检查实际包装时还需要用 `audit` 传入待发表。
#export_name("compare")
pub fn compare(
  count : String,
  original : String,
  inner : String,
  per_case : String,
  staged : String,
) -> String {
  let names = [
    "原单箱数", "原来每箱件数", "每盒件数", "每箱盒数", "已备件数",
  ]
  let values : Array[Int32] = []
  for i, raw in [count, original, inner, per_case, staged] {
    guard decimal(raw) is Some(n) else {
      return problem(number_hint(names[i], raw, i >= 1 && i <= 3))
    }
    if n == 0 && i >= 1 && i <= 3 {
      return problem(names[i] + "至少填 1")
    }
    values.push(n)
  }
  let change : @packledger.Change = {
    previous: {
      sku: "A",
      revision: "r1",
      layers: [{ unit: "箱", count: values[1], }],
    },
    target: spec_for("A", "r2", values[2], values[3]),
    order: {
      sku: "A",
      revision: "r1",
      amounts: [{ unit: "箱", count: values[0], }],
    },
    instructions: [KeepPieces],
    policy: AllowLoose,
    ship_unit: "箱",
  }
  // Keeping pieces with loose units is always feasible for valid scales.
  let base = match @packledger.plan(change) {
    Err(e) => return problem(e.explain())
    Ok(p) => p
  }
  let whole : @packledger.Change = { ..change, policy: WholeOnly, }
  let cases : @packledger.Change = {
    ..whole,
    instructions: [KeepCount("箱")],
  }
  let result : Json = {
    "before": @json.to_json(base.before),
    "size": @json.to_json(base.ship_factor),
    "staged": @json.to_json(values[4]),
    "cases": decision(cases, values[4]),
    "loose": decision(change, values[4]),
    "whole": decision(whole, values[4]),
  }
  result.stringify()
}

///|
/// 用两个固定的出库单号试算两批发货。`void_second` 填 `yes` 会在末尾冲销第二笔，填 `no` 则保留。
#export_name("dispatch")
pub fn dispatch(
  order : String,
  old : String,
  inner : String,
  per_case : String,
  first : String,
  second : String,
  void_second : String,
) -> String {
  let names = [
    "订单箱数", "原每箱件数", "每盒件数", "每箱盒数", "首批箱数",
    "次批箱数",
  ]
  let values : Array[Int32] = []
  for i, raw in [order, old, inner, per_case, first, second] {
    guard decimal(raw) is Some(n) else {
      return problem(number_hint(names[i], raw, i >= 1 && i <= 3))
    }
    if n == 0 && (i == 1 || i == 2 || i == 3) {
      return problem(names[i] + "至少填 1")
    }
    values.push(n)
  }
  guard void_second == "yes" || void_second == "no" else {
    return problem("是否冲销第二批请填 yes 或 no")
  }
  let change : @packledger.Change = {
    previous: {
      sku: "A",
      revision: "r1",
      layers: [{ unit: "箱", count: values[1], }],
    },
    target: {
      sku: "A",
      revision: "r2",
      layers: [
        { unit: "盒", count: values[2], },
        { unit: "箱", count: values[3], },
      ],
    },
    order: {
      sku: "A",
      revision: "r1",
      amounts: [{ unit: "箱", count: values[0], }],
    },
    instructions: [KeepCount("箱")],
    ship_unit: "箱",
    policy: WholeOnly,
  }
  let events : Array[@packledger.Dispatch] = [
    Send("dispatch-1", {
      sku: "A",
      revision: "r2",
      amounts: [{ unit: "箱", count: values[4], }],
    }),
    Send("dispatch-2", {
      sku: "A",
      revision: "r2",
      amounts: [{ unit: "箱", count: values[5], }],
    }),
  ]
  if void_second == "yes" {
    events.push(Void("dispatch-2"))
  }
  match @packledger.dispatch_progress(change, events) {
    Err(e) => return problem(e.explain())
    Ok(p) => {
      let result : Json = {
        "expected": @json.to_json(p.expected.after),
        "sent": @json.to_json(p.sent),
        "remaining": @json.to_json(p.remaining),
        "excess": @json.to_json(p.excess),
        "active": @json.to_json(p.active),
        "voided": @json.to_json(p.voided),
        "ignored": @json.to_json(p.ignored_replays),
      }
      return result.stringify()
    }
  }
}
