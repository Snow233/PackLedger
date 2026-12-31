# 从旧订单到最后一张出库单

下面的命令都在 PackLedger 仓库根目录运行。样单里的橙汁原来每箱 10 件，新包装每盒 3 件、每箱 4 盒。

## 同一张旧单，两种算法

客户要的还是 20 箱。把 `cases` 和 `whole` 传给程序，得到 20 个新箱，每箱 12 件，合计 240 件。

```sh
moon run cmd/main -- 20 10 3 4 cases whole
```

如果客户只要原来的 200 件，后两个参数就很重要。下面第一行允许拆包，第二行只收整箱。

```sh
moon run cmd/main -- 20 10 3 4 pieces loose
moon run cmd/main -- 20 10 3 4 pieces whole
```

第一行给出 `16 箱 + 2 盒 + 2 件`，算回来是 `16 × 12 + 2 × 3 + 2 = 200` 件。第二行返回 `1`。余下 8 件没法单发，还差 4 件才凑够一箱。可以把原单改成 18 箱再跑一次，180 件恰好装 15 箱。

```sh
moon run cmd/main -- 18 10 3 4 pieces whole
```

## 仓库说备了 20 箱

先查箱子上的版本。要是备了 20 个旧箱，数量就少了 40 件。下面用四份待发记录依次检查版本、数量和包装。订单始终要求 20 个新箱。

把代码存为仓库根目录的 `example_test.mbt`，运行 `moon test example_test.mbt`。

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

第一次直接拿旧单当待发清单，得到 `RevisionMismatch`。第二次用新版本登记 200 个散件，`Difference(_, 200, -40)` 里的 `-40` 是短少的件数。第三次补到 240 件，仍按散件登记，所以报 `WrongPackaging`。最后用 20 个新箱作为测试输入，`is_clear()` 才为真。

这里的 `p.proposal` 是测试用的预期装法。接入仓库时，用现场点到的箱、盒和散件构造 `Lot`。若直接把建议装法回填到待发表，程序就查不出仓库少备了几箱。

两个差额的算法可以对照着看。`Plan.delta` 用应发减原单，本例是 `240 − 200 = 40`。`Difference` 的最后一个值用已备减应发，第二次试验是 `200 − 240 = −40`。

## 分批出库

拿[出库日志](../examples/dispatch/events.csv)接着算。按行读完，原单还欠 156 件。下面把日志中的四笔和一次补发放到一起。

| 动作 | 单号 | 本次增减 | 累计已发 | 还欠 |
| --- | --- | ---: | ---: | ---: |
| 发出 7 箱 | OUT-01 | +84 | 84 | 156 |
| 发出 5 箱 | OUT-02 | +60 | 144 | 96 |
| 原样重传第一笔 | OUT-01 | 0 | 144 | 96 |
| 冲销第二笔 | OUT-02 | −60 | 84 | 156 |
| 另开单补发 13 箱 | OUT-03 | +156 | 240 | 0 |

只想知道还欠多少，用 `dispatch_progress`。`remaining` 是欠发件数，`excess` 是超发件数，`outstanding` 给出余下的货怎么装。想查哪一笔改变了余额，用 `dispatch_trace`。`Trace.steps` 与日志逐条对应，`delta` 是本笔增减，`sent` 是本笔过后的累计数，`Trace.progress` 与前一个接口的结果相同。

重传和冲销都要看单号。`Send` 用过的单号只能重传原样的 `Lot`，连数量行的顺序也要一致。`Void("OUT-02")` 撤销整笔，再冲销一次或重传旧单，累计件数都不变。补发要另开单。看 `kind` 可以分辨首次登记和重传，哪怕两次的变化量都是零。

一份日志只记一笔订单、一个商品和一个目标版本。调用方按先后顺序传完整日志，负责存储和并发写入。单号冲突、冲销找不到原单或累计数溢出时，整份日志返回错误。`TraceError.index` 指向出错的第一笔，从 0 开始。若订单本身有错，`index` 是 `None`。

[试跑日志样单](../cmd/audit/README.md#分批出库) · [发货和冲销用例](../dispatch_test.mbt) · [逐笔余额测试](../trace_test.mbt)
