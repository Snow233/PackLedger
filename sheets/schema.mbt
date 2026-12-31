///|
let order_fields : ReadOnlyArray[String] = [
  "sku", "from", "to", "cases", "old", "inner", "boxes", "keep", "policy",
]

///|
let staged_fields : ReadOnlyArray[String] = [
  "sku", "revision", "cases", "boxes", "pieces",
]

///|
fn change(row : Record) -> @packledger.Change raise Invalid {
  let sku = row.name("sku")
  let from = row.name("from")
  let target = row.name("to")
  let count = row.number("cases")
  let old = row.number("old", min=1)
  let inner = row.number("inner", min=1)
  let outer = row.number("boxes", min=1)
  let keep : @packledger.Invariant = match row.raw("keep") {
    "cases" => KeepCount("箱")
    "pieces" => KeepPieces
    _ =>
      raise row.problem(
        "keep", "invalid_keep", "箱数不变填 cases，总件数不变填 pieces",
      )
  }
  let policy : @packledger.Policy = match row.raw("policy") {
    "whole" => WholeOnly
    "loose" => AllowLoose
    _ =>
      raise row.problem(
        "policy", "invalid_policy", "只收整箱填 whole，可以拆包填 loose",
      )
  }
  {
    previous: { sku, revision: from, layers: [{ unit: "箱", count: old, }], },
    target: {
      sku,
      revision: target,
      layers: [{ unit: "盒", count: inner, }, { unit: "箱", count: outer, }],
    },
    order: { sku, revision: from, amounts: [{ unit: "箱", count, }], },
    instructions: [keep],
    ship_unit: "箱",
    policy,
  }
}

///|
fn lot(row : Record) -> @packledger.Lot raise Invalid {
  let sku = row.name("sku")
  let revision = row.name("revision")
  let cases = row.number("cases")
  let boxes = row.number("boxes")
  let pieces = row.number("pieces")
  {
    sku,
    revision,
    amounts: [
      { unit: "箱", count: cases, },
      { unit: "盒", count: boxes, },
      { unit: "piece", count: pieces, },
    ],
  }
}

///|
fn describe(lot : @packledger.Lot) -> String {
  let parts = []
  for q in lot.amounts {
    if q.count != 0 {
      let unit = if q.unit == "piece" { "件" } else { q.unit }
      parts.push("\{q.count} \{unit}")
    }
  }
  if parts.is_empty() {
    "0 件"
  } else {
    parts.join(" + ")
  }
}

///|
/// Keep all contributing line numbers, including repeated identifiers.
#derive(Eq, ToJson)
pub(all) struct Reference {
  source : String
  line : Int32
}

///|
fn[K : Eq + Hash, T] group(
  rows : Array[Located[T]],
  key : (T) -> K,
) -> Map[K, Array[Located[T]]] {
  let map : Map[K, Array[Located[T]]] = Map([])
  for row in rows {
    let id = key(row.value)
    match map.get(id) {
      Some(bucket) => bucket.push(row)
      None => map[id] = [row]
    }
  }
  map
}

///|
fn[T] refs(source : String, rows : Array[Located[T]]) -> Array[Reference] {
  rows.map(row => { source, line: row.line, })
}

///|
/// A data row or an explicit header must always be supplied. For orders
/// an empty manifest is meaningful, but an empty order is not.
fn need_rows(source : String, message : String) -> Diagnostic {
  { source, line: 1, column: 1, field: "", code: "no_rows", message, }
}
