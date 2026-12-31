///|
/// 同一笔货的两次核对结果，`previous` 和 `current` 各有自己的原表行号。
/// `state` 取 `resolved`、`introduced`、`pending` 或 `removed`。某一轮没有记录时，对应的一侧为 `None`。
#derive(Eq, ToJson)
pub(all) struct RecountRow {
  state : String
  previous : Check?
  current : Check?
}

///|
/// 只列至少有一轮出过问题的项目。上次多出的货这次没列出时，计入 `removed`。
/// 本轮清单全部相符且 `removed` 为零时，`clear` 才为真。
#derive(Eq, ToJson)
pub(all) struct Recount {
  kind : String
  clear : Bool
  previous_blocked : Int32
  current_blocked : Int32
  resolved : Int32
  introduced : Int32
  pending : Int32
  removed : Int32
  rows : Array[RecountRow]
}

///|
/// Both readings are computed internally with the same baseline. An order
/// identifies a SKU even if a first reading used the wrong revision. Stock
/// counts must instead be keyed by the full SKU, revision and location tuple.
fn compare_readings(first : Review, second : Review) -> Recount {
  fn key(row : Check) -> (String, String, String) {
    if first.kind == "inventory" {
      (row.sku, row.revision, row.location)
    } else {
      (row.sku, "", "")
    }
  }
  let old : Map[(String, String, String), Check] = Map([])
  let new_rows : Map[(String, String, String), Check] = Map([])
  let ids : Array[(String, String, String)] = []
  for row in first.rows {
    let id = key(row)
    old[id] = row
    ids.push(id)
  }
  for row in second.rows {
    let id = key(row)
    new_rows[id] = row
    if !old.contains(id) {
      ids.push(id)
    }
  }
  let rows = []
  let mut resolved = 0
  let mut introduced = 0
  let mut pending = 0
  let mut removed = 0
  for id in ids {
    let previous = old.get(id)
    let current = new_rows.get(id)
    let state = match (previous, current) {
      (Some({ code: "ok", .. }), Some({ code: "ok", .. })) => continue
      (_, None) => {
        removed += 1
        "removed"
      }
      (_, Some({ code: "ok", .. })) => {
        resolved += 1
        "resolved"
      }
      (None, _) | (Some({ code: "ok", .. }), _) => {
        introduced += 1
        "introduced"
      }
      _ => {
        pending += 1
        "pending"
      }
    }
    rows.push({ state, previous, current, })
  }
  {
    kind: first.kind,
    clear: second.clear && removed == 0,
    previous_blocked: first.blocked,
    current_blocked: second.blocked,
    resolved,
    introduced,
    pending,
    removed,
    rows,
  }
}

///|
fn recount(
  first : Result[Review, Array[Diagnostic]],
  second : () -> Result[Review, Array[Diagnostic]],
  previous_role : String,
) -> Result[Recount, Array[Diagnostic]] {
  match first {
    Err(issues) =>
      Err(
        issues.map(d => {
          if d.source == previous_role {
            { ..d, source: "previous_" + previous_role, }
          } else {
            d
          }
        }),
      )
    Ok(a) =>
      match second() {
        Err(issues) => Err(issues)
        Ok(b) => Ok(compare_readings(a, b))
      }
  }
}

///|
/// 固定订单，比较两份完整的待发表。即使实物版本发生变化，也按商品编码找回同一行。
/// 上轮待发表有格式错误时，诊断中的表名为 `previous_staged`。
pub fn recheck_order(
  orders : String,
  previous : String,
  current : String,
) -> Result[Recount, Array[Diagnostic]] {
  recount(
    check_order(orders, previous),
    () => check_order(orders, current),
    "staged",
  )
}

///|
/// 用同一份规格表和账面表，对照同一盘点时点的两次实盘。按商品、版本和库位匹配。
/// 上轮实盘表有格式错误时，诊断中的表名为 `previous_counted`。
pub fn recheck_inventory(
  catalog : String,
  book : String,
  previous : String,
  current : String,
) -> Result[Recount, Array[Diagnostic]] {
  recount(
    check_inventory(catalog, book, previous),
    () => check_inventory(catalog, book, current),
    "counted",
  )
}
