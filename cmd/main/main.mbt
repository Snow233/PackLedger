///|
/// Command-line adapter for a two-tier shipment with optional inner boxes.
fn decide(
  count : Int32,
  old_size : Int32,
  inner : Int32,
  boxes : Int32,
  invariant : String,
  policy : String,
) -> Result[@packledger.Plan, String] {
  let instructions : Array[@packledger.Invariant] = match invariant {
    "cases" => [KeepCount("箱")]
    "pieces" => [KeepPieces]
    _ => return Err("保留量请选择 cases 或 pieces")
  }
  let mode : @packledger.Policy = match policy {
    "whole" => WholeOnly
    "loose" => AllowLoose
    _ => return Err("拆包规则请选择 whole 或 loose")
  }
  let target : @packledger.Spec = {
    sku: "A",
    revision: "r2",
    layers: [{ unit: "盒", count: inner, }, { unit: "箱", count: boxes, }],
  }
  let change : @packledger.Change = {
    previous: {
      sku: "A",
      revision: "r1",
      layers: [{ unit: "箱", count: old_size, }],
    },
    target,
    order: { sku: "A", revision: "r1", amounts: [{ unit: "箱", count, }], },
    instructions,
    ship_unit: "箱",
    policy: mode,
  }
  match @packledger.plan(change) {
    Ok(plan) => Ok(plan)
    Err(e) => Err(e.explain())
  }
}

///|
fn show_plan(result : Result[@packledger.Plan, String]) -> Bool {
  match result {
    Err(reason) => {
      println("待确认  " + reason)
      false
    }
    Ok(p) => {
      let qty = p.kept.count
      let label = if p.kept.unit == "piece" { "件" } else { p.kept.unit }
      println("保留 \{qty} \{label}  |  新箱规 \{p.ship_factor} 件/箱")
      println(
        "原单 \{p.before} 件  |  应发 \{p.after} 件  |  变动 \{p.delta} 件",
      )
      let parts : Array[String] = []
      for item in p.proposal.amounts {
        let unit = if item.unit == "piece" { "件" } else { item.unit }
        parts.push("\{item.count} \{unit}")
      }
      println("装箱方案  " + parts.join(" + "))
      true
    }
  }
}

///|
fn usage() -> Unit {
  println(
    "moon run cmd/main -- 原箱数 原每箱件数 新每盒件数 新每箱盒数 cases|pieces whole|loose",
  )
  println("例如  moon run cmd/main -- 20 10 3 4 pieces loose")
}

///|
fn integer(s : String) -> Int32 {
  @string.parse_int(s, radix=10) catch {
    _ => {
      println("输入超出范围或并非十进制整数")
      @env.exit(2)
    }
  }
}

///|
fn main {
  match cli_args() {
    [_] | [] => {
      println("样例  A  |  箱数不变")
      ignore(show_plan(decide(20, 10, 3, 4, "cases", "whole")))
      println("\n样例  B  |  总件数不变，允许拆包")
      ignore(show_plan(decide(20, 10, 3, 4, "pieces", "loose")))
      println("\n样例  C  |  总件数不变，只发整箱")
      ignore(show_plan(decide(20, 10, 3, 4, "pieces", "whole")))
    }
    [_, "--help"] => usage()
    [_, n, old, inner, boxes, invariant, policy] => {
      let result = decide(
        integer(n),
        integer(old),
        integer(inner),
        integer(boxes),
        invariant,
        policy,
      )
      if !show_plan(result) {
        @env.exit(1)
      }
    }
    _ => {
      usage()
      @env.exit(2)
    }
  }
}

///|
/// Node passes both its executable and the script name. Keep the script as argv[0].
#cfg(target="js")
fn cli_args() -> Array[String] {
  let args = @env.args().copy()
  if !args.is_empty() {
    ignore(args.remove(0))
  }
  args
}

///|
#cfg(not(target="js"))
fn cli_args() -> Array[String] {
  @env.args()
}
