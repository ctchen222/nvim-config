#!/usr/bin/env bash
# 一個資料夾的存檔驗收：(1) 資料夾內每個已追蹤 JS 用 nvim 存檔後 git status 不出現
# (2) 指定的檔案用 nvim 存檔後縮排/引號跟資料夾多數檔案一樣，且再存一次不變。
# 用法：folder-check.sh <repo> <folder> <file>
set -uo pipefail
repo=${1:?repo}; folder=${2:?folder}; file=${3:?file}
here=$(cd "$(dirname "$0")" && pwd)
cd "$repo"
bad=0

"$here/save-noop-check.sh" . "$folder" || bad=1

save() { GIT_OPTIONAL_LOCKS=0 nvim --headless -c "edit $1" -c write -c 'qa!' >/dev/null 2>&1; }
style() {  # 印出 "<縮排單位>sp <sq|dq>"
  python3 - "$@" <<'EOF'
import re, sys, collections
c = collections.Counter()
for f in sys.argv[1:]:
    t = open(f, encoding='utf-8', errors='replace').read()
    unit = 4 if len(re.findall(r'^ {4}\S', t, re.M)) > len(re.findall(r'^ {2}\S', t, re.M)) else 2
    q = 'sq' if len(re.findall(r"(?<![\w\\])'[^'\n]*'", t)) >= len(re.findall(r'(?<![\w\\])"[^"\n]*"', t)) else 'dq'
    c[f'{unit}sp {q}'] += 1
print(c.most_common(1)[0][0])
EOF
}
want=$(style $(git ls-files -- "$folder" | grep -E '\.js$' | grep -vx "$file"))
save "$file"; got=$(style "$file"); cp "$file" "$file.once"
save "$file"; cmp -s "$file" "$file.once" && stable=yes || stable=no; rm -f "$file.once"
node --check "$file" && syntax=ok || syntax=bad
echo "資料夾多數風格: $want | $file 存檔後: $got | 再存不變: $stable | 語法: $syntax"
[ "$want" = "$got" ] && [ $stable = yes ] && [ $syntax = ok ] || bad=1
[ $bad = 0 ] && echo "LOOP PASS" || { echo "LOOP FAIL"; exit 1; }
