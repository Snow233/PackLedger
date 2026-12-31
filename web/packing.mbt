///|
/// A short, unit-aware projection for the user interface. The client
/// renders these counts directly and never parses a translated label.
#derive(ToJson)
priv struct Pack {
  label : String
  cases : Int32
  boxes : Int32
  pieces : Int32
}

///|
fn packing(lot : @packledger.Lot) -> Pack {
  let mut cases = 0
  let mut boxes = 0
  let mut pieces = 0
  let parts : Array[String] = []
  for q in lot.amounts {
    let unit = if q.unit == "piece" { "件" } else { q.unit }
    parts.push("\{q.count} \{unit}")
    match q.unit {
      "箱" => cases = q.count
      "盒" => boxes = q.count
      _ => pieces = q.count
    }
  }
  { label: parts.join(" + "), cases, boxes, pieces, }
}

///|
fn spec_for(
  sku : String,
  revision : String,
  inner : Int32,
  outer : Int32,
) -> @packledger.Spec {
  {
    sku,
    revision,
    layers: [{ unit: "盒", count: inner, }, { unit: "箱", count: outer, }],
  }
}

///|
fn remedy(t : @packledger.TopUp) -> Json {
  {
    "unit": @json.to_json(t.extra.unit),
    "add": @json.to_json(t.extra.count),
    "limit": @json.to_json(t.new_limit),
    "pack": @json.to_json(packing(t.replacement)),
  }
}

///|
/// 按整箱、额外内盒和散件上限计算能装下的件数。只有发货条件禁止的单位可忽略对应输入。
#export_name("materials")
pub fn materials(
  total : String,
  inner : String,
  outer : String,
  cases : String,
  boxes : String,
  singles : String,
  mode : String,
) -> String {
  let names = [
    "需求件数", "每盒件数", "每箱盒数", "可用整箱", "可用内盒",
    "散件上限",
  ]
  let values : Array[Int32] = []
  if mode != "cases" && mode != "boxes" && mode != "loose" {
    return problem("请选择是否允许拆到盒或散件")
  }
  for i, raw in [total, inner, outer, cases, boxes, singles] {
    if (i == 4 && mode == "cases") || (i == 5 && mode != "loose") {
      continue
    }
    guard decimal(raw) is Some(n) else {
      return problem(number_hint(names[i], raw, i == 1 || i == 2))
    }
    if n == 0 && (i == 1 || i == 2) {
      return problem(names[i] + "至少填 1")
    }
    values.push(n)
  }
  let spec = spec_for("A", "r2", values[1], values[2])
  let goods : @packledger.Lot = {
    sku: spec.sku,
    revision: spec.revision,
    amounts: [{ unit: "piece", count: values[0], }],
  }
  let amounts : Array[@packledger.Quantity] = [
    { unit: "箱", count: values[3], },
  ]
  if mode != "cases" {
    amounts.push({ unit: "盒", count: values[4], })
  }
  if mode == "loose" {
    amounts.push({ unit: "piece", count: values[5], })
  }
  let limits : @packledger.Lot = { ..goods, amounts, }
  let result : Json = match @packledger.material_plan(spec, goods, limits) {
    Err(InvalidGoods(e)) | Err(InvalidLimits(e)) => return problem(e.explain())
    Err(Unassigned(_, _)) =>
      return problem("现有包装装不完，请检查各项可用数量")
    Ok(p) =>
      {
        "total": @json.to_json(p.requested),
        "size": @json.to_json(values[1] * values[2]),
        "assigned": @json.to_json(p.requested - p.unassigned),
        "remaining": @json.to_json(p.unassigned),
        "pack": @json.to_json(packing(p.allocated)),
        "alternatives": @json.to_json(p.alternatives.map(remedy)),
      }
  }
  result.stringify()
}
