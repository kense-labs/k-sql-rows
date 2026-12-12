import std;
import sql_rows from "..";
import sql_rows.internal.rows_db;
fn law(index: i64, expected: bool, actual: bool, post: bool) {
    print(index, " ", if expected { 1 } else { 0 }, " ", if actual { 1 } else { 0 }, " ", if post { 1 } else { 0 });
}
fn main() {
    var k = 0; let tags = [0, 12, 14, 13]; let flags = [0, 1, 2]; let prev = [0, 1, 2, 3];
    for a in 4 { for b in 3 { for c in 4 { for d in 4 {
        var raw = str("\x0a\0\x0f\x01\x01\x01\x01\x01"); raw.push(tags[a] as u8); raw.append("\x10k\0"); raw.push(flags[b] as u8); raw.push(1); raw.push(prev[c] as u8); raw.push(7);
        if a == 2 { raw.push(0); } raw.append("ab"); if d == 1 { raw.pop(); } if d == 2 { raw.push(33); } if d == 3 { raw[3] = 0; }
        var row = sql_rows::Row { id: 42, name: "prior", .. }; let ok = sql_rows::map_row(3, raw, row) == 0;
        let want = d == 0 && (c == 1 || c == 2) && ((b == 0 && a < 3) || (b == 1 && a == 0));
        law(k, want, ok, if ok { row.id == 3 && row.name[..] == "k" && row.deleted == (b == 1) && row.prev_revision == prev[c] && row.old_value[..] == "ab" && !row.old_null && row.value_null == (a == 0) && row.value[..] == (if a == 2 { "\0" } else { "" }) } else { row.id == 42 && row.name[..] == "prior" }); k += 1;
    } } } }
    for i in 128 { tree(i); }
    for i in 192 { numbers(i); }
}

// Two-level table with a hand-built local payload and one or two overflow pages.
fn tree(i: i64) {
    let ids = [1, 127, 128, 16383]; let id = ids[i % 4]; let extra = i / 4 % 2; let fault = i / 8;
    let n = 5000 + 4092 * extra; var value = str("");
    for j in n { value.push(((j + id) % 251) as u8); }
    var record = str("");
    if extra == 0 { record.append("\x0b\0\x0f\x09\x08\x08\x08\x08\xce\x1c\0k"); }
    else { record.append("\x0c\0\x0f\x09\x08\x08\x08\x08\x81\x8e\x14\0k"); }
    record.append(value);
    var db = str(""); rows_db::fresh(db);
    var blank: u8[4096] = [0; 4096]; for j in (3 + extra) { db.append(blank); }
    db[31] = (5 + extra) as u8;
    var key = str(""); if id > 127 { key.push((128 + id / 128) as u8); } key.push((id % 128) as u8);
    db[4096] = 5; db[4107] = 4; db[4099] = 0; db[4100] = 1;
    rows_db::be16(db, 4101, 4090); rows_db::be16(db, 4108, 4090);
    db[8189] = 3; for j in key.len { db[8190 + j] = key[j]; }
    db[12288] = 13; db[12293] = 16;
    let local = 920 + extra; let at = 4096 - local - 6 - key.len;
    db[8192] = 13; db[8196] = 1; rows_db::be16(db, 8197, at); rows_db::be16(db, 8200, at);
    let pos = 8192 + at;
    db[pos] = (128 + record.len / 128) as u8; db[pos + 1] = (record.len % 128) as u8;
    for j in key.len { db[pos + 2 + j] = key[j]; }
    for j in local { db[pos + 2 + key.len + j] = record[j]; }
    db[12287] = 5;
    if extra == 1 { db[16387] = 6; }
    for p in (1 + extra) { for j in 4092 { db[16388 + p * 4096 + j] = record[local + p * 4092 + j]; } }
    if fault == 1 { db[8189] = 2; }
    if fault == 2 { db[8189] = 8; }
    if fault == 3 { db[12287] = 0; }
    if fault == 4 { db[12287] = 2; }
    if fault == 5 { db[12287] = 3; }
    if fault == 6 { db[12287] = 7; }
    if fault == 7 { db[16387] = 5; }
    if fault == 8 { db[16387 + extra * 4096] = 7; }
    if fault == 9 { db.pop(); }
    if fault == 10 { db[8200] = 255; }
    if fault == 11 { db[pos + 2 + key.len] = 9; }
    if fault == 12 { db[pos + 2 + key.len + 3] = 10; }
    if fault == 13 { db[31] = 4; }
    if fault == 14 { db[4096] = 10; }
    var e = sql_rows::Event { .. }; e.id = 61; e.name.append("old"); e.value.append("v"); e.old_value.append("p");
    let request = if fault == 15 { id + 1 } else { id };
    let rc = sql_rows::read_event(db, request, e);
    let good = if fault == 0 { e.id == id && e.name[..] == "k" && e.created && !e.deleted && !e.value_null && e.value == value && e.old_null && e.old_value.len == 0 }
        else { e.id == 61 && e.name[..] == "old" && e.value[..] == "v" && e.old_value[..] == "p" && rc == (if fault == 15 { 2 } else if fault == 11 || fault == 12 { 3 } else { 1 }) };
    law(192 + i, fault == 0, rc == 0, good);
}

fn numbers(i: i64) {
    let tags = [8, 9, 1, 2, 3, 4, 5, 6]; let widths = [0, 0, 1, 2, 3, 4, 6, 8];
    let maxima = [0, 1, 127, 32767, 8388607, 2147483647, 140737488355327, 9223372036854775807];
    let t = i % 8; let kind = i / 8 % 3; let bad = i / 24;
    var raw = str("\x0a\0\x0f\x08\x08\x09\x09"); raw.push(tags[t] as u8); raw.push((if kind == 0 { 0 } else if kind == 1 { 12 } else { 16 }) as u8);
    raw.append("\x0eK");
    for j in widths[t] { raw.push((if j == 0 { 127 } else { 255 }) as u8); }
    if kind == 2 { raw.append("a\0"); } raw.append("b");
    if bad == 1 { raw[4] = 9; }
    if bad == 2 { raw[5] = 8; }
    if bad == 3 { raw[6] = 8; }
    if bad == 4 { raw[7] = 7; }
    if bad == 5 { raw[8] = 13; }
    if bad == 6 { raw.pop(); }
    if bad == 7 { raw[3] = 9; }
    var e = sql_rows::Event { .. }; e.id = 99; e.value.append("saved"); e.lease = 12;
    let rc = sql_rows::decode_event(2, raw, e); let valid = bad == 0 || (bad == 1 && kind == 0);
    let post = if valid { e.id == 2 && e.lease == maxima[t] && e.name[..] == "K" && e.value_null == (kind == 0) && e.value[..] == (if kind == 2 { "a\0" } else { "" }) && e.old_value[..] == "b" && e.deleted == (bad == 1) }
        else { e.id == 99 && e.value[..] == "saved" && e.lease == 12 };
    law(320 + i, valid, rc == 0, post);
}
