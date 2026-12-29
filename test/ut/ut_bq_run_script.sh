#!/usr/bin/env bash
set -euo pipefail
repo_root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export BQ_TEST_DIR="$tmp"
cat > "$tmp/bq" <<'SH'
#!/usr/bin/env bash
printf 'call\n' >> "$BQ_TEST_DIR/calls"
printf '%s' "$3" > "$BQ_TEST_DIR/query_$(wc -l < "$BQ_TEST_DIR/calls" | tr -d ' ')"
SH
chmod +x "$tmp/bq"
printf 'SELECT 1;\nSELECT 2;\n' > "$tmp/legacy.sql"
printf '%s\n' '-- bq:multi-statement' 'SELECT "a;--b", @test_value;' 'SELECT 2;' > "$tmp/multi.sql"
printf '%s\n' '{"variables":{"@test_value":"42"}}' > "$tmp/config.json"
PATH="$tmp:$PATH" python3 "$repo_root/scripts/bq_run_script.py" -c "$tmp/config.json" "$tmp/legacy.sql" "$tmp/multi.sql" > /dev/null
[[ $(wc -l < "$tmp/calls" | tr -d ' ') == 3 ]]
grep -Fq 'SELECT 1' "$tmp/query_1"
grep -Fq 'SELECT 2' "$tmp/query_2"
grep -Fq 'SELECT "a;--b", 42;' "$tmp/query_3"
grep -Fq 'SELECT 2;' "$tmp/query_3"
echo 'BigQuery runner legacy and multi-statement tests passed'
