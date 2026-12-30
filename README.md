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
