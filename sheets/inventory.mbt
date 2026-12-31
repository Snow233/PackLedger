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
      .finding("ok", "账实相符", "账面和实盘都是 \{n} 件。")
    Variance(a, b, d) => {
      let row = base.quantities(a, b)
      if d < 0 {
        row.finding(
          "short",
          "盘亏",
          "比账上少 \{-d} 件。请复点这个库位，再查出入库记录。",
        )
      } else {
        row.finding(
          "extra",
          "盘盈",
          "比账上多 \{d} 件。请查库位和包装版本有没有记错。",
        )
      }
    }
    Uncounted(n) => {
      let row : Check = { ..base, expected: Some(n), }
      row.finding(
        "uncounted",
        "未盘点",
        "账上有 \{n} 件，实盘表里缺这一行。请到这个库位补点。",
      )
    }
    UnexpectedStock(n) => {
      let row : Check = { ..base, actual: Some(n), }
      row.finding(
        "unexpected",
        "账外记录",
        "实盘记了 \{n} 件，账上查不到这笔货。请核对库位、版本和入库单。",
      )
    }
    InvalidLocation =>
      base.finding(
        "location", "库位无效", "请填写库位，首尾不要留空格。",
      )
    MissingSpec =>
      base.finding(
        "no_spec", "缺少箱规", "规格表里缺这个版本。请补上每盒件数和每箱盒数。",
      )
    AmbiguousSpec =>
      base.finding(
        "duplicate_spec", "箱规重复", "同一商品的这个版本有多条规格。请对照标出的两行，查清后只留一条。",
      )
    DuplicateBook =>
      base.finding(
        "duplicate_book", "账面重复", "这笔货在同一库位记了多次。请查账面表里的重复行。",
      )
    DuplicateCount =>
      base.finding(
        "duplicate_count", "实盘重复", "同一库位有多条实盘记录。请查有没有重复点货。",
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
    return Err([
      need_rows(
        "book", "账面表和实盘表都只有表头。至少要有一张表填了数据。",
      ),
    ])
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
