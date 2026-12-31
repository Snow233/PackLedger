# 给 200 件货挑箱子

手头有两种箱子，一种装 12 件，另一种装 20 件。客户只收整箱。`@options.compare` 把每种箱规离 200 件最近的装法列出来，顺序和传入的版本一致。

跟单员想先挑出少发不超过 7 件、多发不超过 4 件的方案，再和客户商量。传 `{ short: 7, extra: 4 }`，就会得到这三行。

| 包装版本 | 装法 | 差额 | `decision` |
| --- | --- | ---: | --- |
| v2 | 16 箱 × 12 件 = 192 件 | −8 | `OutsideTolerance`，少了 8 件，超出上限 1 件 |
| v2 | 17 箱 × 12 件 = 204 件 | +4 | `Confirm`，多发 4 件得先问客户 |
| v3 | 10 箱 × 20 件 = 200 件 | 0 | `Exact`，件数刚好，另确认能否用 v3 |

两项上限都按件填，边界算在内。订单一件也不许增减时，两项都填 0。函数只列出选择，原订单保持不变。

## 跑一遍

在调用方项目中运行 `moon add Snow233/packledger`。新建目录 `comparison`，把下面两段分别存为 `moon.pkg` 和 `example_test.mbt`，进入该目录运行 `moon test .`。在业务代码中导入时，去掉 `for "test"`。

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

## 哪些装法会出现在结果里

`compare` 先用 `KeepPieces` 和 `WholeOnly` 试算。刚好装完时只列一种，原单为零时也一样。有余件时，先列已经装满的整箱数，再列补满下一箱的结果。原单连一箱都不够，第一行就是零箱。

`delta` 等于方案件数减原单件数。凑满下一箱后如果会超过 2,147,483,647 件，`choices` 只列向下取整的方案。`overflow_gap` 记录还差几件才能凑满。

## 输入出错时

每个候选都得是同一商品的新版本，版本号互不重复，也不能沿用旧版。各版本要有同名的发货单位。`piece` 是基础件，不能拿来当整包装比较。

候选列表为空、上限为负、版本重复或某个规格无效，都会使整次比较失败。`BadOrder` 保留原单的错误。`BadTarget(i, issue)` 指向第一个有问题的候选，`i` 从 0 开始，`issue` 说明哪个单位或倍率有误。

[测试](compare_test.mbt)分别试装 0 到 64 件货和每箱 1 到 12 件的箱子，枚举整数箱数作对照。另有多级包装、同一订单多个版本和整数上限附近的用例。
