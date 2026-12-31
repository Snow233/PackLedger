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
    _ => return Err(Choice("保留量请选择 cases 或 pieces"))
  }
  let mode : @packledger.Policy = match policy {
    "whole" => WholeOnly
    "loose" => AllowLoose
    _ => return Err(Choice("拆包规则请选择 whole 或 loose"))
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
    Err(Order(issue)) => ("待确认  " + issue.explain(), 1)
    Ok(p) => {
      let qty = p.kept.count
      let label = if p.kept.unit == "piece" { "件" } else { p.kept.unit }
      let parts : Array[String] = []
      for item in p.proposal.amounts {
        let unit = if item.unit == "piece" { "件" } else { item.unit }
        parts.push("\{item.count} \{unit}")
      }
      let text = [
        "保留 \{qty} \{label}  |  新箱规 \{p.ship_factor} 件/箱",
        "原单 \{p.before} 件  |  应发 \{p.after} 件  |  变动 \{p.delta} 件",
        "装箱方案  " + parts.join(" + "),
      ].join("\n")
      (text, 0)
    }
  }
}

///|
fn usage() -> String {
  [
    "moon run cmd/main -- 原箱数 原每箱件数 新每盒件数 新每箱盒数 cases|pieces whole|loose",
    "cases 保留箱数，pieces 保留件数。whole 只发整箱，loose 允许拆包。",
    "例如  moon run cmd/main -- 20 10 3 4 pieces loose", "退出码  0 成功  1 订单待确认  2 参数错误",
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
        "样例  A  |  箱数不变", a, "\n样例  B  |  总件数不变，允许拆包",
        b, "\n样例  C  |  总件数不变，只发整箱", c,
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
        let message = fields[i] + "须为 0 至 2147483647 的十进制整数"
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
