///|
priv suberror InputError {
  Field(String, String, String)
}

///|
fn required(row : Map[String, Json], key : String) -> Json raise InputError {
  match row.get(key) {
    Some(v) => v
    None => raise Field(key, "missing", "缺少必填字段")
  }
}

///|
fn label(row : Map[String, Json], key : String) -> String raise InputError {
  guard required(row, key) is String(s) else {
    raise Field(key, "type", "字段必须为字符串")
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
    raise Field(key, "type", "字段必须为 JSON 整数")
  }
  if s.contains(".") || s.contains("e") || s.contains("E") {
    raise Field(key, "type", "请使用十进制整数，例如 10")
  }
  let n = @string.parse_int(s, radix=10) catch {
    _ => raise Field(key, "range", "整数超出 32 位范围")
  }
  if n < minimum {
    raise Field(key, "range", "最小允许值为 \{minimum}")
  }
  n
}

///|
fn decode(row : Map[String, Json]) -> @packledger.Change raise InputError {
  for key in row.keys() {
    match key {
      "sku" | "cases" | "old" | "inner" | "boxes" | "keep" | "policy" => ()
      _ => raise Field(key, "unknown", "不支持此字段，请核对列名")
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
    _ => raise Field("keep", "choice", "请选择 cases 或 pieces")
  }
  let policy : @packledger.Policy = match label(row, "policy") {
    "whole" => WholeOnly
    "loose" => AllowLoose
    _ => raise Field("policy", "choice", "请选择 whole 或 loose")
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
      "reason": "每行必须为一个对象",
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
    return failure("invalid_batch", "请提供非空的订单数组")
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
        failure("input", "请检查输入路径、读取权限与 UTF-8 编码")
      } else {
        batch(input)
      }
    }
    [_, _, input] => batch(input)
    _ =>
      failure(
        "usage", "请传入一个 JSON 参数、- 或 --file 文件路径",
      )
  }
}

///|
#cfg(not(target="js"))
fn run(args : Array[String]) -> (Json, Int32) {
  match args {
    [_, input] => batch(input)
    _ => failure("usage", "请传入一个 JSON 数组参数")
  }
}

///|
fn main {
  let (doc, status) = run(@env.args())
  println(doc.stringify())
  finish(status)
}
