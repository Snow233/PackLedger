# PackLedger 版本记录

## 0.3.0 · 2026-12-31

[试用装车复核](https://snow233.github.io/PackLedger/#review) · [下载单文件工作台](https://snow233.github.io/PackLedger/PackLedger.zip) · [使用示例](README.md)

### 开发者接口

- 新增 [`sheets`](sheets/README.md)。用 `check_order`、`check_dispatch`、`check_inventory` 从 CSV 或 TSV 核对待发、出库与库存。解析错误给出来源、行列、字段和原因。可计算的数量差异与无法核实的缺失值分开表示。
- `recheck_order` 和 `recheck_inventory` 在同一份订单或账面下对比两轮实物清单。上轮单外或账外记录本轮消失时单独提示。
- 新增 `dispatch_trace`，可以查到每一次发货、重复提交和冲销对累计件数的影响，以及出错事件在日志中的位置。仅需期末余额时仍可使用 `dispatch_progress`。
- 根库和 `options` 保留 0.2.0 的调用方式。根库允许任意命名的多级包装。表格模板固定为箱、盒、件，便于业务人员交换记录。

### 操作与交接

- [工作台](web/README.md)可比选整箱方案、从试算创建空白实物底稿、逐项定位原表记录、登记多批发货和冲销、核对库存和两轮复点。除下载外也能预览和复制报告。
- [表格命令行](cmd/audit/README.md)可从文件或管道读表，输出 JSON 或 CSV。退出码区分相符、需要复核和输入无效。
- 试算、包材、实物复核和日志仅在本地处理。导出的底稿包含本轮输入。复点历史需要单独导出。更换规格时仍须人工确认版本与交付条件。

### 验证

用 `sh scripts/check.sh` 检查格式、类型、四个后端构建与测试、真实命令行输出和网页内嵌计算。用 `python3 scripts/check_package.py` 从干净归档验证三个导入示例。演示页与 ZIP 中的网页在构建时逐字节比对。

## 0.2.0

提供换箱试算、包材上限与最小补料、多版本整箱比选、待发复核、出库日志回放、跨库盘点、单笔与批量命令行及离线演示。
