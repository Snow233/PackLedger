# 用表格核对一批货

在仓库根目录运行下面的命令。读文件或管道需要 MoonBit 和 Node.js 24 或 26。只想算一批互不相关的换箱订单，可用 [cmd/batch](../batch/README.md)。

## 装车复核

```sh
moon run cmd/audit --target js -- order examples/orders/orders.csv examples/orders/staged.csv
moon run cmd/audit --target js -- order examples/orders/orders.csv examples/orders/verified.csv
```

第一条把[订单表](../../examples/orders/orders.csv)和[待发表](../../examples/orders/staged.csv)按商品编码对起来。六种货有三种需要再看，命令返回 `1`。第二条换用[复点后的清单](../../examples/orders/verified.csv)，全部相符，返回 `0`。

两张表里的 `boxes` 含义不同。看橙汁这两行就能分清。

```csv
sku,from,to,cases,old,inner,boxes,keep,policy
橙汁-01,v1,v2,20,10,3,4,cases,whole
```

原订单是 `v1` 版的 20 箱，每箱 10 件。换成 `v2` 后，每盒 3 件，**每箱 4 盒**。`keep` 填 `cases` 保留箱数，填 `pieces` 保留件数。`policy` 填 `whole` 只收整箱，填 `loose` 允许拆包。这里要求 20 个新箱，共 240 件。

```csv
sku,revision,cases,boxes,pieces
橙汁-01,v2,19,0,0
```

待发表记的是实物。`revision` 写实际版本，后三列依次填整箱数、**箱外另有几盒**、散件数。19 个整箱共 228 件，少了 12 件。这行对应的结果码是 `short`，差额 `delta` 为 `-12`。

订单表至少填一种商品，待发表尚无记录时可以只留表头。每种商品在每张表里各写一行。重复的商品不会自动合并。[异常清单](../../examples/orders/exceptions.csv)里还有同一商品登记两次、放错版本、漏记和单外商品的例子。

## 分批出库

```sh
moon run cmd/audit --target js -- dispatch examples/dispatch/orders.csv examples/dispatch/events.csv
```

每份[出库日志](../../examples/dispatch/events.csv)配[一行订单](../../examples/dispatch/orders.csv)。这份样单先发 7 箱，再发 5 箱，重传第一笔，最后冲销第二笔。`steps` 里的累计已发件数依次为 84、144、144、84。还欠 156 件，所以返回 `1`。

```csv
action,id,sku,revision,cases,boxes,pieces
send,OUT-01,橙汁-01,v2,7,0,0
send,OUT-02,橙汁-01,v2,5,0,0
send,OUT-01,橙汁-01,v2,7,0,0
void,OUT-02,,,,,
```

`send` 登记一笔发货。相同单号和相同内容只计一次。`void` 撤销整笔，用原单号，后五格都留空。冲销后重传原单也不会重新计入。若要改数量，冲销后另开单号。

记录按文件顺序处理，未发货时只写表头。单号重复且明细不同，或冲销时找不到原单，整份日志返回错误。余额看 `remaining` 和 `excess`，分别是欠发和超发件数。

## 库存盘点

```sh
moon run cmd/audit --target js -- inventory examples/inventory/catalog.csv examples/inventory/book.csv examples/inventory/counted.csv
```

[规格表](../../examples/inventory/catalog.csv)每种商品的每个版本写一行。表头为 `sku,revision,inner,boxes`，后两列是每盒件数和每箱盒数。整箱内没有内盒时，可以填每盒 1 件，再把每箱件数填在 `boxes`。

[账面表](../../examples/inventory/book.csv)和[实盘表](../../examples/inventory/counted.csv)都用 `location,sku,revision,cases,boxes,pieces`。第一列填库位，其余同待发表。两张表取同一时点的记录，至少一张有数据。

同一商品分放在两个库位要写两行。同一库位摆了新旧两版，也要分行核对。先按账面顺序列出结果，再列账外记录。规格表里有重复定义时，`refs` 指向最先冲突的两行。本例共 7 项，其中 5 项待查，返回 `1`。

