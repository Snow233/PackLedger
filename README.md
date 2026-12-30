# PackLedger

PackLedger is a MoonBit library for changing unit packs without silently changing an order. It models a particular SKU and a specific packaging revision.

一款货物原来每箱 10 件，客户订了 20 箱。新版包装每箱 12 件。客户说“改成新箱规”时，仓库该发多少件？

| 客户补充的约束 | 应发 | 核对结论 |
| --- | ---: | --- |
| 仍发 20 箱 | 240 件 | 比原单多 40 件 |
| 仍发 200 件，允许散件 | 16 箱和 8 件 | 总件数保持不变 |
| 仍发 200 件，只发整箱 | 暂停 | 差 4 件才够第 17 箱 |
| 没给约束或同时要求两个条件 | 暂停 | 先确认保留哪个数量 |

[设计与验收实例](docs/design.md) · [MIT](LICENSE)

## 运行

使用 MoonBit v1.0.0-rc3 的稳定版工具链和随附的标准库，不需要额外依赖。

```sh
moon check --deny-warn
moon test --deny-warn
moon test --deny-warn --target all
```

最后一条跨后端测试还需要 Node.js 和本机编译环境。只跑默认的 wasm-gc 测试不要求这两项。

核心接口为 [plan 和 pieces](convert.mbt)。[黑盒测试](convert_test.mbt) 包括 8,320 组由旧箱规、新箱规和箱数构成的穷举组合，逐组检查两个不同约束、整除判断及来回转换。

## 试算一单

```sh
moon run cmd/main
moon run cmd/main -- 20 10 3 4 cases whole
moon run cmd/main -- 20 10 3 4 pieces loose
moon run cmd/main -- 20 10 3 4 pieces whole
```

第一条依次演示三种结果。其余命令的四个数字分别为原箱数、原每箱件数、新每盒件数、新每箱盒数。最后一条会报告余 8 件并返回退出码 1，表示需人工确认。参数数量或整数格式有误时返回 2。

- `cases` 保留箱数，`pieces` 保留总件数。
- `whole` 只按整箱出货，`loose` 允许拆成盒和件。
- [完整验证脚本](scripts/check.sh) 覆盖格式、严格类型检查、四后端测试以及每个后端的实用命令和退出码。

## 在应用中接入

[公开接口清单](pkg.generated.mbti) 由 MoonBit 编译器生成。CLI 只实现最常见的两层箱规。库接口可按需定义更多层级。

| 接口 | 输入、输出及约束 |
| --- | --- |
| `pieces(spec, lot)` | 校验商品与版本，把多个计量行折成件数。空清单不等于零。 |
| `plan(change)` | 返回可核查的原件数、新件数、倍率、差额和装箱明细，或结构化原因。 |
| `reconcile(changes, staged)` | 在同一张订单内按 SKU 比对待发单。逐项诊断漏发、多发、版本过期、重复、额外项目及包装不符。 |
| `report.is_clear()` | 非空且每一项都符合才返回 true。相等的总件数无法抵消单个 SKU 的错误。 |

[逐行复核示例与独立验证](docs/walkthrough.md) · [复核测试](reconcile_test.mbt)

## 使用边界

- 使用 0 至 2,147,483,647 的整数件数。所有层级倍率须为正整数，换算和累加超过范围就报告错误。拒绝缺失的约束和多重指令。
- 基础单位固定为 `piece`。标识符区分大小写，不能使用空字符串或带前后空格、制表符、换行符、全角空格的名称。请先在应用侧维护 SKU、层级名称及其别名映射。
- 对账时，一个 SKU 在同一张订单中有一个变更请求和一个待发批次。同一批次内可以列出多条数量，多个批次请先明确业务归属。调用方负责保存 SKU 与版本对应的权威箱规，也应确认新旧层级名称确实同义。
- 本库按已确认的结构化输入计算，不能替客户判断保留量。请由业务人员确认最终出库。

## 来源与复现

本项目使用 AI 辅助设计、实现、测试和编写文档。示例数据均为合成，未接入生产订单或外部推理服务。仅依赖 MoonBit 标准库。为便于复现，首次验证采用 moon 0.1.20261218、moonc v1.0.0-rc3+59b6157b9，目标为 wasm、wasm-gc、js 和 native。
