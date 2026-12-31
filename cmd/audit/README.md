# 核对订单、盘点和出库记录

`cmd/audit` 读取同一业务下的多张表。订单与备货按商品编码匹配，盘点还要匹配包装版本和库位，出库按日志原有顺序回放。只需逐行试算互相独立的订单时，可用 [JSON 批量试算](../batch/README.md)。

## 运行样单

在仓库根目录安装好 MoonBit 和 Node.js 后，逐条运行下列命令。含差异的样单会返回 `1`，仍会生成完整报告。

```sh
moon run cmd/audit --target js -- order examples/orders/orders.csv examples/orders/staged.csv
moon run cmd/audit --target js -- order examples/orders/orders.csv examples/orders/verified.csv
moon run cmd/audit --target js -- inventory examples/inventory/catalog.csv examples/inventory/book.csv examples/inventory/counted.csv
moon run cmd/audit --target js -- dispatch examples/dispatch/orders.csv examples/dispatch/events.csv
```

| 样单 | 预期结果 | 退出码 |
| --- | --- | ---: |
| 首次备货 | 6 个商品中 3 个相符。橙汁少 12 件，苏打多 12 件，乌龙茶按盒登记却要求整箱。 | 1 |
| 重新备货并复点 | 6 个商品全部相符。 | 0 |
| 三个仓库盘点 | 共 7 项。2 项相符，5 项待查，包括少盘、多盘、未盘和账外记录。 | 1 |
| 出库日志 | 首批 84 件，次批 60 件。首批重试只计一次，次批整笔撤销。有效已发 84 件，欠 156 件。 | 1 |

`--csv` 放在业务名之前。使用 `-` 可从标准输入读取其中一张表。将结果重定向到新文件时请检查退出码，避免把空文件当成复核通过。

```sh
moon run cmd/audit --target js -- --csv order examples/orders/orders.csv - < examples/orders/verified.csv > review.csv
```

默认输出 JSON。返回 `0` 表示全部相符或已发足，`1` 表示有完整报告且需要复核，`2` 表示输入有误，无法出具报告。返回 `2` 时默认输出 JSON 诊断，使用 `--csv` 时诊断会写入标准错误。`--help` 列出参数。四个后端都支持 `--text`，此时每个位置参数都是一张完整表格的文本。直接读取文件或管道需要 JS 后端。

## 每张表怎么填

使用 UTF-8 编码，允许文件开头的 BOM。第一条非空行为表头。每张表可单独采用逗号或制表符分隔。允许调换列顺序，列名大小写须与模板一致，不能缺列、重名或添列。含分隔符的值用双引号包围，值中的双引号写两次。每条记录占一个物理行，支持 LF、CRLF 和 CR。完全空行跳过，行号仍按原文件计算。

数量用十进制非负整数，空值不表示零。每级包装倍率须为正整数，单商品的换算结果和各数量上限均为 2,147,483,647。编码、版本、库位和单号按原文匹配，不能有首尾空白或控制字符。含前导零的编码在表格软件中请按文本导入。核对报告供阅览，程序对接请用 JSON 保留原始编码。

### 装车复核

- [订单表](../../examples/orders/orders.csv)的 `sku` 是商品编码。`from`、`to` 分别为原包装和新包装的版本号。`cases` 是原单箱数，`old` 是原每箱件数，`inner` 是新每盒件数，`boxes` 是新每箱盒数。`keep` 填 `cases` 保留箱数，填 `pieces` 保留总件数。`policy` 填 `whole` 只收整箱，填 `loose` 允许使用更小单位。
- [待发表](../../examples/orders/staged.csv)填写 `sku,revision,cases,boxes,pieces`，即商品、实物版本、整箱数、整箱以外的盒数、其余散件。每个商品一行。比如 16 箱、2 盒、2 件写成 `柚茶-04,v2,16,2,2`。
- [复点清单](../../examples/orders/verified.csv)用于演示修正后三处差异的核对结果。[异常清单](../../examples/orders/exceptions.csv)覆盖版本不符、重复备货、漏项和单外商品。实际操作需先核实实物，再改表重算。
- 订单至少一行。只有表头的待发表代表尚未登记任何商品。缺少记录和明确备货为零会得到不同结果。重复商品要先查清原始记录，工具不会擅自相加。

### 库存盘点

