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

### 逐笔追溯余额

只要最终欠发量时调用 `dispatch_progress`。要解释这个数字如何得到，可以对同一组输入调用 `dispatch_trace`。两者共用一次遍历的核算逻辑。以下是[追溯测试](../trace_test.mbt)里的发货记录，每箱 12 件。

| 操作 | 单号 | 计入件数 | 有效已发 | 说明 |
| --- | --- | ---: | ---: | --- |
| 发出 7 箱 | A1 | +84 | 84 | 首次登记 |
| 发出 5 箱 | A2 | +60 | 144 | 首次登记 |
| 再传 7 箱 | A1 | 0 | 144 | 原样重试 |
| 冲销 | A2 | −60 | 84 | 第二批全部撤销 |
| 再次冲销 | A2 | 0 | 84 | 重复冲销 |
| 再传 5 箱 | A2 | 0 | 84 | 已撤销的单号维持原状态 |
| 发出 13 箱 | A3 | +156 | 240 | 新单号补足 |

`Trace.steps` 与输入记录一一对应。`kind` 区分正常发货、冲销和重试，零件数的首次登记仍算正常发货。`delta` 是这一笔的变化量，`sent` 是操作后的有效已发量。`Trace.progress` 与直接调用 `dispatch_progress` 返回的余额相同。若单号复用但内容变化、冲销找不到原单或数量溢出，整个日志无效。`TraceError.index` 给出从零开始的首个问题位置，订单本身无效时为 `None`。

## 重复验证

```sh
moon test --deny-warn
./scripts/check.sh
```

后者还需要 Node.js 和 native 工具链。8,320 组枚举来自旧箱规 1 到 16 件、新每箱盒数 1 到 8、箱数 0 到 64 的笛卡尔积，每盒 3 件。每组包含保留箱数、保留件数、整箱限制、分层独立回算、反向换回五种检查。枚举结果只说明覆盖了该输入域。溢出、商品错配及歧义单独覆盖。
