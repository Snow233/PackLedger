# PackLedger · 包装换算与出库核对

[打开装车样单](https://snow233.github.io/PackLedger/#review) · [下载离线版](https://snow233.github.io/PackLedger/PackLedger.zip) · [工作台用法](web/README.md) · [Mooncakes](https://mooncakes.io/docs/Snow233/packledger) · [构建与测试](https://github.com/Snow233/PackLedger/actions/workflows/ci.yml)

上周客户订了 20 箱橙汁，每箱 10 罐。今天发货，仓库里只剩每箱 12 罐的新包装。这单怎么发？

还是发 20 箱，客户就会收到 **240 罐**。要是只发原来的 **200 罐**，装满 16 箱还剩 8 罐。这 8 罐能不能拆零发，得问客户。

PackLedger 是用 MoonBit 写的包装换算库，带命令行工具和浏览器工作台。跟单员把新旧箱规和客户确认的发法填进去，就能算出该备多少货。装车前，仓库再用待发清单核对订单，查哪些货少备了，哪些货还用着旧包装。

## 合计都是 714 件，三种货没对上

[装车样单](https://snow233.github.io/PackLedger/#review)里有六种饮料，客户要的是 20 箱新装橙汁。点开橙汁的「明细」，再点「待发表 · 第 5 行」，就能看到仓库填的是 19 箱。

[![订单和待发表各有 714 件。橙汁少 12 件，苏打多 12 件，乌龙茶件数相同，包装不符。](docs/review-example.svg)](https://snow233.github.io/PackLedger/#review)

少了一箱，合计怎么还对得上？苏打应发 10 箱，仓库备了 11 箱。两种饮料都是每箱 12 罐，一多一少，刚好抵消。

乌龙茶一罐也没少。客户订的是 4 个整箱，仓库记的是 16 盒，折算出来都是 32 罐。装车前还得看一眼，这 16 盒到底装箱了没有。

在「载入样单」里选「复点后清单」，再点「查看变化」，就能并排看这三行改了什么。

用自己的数据时，点「导入表格」，选 CSV 文件或从电子表格连表头一起粘贴。表格只在本机处理，关闭页面前记得[保存底稿](web/README.md#保存和交接)。

## 如果客户只要 200 罐

在[换箱试算](https://snow233.github.io/PackLedger/#conversion)里，一罐算一件。新包装每盒 3 件，每箱 4 盒。允许拆包的话，剩下的 8 罐还能装两盒，最后两罐散装。

![200 件分装成 16 箱、2 盒和 2 个散件。](docs/packing-example.svg)

如果客户只收整箱，16 箱少 8 件，17 箱多 4 件。点「比选箱规」换成每箱 20 件，10 箱就能发齐。

## 查包材、出库单和库存

- [包材试配](https://snow233.github.io/PackLedger/#materials)要装 200 件，现有包装只够装 194 件。补一套整箱包装或两个内盒都能装完。[补料量怎么算](docs/materials.md)
- [分批出库](https://snow233.github.io/PackLedger/#dispatch)用的是 20 箱那张单。第一批 7 箱，重传一次仍算 7 箱。第二批 5 箱已冲销，所以还欠 13 箱。
- [库存盘点](https://snow233.github.io/PackLedger/#inventory)按库位和版本分开记。北仓旧装橙汁少 2 件，南仓新装多 2 件，两笔都能查到。

## 从源码运行

安装 [MoonBit 工具链](https://www.moonbitlang.com/download/)和标准库。项目用 `moonc v1.0.0-rc3` 测过。

```sh
git clone https://github.com/Snow233/PackLedger.git
cd PackLedger
moon run cmd/main
moon run cmd/main -- 20 10 3 4 pieces loose
```

不带参数会列出三种发法。最后一条命令只算允许拆包的那种。四个数依次是原单箱数、原来每箱几件、新包装每盒几件、每箱几盒。`pieces` 保留件数，`cases` 保留箱数。`loose` 允许拆包，`whole` 只发整箱。算出方案返回 `0`，订单待确认返回 `1`，参数写错返回 `2`。

安装 Node.js 24 或 26 后，可以直接读仓库里的样单。

```sh
moon run cmd/audit --target js -- order examples/orders/orders.csv examples/orders/staged.csv
moon run cmd/audit --target js -- --csv recheck-order examples/orders/orders.csv examples/orders/staged.csv examples/orders/verified.csv
```

第一条会输出 JSON，列出三处差异，退出码是 `1`。第二条把复点前后的变化写到标准输出，格式为 CSV，退出码是 `0`。

[表格格式和命令参数](cmd/audit/README.md) · [用 JSON 批量换箱](cmd/batch/README.md) · [自己构建离线版](web/README.md#从源码构建)

## 在 MoonBit 里核对一笔订单

新建一个项目试跑。已有项目只需执行最后一行。

```sh
moon new packdemo --user example
cd packdemo
moon add Snow233/packledger
```

把 `cmd/main/moon.pkg` 换成下面的内容。

```moonbit-package
import {
  "Snow233/packledger",
}

pkgtype(kind: "executable")
```

再把这段代码放进 `cmd/main/main.mbt`。`layers` 从小到大写，`count` 表示一个包装里有几个下一级单位。新包装里的 `3` 指一盒有 3 件，`4` 指一箱有 4 盒。

```mbt
///|
fn main {
  let change : @packledger.Change = {
    previous: { sku: "橙汁-01", revision: "v1", layers: [{ unit: "箱", count: 10 }] },
    target: {
      sku: "橙汁-01",
      revision: "v2",
      layers: [{ unit: "盒", count: 3 }, { unit: "箱", count: 4 }],
    },
    order: { sku: "橙汁-01", revision: "v1", amounts: [{ unit: "箱", count: 20 }] },
    instructions: [KeepCount("箱")],
    ship_unit: "箱",
    policy: WholeOnly,
  }
  let staged : @packledger.Lot = {
    sku: "橙汁-01", revision: "v2", amounts: [{ unit: "箱", count: 19 }],
  }
  let report = @packledger.reconcile([change], [staged])
  for row in report.rows {
    match row.outcome {
      Difference(p, actual, gap) => {
        println("\{row.sku}  原单 \{p.before} 件，应发 \{p.after} 件，已备 \{actual} 件")
        println("应发减原单 = \{p.delta} 件，已备减应发 = \{gap} 件")
      }
      Matched(_) => println("\{row.sku}  备货相符")
      _ => println("\{row.sku}  请查订单和待发清单")
    }
  }
}
```

运行 `moon run cmd/main`。

```text
橙汁-01  原单 200 件，应发 240 件，已备 228 件
应发减原单 = 40 件，已备减应发 = -12 件
```

`+40` 是换箱后比原单多发的件数。`-12` 表示仓库少备了 12 件，**再备一箱新装橙汁就够了**。

## 接口和约定

`pieces` 把混装数量折成件，`plan` 按指定条件分装，`reconcile` 用待发清单核对订单。`report.is_clear()` 要求至少有一项且每项都相符。[按顺序看一次换箱和复核](docs/walkthrough.md)

| 要处理的数据 | 入口 |
| --- | --- |
| 包装库存和可用数量 | [`repack`、`material_plan`](docs/materials.md) |
| 同一商品的几种新箱规 | [`@options.compare`](options/README.md) |
| 一笔订单的发货和冲销记录 | [`dispatch_progress`、`dispatch_trace`](docs/walkthrough.md#分批出库) |
| 同一时点的账面和实盘数量 | [`stocktake`](stocktake.mbt) |
| 多张 CSV 或 TSV，包括两次点货的记录 | [`@sheets`](sheets/README.md) |

最小单位叫 `piece`，样单中一罐饮料算一件。数量取 0 到 2,147,483,647 的整数。包装倍率必须是正整数。商品编码和版本区分大小写。换了规格要另起版本，旧订单仍按旧版计算。

库只处理已经填好的数量和交付条件。订单、库存和出库日志由调用方保存。程序不会扣库存或发货，也不估算重量、体积和运费。

## 测试

在仓库根目录运行 `moon test --deny-warn`。完整检查还需要 Node.js、Python 3 和 C 编译器。

```sh
sh scripts/check.sh
python3 scripts/check_package.py
```

第一条检查格式和类型，在四个后端构建、运行测试，再检查命令行和网页。第二条从发行包里取出三个 README 和换箱教程中的代码，放进独立项目运行。加 `--registry` 可改用 Mooncakes 上与 `moon.mod` 同版本的包。

[设计说明](docs/design.md) · [公开接口](pkg.generated.mbti) · [版本记录](CHANGELOG.md) · [MIT 许可](LICENSE)

核心库只依赖 MoonBit 标准库。样单中的商品和记录均为虚构。项目设计、编程、测试和文档撰写使用了 AI 辅助。
