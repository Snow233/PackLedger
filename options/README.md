# 只发整箱时，怎样保留原单件数？

客户订了 20 箱旧包装，每箱 10 件。仓库新包装有两种，分别装 12 件和 20 件。跟单员希望优先保留 200 件。若做不到，最多能向客户提议少 7 件或多 4 件。只有在得到确认后才能更改订单。

| 新版箱规 | 整箱数 | 总件数 | 相对原单 | 核对结论 |
| --- | ---: | ---: | ---: | --- |
| v2，每箱 12 件 | 16 | 192 | −8 | 超出容差，不可采用 |
| v2，每箱 12 件 | 17 | 204 | +4 | 容差内，需客户确认 |
| v3，每箱 20 件 | 10 | 200 | 0 | 件数相符，需确认版本 |

`compare` 只返回复核信息。它保留输入版本顺序，不指定默认方案，不改写订单，也不会调用发货接口。若客户严格要求原件数，应把两个容差都设为零。

## 使用示例

在另一个模块中执行 `moon add Snow233/packledger`。在调用方的测试包目录里使用下面的 `moon.pkg`，将示例保存为 `example_test.mbt`，进入该目录运行 `moon test .`。若在业务代码中使用，去掉导入声明末尾的 `for "test"`。

```moonbit-package
import {
  "Snow233/packledger",
  "Snow233/packledger/options",
} for "test"
```

```mbt
///|
test "compare whole-carton proposals" {
  let previous : @packledger.Spec = {
    sku: "A", revision: "v1", layers: [{ unit: "箱", count: 10 }],
  }
  let order : @packledger.Lot = {
    sku: "A", revision: "v1", amounts: [{ unit: "箱", count: 20 }],
  }
  let choices : Array[@packledger.Spec] = [
    { sku: "A", revision: "v2", layers: [
      { unit: "盒", count: 3 }, { unit: "箱", count: 4 },
    ] },
    { sku: "A", revision: "v3", layers: [{ unit: "箱", count: 20 }] },
  ]
  let result = @options.compare(previous, order, choices, "箱", { short: 7, extra: 4 })
  guard result is Ok(report) else { fail("invalid order or candidate") }
  assert_true(report.requested == 200)
  assert_true(report.versions[0].choices[0].decision == OutsideTolerance)
  assert_true(report.versions[0].choices[1].decision == Confirm)
  assert_true(report.versions[1].choices[0].decision == Exact)
  println(report.summary())
}
```

## 确认边界

- `short` 和 `extra` 按件计，含边界，必须非负。每个候选的 `delta` 等于候选件数减原件数。负值表示少发，正值表示多发。
- 新版均须属于同一 SKU，每个版本号只出现一次，且不能复用原单版本。所有新版中都要有同名目标包装层级。保留的基础单位 `piece` 不作为整包装层级。
- 根库用 `KeepPieces` 与 `WholeOnly` 核算，恰好整除时只有一个件数相符的方案，包括原单为零的情况。需要拆包时仅显示上下相邻整包装数。若原单不足一箱，向下方案是零箱，仍需按容差复核。
- 上调会超过 2,147,483,647 件时，只列出向下候选，并在 `overflow_gap` 中记录若要上调需增加的件数。层级倍率本身无效或溢出时，整次比较返回错误。
- `BadOrder` 和 `BadTarget` 保留根库诊断。后者的序号从 0 开始。空版本列表、负容差以及重复版本也会中止比较，避免遗漏不符合要求的选项。
- [黑盒测试](compare_test.mbt) 独立枚举 0 至 64 件、每箱 1 至 12 件的 780 种组合，逐个试装整数箱数，验证上下界、差额及审批标记。另测箱规嵌套、整数上限、输入错误和同一件数下的多版本比较。
