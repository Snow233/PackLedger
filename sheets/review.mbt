///|
/// One independent check. Missing or uninterpretable quantities stay absent,
/// never zero. Delta is actual minus expected. The optional before value
/// describes the original order, not the warehouse balance. For a staged
/// manifest, revision is the unique order target and observed_revision is
/// the unique staged version. Neither is inferred from the other.
#derive(Eq, ToJson)
pub(all) struct Check {
  sku : String
  revision : String
  observed_revision : String
  location : String
  code : String
  title : String
  detail : String
  before : Int32?
  expected : Int32?
  actual : Int32?
  delta : Int32?
  proposed : String
  observed : String
  refs : Array[Reference]
}

///|
/// A sheet-level review. Only a non-empty set of exclusively "ok" rows clears.
#derive(Eq, ToJson)
pub(all) struct Review {
  kind : String
  clear : Bool
  matched : Int32
  blocked : Int32
  rows : Array[Check]
}

///|
fn review(kind : String, rows : Array[Check]) -> Review {
  let mut matched = 0
  for row in rows {
    if row.code == "ok" {
      matched += 1
    }
  }
  let blocked = rows.length() - matched
  { kind, clear: blocked == 0 && matched > 0, matched, blocked, rows, }
}

///|
fn check_row(
  sku : String,
  revision : String,
  observed_revision : String,
  location : String,
  observed : String,
  refs : Array[Reference],
) -> Check {
  {
    sku,
    revision,
    observed_revision,
    location,
    observed,
    refs,
    code: "unknown",
    title: "待复核",
    detail: "",
    before: None,
    expected: None,
    actual: None,
    delta: None,
    proposed: "",
  }
}

///|
fn Check::finding(
  self : Check,
  code : String,
  title : String,
  detail : String,
) -> Check {
  { ..self, code, title, detail, }
}

///|
fn Check::quantities(self : Check, expected : Int32, actual : Int32) -> Check {
  {
    ..self,
    expected: Some(expected),
    actual: Some(actual),
    delta: Some(actual - expected),
  }
}

///|
fn Check::planned(self : Check, p : @packledger.Plan) -> Check {
  {
    ..self,
    before: Some(p.before),
    expected: Some(p.after),
    proposed: describe(p.proposal),
  }
}

///|
fn order_check(
  item : @packledger.Review,
  orders : Array[Located[@packledger.Change]],
  staged : Array[Located[@packledger.Lot]],
) -> Check {
  let revision = match orders {
    [order] => order.value.target.revision
    _ => ""
  }
  let observed = match staged {
    [row] => describe(row.value)
    _ => ""
  }
  let links = refs("orders", orders)
  links.append(refs("staged", staged))
  let observed_revision = if staged is [lot] { lot.value.revision } else { "" }
  let base = check_row(
    item.sku,
    revision,
    observed_revision,
    "",
    observed,
    links,
  )
  match item.outcome {
    Matched(p) =>
      base
      .planned(p)
      .quantities(p.after, p.after)
      .finding("ok", "相符", "数量、版本和包装符合要求")
    Difference(p, actual, gap) => {
      let row = base.planned(p).quantities(p.after, actual)
      if gap < 0 {
        row.finding(
          "short",
          "少备",
          "少备 \{-gap} 件，请按确认的包装补齐",
        )
      } else {
        row.finding(
          "extra",
          "多备",
          "多备 \{gap} 件，请移出多余货品后复核",
        )
      }
    }
    WrongPackaging(p, unit) => {
      let unit = if unit == "piece" { "散件" } else { unit }
      base
      .planned(p)
      .quantities(p.after, p.after)
      .finding(
        "packaging",
        "包装不符",
        "件数相同，交付条件不允许使用\{unit}，请重新分装",
      )
    }
    MissingShipment(p) =>
      base
      .planned(p)
      .finding(
        "missing", "缺少备货", "没有待发记录，请核实实物后补录",
      )
    UnexpectedShipment =>
      base.finding(
        "unexpected", "单外商品", "原单中没有这件商品，请核对订单归属",
      )
    DuplicateChange =>
      base.finding(
        "duplicate_order", "订单重复", "同一商品有多条订单记录，请先确认是否应当合并",
      )
    DuplicateShipment =>
      base.finding(
        "duplicate_lot", "备货重复", "同一商品有多条待发记录，请排除重复扫码后再合并",
      )
    InvalidChange(issue) => {
      let code = match issue {
        SplitRequired(_, _, _) => "split"
        RevisedInPlace(_) => "revision_reused"
        Overflow(_) => "overflow"
        _ => "invalid_order"
      }
      base.finding(
        code,
        if code == "split" {
          "需要拆包"
        } else {
          "订单待核实"
        },
        issue.explain(),
      )
    }
    InvalidShipment(issue) => {
      let planned = match orders {
        [row] =>
          match @packledger.plan(row.value) {
            Ok(p) => base.planned(p)
            _ => base
          }
        _ => base
      }
      match issue {
        RevisionMismatch(_, _) =>
          planned.finding("revision", "版本不符", issue.explain())
        Overflow(_) =>
          planned.finding("overflow", "数量超限", issue.explain())
        _ => planned.finding("invalid_lot", "备货待核实", issue.explain())
      }
    }
  }
}

///|
/// Reconcile a single multi-SKU order against a physically staged manifest.
/// Input is UTF-8 CSV or pasted TSV with named columns, in any column order.
/// Lexical errors invalidate the whole import; business discrepancies are
/// reported per SKU in order-first then manifest-only order.
pub fn check_order(
  orders : String,
  staged : String,
) -> Result[Review, Array[Diagnostic]] {
  let issues = []
  let requests = read(orders, "orders", order_fields, change, issues)
  let lots = read(staged, "staged", staged_fields, lot, issues)
  if !issues.is_empty() {
    return Err(issues)
  }
  if requests.is_empty() {
    return Err([need_rows("orders", "请提供至少一行订单")])
  }
  let by_order = group(requests, c => c.previous.sku)
  let by_lot = group(lots, lot => lot.sku)
  let outcome = @packledger.reconcile(
    requests.map(r => r.value),
    lots.map(r => r.value),
  )
  let rows = outcome.rows.map(item => {
    order_check(
      item,
      by_order.get_or_default(item.sku, []),
      by_lot.get_or_default(item.sku, []),
    )
  })
  Ok(review("order", rows))
}
