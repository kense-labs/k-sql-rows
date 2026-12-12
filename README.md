# k-sql-rows

K0608 · 结果集映射 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

映射 k-sql-tx 九列 SQLite 记录载荷或经校验的双页快照。按值复制行，分别保留 NULL、空 BLOB 与二进制，检查创建、删除标志、前序修订关系和编码。仅支持本库约定的单字节整数和序列类型子集，不遍历通用 SQLite 树、WAL 或验证整段历史的跨行一致性。

## 使用与验证

在消费项目运行 `k add kense-labs/k-sql-rows` 和 `k lock`，然后在源码中使用 `import sql_rows;`。

[实现](sql_rows.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

四个值类型、三个删除标志、四种前序修订与四种完整性条件。检查非法记录不污染旧输出。另测临时文件重开、空表、创建更新删除、关闭后结果独立及回滚。未覆盖并行内存访问或所有字节串。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
