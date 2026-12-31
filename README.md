# PackLedger · 包装换算与出库核对

[**在线试用**](https://snow233.github.io/PackLedger/#review) · [下载离线 ZIP](https://snow233.github.io/PackLedger/PackLedger.zip) · [工作台说明](web/README.md) · [示例表格与命令行](cmd/audit/README.md) · [Mooncakes API](https://mooncakes.io/docs/Snow233/packledger) · [持续集成](https://github.com/Snow233/PackLedger/actions/workflows/ci.yml) · [MIT](LICENSE)

PackLedger 是一个面向**按箱下单、按件记账**业务的 MoonBit 库。经销商换箱规时，跟单员用它确认交付数量，仓管员用它核对待发实物、分批出库和库存盘点。浏览器工作台与命令行共用计算代码，可以直接处理 UTF-8 CSV 和从表格软件复制的 TSV。

[![装车复核样单。订单和待发合计都是 714 件，橙汁少 12 件，苏打多 12 件，乌龙茶用内盒代替了整箱。点击打开样单。](docs/review-example.svg)](https://snow233.github.io/PackLedger/#review)

## 一车货合计没错，能装车吗？

[打开合成样单](https://snow233.github.io/PackLedger/#review)，无需账号和安装。订单有六种饮料，仓库登记的总件数刚好吻合。**橙汁少备的一箱被苏打多备的一箱抵消了。** 乌龙茶数量也对，但客户只收整箱，待发表却登记成 16 个内盒。

1. 点「待复核」筛出三条差异。打开橙汁的「明细」，再点「待发表 · 第 5 行」，可以直接找到原记录的 19 箱。取消编辑回到报告。
2. 点「载入样单 → 复点后清单」。六项相符。点「查看变化」，核对橙汁从 19 箱补到 20 箱、苏打从 11 箱减到 10 箱，乌龙茶从 16 个内盒改为 4 个整箱，仍是 32 件。
3. 试试先载入「异常清单」，再载入「复点后清单」。本轮六种商品都相符，但上轮多出的白桃没有再列出，仍需查明去向。

自己的订单可以通过「导入表格」打开，也可在「录入复点」中固定订单、只换实物清单。数据只在当前页处理，刷新前可下载底稿。点右上角「离线版」，解压后打开 `PackLedger.html` 即可离线使用。

## 每箱从 10 罐改成 12 罐，原来的 20 箱怎么发？

原单一共 **200 罐**。新包装每盒 3 罐，每箱 4 盒。把一罐记作一件，打开[换箱试算](https://snow233.github.io/PackLedger/#conversion)，看客户确认的要求如何改变备货量。

| 客户确认的要求 | 仓库怎么备货 | 数量变化 |
| --- | --- | --- |
| 仍要 20 箱 | 20 箱 × 12 件 | 应发 240 件，比原单多 40 件 |
| 仍要 200 件，允许拆包 | 16 箱、2 盒、2 件 | 件数不变 |
| 仍要 200 件，只收整箱 | 暂停，向客户确认 | 16 箱少 8 件，17 箱多 4 件 |

![保留 200 件时，16 个整箱共 192 件，另加 2 盒共 6 件和 2 个散件，合计 200 件。](docs/packing-example.svg)

点「比选箱规」可以看到 20 件装正好 10 箱。若只能用 12 件装，即使容差允许多出 4 件，客户仍需确认是否改量。试算可生成核对底稿，**实物数量和出库日志留空，按现场记录另填**。

| 接下来的工作 | 样单中会遇到什么 | 如何核实 |
| --- | --- | --- |
| [包材试配](https://snow233.github.io/PackLedger/#materials) | 要装 200 件，有 15 套整箱包装、4 个独立内盒，另可散装 2 件。 | 目前能装 194 件。补 1 套整箱包装或 2 个内盒均能装完。[为什么是最小补量](docs/materials.md) |
| [分批出库](https://snow233.github.io/PackLedger/#dispatch) | 应发 240 件。先发 7 箱和 5 箱，重传首单，冲销次单。 | 有效已发依次为 84、144、144、84 件。用新单号登记 13 箱后发足。 |
| [库存盘点](https://snow233.github.io/PackLedger/#inventory) | 北仓旧版少 2 件，南仓新版多 2 件。 | 按库位、商品、版本分别处理。缺少记录和明确盘点为零有不同结论。 |

## 在本机运行

安装 [MoonBit 工具链](https://www.moonbitlang.com/download/)及随附的标准库。项目已在 `moonc v1.0.0-rc3` 上验证。第一条运行命令会展示三种交付条件，第二条只看保持件数且允许拆包的结果。

```sh
git clone https://github.com/Snow233/PackLedger.git
cd PackLedger
moon run cmd/main
moon run cmd/main -- 20 10 3 4 pieces loose
```

四个数字依次为原箱数、原每箱件数、新每盒件数、新每箱盒数。`pieces` 保留件数，`cases` 保留箱数。`loose` 允许拆包，`whole` 只发整箱。单笔命令成功返回 `0`，交付条件待确认返回 `1`，参数格式错误返回 `2`。

### 用两张表核对整车货

安装 Node.js 24 或 26 后，在仓库根目录运行以下命令。第一条命令按预期返回 `1`，JSON 报告含三项差异。第二条比较两次备货，输出 CSV 并返回 `0`。

```sh
moon run cmd/audit --target js -- order examples/orders/orders.csv examples/orders/staged.csv
moon run cmd/audit --target js -- --csv recheck-order examples/orders/orders.csv examples/orders/staged.csv examples/orders/verified.csv
```

- [表格复核](cmd/audit/README.md)支持订单、分批出库、盘点和两轮复点。返回 `2` 表示没有有效报告，诊断给出来源表、物理行号和列号。支持管道输入。
- [JSON 批量试算](cmd/batch/README.md)逐行处理相互独立的换箱请求。试跑 `moon run cmd/batch --target js -- --file cmd/batch/example.json`，可看到两行成功、一行无法整箱、一行类型错误。
- [离线工作台](web/README.md)用 `node web/build.mjs` 构建。双击 `_build/offline/PackLedger.html` 即可使用，无需启动服务器。

## 接入 MoonBit 项目

假设客户确认保留 20 箱，仓库按新包装备了 19 箱。**订单比原来增加了多少？仓库还要补多少？** 下面用 `reconcile` 分别计算这两个差额。

在仓库之外新建示例项目，已有项目只需执行最后一条命令。

```sh
moon new packdemo --user example
cd packdemo
moon add Snow233/packledger
```

以下示例已用 `Snow233/packledger@0.3.0` 验证。将示例项目的 `cmd/main/moon.pkg` 替换为以下内容。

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
| `dispatch_progress`、`dispatch_trace` | 按订单和 SKU 回放 `Send` 与 `Void`。同单号同内容重试只计一次，同单号不同内容报错。整笔冲销保留原记录，逐笔轨迹能定位无效事件。 |
| `stocktake` | 对照同一时点的账面和实盘记录，逐个库位报告差异。 |
| [`@options.compare`](options/README.md) | 比较多个候选包装版本的整箱方案，可分别设置少发和多发容差。 |
| [`@sheets`](sheets/README.md) | `check_order`、`check_dispatch`、`check_inventory` 处理多张具名表格。`recheck_order` 和 `recheck_inventory` 对比两轮实物记录。 |

基础单位为 `piece`，数量范围为 0 至 2,147,483,647，包装倍率必须为正整数。超出范围会报错。商品和版本标识区分大小写。包装定义发生变化时应新建版本，原单继续使用原版本。

调用方负责保存箱规、客户确认结果和出库记录。PackLedger 不读取自然语言订单，不计算重量、体积或运费，也不会扣减库存或执行发货。

[版本记录](CHANGELOG.md) · [设计约定](docs/design.md) · [逐步核对示例](docs/walkthrough.md) · [公开接口清单](pkg.generated.mbti)

## 验证与许可

在 PackLedger 仓库根目录执行 `moon test --deny-warn` 即可运行默认后端测试。完整验证还需要 Node.js、C 编译环境和 Python 3。

```sh
sh scripts/check.sh
python3 scripts/check_package.py
```

第一条命令检查格式、类型、四个后端的构建和测试，以及命令行、批量输入和工作台计算。第二条命令校验打包内容，在独立项目中编译并运行本页示例、[多版本示例](options/README.md)和[表格核对示例](sheets/README.md)。[补料测试](materials_test.mbt)用独立枚举核对 27,972 组输入，[跨功能测试](lifecycle_test.mbt)覆盖 3,025 种发货拆分。[出库轨迹测试](trace_test.mbt)对照独立模型回放 4,096 种事件序列。

发布后运行 `python3 scripts/check_package.py --registry`，可在全新消费项目中改用 Mooncakes 上的指定版本核对三组示例。

核心库仅依赖 MoonBit 标准库，采用 [MIT 许可证](LICENSE)。项目使用 AI 辅助设计、编码、测试和文档编写。所有示例均为合成数据。
