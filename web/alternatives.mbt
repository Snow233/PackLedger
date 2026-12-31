///|
/// Whole-carton candidates are previews. Only an exact choice can be carried
/// back into the calculator without editing the quantity requested.
fn option_json(candidate : @options.Candidate) -> Json {
  let decision = match candidate.decision {
    Exact => "exact"
    Confirm => "confirm"
    OutsideTolerance => "outside"
  }
  {
    "packs": @json.to_json(candidate.packs),
    "pieces": @json.to_json(candidate.pieces),
    "delta": @json.to_json(candidate.delta),
    "decision": @json.to_json(decision),
  }
}

///|
/// `rows` 是 JSON 数组，每种箱规用一对字符串表示每盒件数和每箱盒数。
/// 最多比较六种。方案编号仅供试算，创建订单时另填商品编码和实际包装版本。
#export_name("alternatives")
pub fn alternatives(
  count : String,
  original : String,
  rows : String,
  short : String,
  extra : String,
) -> String {
  guard decimal(count) is Some(cases) &&
    decimal(original) is Some(old) &&
    old > 0 else {
    return problem("请先填原单箱数和原来每箱的件数")
  }
  guard decimal(short) is Some(minus) && decimal(extra) is Some(plus) else {
    return problem(
      "少发和多发上限都填整数，范围是 0 到 2147483647",
    )
  }
  let doc = @json.parse(rows[:]) catch {
    _ => return problem("读不出这组包装规格，请重新填写")
  }
  guard doc is Array(pairs) && pairs.length() >= 1 && pairs.length() <= 6 else {
    return problem("一次可以比较 1 到 6 种箱规")
  }
  let targets : Array[@packledger.Spec] = []
  for i, row in pairs {
    guard row is Array([String(a), String(b)]) &&
      decimal(a) is Some(inner) &&
      inner > 0 &&
      decimal(b) is Some(outer) &&
      outer > 0 else {
      return problem(
        "方案 \{i + 1} 的每盒件数和每箱盒数都要填正整数，最大为 2147483647",
      )
    }
    targets.push(spec_for("A", "option-\{i + 1}", inner, outer))
  }
  let previous : @packledger.Spec = {
    sku: "A",
    revision: "original",
    layers: [{ unit: "箱", count: old, }],
  }
  let order : @packledger.Lot = {
    sku: previous.sku,
    revision: previous.revision,
    amounts: [{ unit: "箱", count: cases, }],
  }
  let report = match
    @options.compare(previous, order, targets, "箱", {
      short: minus,
      extra: plus,
    }) {
    Ok(r) => r
    Err(BadTarget(i, e)) =>
      return problem("方案 \{i + 1} 算不出结果。" + e.explain())
    Err(BadOrder(e)) => return problem(e.explain())
    Err(_) =>
      return problem("请检查各方案的箱规和多发、少发上限")
  }
  let entries : Array[Json] = []
  for item in report.versions {
    entries.push({
      "size": @json.to_json(item.pack_size),
      "choices": @json.to_json(item.choices.map(option_json)),
      "overflowGap": match item.overflow_gap {
        Some(n) => @json.to_json(n)
        None => @json.null
      },
    })
  }
  let result : Json = {
    "requested": @json.to_json(report.requested),
    "versions": @json.to_json(entries),
  }
  result.stringify()
}
