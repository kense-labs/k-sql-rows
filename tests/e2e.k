import std;
import sql_rows from "..";
import sql_rows.internal.rows_db;
import os;
fn main() {
    var dir = str(""); assert(temp_dir(dir)); let path = str(dir, "/rows-", random_seed()); var t = rows_db::Tx { .. }; var st = rows_db::Insert { .. }; var row = sql_rows::Row { .. };
    assert(rows_db::begin_tx(path, t) == 0 && sql_rows::read_row(t.page, 1, row) == 2);
    assert(rows_db::prepare(t, "O'Brien", 0, false, 4, st) == 0 && rows_db::append(t, st, "", false) == 0);
    assert(rows_db::prepare(t, "O'Brien", 1, false, 5, st) == 0 && rows_db::append(t, st, "\0x", false) == 0);
    assert(rows_db::prepare(t, "O'Brien", 2, true, 0, st) == 0 && rows_db::append(t, st, "", true) == 0);
    assert(rows_db::commit(t) == 0); defer delete_file(path);
    assert(rows_db::begin_tx(path, t) == 0 && sql_rows::read_row(t.page, 1, row) == 0 && row.created && row.value.len == 0 && !row.value_null && row.old_null);
    assert(sql_rows::read_row(t.page, 2, row) == 0 && row.name[..] == "O'Brien" && row.value[..] == "\0x" && row.lease == 5 && row.old_value.len == 0 && !row.old_null);
    assert(sql_rows::read_row(t.page, 3, row) == 0 && row.value_null && row.deleted && row.old_value[..] == "\0x" && row.prev_revision == 2 && row.create_revision == 1);
    rows_db::request_close(t); assert(rows_db::rollback(t) == 0 && sql_rows::read_row(t.page, 3, row) == 1 && row.old_value[..] == "\0x");
    assert(sql_rows::rows_diagnostic(2) == "row not found"); print("E2E OK");
}
