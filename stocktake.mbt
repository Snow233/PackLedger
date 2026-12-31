///|
/// 一次盘点中某个库位的一种商品、一个版本。账面和实盘都用这个类型。
#derive(Eq)
pub(all) struct Bin {
  location : String
  lot : Lot
}

///|
/// `Variance(book, counted, delta)` 里的差额等于实盘减账面。
/// 缺少实盘记录时返回 `Uncounted(book)`，明确填了 0 则按零库存计算。
#derive(Eq)
pub(all) enum Finding {
  Balanced(Int32)
  Variance(Int32, Int32, Int32)
  Uncounted(Int32)
  UnexpectedStock(Int32)
  InvalidLocation
  MissingSpec
  AmbiguousSpec
  DuplicateBook
  DuplicateCount
  InvalidSpec(Issue)
  BadBook(Issue)
  BadCount(Issue)
}

///|
/// 按商品、版本和库位定位的盘点结果。不同库位的盈亏分开列出。
#derive(Eq)
pub(all) struct StockRow {
  sku : String
  revision : String
  location : String
  finding : Finding
}

///|
fn assess(
  location : String,
  definition : Result[Scale, Finding]?,
  records : Array[Lot]?,
  observations : Array[Lot]?,
) -> Finding {
  if !valid_name(location) {
    return InvalidLocation
  }
  let s = match definition {
    None => return MissingSpec
    Some(Err(issue)) => return issue
    Some(Ok(s)) => s
  }
  let expected = match records {
    None => None
    Some([lot]) =>
      match s.sum(lot) {
        Err(e) => return BadBook(e)
        Ok(n) => Some(n)
      }
    _ => return DuplicateBook
  }
  let actual = match observations {
    None => None
    Some([lot]) =>
      match s.sum(lot) {
        Err(e) => return BadCount(e)
        Ok(n) => Some(n)
      }
    _ => return DuplicateCount
  }
  match (expected, actual) {
    (Some(a), Some(b)) =>
      if a == b {
        Balanced(a)
      } else {
        Variance(a, b, b - a)
      }
    (Some(a), None) => Uncounted(a)
    (None, Some(b)) => UnexpectedStock(b)
    (None, None) => MissingSpec
  }
}

///|
/// 比较同一时点的账面与实盘。按账面顺序输出，账外记录按出现顺序附在最后。
/// 只检查两份记录中出现的组合。同一商品、版本在规格表中重复出现会得到 `AmbiguousSpec`。
pub fn stocktake(
  specs : Array[Spec],
  book : Array[Bin],
  counted : Array[Bin],
) -> Array[StockRow] {
  // A revision can appear at thousands of locations. Validate its factors once.
  // More than one definition is ambiguous even if both definitions agree.
  let catalog : Map[(String, String), Result[Scale, Finding]] = Map([])
  for s in specs {
    let key = (s.sku, s.revision)
    if catalog.contains(key) {
      catalog[key] = Err(AmbiguousSpec)
    } else {
      catalog[key] = match scale(s) {
        Ok(compiled) => Ok(compiled)
        Err(issue) => Err(InvalidSpec(issue))
      }
    }
  }
  let expected : Map[(String, String, String), Array[Lot]] = Map([])
  let actual : Map[(String, String, String), Array[Lot]] = Map([])
  let keys : Array[(String, String, String)] = []
  for row in book {
    let key = (row.lot.sku, row.lot.revision, row.location)
    match expected.get(key) {
      Some(group) => group.push(row.lot)
      None => {
        expected[key] = [row.lot]
        keys.push(key)
      }
    }
  }
  for row in counted {
    let key = (row.lot.sku, row.lot.revision, row.location)
    match actual.get(key) {
      Some(group) => group.push(row.lot)
      None => {
        actual[key] = [row.lot]
        if !expected.contains(key) {
          keys.push(key)
        }
      }
    }
  }
  let results : Array[StockRow] = []
  for key in keys {
    let (sku, revision, location) = key
    let finding = assess(
      location,
      catalog.get((sku, revision)),
      expected.get(key),
      actual.get(key),
    )
    results.push({ sku, revision, location, finding, })
  }
  results
}
