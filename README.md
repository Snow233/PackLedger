# PackLedger

PackLedger is a MoonBit library for changing unit packs without silently changing an order. It models a particular SKU and a specific packaging revision.

一款商品原来每箱 10 件，客户订了 20 箱。新版包装每盒 3 件，每箱 4 盒，合计 12 件。客户说“改成新箱规”时，仓库该发多少件？

| 客户补充的约束 | 应发 | 核对结论 |
| --- | ---: | --- |
| 仍发 20 箱 | 240 件 | 比原单多 40 件 |
| 仍发 200 件，允许散件 | 16 箱、2 盒、2 件（每盒 3 件） | 总件数保持不变 |
| 仍发 200 件，只发整箱 | 暂停 | 差 4 件才够第 17 箱 |
| 没给约束或同时要求两个条件 | 暂停 | 先确认保留哪个数量 |

[设计与验收实例](docs/design.md) · [MIT](LICENSE)

## 跑一张样单

安装 [MoonBit 工具链](https://www.moonbitlang.com/download/) 和随附的标准库。最低验证版本为 `moonc v1.0.0-rc3`。试算命令只需要 MoonBit，无需业务账号或外部服务。

```sh
git clone https://github.com/Snow233/PackLedger.git
cd PackLedger
moon version --all
moon run cmd/main
moon test --deny-warn
```

第一张样单保留 20 箱，改成每箱 12 件后应发 **240 件**。第二张保留 200 件，允许拆包，得到 **16 箱、2 盒、2 件**。第三张同时坚持 200 件和整箱出货，程序会指出 **余 8 件，还差 4 件才能凑整**。三种结果对应不同的客户要求。

## 给自己的项目接入换箱核算

以下例子使用 Mooncakes 上的包名 `Snow233/packledger`。在新的工作目录创建调用方。

```sh
moon new packdemo --user example
cd packdemo
moon add Snow233/packledger
```

将 `cmd/main/moon.pkg` 的内容替换为以下配置。

```moonbit-package
import {
  "Snow233/packledger",
}

pkgtype(kind: "executable")
```

用下面的代码替换 `cmd/main/main.mbt`。仓库已经按新包装备了 19 箱，客户仍要 20 箱。程序先确定应发量，再比较实物清单。

```mbt
///|
fn main {
  let change : @packledger.Change = {
    previous: { sku: "A", revision: "r1", layers: [{ unit: "箱", count: 10 }] },
    target: { sku: "A", revision: "r2", layers: [{ unit: "箱", count: 12 }] },
    order: { sku: "A", revision: "r1", amounts: [{ unit: "箱", count: 20 }] },
    instructions: [KeepCount("箱")],
    ship_unit: "箱",
    policy: WholeOnly,
  }
  let staged : @packledger.Lot = {
    sku: "A", revision: "r2", amounts: [{ unit: "箱", count: 19 }],
  }
  let report = @packledger.reconcile([change], [staged])
  match report.rows[0].outcome {
    Difference(p, actual, delta) =>
      println("应发 \{p.after} 件，已备 \{actual} 件，备货差额 \{delta} 件")
    Matched(_) => println("待发清单相符")
    _ => println("请复核商品、版本和包装要求")
  }
}
```

执行 `moon run cmd/main` 应得到下面一行。

```text
应发 240 件，已备 228 件，备货差额 -12 件
```

订单比原来多了 40 件，仓库还差 12 件。`Plan.delta` 比较新旧订单，`Difference` 的第三个字段比较待发与应发，两个差额不能混用。

## 回归验证

在 PackLedger 仓库根目录执行 `sh scripts/check.sh`，需要 Node.js 24 或 26 及本机 C 编译环境。脚本执行格式、类型检查、四后端构建与测试，验证命令退出码、批量 JSON 输入和离线试算。只跑默认后端的 `moon test` 无需 Node.js 或 C 编译器。

[GitHub Actions](https://github.com/Snow233/PackLedger/actions/workflows/ci.yml) 还会核对公开接口，打包后在临时工作区编译本页的调用方示例和[多版本比较示例](options/README.md)。本地复现这一步需要 Python 3，执行 `python3 scripts/check_package.py`。该步骤不会发布包。

核心接口为 [plan 和 pieces](convert.mbt)。包材补料接口见 [docs/materials.md](docs/materials.md)。[黑盒测试](convert_test.mbt) 遍历 8,320 组旧箱规、新箱规和箱数的组合，逐组检查两种约束、整除判断和来回转换。[跨功能测试](lifecycle_test.mbt) 核对 3,025 种发货拆分，检查分装、盘点、重复发送、冲销和补发是否一致。

## 离线试算与备货对照

运行 `node web/build.mjs`，打开 `_build/offline/PackLedger.html`。这是一个内嵌 MoonBit 核心的单文件工作台，包含换箱试算、包材试配和出库复核三个页面。换箱试算并排比较三种交付条件，包材试配在库存不足时给出只补一种包材的最少方案，出库复核回放两批固定单号并支持整笔冲销。页面可以打印试算单或导出 CSV。[试算器与复核方法](web/README.md) 说明如何区分订单增加 40 件和仓库少备 40 件。页面使用编译到 JavaScript 的 MoonBit 核心库，数据只在本地处理。

## 自定义订单参数

```sh
moon run cmd/main
moon run cmd/main -- 20 10 3 4 cases whole
moon run cmd/main -- 20 10 3 4 pieces loose
moon run cmd/main -- 20 10 3 4 pieces whole
```

第一条依次演示三种结果。其余命令的四个数字分别为原箱数、原每箱件数、新每盒件数、新每箱盒数。最后一条会报告余 8 件并返回退出码 1，表示需人工确认。数字须为 0 至 2,147,483,647 之间的十进制整数。参数个数、数字格式或选项有误时返回 2。箱规倍率为零等业务条件无效时返回 1。

- `cases` 保留箱数，`pieces` 保留总件数。
- `whole` 只按整箱出货，`loose` 允许拆成盒和件。
- [完整验证脚本](scripts/check.sh) 覆盖格式、严格类型检查、四后端测试以及每个后端的实用命令和退出码，另测批量接口和离线试算器。

## 比较可用的新箱规

[整箱方案比较](options/README.md) 同时计算同一商品的多种新箱规。以原单 200 件为例，每箱 12 件时可装 16 箱少 8 件，或 17 箱多 4 件。每箱 20 件则正好 10 箱。调用方可以分别设置允许少发和多发的件数，区分件数相符、需要客户确认和超出容差的方案。库不会替客户选定版本或更改订单。

## 批量核算订单

[批处理入口](cmd/batch/README.md) 接收 JSON 数组，逐行输出换规方案或待确认的具体原因。一笔填错不会阻塞其余订单。JS 版本可以从文件和标准输入读取，原生程序可以接收 JSON 参数。

```sh
moon run cmd/batch --target js -- --file cmd/batch/example.json
```

[样例](cmd/batch/example.json) 含四笔记录。两笔通过，一笔无法整箱，一笔箱数字段类型有误，因此整体退出码为 1。无效文档返回 2，全部通过返回 0。

## 在应用中接入

[公开接口清单](pkg.generated.mbti) 由 MoonBit 编译器生成。CLI 只实现最常见的两层箱规。库接口可按需定义更多层级。

| 接口 | 输入、输出及约束 |
| --- | --- |
| `pieces(spec, lot)` | 校验商品与版本，把多个计量行折成件数。空清单不等于零。 |
| `plan(change)` | 返回可核查的原件数、新件数、倍率、差额和装箱明细，或结构化原因。 |
| `reconcile(changes, staged)` | 在同一张订单内按 SKU 比对待发单。逐项诊断漏发、多发、版本过期、重复、额外项目及包装不符。 |
| `repack(spec, goods, limits)` | 在可用包装容量内重新组合箱、盒和散件，报告余量。 |
| `stocktake(specs, book, counted)` | 逐 SKU、版本和库位比较账面与实盘数量，列出差异和缺失数据。 |
| `dispatch_progress(change, events)` | 按出库单号累计分批发货，处理重试、整笔冲销、欠发补货建议与超发数量。 |
| `report.is_clear()` | 非空且每一项都符合才返回 true。相等的总件数无法抵消单个 SKU 的错误。 |

[逐行复核示例与独立验证](docs/walkthrough.md) · [复核测试](reconcile_test.mbt)

## 使用边界

- 使用 0 至 2,147,483,647 的整数件数。所有层级倍率须为正整数，换算和累加超过范围就报告错误。拒绝缺失的约束和多重指令。
- 基础单位固定为 `piece`。标识符区分大小写，不能使用空字符串或带前后空格、制表符、换行符、全角空格的名称。请先在应用侧维护 SKU、层级名称及其别名映射。
- 单次快照接口 `reconcile` 对每个 SKU 接受一个变更请求和一个待发批次，同一批次内可以列出多条数量。多个出库批次使用 `dispatch_progress`，按订单和 SKU 分开回放。调用方负责保存 SKU 与版本对应的权威箱规，也应确认新旧层级名称确实同义。
- 本库按已确认的结构化输入计算，不能替客户判断保留量。请由业务人员确认最终出库。

## 来源与复现

本项目使用 AI 辅助设计、实现、测试和编写文档。示例数据均为合成，未接入生产订单或外部推理服务。仅依赖 MoonBit 标准库。为便于复现，首次验证采用 moon 0.1.20261218、moonc v1.0.0-rc3+59b6157b9，目标为 wasm、wasm-gc、js 和 native。

## 现场只有一个空箱，怎样装下 32 件？

`repack(spec, goods, limits)` 在同一 SKU、同一版本下，把原来的混合计量行合并，按可用包材重新分装。假定每箱装 4 盒，每盒 3 件，原货为 2 箱、2 盒、2 件，共 32 件。若还有 1 个空箱、7 个空盒，允许最多 2 个散件，结果是 1 箱、6 盒、2 件。若只许用箱且备有足够的箱子，最多装 2 箱，返回 `Err(Unassigned(..., 8))`，剩余 8 件必须另行处置。

`limits` 是带版本的容量上限。缺省层级不可用，缺省 `piece` 时禁止散件；重复限额、负数或版本错误会终止计算。层级由整数倍率构成，高层是低层件数的整倍数，因此按从大到小的顺序优先占用可用包装能得到最大的不超量分装数。算法先用剩余件数除以倍率，再与容量上限取小值，避免直接把全部库存换算成件数而溢出。无法装入任何一件时错误中的部分方案明细为空。调用方只能把 `Ok` 当作完整方案。

[分装回归测试](repack_test.mbt) 枚举 3,328 组需求量与容量限制，对每组逐一试遍允许的箱、盒和散件数量，用独立枚举得出的最大可装件数核对算法。

## 分批出库时怎样避免重算？

`Send(id, lot)` 记录发货，`Void(id)` 冲销整笔记录。每次调用 `dispatch_progress` 都从头按顺序回放同一商品的完整事件日志。重复提交完全相同的出库数据或重复冲销不会改变发货量，记录号会出现在 `ignored_replays` 中。已冲销的单号无法复用。相同单号内容不一致、先冲销再发货、批次版本错误、违反整箱约束或累计溢出时，整个复核返回错误。

成功时返回实际已发数量、欠发数、超发数与建议补发明细，以及有效、冲销和重放的单号。举例来说，20 箱先发 7 箱再发 5 箱，系统建议补 8 箱。若已发 21 箱，每箱 12 件，超发量就是 12 件。[回放测试](dispatch_test.mbt) 覆盖 20 箱的所有两次拆分、冲销后重放以及临界累计值。

## 同一商品换包装后怎样盘点？

给 `stocktake(specs, book, counted)` 提供箱规目录、账面库存和实盘记录。每条 `Bin` 包含库位与带 SKU、版本、计量明细的 `Lot`。每个 SKU 和版本在目录中必须能找到唯一箱规。核算以 SKU、版本和库位组成的三元组为键。结果按照账面顺序排列，最后附上实盘发现的额外条目。

| 库位 | 版本 | 账面 | 实盘 | 结论 |
| --- | --- | ---: | ---: | --- |
| 北仓 | 旧版，10 件一箱 | 1 箱 | 8 件 | 少 2 件 |
| 北仓 | 新版，12 件一箱 | 1 箱 | 4 盒，每盒 3 件 | 相符 |
| 南仓 | 新版，12 件一箱 | 1 箱 | 14 件 | 多 2 件 |

全仓合计都是 34 件。逐项比较能同时发现两处差异。`Variance(book, counted, delta)` 的差额按实盘减账面计算。没有实盘记录会返回 `Uncounted`；实盘为零则按实测零件数核对。未入账、重复快照、未知版本、无效单位等问题分别报告。[盘点测试](stocktake_test.mbt) 还覆盖了标识符含有分隔符时的键冲突。调用方负责按同一盘点时刻提供快照。
