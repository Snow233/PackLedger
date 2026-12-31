# 从表格文本生成核对报告

在调用方用 `moon add Snow233/packledger` 安装主模块。将下面的配置和测试保存到同一测试目录（例如 `loading`）下的 `moon.pkg` 与 `example_test.mbt`，运行 `moon test .`。示例用一个商品演示怎样定位少备的 12 件。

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
  // A new physical reading, with the original order held fixed.
  let recounted = "sku,revision,cases,boxes,pieces\nA,v2,20,0,0"
  guard @sheets.recheck_order(orders, staged, recounted) is Ok(change) else {
    fail("invalid recount")
  }
  assert_true(change.clear && change.resolved == 1)
  assert_true(change.rows[0].previous is Some({ actual: Some(228), .. }))
  assert_true(change.rows[0].current is Some({ actual: Some(240), .. }))
}
```

`check_order(orders, staged)` 和 `check_inventory(catalog, book, counted)` 返回 `Result[Review, Array[Diagnostic]]`。`check_dispatch(orders, events)` 返回 `Result[Journal, Array[Diagnostic]]`。三个函数只接收字符串，不访问文件系统。`Ok` 表示获得报告，调用方还需读取 `clear`。报告可调用 `csv()`，也能使用 MoonBit 标准库的 `@json.to_json` 转换。

装车报告的 `revision` 是可唯一确定的订单目标版本，`observed_revision` 是实际备货版本。无法确定的版本保留空串。盘点报告的 `revision` 来自库位、商品和版本的组合键。缺少实物记录时不会填充 `observed_revision`。

复点使用 `recheck_order(orders, previous, current)` 或 `recheck_inventory(catalog, book, previous, current)`，返回 `Result[Recount, Array[Diagnostic]]`。两次核对共用同一份基准，`rows` 只列出至少一轮有问题的项目。上轮问题数等于 `resolved + pending + removed`，本轮问题数等于 `introduced + pending`。本轮无差异且没有上轮未再列出的项目，复点报告才通过。可用 `csv()` 导出两轮结果。

[表头、退出码与示例文件](../cmd/audit/README.md) · [完整公开类型](pkg.generated.mbti)
