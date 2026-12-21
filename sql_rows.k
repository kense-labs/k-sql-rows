namespace sql_rows;
import std;
import .internal.rows_db;
struct Row {
    id:    i64      = 0, name: u8[..57] = "", created: bool = false, deleted: bool = false, create_revision: i64 = 0, prev_revision: i64 = 0, lease: i64 = 0,
    value: u8[..57] = "", value_null: bool = true, old_value: u8[..57] = "", old_null: bool = true,
}
inline fn rows_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 1 { return "invalid snapshot"; } if rc == 2 { return "row not found"; } if rc == 3 { return "invalid record encoding"; } return "invalid revision or flags";
}
// Decode the nine-column record body, after the table leaf payload length and rowid.
inline fn map_row(id: i64, raw: const u8[:], out: Row&) -> i64 {
    if raw.len < 16 || raw.len > 127 || raw[0] != 10 || raw[1] != 0 || raw[2] < 15 || raw[2] > 127 || (raw[2] & 1) != 1 { return 3; }
    let hdr = raw[..10];
    for i in 5 { if hdr[3 + i] != 1 { return 3; } }
    let t0 = hdr[8]; if t0 != 0 && (t0 < 12 || t0 > 126 || (t0 & 1) != 0) { return 3; }
    let t1 = hdr[9]; if t1 != 0 && (t1 < 12 || t1 > 126 || (t1 & 1) != 0) { return 3; }
    let end = 10 + rows_db::size(hdr[2]); let mid = end + 5 + rows_db::size(t0); if mid + rows_db::size(t1) != raw.len { return 3; }
    let key = raw[10..end]; for c in key { if c < 32 || c > 126 { return 3; } }
    let f = raw[end..end + 5];
    let created = f[0]; let deleted = f[1]; let first = f[2]; let prev = f[3]; let lease = f[4];
    if id < 1 || id > 64 || created > 1 || deleted > 1 || lease > 127 || prev >= id { return 4; }
    if created == 1 { if deleted == 1 || first != 0 || t1 != 0 { return 4; } }
    else if first == 0 || first > prev { return 4; }
    if deleted == 1 && t0 != 0 { return 4; }
    out = Row { id, key, created == 1, deleted == 1, first, prev, lease, raw[end + 5..mid], t0 == 0, raw[mid..], t1 == 0 }; return 0;
}
inline fn read_row(data: const u8[:], id: i64, out: Row&) -> i64 {
    if !rows_db::inspect(data) { return 1; }
    let d = data[..8192];
    if id < 1 || id > rows_db::get16(d, 4099) { return 2; }
    let at = rows_db::offset(d, id - 1); return map_row(id, d[at..at + d[at - 2]], out);
}

