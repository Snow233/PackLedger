///|
priv enum Problem {
  Choice(String)
  Order(@packledger.Issue)
}

///|
/// Command-line adapter for a two-tier shipment with optional inner boxes.
fn decide(
  count : Int32,
  old_size : Int32,
  inner : Int32,
  boxes : Int32,
  invariant : String,
  policy : String,
) -> Result[@packledger.Plan, Problem] {
  let instructions : Array[@packledger.Invariant] = match invariant {
    "cases" => [KeepCount("箱")]
    "pieces" => [KeepPieces]
    _ =>
      return Err(
        Choice(
          "第 5 个参数填 cases 或 pieces，分别保留箱数或件数",
        ),
      )
  }
  let mode : @packledger.Policy = match policy {
    "whole" => WholeOnly
    "loose" => AllowLoose
    _ =>
      return Err(
        Choice(
          "第 6 个参数填 whole 或 loose，分别表示只发整箱或允许拆包",
        ),
      )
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
    Err(e) => Err(Order(e))
  }
}

///|
/// Format without exiting so callers can distinguish bad arguments from an
/// order which is valid but needs the customer to decide.
fn render(result : Result[@packledger.Plan, Problem]) -> (String, Int32) {
  match result {
    Err(Choice(message)) => (message, 2)
    Err(Order(issue)) => (issue.explain(), 1)
    Ok(p) => {
      let qty = p.kept.count
      let label = if p.kept.unit == "piece" { "件" } else { p.kept.unit }
      let parts : Array[String] = []
      for item in p.proposal.amounts {
        let unit = if item.unit == "piece" { "件" } else { item.unit }
        parts.push("\{item.count} \{unit}")
      }
      let change = if p.delta > 0 {
        "比原单多 \{p.delta} 件"
      } else if p.delta < 0 {
        "比原单少 \{-p.delta} 件"
      } else {
        "件数不变"
      }
      let text = [
        "按 \{qty} \{label}发货，每箱 \{p.ship_factor} 件",
        "原单 \{p.before} 件，应发 \{p.after} 件，\{change}",
        "分装  " + parts.join(" + "),
      ].join("\n")
      (text, 0)
    }
  }
}

///|
fn usage() -> String {
  [
    "moon run cmd/main -- 原箱数 原每箱件数 新每盒件数 新每箱盒数 cases|pieces whole|loose",
    "第 5 个参数决定保留哪个数。cases 按箱数，pieces 按件数。\n第 6 个参数决定怎么装。whole 只发整箱，loose 可以拆包。",
    "试算 200 件，允许拆包", "  moon run cmd/main -- 20 10 3 4 pieces loose",
    "退出码  0 算出方案  1 无法按要求装箱  2 参数有误",
  ].join("\n")
}

///|
fn command(args : Array[String]) -> (String, Int32) {
  match args {
    [_] | [] => {
      let (a, _) = render(decide(20, 10, 3, 4, "cases", "whole"))
      let (b, _) = render(decide(20, 10, 3, 4, "pieces", "loose"))
      let (c, _) = render(decide(20, 10, 3, 4, "pieces", "whole"))
      let text = [
        "原单 20 箱，每箱 10 件。新包装每盒 3 件，每箱 4 盒。\n",
        "保留箱数", a, "\n保留件数，允许拆包", b, "\n保留件数，只收整箱",
        c,
      ].join("\n")
      (text, 0)
    }
    [_, "--help"] => (usage(), 0)
    [_, n, old, inner, boxes, invariant, policy] => {
      let fields = [
        "原箱数", "原每箱件数", "新每盒件数", "新每箱盒数",
      ]
      let values : Array[Int32] = []
      for i, raw in [n, old, inner, boxes] {
        let minimum = if i == 0 { 0 } else { 1 }
        let message = fields[i] +
          "请填 \{minimum} 到 2147483647 之间的整数"
        for ch in raw {
          if ch < '0' || ch > '9' {
            return (message, 2)
          }
        }
        let value = @string.parse_int(raw, radix=10) catch {
          _ => return (message, 2)
        }
        values.push(value)
      }
      render(
        decide(values[0], values[1], values[2], values[3], invariant, policy),
      )
    }
    _ => (usage(), 2)
  }
}

///|
fn main {
  let (text, status) = command(cli_args())
  println(text)
  if status != 0 {
    @env.exit(status)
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
