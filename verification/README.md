# 有限域契约验证

- 实现提交 `73a661a2ce52e3c746ae469a8995fd292347f5d0`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为映射 k-sql-tx 九列 SQLite 记录载荷或经校验的双页快照。按值复制行，分别保留 NULL、空 BLOB 与二进制，检查创建、删除标志、前序修订关系和编码。仅支持本库约定的单字节整数和序列类型子集，不遍历通用 SQLite 树、WAL 或验证整段历史的跨行一致性。
- [独立判据及枚举](model.k) 生成 192 个观察值，期望为真的有 8 个，为假的有 184 个。
- 输入边界为四个值类型、三个删除标志、四种前序修订与四种完整性条件。检查非法记录不污染旧输出。另测临时文件重开、空表、创建更新删除、关闭后结果独立及回滚。未覆盖并行内存访问或所有字节串。
- 契约文件 SHA-256 为 `8c8ae8d2a218f3c4e8d1fa14844943d683bfe21a964e23f57e69e54ed46e5d66`。

## 结果

```text
states: 383 generated, 192 distinct, 0 left on queue, depth 2
actions (times enabled): Done=191 Evaluate=191
VERDICT: PASS
states: 385 generated, 193 distinct, 0 left on queue, depth 2
actions (times enabled): Done=192 Evaluate=192
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `prev >= id` 改为 `prev > id` 后，第 12 号观察值出现反例。预期 0，实际 1，后置条件 1。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
