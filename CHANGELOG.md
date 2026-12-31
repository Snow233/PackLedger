# PackLedger 版本记录

## 0.3.1 · 2026-12-31

- [装车页](https://snow233.github.io/PackLedger/#review)列出少备、多备和包装不符各有几种。每行都能换算且两张表的总数相等时，页首会注明两边各有多少件。
- 复点时，若上轮多出的货这次没列出，页面单独提示还有几项去向待查。
- 导入框按当前表格解释列名。`boxes` 在订单表指每箱几盒，在待发表指箱外还有几盒。漏填或误填 0 时，会按所在列给出改法。
- [README](README.md)、[工作台说明](web/README.md)、命令行示例和接口说明改用同一套用词。报告的说明文字有调整，公开接口、结果码、表头和底稿格式沿用 0.3.0。

## 0.3.0 · 2026-12-31

- 新增 [`sheets`](sheets/README.md) 和 [`cmd/audit`](cmd/audit/README.md)。可以从 CSV 或 TSV 读入订单、待发表、库存和出库日志。出错时能查到原表行号和列名。
- `recheck_order` 和 `recheck_inventory` 对照两次点货。上轮单外或账外的商品本轮消失时，单列为 `removed`。
- 新增 `dispatch_trace`，每笔发货、重传、冲销后都能查到余额。只读最终余额仍用 `dispatch_progress`。
- [工作台](web/README.md)可以从试算创建订单底稿、登记分批发货、复点和导出报告。提供[离线版](https://snow233.github.io/PackLedger/PackLedger.zip)。
- 根库和 `options` 保留 0.2.0 的调用方式。根库支持自定义包装层级，表格模板用箱、盒、件。

## 0.2.0

实现包装换算、限量分装和补料试算。支持比较几种整箱装法、核对待发清单、回放出库日志和分库盘点。提供单笔命令、批量 JSON 输入和离线演示。
