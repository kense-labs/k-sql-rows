# k-sql-rows

K0608 · 结果集映射 · **v0.2.0** · K `>=0.8.5` · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

保留 k-sql-tx 双页快照与九列记录映射。新增纯 K 读取已合并 WAL 的 Kine SQLite 快照，从目录定位表，按正修订号查找表 B 树并拼接溢出页。复制键名和新旧值，区分 NULL 与空 BLOB。限制 UTF-8、无页尾保留区、64 MiB 映像、16 MiB 单条载荷、32 层路径和 1024 条目录记录。未证明其他表结构、整库完整性、并发或跨行历史一致性。

## 架构与安装

根门面 [`sql_rows.k`](sql_rows.k) 暴露公开类型与 API，核心实现隔离在 [`internal/`](internal/) 目录。

在消费项目运行以下命令安装并锁定兼容版本，随后在源码中 `import sql_rows;`：

```sh
k add kense-labs/k-sql-rows --version "^0.2.0"
k lock
k audit
```

## 本地验证与版本演进

[实现](sql_rows.k) · [端到端测试](tests/e2e.k) · [形式化验证与反例](verification/README.md) · [变更日志](CHANGELOG.md)

```sh
k task ci
# 或分步执行：
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
k publish --dry-run
```

验证域：保留 192 项旧映射检查，新增 4 个行号、2 种溢出链长度、16 种路径与记录状态的 128 项检查，再检查 8 种整数编码、3 种值类型、8 种标志与编码条件共 192 项。失败保持原输出。TLC 边界从 191、192 增至 511、512。端到端另验截断、空表、创建更新删除、关闭后结果独立及回滚。未覆盖任意字节串或所有页布局。

[设计](DESIGN.md)、[接口草案](API.md)与[验收规划](ACCEPTANCE.md)保留立项约定；版本演进遵循 [SemVer 2.0.0](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。
