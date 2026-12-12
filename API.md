# 结果集映射接口草案

建议导入名为 `sql_rows`。以下为讨论用伪签名，未承诺 K ABI。

```text
map_row(input, options) -> Result
rows_diagnostic(error) -> Diagnostic
```

| 契约 | 含义 |
| --- | --- |
| 输入 | 连接与参数化语句，首个夹具使用「为结果集映射构造最小有效连接与参数化语句，调用 map_row。对照组覆盖空表、NULL 和带引号的参数」 |
| 成功 | 返回类型行或受影响行数，可按[验收用例](ACCEPTANCE.md)复核 |
| 失败 | 保留错误分类和出错上下文。事务出错后恢复或丢弃连接 |
| 生命周期 | 调用方持有输入。跨调用保存的数据须显式复制或转移所有权 |

## 按修订号读取 Kine 快照

`read_event(db, id, out)` 在已恢复的 SQLite 主文件映像中查找 sqlite_schema 的 kine 表，按正行号遍历表 B 树。按 [SQLite 文件格式](https://sqlite.org/fileformat.html)读取本地载荷和溢出页，解码 [Kine v0.17.9 的九列顺序](https://github.com/k3s-io/kine/blob/v0.17.9/pkg/drivers/sqlite/sqlite.go)。`decode_event(id, raw, out)` 可直接解码调用方提供的完整记录体。

成功返回 0，Event 持有键名、新值和旧值的副本。value_null 和 old_null 独立表示 NULL，允许空 BLOB。失败时保持原 Event，1 表示不支持的快照或路径损坏，2 表示修订不存在，3 表示记录编码错误，4 表示标志或修订关系异常。

只读静止副本。输入须已合并 WAL，UTF-8 数据库、无页尾保留区，最大 64 MiB。最多读取 1024 个目录记录，查找路径最多 32 层，单条载荷最多 16 MiB。支持非负整数和正行号，名称按字节复制。仅校验访问路径与目标记录，不检查整库索引、其他行或所有 SQL 约束。调用方负责确认表结构版本。
