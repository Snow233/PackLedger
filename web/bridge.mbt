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
      let parts : Array[String] = []
      for q in p.proposal.amounts {
        let unit = if q.unit == "piece" { "件" } else { q.unit }
        parts.push("\{q.count} \{unit}")
      }
      {
        "after": @json.to_json(p.after),
        "delta": @json.to_json(p.delta),
        "packed": @json.to_json(parts.join(" + ")),
        "stagedDelta": @json.to_json(staged - p.after),
      }
    }
  }
}

///|
/// Evaluate three mutually exclusive policies without committing any of them.
/// Only the staged quantity is compared. A piece count cannot prove packing.
#export_name("compare")
pub fn compare(
  count : String,
  original : String,
  inner : String,
  per_case : String,
  staged : String,
) -> String {
  let names = [
    "原箱数", "原每箱件数", "新每盒件数", "新每箱盒数", "待发件数",
  ]
  let values : Array[Int32] = []
  for i, raw in [count, original, inner, per_case, staged] {
    guard decimal(raw) is Some(n) else {
      return problem(names[i] + "须为 0 到 2147483647 的整数")
    }
    if n == 0 && i >= 1 && i <= 3 {
      return problem(names[i] + "必须大于零")
    }
    values.push(n)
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
