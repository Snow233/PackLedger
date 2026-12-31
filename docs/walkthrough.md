# 用一张订单验证 PackLedger

## 先看明细

在已经安装 MoonBit 的环境中进入仓库，执行下面的命令。请先手算结果，再运行程序。案例中的商品与数据均为虚构。

```sh
moon run cmd/main -- 20 10 3 4 cases whole
```

原单共 20 × 10 = 200 件。新箱规每盒 3 件，每箱 4 盒，共 12 件。保留 20 箱就需要 240 件。此时 40 件是订单变化量，只有与待发清单比较后才能判断有无少发。

改成保留件数并允许拆包。

```sh
moon run cmd/main -- 20 10 3 4 pieces loose
```

200 ÷ 12 得 16 箱，余 8 件。8 ÷ 3 得 2 盒，余 2 件。按 16 × 12 + 2 × 3 + 2 回算，仍是 200 件。

将最后一个参数改成 `whole`，程序应提示需要确认。另试一个新数量，例如 18 箱原单共 180 件，新包装刚好 15 箱。

```sh
moon run cmd/main -- 18 10 3 4 pieces whole
```

## 再查仓库会不会错发

以下测试可以直接保存为仓库根目录的 `example_test.mbt` 后运行 `moon test`。样例先独立核对总数，再核对物理包装。

```mbt
///|
test "stage the wrong packaging revision and then repair it" {
  let req : @packledger.Change = {
    previous: { sku: "A", revision: "old", layers: [{ unit: "箱", count: 10 }] },
    target: { sku: "A", revision: "new", layers: [{ unit: "箱", count: 12 }] },
    order: { sku: "A", revision: "old", amounts: [{ unit: "箱", count: 20 }] },
    instructions: [KeepCount("箱")],
    ship_unit: "箱",
    policy: WholeOnly,
  }
  let stale = @packledger.reconcile([req], [req.order])
  assert_true(stale.rows[0].outcome == InvalidShipment(RevisionMismatch("new", "old")))
  let short : @packledger.Lot = {
    sku: "A", revision: "new", amounts: [{ unit: "piece", count: 200 }],
  }
  let mismatch = @packledger.reconcile([req], [short])
  assert_true(mismatch.rows[0].outcome is Difference(_, 200, -40))
  let loose : @packledger.Lot = {
    ..short, amounts: [{ unit: "piece", count: 240 }],
  }
  let packaging = @packledger.reconcile([req], [loose])
  assert_true(packaging.rows[0].outcome is WrongPackaging(_, "piece"))
  guard @packledger.plan(req) is Ok(p) else { fail("expected a valid plan") }
  assert_true(@packledger.reconcile([req], [p.proposal]).is_clear())
}
```

旧版本有 20 箱，不能直接当作 20 个新箱。改成待发 200 件后，清单与应发数量差 −40 件。即便改到 240 件，按散件登记仍不能通过只发整箱的约束。最后按方案登记新版 20 箱才能通过。

## 如何解释每一步

- 每个层级的换算倍率是所有下级倍率的乘积。只要输入为正整数，层级之间便有确定的整除关系。按目标层级向下依次取商和余数，能得到唯一的逐层规范表达。禁止拆包时发现余件就暂停。
- `Plan.delta` 等于新订单件数减旧订单件数。`Difference(plan, actual, gap)` 的 `gap` 等于待发数量减新订单件数。两者的基准不同，符号也可以相反。
- 乘法前先验 `factor > LIMIT / multiplier`。每次加量用 `count > (LIMIT - total) / factor` 验证，避免先发生溢出再检查。两个合法非负件数的差仍在有符号 32 位范围内。
- 对账按原订单 SKU 顺序返回，随后附上待发单中多余的 SKU。每个 SKU 一次报告一个首要问题，优先处理重复记录，再核对变更、待发版本、数量和包装。修正后再次运行即可发现后续问题。
- 设包装层级数为 d，计量行数为 m。`pieces` 先建立单位到层级的哈希索引，再逐行换算。按单位名长度有界计算，预期时间为 O(d + m)，额外空间为 O(d)。批量复核时，按 SKU 分组所用的哈希表空间随输入行数线性增长。
- 目前不支持重量、体积、损耗率、不同商品互换。若订单要求跨 SKU 转换，调用方必须另行确认规则。

## 分批发货与冲销

沿用上文的 20 箱目标，执行 `moon test dispatch_test.mbt` 查看独立的分批案例。每箱 12 件，第一个出库单 d1 发 7 箱，第二个 d2 发 5 箱。若再次收到相同的 d1，累计发货仍为 12 箱，待发 8 箱。调用者可以用 `Progress.outstanding` 生成新单 d3。冲销 d1 时，需以 `Void("d1")` 记录一次冲销。冲销后再次收到原始 d1 不会把已作废的单子重新计入。需要补发时必须分配新的出库单号。

记录属于同一张订单、同一 SKU、同一目标版本。分批接口接收事件数组并按顺序回放，不保存任何外部状态。应由调用方提供完整日志并安排存储和并发控制。冲销指的是撤销整笔已登记的出库事件，不处理部分退货。

## 重复验证

```sh
moon test --deny-warn
./scripts/check.sh
```

后者还需要 Node.js 和 native 工具链。8,320 组枚举来自旧箱规 1 到 16 件、新每箱盒数 1 到 8、箱数 0 到 64 的笛卡尔积，每盒 3 件。每组包含保留箱数、保留件数、整箱限制、分层独立回算、反向换回五种检查。枚举结果只说明覆盖了该输入域。溢出、商品错配及歧义单独覆盖。
