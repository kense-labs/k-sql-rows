namespace rows_db;
import std;
import os;
struct Tx { file: u8[..3800] = "", base: i64 = 0, n: i64 = 0, live: bool = false, closing: bool = false, epoch: i64 = 0, page: u8[..8192] = "", }
struct Insert { epoch: i64 = 0, name: u8[..57] = "", prev: i64 = 0, deleted: bool = false, lease: i64 = 0, }
inline fn tx_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 1 { return "inactive transaction"; } if rc == 2 { return "writer busy"; } if rc == 3 { return "invalid database or filesystem error"; } if rc == 4 { return "invalid binding"; } if rc == 5 { return "revision conflict"; } return "page full";
}
inline fn be16(b: u8[:], i: i64, v: i64) { b[i] = (v >> 8) as u8; b[i + 1] = v as! u8; }
inline fn get16(b: const u8[:], i: i64) -> i64 { return ((b[i] as i64) << 8) | (b[i + 1] as i64); }
inline fn fill_fresh(page: u8[8192]&) {
    let magic = "SQLite format 3"; for i in 15 { page[i] = magic[i]; }
    be16(page, 16, 4096); page[18] = 1; page[19] = 1; page[21] = 64; page[22] = 32; page[23] = 32;
    page[27] = 1; page[31] = 2; page[43] = 1; page[47] = 4; page[59] = 1; page[95] = 1;
    let sql = "CREATE TABLE kine(id INTEGER PRIMARY KEY,name TEXT,created INTEGER,deleted INTEGER,create_revision INTEGER,prev_revision INTEGER,lease INTEGER,value BLOB,old_value BLOB)";
    let row_len = 21 + sql.len; let serial = 13 + 2 * sql.len;
    let at = 4096 - row_len - 3; page[100] = 13; page[104] = 1; be16(page, 105, at); be16(page, 108, at);
    page[at & 8191] = (128 + (row_len >> 7)) as u8; page[(at + 1) & 8191] = (row_len & 127) as u8; page[(at + 2) & 8191] = 1;
    let hdr = "\x07\x17\x15\x15\x01"; for i in 5 { page[(at + 3 + i) & 8191] = hdr[i]; }
    page[(at + 8) & 8191] = (128 + (serial >> 7)) as u8; page[(at + 9) & 8191] = (serial & 127) as u8;
    let pre = "tablekinekine\x02"; for i in 14 { page[(at + 10 + i) & 8191] = pre[i]; }
    for i in sql.len { page[(at + 24 + i) & 8191] = sql[i]; }
    page[4096] = 13; be16(page, 4101, 4096);
}
inline fn fresh(out: u8[>..]&) {
    var page: u8[8192] = [0; 8192]; fill_fresh(page); out.clear(); out.append(page);
}
// Return the offset of the record header. Only use after validation.
inline fn offset(data: const u8[:], index: i64) -> i64 { return 4096 + get16(data, 4104 + 2 * index) + 2; }
inline fn size(tag: u8) -> i64 { if tag == 0 { return 0; } return ((tag as i64) - 12) >> 1; }
fn inspect(data: const u8[:]) -> bool {
    if data.len != 8192 { return false; }
    let d = data[..8192];
    var header: u8[8192] = [0; 8192]; fill_fresh(header);
    if d[..27] != header[..27] || d[28..95] != header[28..95] || d[96..4099] != header[96..4099] || d[4103] != 0 { return false; }
    let n = get16(d, 4099); if n > 64 || d[27] != n + 1 || d[95] != n + 1 { return false; }
    var end = 8192;
    for i in n {
        let r = offset(d, i); if r - 2 < 4104 + 2 * n || r + 15 > end || r + d[r - 2] != end || d[r - 1] != i + 1 || d[r] != 10 || d[r + 1] != 0 { return false; }
        let tag = d[r + 2]; if tag < 15 || tag > 127 || (tag & 1) != 1 { return false; }
        for j in 5 { if d[r + 3 + j] != 1 { return false; } }
        let t0 = d[r + 8]; if t0 != 0 && (t0 < 12 || t0 > 126 || (t0 & 1) != 0) { return false; }
        let t1 = d[r + 9]; if t1 != 0 && (t1 < 12 || t1 > 126 || (t1 & 1) != 0) { return false; }
        let f = r + 10 + size(tag); if f + 5 + size(t0) + size(t1) != end || d[f] > 1 || d[f + 1] > 1 || d[f + 3] > i || d[f + 4] > 127 { return false; }
        end = r - 2;
    }
    return end == 4096 + get16(d, 4101);
}
inline fn owns(t: const Tx&) -> bool { var token: u8[>..] = []; return t.live && readlink(str(t.file, ".writer"), token) && token == str("writer-", t.epoch); }
inline fn finish(t: Tx&) -> i64 {
    if !owns(t) { return 1; } let ok = delete_file(str(t.file, ".writer")); t = Tx { .. }; return if ok { 0 } else { 3 };
}
fn begin_tx(file: const u8[:], t: Tx&) -> i64 {
    if t.live || file.len == 0 || file.len > 3800 || contains(file, 0) { return 1; }
    let lock = str(file, ".writer"); let epoch = random_seed() as! i64; if !symlink(str("writer-", epoch), lock) { return if stat_kind(lock, false) != 0 { 2 } else { 3 }; }
    var ok = false; defer { if !ok { delete_file(lock); } }
    var data: u8[>..] = []; let kind = stat_kind(file, false);
    if kind == 0 { fresh(data); } else if kind != 1 || stat_size(file, false) != 8192 || !read_file(file, data) || !inspect(data) { return 3; }
    let n = get16(data, 4099); t = Tx { file, n, n, true, false, epoch, data }; ok = true; return 0;
}
inline fn prepare(t: const Tx&, name: const u8[:], prev: i64, deleted: bool, lease: i64, st: Insert&) -> i64 {
    if !t.live || t.closing { return 1; }
    if name.len == 0 || name.len > 57 || prev < 0 || prev > 64 || lease < 0 || lease > 127 { return 4; }
    for c in name { if c < 32 || c > 126 { return 4; } }
    st = Insert { t.epoch, name, prev, deleted, lease }; return 0;
}
fn append(t: Tx&, st: const Insert&, value: const u8[:], is_null: bool) -> i64 {
    if !t.live || t.closing || t.epoch != st.epoch { return 1; }
    var check = Insert { .. }; if prepare(t, st.name, st.prev, st.deleted, st.lease, check) != 0 || value.len > 57 || (is_null && value.len > 0) || (st.deleted && !is_null) { return 4; }
    if !inspect(t.page) || get16(t.page, 4099) != t.n { return 3; }
    var prev = 0; var create = 0; var old: u8[..57] = ""; var old_tag: u8 = 0;
    for j in t.n {
        let r = offset(t.page, t.n - j - 1); let f = r + 10 + size(t.page[r + 2]);
        if t.page[r + 10..f] == st.name[..] {
            prev = t.n - j; if t.page[f + 1] == 0 { create = if t.page[f] == 1 { prev } else { t.page[f + 2] }; old_tag = t.page[r + 8]; old = t.page[f + 5..f + 5 + size(old_tag)]; } break;
        } }
    if st.prev != prev || (st.deleted && create == 0) { return 5; }
    let len = 15 + st.name.len + value.len + old.len; let pos = 4096 + get16(t.page, 4101) - len - 2;
    if t.n >= 64 || pos < 4104 + 2 * (t.n + 1) || len > 127 { return 6; }
    var cell: u8[129] = [0; 129]; var cn = 0;
    cell[0] = len as u8; cell[1] = (t.n + 1) as u8; cell[2] = 10; cell[3] = 0;
    cell[4] = (13 + 2 * st.name.len) as u8;
    cell[5] = 1; cell[6] = 1; cell[7] = 1; cell[8] = 1; cell[9] = 1;
    cell[10] = if is_null { 0 as u8 } else { (12 + 2 * value.len) as u8 }; cell[11] = old_tag; cn = 12;
    for i in st.name.len { cell[cn] = st.name[i]; cn += 1; }
    cell[cn] = if create == 0 { 1 as u8 } else { 0 as u8 }; cell[cn + 1] = if st.deleted { 1 as u8 } else { 0 as u8 };
    cell[cn + 2] = create as u8; cell[cn + 3] = prev as u8; cell[cn + 4] = st.lease as u8; cn += 5;
    for i in value.len { cell[cn] = value[i]; cn += 1; }
    for i in old.len { cell[cn] = old[i]; cn += 1; }
    let dst = t.page[pos..pos + cn]; for i in cn { dst[i] = cell[i]; }
    be16(t.page, 4104 + 2 * t.n, pos - 4096); be16(t.page, 4101, pos - 4096); t.n += 1; be16(t.page, 4099, t.n); t.page[27] = (t.n + 1) as u8; t.page[95] = t.page[27]; return 0;
}
inline fn request_close(t: Tx&) { if t.live { t.closing = true; } }
fn commit(t: Tx&) -> i64 {
    if !t.live || t.closing { return 1; }
    if !owns(t) || !inspect(t.page) || get16(t.page, 4099) != t.n || !write_file_atomic(t.file, t.page) { return 3; }
    return finish(t);
}
inline fn rollback(t: Tx&) -> i64 { return finish(t); }
