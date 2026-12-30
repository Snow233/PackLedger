# 批量换规核算

把导出的多笔整箱订单交给 `cmd/batch`。每一笔独立调用 `@packledger.plan`，按输入顺序返回可执行的装箱方案或首个阻塞原因。相同 SKU 可以出现多次，按行号关联原单。此命令只做核算，不发送或修改订单。

## 运行

从项目根目录执行。Node.js 文件和管道入口需要 `process.getBuiltinModule`，已使用 Node.js 26.6 验证。原生版直接传入一个 JSON 参数。

```sh
moon run cmd/batch --target native -- '[{"sku":"A","cases":20,"old":10,"inner":3,"boxes":4,"keep":"cases","policy":"whole"}]'
moon run cmd/batch --target js -- --file cmd/batch/example.json
```

第二条命令演示一批四笔订单，预期退出码为 1。第一笔保留 20 箱，从 200 件变为 240 件。第二笔保留 200 件且只准整箱发货，余 8 件，再加 4 件才能凑整。第三笔的箱数误写成字符串。第四笔允许拆包，200 件配成 16 箱、2 盒和 2 件。

## 输入约定

UTF-8 文档的顶层是非空数组，每一项包含下列七个必填字段。未知字段会被拒绝。数字须用十进制 JSON 整数字面量，禁止小数、指数、数字字符串或自动取整。数值和换算结果不得超过 2147483647。

| 字段 | 含义 | 取值 |
| --- | --- | --- |
| `sku` | 商品标识 | 无首尾空格的非空字符串 |
| `cases` | 原订单箱数 | ≥ 0，显式零箱有效 |
| `old` | 原每箱件数 | ≥ 1 |
| `inner` | 新每盒件数 | ≥ 1 |
| `boxes` | 新每箱盒数 | ≥ 1 |
| `keep` | 保留量 | `cases` 保箱数，`pieces` 保总件数 |
| `policy` | 出货约束 | `whole` 只发整箱，`loose` 可拆至盒和件 |

此入口将原箱规与新箱规映射到 `r1` 和 `r2`。混合单位原单、自定义层级和版本号可直接调用模块的 `plan(Change)`。

## 输出与错误处理

标准输出为一份 JSON 文档。退出码 0 表示全部通过，1 表示至少一笔被阻塞。两者均返回 `accepted`、`blocked` 和 `rows`，行号 `row` 从 1 开始，无法读取的 `sku` 为 null。

- `ok=true` 的 `plan` 包含原件数 `before`、应发件数 `after`、带符号差额 `delta`、保留量 `kept`、新每箱件数 `piecesPerCase` 和按大单位优先的 `proposal` 列表。数量对象包含 `unit`（箱、盒或 piece）和 `count`。
- `ok=false` 返回 `error.code`、字段 `field`（`$` 代表整行）和中文 `reason`。业务系统可按错误码分流，无须解析说明文字。格式校验有 `missing`、`unknown`、`type`、`range`、`choice`，换规校验有 `invalid_sku`、`overflow`、`invalid_change` 和 `split_required`。最后一种额外给出余件数 `remainder` 和凑整缺件数 `shortfall`，供人工确认，程序不会自动补货。
- 退出码 2 表示整份输入不可处理，返回顶层 `error.code` 和 `error.reason`。参数错误为 `usage`，读取或编码错误为 `input`，语法错误及重复键为 `invalid_json`，非数组或空数组为 `invalid_batch`。

例如第二行的实际返回值如下。

```json
{"row":2,"sku":"B","ok":false,"error":{"code":"split_required","field":"policy","reason":"按 箱 出货余 8 件，再加 4 件可凑整，须先确认","remainder":8,"shortfall":4}}
```

## 应用集成与回归验证

先编译一次，之后调用生成的程序。JS 支持把 `-` 作为参数从标准输入读取，避免命令行长度限制。输入和结果整批驻留内存，大文件请按订单拆为多批。业务程序使用参数数组传值，勿拼接 shell 命令。

```sh
moon build cmd/batch --target js
moon build cmd/batch --target native
node cmd/batch/check.mjs
```

[check.mjs](check.mjs) 用 Node 标准库演示如何处理各退出码、读取 JSON、核对两端结果并验证 4096 行管道输出完整性。下列最小调用适合小批次，调用方可按估计的输出大小调整缓冲区。

```js
import { spawnSync } from 'node:child_process';

function planOrders(orders) {
  const cli = '_build/js/debug/build/cmd/batch/batch.js';
  const result = spawnSync(process.execPath, [cli, '-'], {
    input: JSON.stringify(orders), encoding: 'utf8', maxBuffer: 8 * 1024 * 1024
  });
  if (result.error) throw result.error;
  if (result.status === 2) throw new Error(JSON.parse(result.stdout).error.reason);
  if (![0, 1].includes(result.status)) throw new Error(result.stderr || 'batch failed');
  return JSON.parse(result.stdout);
}
```

原生程序可按相同协议调用 `_build/native/debug/build/cmd/batch/batch.exe`，将完整 JSON 作为首个参数。
