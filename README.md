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
