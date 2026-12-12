namespace sql_rows;
import std;
import .internal.rows_db;
struct Row {
    id:    i64      = 0, name: u8[..57] = "", created: bool = false, deleted: bool = false, create_revision: i64 = 0, prev_revision: i64 = 0, lease: i64 = 0,
    value: u8[..57] = "", value_null: bool = true, old_value: u8[..57] = "", old_null: bool = true,
}
fn rows_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 1 { return "invalid snapshot"; } if rc == 2 { return "row not found"; } if rc == 3 { return "invalid record encoding"; } return "invalid revision or flags";
}
// Decode the nine-column record body, after the table leaf payload length and rowid.
fn map_row(id: i64, raw: const u8[:], out: Row&) -> i64 {
    if raw.len < 16 || raw.len > 127 || raw[0] != 10 || raw[1] != 0 || raw[2] < 15 || raw[2] > 127 || raw[2] % 2 != 1 { return 3; }
    for i in 5 { if raw[3 + i] != 1 { return 3; } }
    for i in 2 { let tag = raw[8 + i]; if tag != 0 && (tag < 12 || tag > 126 || tag % 2 != 0) { return 3; } }
    let end = 10 + rows_db::size(raw[2]); let mid = end + 5 + rows_db::size(raw[8]); if mid + rows_db::size(raw[9]) != raw.len { return 3; }
    let key = raw[10..end]; for c in key { if c < 32 || c > 126 { return 3; } }
    let created = raw[end]; let deleted = raw[end + 1]; let first = raw[end + 2]; let prev = raw[end + 3]; let lease = raw[end + 4];
    if id < 1 || id > 64 || created > 1 || deleted > 1 || lease > 127 || prev >= id { return 4; }
    if created == 1 { if deleted == 1 || first != 0 || raw[9] != 0 { return 4; } }
    else if first == 0 || first > prev { return 4; }
    if deleted == 1 && raw[8] != 0 { return 4; }
    out = Row { id, key, created == 1, deleted == 1, first, prev, lease, raw[end + 5..mid], raw[8] == 0, raw[mid..], raw[9] == 0 }; return 0;
}
fn read_row(data: const u8[:], id: i64, out: Row&) -> i64 {
    if !rows_db::inspect(data) { return 1; }
    if id < 1 || id > rows_db::get16(data, 4099) { return 2; }
    let at = rows_db::offset(data, id - 1); return map_row(id, data[at..at + data[at - 2]], out);
}
