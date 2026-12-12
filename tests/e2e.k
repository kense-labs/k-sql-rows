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
    var e = sql_rows::Event { .. };
    assert(sql_rows::read_event(t.page, 1, e) == 0 && e.created && !e.value_null && e.value.len == 0 && e.old_null && e.lease == 4);
    assert(sql_rows::read_event(t.page, 2, e) == 0 && e.name[..] == "O'Brien" && e.value[..] == "\0x" && !e.old_null && e.old_value.len == 0);
    assert(sql_rows::read_event(t.page, 3, e) == 0 && e.deleted && e.value_null && e.old_value[..] == "\0x");
    assert(sql_rows::read_event(t.page, 4, e) == 2 && e.id == 3);
    rows_db::request_close(t); assert(rows_db::rollback(t) == 0 && sql_rows::read_row(t.page, 3, row) == 1 && row.old_value[..] == "\0x");
    assert(e.id == 3 && e.old_value[..] == "\0x" && e.name[..] == "O'Brien");
    var pos = 0;
    assert(sql_rows::read_varint("\xbf\xff\xff\xff\xff\xff\xff\xff\xff", pos) == 9223372036854775807 && pos == 9);
    pos = 0; assert(sql_rows::read_varint("\xc0\x80\x80\x80\x80\x80\x80\x80\0", pos) == -1);
    let wide = "\x0a\0\x0f\x08\x08\x03\x05\x06\x0c\x0eK\x01\0\0\0\x01\0\0\0\0\x7f\xff\xff\xff\xff\xff\xff\xffx";
    assert(sql_rows::decode_event(4294967297, wide, e) == 0 && e.prev_revision == 4294967296 && e.create_revision == 65536);
    assert(e.lease == 9223372036854775807 && !e.value_null && e.value.len == 0 && e.old_value[..] == "x");
    for i in wide.len { assert(sql_rows::decode_event(4294967297, wide[..i], e) != 0 && e.id == 4294967297 && e.old_value[..] == "x"); }
    assert(sql_rows::rows_diagnostic(2) == "row not found"); print("E2E OK");
}
