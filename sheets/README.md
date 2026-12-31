# 在 MoonBit 里读两张表

下面的订单要 20 箱，仓库备了 19 箱。把两张表的 CSV 或 TSV 原文传给 `@sheets.check_order`。先看报告里差了几件，再按 `refs` 找回原表中的那一行。

在调用方运行 `moon add Snow233/packledger`，新建 `loading` 目录。把下面两段分别存成 `moon.pkg` 和 `example_test.mbt`，进入该目录运行 `moon test .`。

```moonbit-package
import {
  "Snow233/packledger/sheets",
} for "test"
```

```mbt
///|
test "find the row to recount before loading a truck" {
  let orders = "sku,from,to,cases,old,inner,boxes,keep,policy\nA,v1,v2,20,10,3,4,cases,whole"
  let staged = "sku,revision,cases,boxes,pieces\nA,v2,19,0,0"
  guard @sheets.check_order(orders, staged) is Ok(report) else {
    fail("invalid input")
  }
  assert_true(!report.clear && report.blocked == 1)
  let row = report.rows[0]
  assert_true(row.code == "short" && row.delta == Some(-12))
  assert_true(row.refs[1].source == "staged" && row.refs[1].line == 2)
  assert_true(report.csv().contains("少备"))
  // 第二次点到 20 箱，仍用原先那张订单。
  let recounted = "sku,revision,cases,boxes,pieces\nA,v2,20,0,0"
  guard @sheets.recheck_order(orders, staged, recounted) is Ok(change) else {
    fail("invalid recount")
  }
  assert_true(change.clear && change.resolved == 1)
  assert_true(change.rows[0].previous is Some({ actual: Some(228), .. }))
  assert_true(change.rows[0].current is Some({ actual: Some(240), .. }))
}
```

## 看报告还是看错误

| 调用 | 成功时拿到的类型 | 先看哪一项 |
| --- | --- | --- |
| `check_order(orders, staged)` | `Review` | `rows` 按商品列出备货结果 |
| `check_inventory(catalog, book, counted)` | `Review` | 同一商品要分版本和库位看 |
| `check_dispatch(orders, events)` | `Journal` | `steps` 逐笔列出增减和累计件数 |
| `recheck_order(orders, previous, current)` | `Recount` | 对照两次备货 |
| `recheck_inventory(catalog, book, previous, current)` | `Recount` | 对照同一盘点时点的两份实盘表 |

这五个函数只读传入的字符串。拿到 `Ok(report)` 后再查 `report.clear`。上例第一次读表能出报告，`clear` 为假，`delta` 是 `Some(-12)`。缺少整行记录时，差额无从计算，`delta` 是 `None`。

读不到完整报告时返回 `Err(Array[Diagnostic])`。每条诊断的 `source` 是表名，`line` 和 `column` 从 1 开始。上轮待发表或实盘表报错时，表名分别是 `previous_staged`、`previous_counted`。三种报告都能调用 `csv()`，也能用 `@json.to_json` 转换。

## 版本和复点

装车时，`revision` 取订单要求的版本，`observed_revision` 取实物版本。哪一侧不能唯一确定，那一侧就留空串。盘点时，`revision` 和商品、库位一起定位一行。没找到实物记录，`observed_revision` 留空。

复点的两轮共用一份订单或一套规格和账面。两轮都相符的行会略过。看 `previous` 和 `current` 可以分别取回两轮的结果和原始行号。

上轮问题数是 `resolved + pending + removed`，本轮问题数是 `introduced + pending`。上轮多出一种订单上没有的货，本轮整行消失时，`removed` 加一。即使本轮各行都对，也得先查清那批货的去向。只有本轮相符且 `removed == 0`，复点报告的 `clear` 才为真。

[表头和样单](../cmd/audit/README.md) · [接口类型](pkg.generated.mbti)
