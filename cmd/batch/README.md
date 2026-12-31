# 用 JSON 批量试算换箱订单

`cmd/batch` 按数组顺序逐笔调用 `@packledger.plan`。同一商品可以在不同订单里出现多次，靠返回的 `row` 找回原单。若要把订单和仓库的待发表对起来，用 [cmd/audit](../audit/README.md)。

## 试两种输入

进入仓库根目录。原生版可以直接接收一个 JSON 参数。用 Node.js 24 或 26 还可以读文件或管道。

```sh
moon run cmd/batch --target native -- '[{"sku":"A","cases":20,"old":10,"inner":3,"boxes":4,"keep":"cases","policy":"whole"}]'
moon run cmd/batch --target js -- --file cmd/batch/example.json
```

[example.json](example.json) 里有四笔订单。第一笔按原箱数发，要备 240 件。第二笔只要 200 件，又要求整箱，最后 8 件装不满一箱。第三笔把 `20` 写成了字符串 `"20"`。第四笔允许拆包，200 件能装成 16 箱、2 盒和 2 件。

第二条命令会返回 `1`。两笔算出了装法，另外两笔各有一条错误信息。第二笔的错误里写出了余下的 8 件和凑满一箱还差的 4 件。

```json
{"row":2,"sku":"B","ok":false,"error":{"code":"split_required","field":"policy","reason":"只发整箱会余 8 件，再加 4 件才能装满。请确认能否拆包或换规格","remainder":8,"shortfall":4}}
```

## 七个字段

输入用 UTF-8，最外层是一个非空数组。每个对象只填下面七项，不能多也不能少。

| 字段 | 填什么 |
| --- | --- |
| `sku` | 商品编码。非空字符串，首尾不留空格 |
| `cases` | 原订单箱数，可以填 0 |
| `old` | 原包装每箱件数，至少 1 |
| `inner` | 新包装每盒件数，至少 1 |
| `boxes` | 新包装每箱盒数，至少 1 |
| `keep` | `cases` 保留箱数，`pieces` 保留件数 |
| `policy` | `whole` 只收整箱，`loose` 允许拆到盒或件 |

数字直接写成十进制整数，不加引号、小数点或指数。数值和换算结果上限均为 2,147,483,647。这里用 `r1` 代表旧包装，`r2` 代表新包装。原单里混有整箱和散件、需要自定包装层级或版本号时，可以[直接调用库](../../docs/design.md)。

## 读返回值

程序向标准输出写一份 JSON。退出码为 `0` 时每行都有装法，为 `1` 时有些行需要处理。两种情况下都能读到成功笔数 `accepted`、失败笔数 `blocked` 和逐笔结果 `rows`。`row` 从 1 开始，读不到商品编码时 `sku` 为 `null`。

`ok=true` 时看 `plan`。`before` 是原单件数，`after` 是应发件数，`delta` 是后者减前者。`kept` 记下保留的数量和单位，`piecesPerCase` 是新包装每箱几件。`proposal` 从大到小列分装数量，每项有 `unit` 和 `count`，其中 `piece` 表示散件。

`ok=false` 时看 `error`。按 `code` 处理，`field` 指出要改的字段，`$` 指整行。`reason` 供人阅读。

- `missing`、`unknown`、`type`、`range`、`choice` 分别表示缺字段、多字段、类型错、数值越界和选项无效。
- `invalid_sku`、`overflow`、`invalid_change` 分别表示编码无效、换算溢出或包装变更有误。
- `split_required` 表示整箱装不完。`remainder` 是余件数，`shortfall` 是凑满下一箱还差的件数。

退出码为 `2` 时整批没法处理，读顶层的 `error.code` 和 `error.reason`。`usage` 表示命令参数有误，`input` 表示文件读取或编码有误，`invalid_json` 包括语法错和键名重复，`invalid_batch` 表示数组为空或顶层类型不对。

## 从 Node.js 调用

在仓库根目录编译并检查两种版本。

```sh
moon build cmd/batch --target js
moon build cmd/batch --target native
node cmd/batch/check.mjs
```

把下面的代码保存为仓库根目录的 `batch-demo.mjs`，运行 `node batch-demo.mjs`。参数 `-` 让命令从标准输入读取订单。整批输入和输出都要占用内存，大文件可以分批传入。

```js
import { readFileSync } from 'node:fs';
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

const orders = JSON.parse(readFileSync('cmd/batch/example.json', 'utf8'));
const result = planOrders(orders);
console.log(`共 ${result.rows.length} 笔，算出装法 ${result.accepted} 笔，待处理 ${result.blocked} 笔`);
```

```text
共 4 笔，算出装法 2 笔，待处理 2 笔
```

这段示例为输出预留了 8 MiB 缓冲区。原生版路径是 `_build/native/debug/build/cmd/batch/batch.exe`，把整个 JSON 作为首个参数传入。[集成测试](check.mjs)比较两种后端的结果，也会检查 4,096 行管道输出的末行。
