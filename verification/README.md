# 有限域契约验证

- 实现提交 `ce3925d761fc7fed7575013f8944044095f409d4`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为保留 k-sql-tx 双页快照与九列记录映射。新增纯 K 读取已合并 WAL 的 Kine SQLite 快照，从目录定位表，按正修订号查找表 B 树并拼接溢出页。复制键名和新旧值，区分 NULL 与空 BLOB。限制 UTF-8、无页尾保留区、64 MiB 映像、16 MiB 单条载荷、32 层路径和 1024 条目录记录。未证明其他表结构、整库完整性、并发或跨行历史一致性。
- [独立判据及枚举](model.k) 生成 512 个观察值，期望为真的有 48 个，为假的有 464 个。
- 输入边界为保留 192 项旧映射检查，新增 4 个行号、2 种溢出链长度、16 种路径与记录状态的 128 项检查，再检查 8 种整数编码、3 种值类型、8 种标志与编码条件共 192 项。失败保持原输出。TLC 边界从 191、192 增至 511、512。端到端另验截断、空表、创建更新删除、关闭后结果独立及回滚。未覆盖任意字节串或所有页布局。
- 契约文件 SHA-256 为 `e1ed17f24c31a29d2cfcdfcf0a991e8693f1302df40fdc9e6d4fc45ff1d5af63`。

## 结果

```text
states: 1023 generated, 512 distinct, 0 left on queue, depth 2
actions (times enabled): Done=511 Evaluate=511
VERDICT: PASS
states: 1025 generated, 513 distinct, 0 left on queue, depth 2
actions (times enabled): Done=512 Evaluate=512
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `return next == 0;` 改为 `return true;` 后，第 248 号观察值出现反例。预期 0，实际 1，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
