///|
/// One issue across two readings of the same order or stock book. Each side
/// retains its own physical line references. A missing side is never zero.
/// State is "resolved", "introduced", "pending", or "removed".
#derive(Eq, ToJson)
pub(all) struct RecountRow {
  state : String
  previous : Check?
  current : Check?
}

///|
/// Only issues from either reading are included, in first-seen order.
/// An unlisted item that disappears between counts is not proven resolved.
/// Thus clear requires a clean current reading AND no removed rows.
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
/// Recheck the same order against two complete staged manifests. A malformed
/// first manifest is diagnosed as "previous_staged" before reading the second.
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
/// Compare two counts with one shared catalog and stock book. Use the same
/// inventory cut-off for both. "previous_counted" identifies the first sheet.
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