[规格表](../../examples/inventory/catalog.csv)填写 `sku,revision,inner,boxes`，最后两列分别为每盒件数和每箱盒数。只有整箱的包装可按每盒 1 件、每箱若干盒登记。[账面表](../../examples/inventory/book.csv)和[实盘表](../../examples/inventory/counted.csv)均比待发表多一列 `location` 表示库位。两份清单采用同一盘点时点，至少一份有数据。

同一商品的不同包装版本可以同时存在。结果先按账面顺序排列，再列出实盘发现的账外记录。仅检查账面或实盘出现的组合。每个商品、版本和库位只报告一个首要问题，修正后可再次核对。规格重复时会指向前两条冲突定义。

### 分批出库

[单行订单表](../../examples/dispatch/orders.csv)格式同装车订单，恰好一行数据。[出库日志](../../examples/dispatch/events.csv)在待发表前增加两列 `action,id`。

- `send,OUT-01,橙汁-01,v2,7,0,0` 登记一笔 7 箱出库。重复提交完全相同的记录，变化量为零。同一单号数量不同会报错。
- `void,OUT-01,,,,,` 撤销该单号整笔记录，其他五个字段留空。作废后再次收到原记录不会恢复发货。更正数量须使用新单号。
- 无事件时保留表头。日志中的错误会使整次回放失败。每个单号仅在当前订单的日志内有效，记录顺序由调用者保证。

## 如何读取输出

`clear` 表示本次核算是否相符。装车与盘点报告的 `rows` 含结论码 `code`、处理说明 `detail` 和原表位置 `refs`。`delta` 统一为实际减目标。只有具备可比较数量时才有该字段，无法解释的数量在 JSON 中省略，CSV 中留空。出库报告的 `steps` 列出每笔变动和有效已发量，末尾分别给出欠发量 `remaining` 和超发量 `excess`。

解析失败时，`errors` 数组给出来源、从 1 开始的物理行号和列序号、字段名、原因及错误码。每条数据行先给一个需修正的问题。表头无法解析时停止读取该表。无法读取文件、编码有误或参数缺失时，`error.input` 指向从 1 开始的文件参数，`0` 代表命令本身。

CSV 报告使用 UTF-8 BOM 和 CRLF。可能被表格软件当成公式的文本会加单引号前缀，负的数量差额仍为数值。导入和导出均不写回原表，也不改动库存。

[在 MoonBit 中调用表格接口](../../sheets/README.md)

## 比较两次复点

保持订单不动，给出两份完整的待发表，或固定规格表与同一时点的账面表，给出两份完整的实盘表。两种复点命令都支持 `--csv`、`--text` 和单个标准输入 `-`。

```sh
moon run cmd/audit --target js -- recheck-order examples/orders/orders.csv examples/orders/staged.csv examples/orders/verified.csv
moon run cmd/audit --target js -- recheck-order examples/orders/orders.csv examples/orders/exceptions.csv examples/orders/verified.csv
moon run cmd/audit --target js -- recheck-inventory examples/inventory/catalog.csv examples/inventory/book.csv examples/inventory/counted.csv examples/inventory/counted.csv
```

第一条命令的三项差异全部解决，退出码为 `0`。第二条命令中，上轮的白桃没有出现在本轮，不能仅凭删行认定已处理，退出码为 `1`。第三条命令刻意把同一份实盘表读两遍，五项差异仍然存在，退出码为 `1`。

| 复点码 | 结果 | 判断依据 |
| --- | --- | --- |
| `resolved` | 已解决 | 上轮有问题，本轮有相符记录。 |
| `introduced` | 新增差异 | 上轮相符或没有此项，本轮有问题。 |
| `pending` | 仍待复核 | 两轮都有问题，问题类型可以发生变化。 |
| `removed` | 本轮未列 | 上轮出现的单外或账外记录本轮未列出，去向还需查明。 |

两个轮次都相符的项目不列入复点报告。`previous_blocked` 和 `current_blocked` 分别统计两轮各自的待查项。只有 `current_blocked` 与 `removed` 同时为零，复点的 `clear` 才为真。每一项的 `previous` 和 `current` 含各自的核对结果及来源行。缺少一侧时不生成该侧记录，CSV 中相应单元格留空。上轮文件格式有误时，诊断来源标为 `previous_staged` 或 `previous_counted`。
