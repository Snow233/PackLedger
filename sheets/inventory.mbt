///|
let catalog_fields : ReadOnlyArray[String] = [
  "sku", "revision", "inner", "boxes",
]

///|
let bin_fields : ReadOnlyArray[String] = [
  "location", "sku", "revision", "cases", "boxes", "pieces",
]

///|
fn definition(row : Record) -> @packledger.Spec raise Invalid {
  let sku = row.name("sku")
  let revision = row.name("revision")
  let inner = row.number("inner", min=1)
  let boxes = row.number("boxes", min=1)
  {
    sku,
    revision,
    layers: [{ unit: "盒", count: inner, }, { unit: "箱", count: boxes, }],
  }
}

///|
fn bin(row : Record) -> @packledger.Bin raise Invalid {
  let location = row.name("location")
  let lot = lot(row)
  { location, lot, }
}

///|
fn bin_key(value : @packledger.Bin) -> (String, String, String) {
  (value.lot.sku, value.lot.revision, value.location)
}

///|
fn inventory_check(
  finding : @packledger.StockRow,
  specs : Array[Located[@packledger.Spec]],
  book : Array[Located[@packledger.Bin]],
  counted : Array[Located[@packledger.Bin]],
) -> Check {
  let links = refs("book", book)
  links.append(refs("counted", counted))
  // Point to the first conflicting definitions without expanding a whole
  // duplicate catalog into each location's output.
  for i, row in specs {
    if i >= 2 {
      break
    }
    links.push({ source: "catalog", line: row.line, })
  }
  let observed = if counted is [r] { describe(r.value.lot) } else { "" }
  let proposed = if book is [r] { describe(r.value.lot) } else { "" }
  let root = check_row(
    finding.sku,
    finding.revision,
    if counted.is_empty() {
      ""
    } else {
      finding.revision
    },
    finding.location,
    observed,
    links,
  )
  let base : Check = { ..root, proposed, }
  match finding.finding {
    Balanced(n) =>
      base
      .quantities(n, n)
      .finding("ok", "账实相符", "此库位的账面与实盘件数相同")
    Variance(a, b, d) => {
      let row = base.quantities(a, b)
      if d < 0 {
        row.finding(
          "short",
          "盘亏",
          "实盘少 \{-d} 件，请复点并核对出入库记录",
        )
      } else {
        row.finding(
          "extra",
          "盘盈",
          "实盘多 \{d} 件，请核对库位与包装版本",
        )
      }
    }
    Uncounted(n) => {
      let row : Check = { ..base, expected: Some(n), }
      row.finding(
        "uncounted", "未盘点", "缺少实盘记录，不能视为零库存",
      )
    }
    UnexpectedStock(n) => {
      let row : Check = { ..base, actual: Some(n), }
      row.finding(
        "unexpected", "账外记录", "该库位、商品与包装版本的组合没有账面记录",
      )
    }
    InvalidLocation =>
      base.finding("location", "库位无效", "请填入有效库位")
    MissingSpec =>
      base.finding(
        "no_spec", "缺少箱规", "请在规格表补录该商品与版本",
      )
    AmbiguousSpec =>
      base.finding(
        "duplicate_spec", "箱规重复", "同一商品和版本只能有一种定义，请检查冲突行",
      )
    DuplicateBook =>
      base.finding(
        "duplicate_book", "账面重复", "同一库位、商品和版本存在多条账面记录",
      )
    DuplicateCount =>
      base.finding(
        "duplicate_count", "实盘重复", "同一库位、商品和版本存在多条实盘记录",
      )
    InvalidSpec(e) => base.finding("invalid_spec", "箱规无效", e.explain())
    BadBook(e) => base.finding("invalid_book", "账面无效", e.explain())
    BadCount(e) => base.finding("invalid_count", "实盘无效", e.explain())
  }
}

///|
/// Count inventory independently by (SKU, revision, location). A header-only
/// book or count is allowed, but not both. Only observed keys are assessed.
pub fn check_inventory(
  catalog : String,
  book : String,
  counted : String,
) -> Result[Review, Array[Diagnostic]] {
  let issues = []
  let specs = read(catalog, "catalog", catalog_fields, definition, issues)
  let written = read(book, "book", bin_fields, bin, issues)
  let seen = read(counted, "counted", bin_fields, bin, issues)
  if !issues.is_empty() {
    return Err(issues)
  }
  if written.is_empty() && seen.is_empty() {
    return Err([need_rows("book", "账面和实盘不能同时为空")])
  }
  let by_spec = group(specs, s => (s.sku, s.revision))
  let by_book = group(written, bin_key)
  let by_count = group(seen, bin_key)
  let findings = @packledger.stocktake(
    specs.map(r => r.value),
    written.map(r => r.value),
    seen.map(r => r.value),
  )
  let rows = []
  for item in findings {
    let key = (item.sku, item.revision, item.location)
    rows.push(
      inventory_check(
        item,
        by_spec.get_or_default((item.sku, item.revision), []),
        by_book.get_or_default(key, []),
        by_count.get_or_default(key, []),
      ),
    )
  }
  Ok(review("inventory", rows))
}
