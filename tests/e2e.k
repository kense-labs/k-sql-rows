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
    assert(sql_rows::rows_diagnostic(2) == "row not found");
    // Exercise created==0 && first==0 in map_row and decode_event.
    let bad_rev = "\x0a\0\x0f\x01\x01\x01\x01\x01\x0c\x0cK\0\0\0\0\0";
    assert(sql_rows::map_row(2, bad_rev, row) == 4);
    assert(sql_rows::decode_event(2, bad_rev, e) == 4);
    // Synthetic SQLite image: interior root page (1->2), kine root page 3 with 500-byte overflow payload on page 4.
    var db = str("");
    for i in 4 * 512 { db.push(0); }
    let hdr = "SQLite format 3\0";
    for i in 16 { db[i] = hdr[i]; }
    db[16] = 2; db[17] = 0; db[18] = 1; db[19] = 1; db[20] = 0; db[21] = 64; db[22] = 32; db[23] = 32;
    db[31] = 4; db[59] = 1;
    // Page 1 interior table B-tree (offset 100): 1 cell pointing to page 2 with key 1, right child page 2.
    db[100] = 5; db[104] = 1; db[105] = 1; db[106] = 240; db[111] = 2; db[112] = 1; db[113] = 240;
    db[496] = 0; db[497] = 0; db[498] = 0; db[499] = 2; db[500] = 1;
    // Page 2 leaf sqlite_master: row id=1 -> ("table","kine","kine",3,"sql").
    let mrec = "\x06\x17\x15\x15\x01\x13tablekinekine\x03sql";
    let p2 = 512; let moff = 512 - mrec.len - 2;
    db[p2] = 13; db[p2 + 4] = 1; db[p2 + 5] = (moff / 256) as u8; db[p2 + 6] = (moff % 256) as u8;
    db[p2 + 8] = (moff / 256) as u8; db[p2 + 9] = (moff % 256) as u8;
    db[p2 + moff] = mrec.len as u8; db[p2 + moff + 1] = 1;
    for i in mrec.len { db[p2 + moff + 2 + i] = mrec[i]; }
    // Page 3 leaf kine table: row id=1 with 500-byte record (local=39 because 39+(500-39)%508=500>477 -> local=low=39), overflow page 4.
    var ovrec = str("\x0b\0\x0f\x09\x08\x08\x08\x08\x87\x5c\0K");
    for i in 488 { ovrec.push(97); }
    assert(ovrec.len == 500);
    let p3 = 1024; let coff = 400;
    db[p3] = 13; db[p3 + 4] = 1; db[p3 + 5] = (coff / 256) as u8; db[p3 + 6] = (coff % 256) as u8;
    db[p3 + 8] = (coff / 256) as u8; db[p3 + 9] = (coff % 256) as u8;
    db[p3 + coff] = 0x83; db[p3 + coff + 1] = 0x74; db[p3 + coff + 2] = 1;
    for i in 39 { db[p3 + coff + 3 + i] = ovrec[i]; }
    db[p3 + coff + 45] = 4;
    let p4 = 1536;
    for i in 461 { db[p4 + 4 + i] = ovrec[39 + i]; }
    assert(sql_rows::read_event(db, 1, e) == 0 && e.id == 1 && e.value.len == 488 && e.name[..] == "K");
    // Depth-32 interior B-tree chain exceeds depth limit (returns 1).
    var deep = str("");
    for i in 34 * 512 { deep.push(0); }
    for i in 16 { deep[i] = hdr[i]; }
    deep[16] = 2; deep[18] = 1; deep[19] = 1; deep[21] = 64; deep[22] = 32; deep[23] = 32;
    deep[31] = 34; deep[59] = 1;
    deep[100] = 5; deep[111] = 2;
    for pg in 2..34 {
        let base = (pg - 1) * 512;
        deep[base] = 5; deep[base + 11] = (pg + 1) as u8;
    }
    assert(sql_rows::read_event(deep, 1, e) == 1);
    // 1024 non-kine rows in sqlite_master exhausts catalog scan (returns 1).
    var cat = str("");
    for i in 6 * 4096 { cat.push(0); }
    for i in 16 { cat[i] = hdr[i]; }
    cat[16] = 16; cat[18] = 1; cat[19] = 1; cat[21] = 64; cat[22] = 32; cat[23] = 32;
    cat[31] = 6; cat[59] = 1;
    // Page 1 interior pointing to leaves 2..6 (each holding 205 rows -> 1025 rows total).
    cat[100] = 5; cat[104] = 4; cat[105] = 15; cat[106] = 0; cat[111] = 6;
    var ipos = 4000;
    for k in 4 {
        cat[112 + k * 2] = (ipos / 256) as u8; cat[113 + k * 2] = (ipos % 256) as u8;
        cat[ipos + 3] = (k + 2) as u8;
        let sep = (k + 1) * 205;
        cat[ipos + 4] = (0x80 | (sep >> 7)) as u8; cat[ipos + 5] = (sep & 127) as u8;
        ipos += 8;
    }
    cat[105] = 15; cat[106] = 160;
    let drec = "\x06\x0f\x0f\x0f\x09\x0fxyza";
    for pg in 2..7 {
        let base = (pg - 1) * 4096;
        cat[base] = 13; cat[base + 4] = 205;
        var pos = 4096;
        for j in 205 {
            let rid = (pg - 2) * 205 + j + 1;
            let rlen = if rid < 128 { 1 } else { 2 };
            pos -= 1 + rlen + drec.len;
            cat[base + 8 + j * 2] = (pos / 256) as u8; cat[base + 9 + j * 2] = (pos % 256) as u8;
            cat[base + pos] = drec.len as u8;
            if rlen == 1 { cat[base + pos + 1] = rid as u8; }
            else { cat[base + pos + 1] = (0x80 | (rid >> 7)) as u8; cat[base + pos + 2] = (rid & 127) as u8; }
            for b in drec.len { cat[base + pos + 1 + rlen + b] = drec[b]; }
        }
        cat[base + 5] = (pos / 256) as u8; cat[base + 6] = (pos % 256) as u8;
    }
    assert(sql_rows::read_event(cat, 1, e) == 1);
    print("E2E OK");
}
