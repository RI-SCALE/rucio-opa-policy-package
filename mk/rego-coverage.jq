# Rego coverage of own policies from `opa test --coverage --format=json`:
# vendored code and tests excluded; Markdown table; error below $min.
def missing: [ .not_covered[]? | if .start.row == .end.row then "\(.start.row)" else "\(.start.row)-\(.end.row)" end ] | join(", ");

[ .files | to_entries[]
  | select((.key | test("/vendor/|_test\\.rego$")) | not)
  | {f: .key, c: (.value.covered_lines // 0), n: (.value.not_covered_lines // 0), m: (.value | missing)} ] as $rows
| ($rows | map(.c) | add // 0) as $c
| ($rows | map(.n) | add // 0) as $n
| (if ($c + $n) == 0 then 100 else ($c * 100 / ($c + $n)) end) as $pct
| "| File | Covered | Not covered | Cover | Missing |",
  "|---|---:|---:|---:|---|",
  ($rows[] | "| \(.f) | \(.c) | \(.n) | \(if (.c + .n) == 0 then 100 else (.c * 100 / (.c + .n) | floor) end)% | \(.m) |"),
  "| **Total** | \($c) | \($n) | **\($pct | floor)%** | |",
  (if $pct < $min then ("Rego coverage \($pct | floor)% is below \($min)%\n" | halt_error(1)) else empty end)