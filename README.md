# k-sql-rows

K0608 · 结果集映射 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

保留 k-sql-tx 双页快照与九列记录映射。新增纯 K 读取已合并 WAL 的 Kine SQLite 快照，从目录定位表，按正修订号查找表 B 树并拼接溢出页。复制键名和新旧值，区分 NULL 与空 BLOB。限制 UTF-8、无页尾保留区、64 MiB 映像、16 MiB 单条载荷、32 层路径和 1024 条目录记录。未证明其他表结构、整库完整性、并发或跨行历史一致性。

## 使用与验证

在消费项目运行 `k add kense-labs/k-sql-rows` 和 `k lock`，然后在源码中使用 `import sql_rows;`。

[实现](sql_rows.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

保留 192 项旧映射检查，新增 4 个行号、2 种溢出链长度、16 种路径与记录状态的 128 项检查，再检查 8 种整数编码、3 种值类型、8 种标志与编码条件共 192 项。失败保持原输出。TLC 边界从 191、192 增至 511、512。端到端另验截断、空表、创建更新删除、关闭后结果独立及回滚。未覆盖任意字节串或所有页布局。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
