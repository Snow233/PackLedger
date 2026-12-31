///|
priv suberror InputError {
  Field(String, String, String)
}

///|
fn required(row : Map[String, Json], key : String) -> Json raise InputError {
  match row.get(key) {
    Some(v) => v
    None => raise Field(key, "missing", "请补上字段 \{key}")
  }
}

///|
fn label(row : Map[String, Json], key : String) -> String raise InputError {
  guard required(row, key) is String(s) else {
    raise Field(key, "type", "\{key} 的值要用双引号括起来")
  }
  s
}

///|
/// Check the original token, never a rounded numeric approximation.
fn integer(
  row : Map[String, Json],
  key : String,
  minimum : Int32,
) -> Int32 raise InputError {
  guard required(row, key) is Number(_, repr=Some(s)) else {
    raise Field(key, "type", "\{key} 要填整数，数字外不要加引号")
  }
  if s.contains(".") || s.contains("e") || s.contains("E") {
    raise Field(
      key, "type", "请直接写整数，如 10。不要带小数点或指数",
    )
  }
  let n = @string.parse_int(s, radix=10) catch {
    _ =>
      raise Field(
        key, "range", "这个数超出 32 位整数范围，最大可填 2147483647",
      )
  }
  if n < minimum {
    raise Field(key, "range", "\{key} 至少要填 \{minimum}")
  }
  n
}

///|
fn decode(row : Map[String, Json]) -> @packledger.Change raise InputError {
  for key in row.keys() {
    match key {
      "sku" | "cases" | "old" | "inner" | "boxes" | "keep" | "policy" => ()
      _ =>
        raise Field(
          key, "unknown", "请检查字段名的拼写，删去模板以外的字段",
        )
    }
  }
  let sku = label(row, "sku")
  let count = integer(row, "cases", 0)
  let old = integer(row, "old", 1)
  let inner = integer(row, "inner", 1)
  let boxes = integer(row, "boxes", 1)
  let keep : @packledger.Invariant = match label(row, "keep") {
    "cases" => KeepCount("箱")
    "pieces" => KeepPieces
    _ =>
      raise Field(
        "keep", "choice", "保留箱数填 cases，保留件数填 pieces",
      )
  }
  let policy : @packledger.Policy = match label(row, "policy") {
    "whole" => WholeOnly
    "loose" => AllowLoose
    _ =>
      raise Field(
        "policy", "choice", "只发整箱填 whole，允许拆包填 loose",
      )
  }
  {
    previous: { sku, revision: "r1", layers: [{ unit: "箱", count: old, }], },
    target: {
      sku,
      revision: "r2",
      layers: [{ unit: "盒", count: inner, }, { unit: "箱", count: boxes, }],
    },
    order: { sku, revision: "r1", amounts: [{ unit: "箱", count, }], },
    instructions: [keep],
    ship_unit: "箱",
    policy,
  }
}

///|
fn quantity(q : @packledger.Quantity) -> Json {
  { "unit": @json.to_json(q.unit), "count": @json.to_json(q.count) }
}

///|
fn evaluate(item : Json) -> Result[Json, Json] {
  guard item is Object(row) else {
    return Err({
      "code": "type",
      "field": "$",
      "reason": "数组里的每一项都要写成一个订单对象",
    })
  }
  let change = decode(row) catch {
    Field(key, code, reason) =>
      return Err({
        "code": @json.to_json(code),
        "field": @json.to_json(key),
        "reason": @json.to_json(reason),
      })
  }
  match @packledger.plan(change) {
    Ok(p) =>
      Ok({
        "before": @json.to_json(p.before),
        "after": @json.to_json(p.after),
        "delta": @json.to_json(p.delta),
        "kept": quantity(p.kept),
        "piecesPerCase": @json.to_json(p.ship_factor),
        "proposal": @json.to_json(p.proposal.amounts.map(quantity)),
      })
    Err(issue) => {
      let reason = @json.to_json(issue.explain())
      match issue {
        SplitRequired(_, rem, gap) =>
          Err({
            "code": "split_required",
            "field": "policy",
            "reason": reason,
            "remainder": @json.to_json(rem),
            "shortfall": @json.to_json(gap),
          })
        InvalidName(_) =>
          Err({ "code": "invalid_sku", "field": "sku", "reason": reason })
        Overflow(_) =>
          Err({ "code": "overflow", "field": "$", "reason": reason })
        _ => Err({ "code": "invalid_change", "field": "$", "reason": reason })
      }
    }
  }
}

///|
fn failure(code : String, reason : String) -> (Json, Int32) {
  (
    {
      "error": { "code": @json.to_json(code), "reason": @json.to_json(reason) },
    },
    2,
  )
}

///|
fn batch(input : String) -> (Json, Int32) {
  let doc = @json.parse(
    input[:],
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    e => return failure("invalid_json", e.to_string())
  }
  guard doc is Array(items) && !items.is_empty() else {
    return failure(
      "invalid_batch", "请用 JSON 数组传入至少一笔订单",
    )
  }
  let rows : Array[Json] = []
  let mut blocked = 0
  for i, item in items {
    let sku : Json = match item {
      Object(row) =>
        match row.get("sku") {
          Some(String(s)) => @json.to_json(s)
          _ => @json.null
        }
      _ => @json.null
    }
    let index = @json.to_json(i + 1)
    match evaluate(item) {
      Ok(plan) =>
        rows.push({ "row": index, "sku": sku, "ok": true, "plan": plan })
      Err(error) => {
        blocked += 1
        rows.push({ "row": index, "sku": sku, "ok": false, "error": error })
      }
    }
  }
  (
    {
      "accepted": @json.to_json(items.length() - blocked),
      "blocked": @json.to_json(blocked),
      "rows": @json.to_json(rows),
    },
    if blocked == 0 {
      0
    } else {
      1
    },
  )
}

///|
/// Only the Node entry point needs a platform adapter for file descriptors.
#cfg(target="js")
extern "js" fn read_input(path : String) -> String =
  #| (path) => {
  #|   try {
  #|     const fs = process.getBuiltinModule("fs");
  #|     const bytes = fs.readFileSync(path === "-" ? 0 : path);
  #|     return new TextDecoder("utf-8", {fatal:true}).decode(bytes);
  #|   } catch { return "\0"; }
  #| }

///|
/// Let Node drain a piped stdout before termination.
#cfg(target="js")
extern "js" fn finish(status : Int32) -> Unit =
  #| (status) => { process.exitCode = status; }

///|
#cfg(not(target="js"))
fn finish(status : Int32) -> Unit {
  if status != 0 {
    @env.exit(status)
  }
}

///|
#cfg(target="js")
fn run(args : Array[String]) -> (Json, Int32) {
  match args {
    [_, _, "-"] | [_, _, "--file", _] => {
      let input = read_input(args[args.length() - 1])
      if input == "\u0000" {
        failure(
          "input", "读不到订单。请检查路径、读取权限和 UTF-8 编码",
        )
      } else {
        batch(input)
      }
    }
    [_, _, input] => batch(input)
    _ =>
      failure(
        "usage", "直接传 JSON 数组，用 - 读标准输入，或用 --file 指定文件路径",
      )
  }
}

///|
#cfg(not(target="js"))
fn run(args : Array[String]) -> (Json, Int32) {
  match args {
    [_, input] => batch(input)
    _ =>
      failure(
        "usage", "请把整批订单写成一个 JSON 数组，作为唯一参数传入",
      )
  }
}

///|
fn main {
  let (doc, status) = run(@env.args())
  println(doc.stringify())
  finish(status)
}
