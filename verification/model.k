import std;
import sql_rows from "..";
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
}