// Immutable SQLite table snapshots, https://sqlite.org/fileformat.html
root struct Event {
    id:              i64     = 0, name: u8[>..] = [], created: bool = false, deleted: bool = false,
    create_revision: i64     = 0, prev_revision: i64 = 0, lease: i64 = 0,
    value:           u8[>..] = [], value_null: bool = true, old_value: u8[>..] = [], old_null: bool = true,
}
struct Column { tag: i64 = 0, start: i64 = 0, end: i64 = 0 }
const COL_SIZES: i64[10] = [0, 1, 2, 3, 4, 6, 8, 8, 0, 0];
inline fn number(b: const u8[:], pos: i64, n: i64) -> i64 {
    if n < 0 || n > 8 || pos < 0 || pos > b.len - n || (n == 8 && b[pos] >= 128) { return -1; }
    let s = b[pos..pos + n];
    var x = 0; for j in n { x = (x << 8) | (s[j] as i64); } return x;
}
inline fn read_varint(b: const u8[:], pos: i64&) -> i64 {
    var v = 0; var p = pos;
    for j in 9 {
        if p < 0 || p >= b.len { pos = p; return -1; }
        let x = b[p]; p += 1;
        if j == 8 {
            if v > 36028797018963967 { pos = p; break; }
            pos = p; return (v << 8) | (x as i64);
        }
        v = (v << 7) | ((x as i64) & 127);
        if x < 128 { pos = p; return v; }
    }
    return -1;
}
inline fn split_columns(raw: const u8[:], cols: Column[:]) -> bool {
    var at = 0; let h = read_varint(raw, at); if h < at || h > raw.len { return false; }
    let hdr = raw[..h];
    var p = h;
    for i in cols.len {
        let t = read_varint(hdr, at); if t < 0 || t == 10 || t == 11 { return false; }
        let n = if t < 10 { COL_SIZES[t] } else { (t - 12) >> 1 };
        if n > raw.len - p { return false; }
        cols[i] = Column { t, p, p + n }; p += n;
    }
    return at == h && p == raw.len;
}
inline fn positive(raw: const u8[:], field: Column) -> i64 {
    if field.tag == 8 || field.tag == 9 { return field.tag - 8; }
    if field.tag < 1 || field.tag > 6 || field.start < 0 || field.start >= raw.len || raw[field.start] >= 128 { return -1; }
    return number(raw, field.start, field.end - field.start);
}
inline fn decode_event(id: i64, raw: const u8[:], out: Event&) -> i64 {
    var c: Column[9] = [default<Column>(); 9];
    if !split_columns(raw, c) || c[0].tag != 0 || c[1].tag < 15 || (c[1].tag & 1) == 0 { return 3; }
    let t7 = c[7].tag; if t7 != 0 && (t7 < 12 || (t7 & 1) != 0) { return 3; }
    let t8 = c[8].tag; if t8 != 0 && (t8 < 12 || (t8 & 1) != 0) { return 3; }
    let created = positive(raw, c[2]); let deleted = positive(raw, c[3]); let first = positive(raw, c[4]);
    let prev = positive(raw, c[5]); let lease = positive(raw, c[6]);
    if id <= 0 || created < 0 || created > 1 || deleted < 0 || deleted > 1 || first < 0 || prev < 0 || prev >= id || lease < 0 { return 4; }
    if created == 1 { if first != 0 || deleted != 0 || t8 != 0 { return 4; } }
    else if first == 0 || first > prev { return 4; }
    if deleted == 1 && t7 != 0 { return 4; }
    out.id = id; out.created = created == 1; out.deleted = deleted == 1;
    out.create_revision = first; out.prev_revision = prev; out.lease = lease;
    out.value_null = t7 == 0; out.old_null = t8 == 0;
    out.name.clear(); out.name.append(raw[c[1].start..c[1].end]);
    out.value.clear(); out.value.append(raw[c[7].start..c[7].end]);
    out.old_value.clear(); out.old_value.append(raw[c[8].start..c[8].end]); return 0;
}
fn payload(db: const u8[:], size: i64, page: const u8[:], at: i64, length: i64, seen: u8[:], body: u8[>..]&) -> bool {
    if length < 1 || length > 16777216 || length > db.len { return false; }
    var local = length;
    if length > size - 35 {
        let low = (size - 12) * 32 / 255 - 23;
        local = low + (length - low) % (size - 4);
        if local > size - 35 { local = low; }
    }
    if at < 0 || at > size - local { return false; }
    body.clear(); body.append(page[at..at + local]);
    if local == length { return true; }
    var next = number(page, at + local, 4);
    while body.len < length {
        if next < 2 || next > seen.len || seen[next - 1] != 0 { return false; }
        seen[next - 1] = 1;
        let pos = (next - 1) * size; let left = length - body.len;
        let take = if left < size - 4 { left } else { size - 4 };
        body.append(db[pos + 4..pos + 4 + take]); next = number(db, pos, 4);
    }
    return next == 0;
}
// Locate a lower bound in a positive-rowid table. Page one has a database header.
fn seek_record(db: const u8[:], size: i64, root_page: i64, wanted: i64, found: i64&, body: u8[>..]&) -> i64 {
    var seen: u8[>..] = []; for j in (db.len / size) { seen.push(0); }
    var pg = root_page; var low = 0; var high = 9223372036854775807;
    for depth in 32 {
        if pg <= 0 || pg > seen.len || seen[pg - 1] != 0 || (pg == 1 && depth > 0) { return 1; }
        seen[pg - 1] = 1;
        let page = db[(pg - 1) * size..pg * size]; let h = if pg == 1 { 100 } else { 0 };
        let leaf = page[h] == 13; if !leaf && page[h] != 5 { return 1; }
        let count = number(page, h + 3, 2); let ptr = h + (if leaf { 8 } else { 12 });
        let start = number(page, h + 5, 2);
        if ptr + 2 * count > size || (count > 0 && (start < ptr + 2 * count || start >= size)) { return 1; }
        var chosen = false; var previous = low; var child = if leaf { 0 } else { number(page, h + 8, 4) };
        var selected = 0; var pos = 0; var bytes = 0; var lower = low; var upper = high;
        let ptrs = page[ptr..ptr + 2 * count];
        for i in count {
            var off = ((ptrs[2 * i] as i64) << 8) | (ptrs[2 * i + 1] as i64); if off < start || off >= size { return 1; }
            var n = 0; var link = 0;
            if leaf { n = read_varint(page, off); if n < 1 { return 1; } }
            else { link = number(page, off, 4); off += 4; if link < 2 || link > seen.len { return 1; } }
            let key = read_varint(page, off); if key <= previous || key > high { return 1; }
            if !chosen && key >= wanted {
                chosen = true; child = link; selected = key; pos = off; bytes = n; lower = previous; upper = key;
            }
            previous = key;
        }
        if leaf {
            if !chosen { return 2; }
            if !payload(db, size, page, pos, bytes, seen, body) { return 1; }
            found = selected; return 0;
        }
        low = if chosen { lower } else { previous }; high = upper; pg = child;
    }
    return 1;
}
fn read_event(db: const u8[:], id: i64, out: Event&) -> i64 {
    if db.len < 512 || db.len > 67108864 || db[..16] != "SQLite format 3\0" || db[20] != 0 || number(db, 56, 4) != 1 { return 1; }
    if db[18] < 1 || db[18] > 2 || db[19] < 1 || db[19] > 2 || db[21] != 64 || db[22] != 32 || db[23] != 32 { return 1; }
    var size = number(db, 16, 2); if size == 1 { size = 65536; }
    if size < 512 || (size & (size - 1)) != 0 || (db.len & (size - 1)) != 0 || number(db, 28, 4) != db.len / size { return 1; }
    if id <= 0 { return 2; }
    var body: u8[>..] = []; var key = 0;
    for i in 1024 {
        if key == 9223372036854775807 { return 1; }
        let want = key + 1;
        if seek_record(db, size, 1, want, key, body) != 0 { return 1; }
        var cols: Column[5] = [default<Column>(); 5]; if !split_columns(body, cols) { return 1; }
        if body[cols[0].start..cols[0].end] != "table" || body[cols[1].start..cols[1].end] != "kine" || body[cols[2].start..cols[2].end] != "kine" { continue; }
        if cols[0].tag != 23 || cols[1].tag != 21 || cols[2].tag != 21 || cols[4].tag < 15 || (cols[4].tag & 1) != 1 { return 1; }
        let root_id = positive(body, cols[3]); if root_id < 2 { return 1; }
        let code = seek_record(db, size, root_id, id, key, body);
        if code != 0 { return code; } if key != id { return 2; }
        return decode_event(id, body, out);
    }
    return 1;
}