## 对比两次点货

两次都要交完整清单。装车时共用一张订单，盘点时共用一套规格和账面。

```sh
moon run cmd/audit --target js -- recheck-order examples/orders/orders.csv examples/orders/staged.csv examples/orders/verified.csv
moon run cmd/audit --target js -- recheck-order examples/orders/orders.csv examples/orders/exceptions.csv examples/orders/verified.csv
moon run cmd/audit --target js -- recheck-inventory examples/inventory/catalog.csv examples/inventory/book.csv examples/inventory/counted.csv examples/inventory/counted.csv
```

第一条返回 `0`，原先三处差异都消了。第二条的本轮清单完全相同，却会返回 `1`。上一轮曾经多出一箱白桃，这次表里没写，去向还得另查。第三条把同一份实盘表读两遍，原有五处差异都还在，返回 `1`。

| `state` | 两次记录 |
| --- | --- |
| `resolved` | 上次有差异，这次有相符的实物记录 |
| `introduced` | 上次相符或没这一项，这次有差异 |
| `pending` | 两次都要查，原因可能不同 |
| `removed` | 上次有单外或账外记录，这次没列出 |

`previous` 和 `current` 各自带原表行号。缺哪一侧就省略哪一侧，CSV 对应位置留空。两轮都相符的项不出现在对比表里。`previous_blocked` 和 `current_blocked` 是各轮待查数。只有 `current_blocked` 和 `removed` 都为零时，`clear` 才为真。

## 管道和退出码

默认输出 JSON。想把结果交给同事看，加 `--csv`。下面从标准输入读待发表，把结果写入 `review.csv`。命令里的 `-` 只能用一次。

```sh
moon run cmd/audit --target js -- --csv order examples/orders/orders.csv - < examples/orders/verified.csv > review.csv
```

`--csv` 和 `--text` 放在命令名之前。加 `--text` 时，每个位置参数直接放一张表的全文，四个后端都支持。用 `--help` 查看参数顺序。

| 退出码 | 可以读到什么 |
| --- | --- |
| `0` | 报告完整，`clear` 为真 |
| `1` | 报告完整，还有差异、欠发、超发或去向不明的记录 |
| `2` | 没有报告，只有 JSON 错误信息。默认写到标准输出，加 `--csv` 时写到标准错误 |

装车和盘点报告中的 `rows` 按行给出 `code`、说明 `detail` 和原表位置 `refs`。`delta` 用实物减应发或账面。无法换算的件数在 JSON 中省略，CSV 对应位置留空。

表格有错时看 `errors`。`source` 指表名，`line` 和 `column` 是从 1 开始的行号和列号，`field` 指字段，`code` 给程序用，`message` 说明怎么改。每行先报一处问题。表头有错时先改表头。复点的上一份清单分别标为 `previous_staged` 或 `previous_counted`。文件打不开或命令参数写错时，看 `error.input`。文件按传入顺序从 1 编号，0 指命令本身。

## 文件格式

- 输入用 UTF-8，开头可以有 BOM。每张表可分别用逗号或制表符分列。第一条非空行是表头，列序可调，大小写和列名须与模板一致。
- 字段含分隔符时用双引号括起来。字段内的双引号写两次。每条记录占一行，接受 LF、CRLF 和 CR。空行跳过，仍计入行号。
- 数量填十进制非负整数，零要写 `0`。每级倍率至少为 1。单个数和换算后的单商品件数都不能超过 2,147,483,647。
- 商品编码、版本、库位和单号按原文匹配。首尾有空白或中间夹了控制字符时，程序会标出那一格，请在原表中改好。带前导零的编码在表格软件里按文本导入。
- CSV 报告带 UTF-8 BOM，用 CRLF 换行。可能被表格软件当成公式的文本前会加单引号，负差额仍是数字。程序要取原始编码时用 JSON。命令只读原表。

[在 MoonBit 里读表](../../sheets/README.md) · [在浏览器里查原始行](../../web/README.md)
