# PackLedger · 包装换算与出库核对

PackLedger 是为**按箱下单、按件记账**的业务开发的 MoonBit 库，适用于批发经销、门店配送和工厂发货。换包装时，跟单员可以用离线工作台算清该发多少、怎么装。装车前，仓储系统可以用同一个库逐项核对商品、包装版本和数量。

[Mooncakes 包与 API](https://mooncakes.io/docs/Snow233/packledger) · [离线工作台](web/README.md) · [批量处理](cmd/batch/README.md) · [持续集成](https://github.com/Snow233/PackLedger/actions/workflows/ci.yml) · [MIT](LICENSE)

## 每箱从 10 罐改成 12 罐，原来的 20 箱怎么发？

经销商订了 20 箱饮料，共 **200 罐**。发货前，工厂换了包装，每盒 3 罐，每箱 4 盒。下文把一罐记作一件。

客户说「换成新包装」。跟单员要先问清楚，**按原来的 20 箱发，还是按 200 罐发？** 如果要 200 罐，还得确认能否拆包。

| 客户确认的要求 | 仓库怎么备货 | 数量变化 |
| --- | --- | --- |
| 仍要 20 箱 | 20 箱 × 12 件 | 应发 240 件，比原单多 40 件 |
| 仍要 200 件，允许拆包 | 16 箱、2 盒、2 件 | 件数不变 |
| 仍要 200 件，只收整箱 | 暂停，向客户确认 | 16 箱少 8 件，17 箱多 4 件 |

![保留 200 件时，16 个整箱共 192 件，另加 2 盒共 6 件和 2 个散件，合计 200 件。](docs/packing-example.svg)

如果保留条件缺失，或客户同时要求箱数和件数不变，`plan` 会提示需要确认。只收整箱又无法整除时，它会给出余量和凑整缺口，由客户决定是否改量。

## 哪些环节用得上

| 环节 | 现场问题 | PackLedger 给出的结果 |
| --- | --- | --- |
| [跟单选箱规](options/README.md) | 200 件必须整箱发，选 12 件装还是 20 件装？ | 12 件装需要调整数量，20 件装正好 10 箱。 |
| [仓库备料](docs/materials.md) | 有 15 套整箱包装、4 个独立内盒，另可散装 2 件，够装 200 件吗？ | 只能装 194 件。再补 1 套整箱包装或 2 个内盒即可。 |
| [装车复核](reconcile_test.mbt) | A 少备 40 件，B 多备 40 件，整单总数相符，能放行吗？ | 复核不通过。两个商品分别报告差额，不能相互抵消。 |
| [分批出库](dispatch_test.mbt) | 应发 20 箱，先发 7 箱再发 5 箱，首张出库单重复上传，还欠多少？ | 首单只计一次，还欠 8 箱。若冲销第二批，则欠 13 箱。 |
| [库存盘点](stocktake_test.mbt) | 北仓旧版少 2 件，南仓新版多 2 件，合计没变，怎么查？ | 按商品、版本和库位分别列出差异，也能区分未盘点和实盘为零。 |

离线工作台一次试算一种商品，支持换箱、包材试配和两批出库演示。批量命令按行处理多笔独立订单。多商品核对、任意批次回放和跨库盘点可通过 MoonBit 库接入。

## 试跑这张订单

安装 [MoonBit 工具链](https://www.moonbitlang.com/download/) 和随附的标准库。项目已在 `moonc v1.0.0-rc3` 上验证。运行后会依次展示饮料订单的三种交付结果。

```sh
git clone https://github.com/Snow233/PackLedger.git
cd PackLedger
moon run cmd/main
```

只看保留件数、允许拆包的结果，运行下面这条命令。

```sh
moon run cmd/main -- 20 10 3 4 pieces loose
```

四个数字依次为原箱数、原每箱件数、新每盒件数、新每箱盒数。`pieces` 保留件数，`cases` 保留箱数。`loose` 允许拆包，`whole` 只发整箱。把末尾改为 `pieces whole`，程序会提示余 8 件、差 4 件凑整。单笔命令成功返回 `0`，订单待确认返回 `1`，参数格式错误返回 `2`。

### 在浏览器里操作

安装 Node.js 24 或 26 后，在仓库根目录运行 `node web/build.mjs`。用浏览器打开生成的 `_build/offline/PackLedger.html`。文件内嵌 MoonBit 编译产物，打开后可离线使用，支持打印和导出 CSV。关闭页面后输入不保留。

1. 在「换箱试算」选「保留件数 / 允许拆包」，核对 16 箱、2 盒、2 件。
2. 点「试配包材」，保留默认库存，选择「增加 2 个内盒」。结果变为 15 箱、6 盒、2 件，仍是 200 件。
3. 切到「出库复核」。这一页用独立的 20 箱样单，先看两批合计已发 144 件，再把次批改为「整笔冲销」，已发量会降到 84 件。

工作台中的「备货件数相符」只比较总件数。核实仓库是否真的按指定版本、指定包装备货，需要下文的 `reconcile` 和实物清单。

### 一次处理多笔订单

```sh
moon run cmd/batch --target js -- --file cmd/batch/example.json
```

[样例文件](cmd/batch/example.json)里有四笔订单。两笔通过，一笔无法整箱，一笔把箱数写成了字符串。程序会输出全部四行结果，并按预期返回 `1`。[批量输入格式](cmd/batch/README.md)列出了字段、错误码和管道用法。

## 接入 MoonBit 项目

假设客户确认保留 20 箱，仓库按新包装备了 19 箱。**订单比原来增加了多少？仓库还要补多少？** 下面用 `reconcile` 分别计算这两个差额。

在仓库之外新建示例项目，已有项目只需执行最后一条命令。

```sh
moon new packdemo --user example
cd packdemo
moon add Snow233/packledger
```

以下示例已用 `Snow233/packledger@0.2.0` 验证。将示例项目的 `cmd/main/moon.pkg` 替换为以下内容。

```moonbit-package
import {
  "Snow233/packledger",
}

pkgtype(kind: "executable")
```

用以下代码替换 `cmd/main/main.mbt`。`layers` 按包装从小到大填写，`count` 表示一个包装里有多少个下级单位。这里先定义每盒 3 件，再定义每箱 4 盒。

```mbt
///|
fn main {
  let change : @packledger.Change = {
    previous: { sku: "A", revision: "r1", layers: [{ unit: "箱", count: 10 }] },
    target: {
      sku: "A",
      revision: "r2",
      layers: [{ unit: "盒", count: 3 }, { unit: "箱", count: 4 }],
    },
    order: { sku: "A", revision: "r1", amounts: [{ unit: "箱", count: 20 }] },
    instructions: [KeepCount("箱")],
    ship_unit: "箱",
    policy: WholeOnly,
  }
  let staged : @packledger.Lot = {
    sku: "A", revision: "r2", amounts: [{ unit: "箱", count: 19 }],
  }
  let report = @packledger.reconcile([change], [staged])
  for row in report.rows {
    match row.outcome {
      Difference(p, actual, delta) => {
        println("商品 \{row.sku}，原单 \{p.before} 件，应发 \{p.after} 件，已备 \{actual} 件")
        println("订单变化 \{p.delta} 件，备货差额 \{delta} 件")
      }
      Matched(_) => println("商品 \{row.sku} 备货相符")
      _ => println("请复核商品 \{row.sku} 的订单、版本和包装")
    }
  }
}
```

运行 `moon run cmd/main` 应得到以下结果。

```text
商品 A，原单 200 件，应发 240 件，已备 228 件
订单变化 40 件，备货差额 -12 件
```

- **订单变化**用应发减原单。`240 − 200 = +40`，表示客户确认的新订单多了 40 件。
- **备货差额**用已备减应发。`228 − 240 = −12`，表示仓库还应补 1 个新箱。

## 接口与使用边界

| 调用 | 适用范围 |
| --- | --- |
| `pieces`、`plan` | 将箱、盒、件等混合数量折算为件数，按保留条件生成分装明细。 |
| `repack`、`material_plan` | 按现有上限分装，或分别求只补一种包材的最小增量。`material_plan` 的 `unassigned` 为零才表示当前能装完。 |
| `reconcile`、`report.is_clear()` | 按商品编码（SKU）核对同一订单的待发清单。每个 SKU 各有一条订单变更和一份待发明细，报告非空且全部相符才通过。 |
| `dispatch_progress` | 按订单和 SKU 回放 `Send` 与 `Void`。同单号同内容重试只计一次，同单号不同内容报错。冲销针对整笔出库。 |
| `stocktake` | 对照同一时点的账面和实盘记录，逐个库位报告差异。 |
| `@options.compare` | 比较多个候选包装版本的整箱方案，可分别设置少发和多发容差。 |

基础单位为 `piece`，数量范围为 0 至 2,147,483,647，包装倍率必须为正整数。超出范围会报错。商品和版本标识区分大小写。包装定义发生变化时应新建版本，原单继续使用原版本。

调用方负责保存箱规、客户确认结果和出库记录。PackLedger 不读取自然语言订单，不计算重量、体积或运费，也不会扣减库存或执行发货。

[设计约定](docs/design.md) · [逐步核对示例](docs/walkthrough.md) · [公开接口清单](pkg.generated.mbti)

## 验证与许可

在 PackLedger 仓库根目录执行 `moon test --deny-warn` 即可运行默认后端测试。完整验证还需要 Node.js、C 编译环境和 Python 3。

```sh
sh scripts/check.sh
python3 scripts/check_package.py
```

第一条命令检查格式、类型、四个后端的构建和测试，以及命令行、批量输入和工作台计算。第二条命令校验打包内容，在独立项目中编译并运行本页示例和[多版本示例](options/README.md)。[补料测试](materials_test.mbt)用独立枚举核对 27,972 组输入，[跨功能测试](lifecycle_test.mbt)覆盖 3,025 种发货拆分。

核心库仅依赖 MoonBit 标准库，采用 [MIT 许可证](LICENSE)。项目使用 AI 辅助设计、编码、测试和文档编写。所有示例均为合成数据。
