#!/usr/bin/env zsh
# test_zip_members.zsh -- member operands on a ZIP select members for -x, -t and -O, by the
# same rule as the tar path: an exact name, or everything under a directory; no wildcards.
# test_zip_members.zsh -- ZIP 上的成員名稱在 -x、-t、-O 時選取成員，規則與 tar 路徑相同：
# 完全相符的名稱，或某目錄之下的一切；不展開萬用字元。
#
#   ./test/test_zip_members.zsh                          # release/swift_tar[.exe]
#   ST=/path/to/swift_tar ./test/test_zip_members.zsh    # a specific binary
#
# 0.2.2 refused member operands on a ZIP ("member names are not supported for ZIP yet"), so
# taking two files out of a package such as a NuGet .nupkg meant extracting all of it. The tar
# path's own cases are N2 in test_review_20261031.zsh; this file holds the ZIP side to them.
# 0.2.2 拒絕 ZIP 上的成員名稱（"member names are not supported for ZIP yet"），所以要從
# NuGet .nupkg 之類的套件取出兩個檔案，就得整包解開。tar 路徑自己的案例是
# test_review_20261031.zsh 的 N2；本檔是對應的 ZIP 一側。
set -euo pipefail

script_path="${0:A}"
if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,15p' "$script_path" | sed 's/^# \{0,1\}//'
  exit 0
fi
HERE="${script_path:h}"
ROOT="${HERE:h}"
case "$(uname -s)" in
  MSYS*|MINGW*|CYGWIN*) : "${ST:=$ROOT/release/swift_tar.exe}" ;;
  *) : "${ST:=$ROOT/release/swift_tar}" ;;
esac
[ -x "$ST" ] || { echo "error: build first — missing $ST" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cd "$TMP"

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass + 1)); }
bad() { echo "FAIL: $1"; fail=$((fail + 1)); }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (want '$2', got '$3')"; fi; }

# Run swift_tar with stdout+stderr in $TMP/out and the exit status in $rc.
# 執行 swift_tar，stdout+stderr 存到 $TMP/out，退出碼存到 $rc。
run() { rc=0; "$ST" "$@" > "$TMP/out" 2>&1 || rc=$?; }
# The files under a directory, sorted, on one line. / 某目錄下的檔案，排序後放在一行。
tree() { (cd "$1" && find . -type f | sed 's|^\./||' | LC_ALL=C sort | tr '\n' ' ') }

# Shaped like a NuGet package: the two wanted files sit deep, beside others of the same name.
# 仿 NuGet 套件的形狀：要取的兩個檔案在深處，旁邊有同名的其他檔案。
mkdir -p src/build/native/x64 src/build/native/arm64 src/lib
print loader-x64 > src/build/native/x64/WebView2Loader.dll
print lib-x64    > src/build/native/x64/WebView2LoaderStatic.lib
print loader-arm > src/build/native/arm64/WebView2Loader.dll
print header     > src/build/native/WebView2.h
print managed    > src/lib/Core.dll
print readme     > src/README.txt

for codec in --zip --zip64; do
  z="pkg${codec#--}.zip"
  run -c $codec -f "$z" -C src build lib README.txt
  eq "$codec: -c exits 0" 0 "$rc"

  # Two files by full name: only they are written. / 以完整名稱取兩個檔案：只寫出它們。
  rm -rf o; mkdir o
  run -xf "$z" -C o build/native/x64/WebView2Loader.dll build/native/WebView2.h
  eq "$codec -x two names: exits 0" 0 "$rc"
  eq "$codec -x two names: only those two files" \
    "build/native/WebView2.h build/native/x64/WebView2Loader.dll " "$(tree o)"
  eq "$codec -x two names: content intact" loader-x64 "$(<o/build/native/x64/WebView2Loader.dll)"

  # A directory name takes everything under it, and nothing whose name only starts the same.
  # 目錄名稱取其下一切，而不取只是名稱開頭相同者。
  rm -rf o; mkdir o
  run -xf "$z" -C o build/native/x64
  eq "$codec -x a directory: exits 0" 0 "$rc"
  eq "$codec -x a directory: everything under it, nothing beside it" \
    "build/native/x64/WebView2Loader.dll build/native/x64/WebView2LoaderStatic.lib " "$(tree o)"
  rm -rf o; mkdir o
  run -xf "$z" -C o build/native/x6
  eq "$codec -x a name prefix that is not a directory: exits 1" 1 "$rc"
  eq "$codec -x a name prefix that is not a directory: writes nothing" "" "$(tree o)"

  # The operand's spelling: "./" in front and "/" behind do not change what it selects.
  # 名稱的寫法：前面的 "./" 與後面的 "/" 不改變它選取的對象。
  rm -rf o; mkdir o
  run -xf "$z" -C o ./lib/
  eq "$codec -x ./lib/: exits 0" 0 "$rc"
  eq "$codec -x ./lib/: the same as lib" "lib/Core.dll " "$(tree o)"

  # -t lists only the selection, the directory member included. / -t 只列出選中者，含目錄成員本身。
  run -tf "$z" build/native/arm64
  eq "$codec -t a directory: exits 0" 0 "$rc"
  eq "$codec -t a directory: the directory and what is under it" \
    "build/native/arm64/ build/native/arm64/WebView2Loader.dll " "$(LC_ALL=C sort "$TMP/out" | tr '\n' ' ')"

  # -O writes only the selected member's data. / -O 只寫出選中成員的資料。
  rc=0; "$ST" -xO -f "$z" README.txt > "$TMP/o_out" 2>"$TMP/o_err" || rc=$?
  eq "$codec -xO one name: exits 0" 0 "$rc"
  eq "$codec -xO one name: only that member's data" readme "$(<$TMP/o_out)"

  # A name not in the archive: the others still land, then exit 1 naming it, as on tar.
  # 封存中沒有的名稱：其他的照樣寫出，最後以 1 結束並指出它，與 tar 相同。
  rm -rf o; mkdir o
  run -xf "$z" -C o README.txt nosuch.dll
  eq "$codec -x with a missing name: exits 1" 1 "$rc"
  eq "$codec -x with a missing name: the found one is written" "README.txt " "$(tree o)"
  if grep -q 'nosuch.dll: not found in archive' "$TMP/out"; then
    ok "$codec -x with a missing name: names it on stderr"
  else
    bad "$codec -x with a missing name: names it on stderr ($(<$TMP/out))"
  fi

  # No wildcards: "*" is a literal name, as on the tar path.
  # 不展開萬用字元："*" 是字面名稱，與 tar 路徑相同。
  rm -rf o; mkdir o
  run -xf "$z" -C o 'build/native/*/WebView2Loader.dll'
  eq "$codec -x a wildcard: exits 1 (no such member)" 1 "$rc"
  eq "$codec -x a wildcard: writes nothing" "" "$(tree o)"

  # --exclude still applies inside a selection. / 選取範圍內 --exclude 照樣生效。
  rm -rf o; mkdir o
  run -xf "$z" -C o --exclude '*.lib' build/native/x64
  eq "$codec -x a directory with --exclude: exits 0" 0 "$rc"
  eq "$codec -x a directory with --exclude: the excluded file is not written" \
    "build/native/x64/WebView2Loader.dll " "$(tree o)"

  # Control: no operands still extracts everything. / 對照：沒有名稱時照樣解出全部。
  rm -rf o; mkdir o
  run -xf "$z" -C o
  eq "$codec -x no names: exits 0" 0 "$rc"
  eq "$codec -x no names: all six files" 6 "$(cd o && find . -type f | wc -l | tr -d ' ')"
done

# A ZIP from another tool, when one is installed: Info-ZIP stores directory members too, and a
# package is rarely made by swift_tar. / 若有其他工具，也測它做的 ZIP：Info-ZIP 同樣存目錄成員，
# 而套件很少是 swift_tar 做的。
if command -v zip >/dev/null 2>&1; then
  (cd src && zip -qr ../ext.zip build lib README.txt)
  rm -rf o; mkdir o
  run -xf ext.zip -C o build/native/x64/WebView2Loader.dll build/native/WebView2.h
  eq "zip-made: -x two names: exits 0" 0 "$rc"
  eq "zip-made: -x two names: only those two files" \
    "build/native/WebView2.h build/native/x64/WebView2Loader.dll " "$(tree o)"
else
  echo "SKIP: a ZIP made by Info-ZIP (zip is not installed)"
fi

# --strip-components is still refused on ZIP; this pins that it is not silently ignored now
# that operands are accepted. / ZIP 仍拒絕 --strip-components；現在名稱可用了，這裡確認它沒有
# 被默默忽略。
rm -rf o; mkdir o
run -xf pkgzip.zip -C o --strip-components 3 build/native/x64
eq "--strip-components on ZIP: still refused (exit 1)" 1 "$rc"
eq "--strip-components on ZIP: writes nothing" "" "$(tree o)"

echo "-----------------------------------------"
echo "PASS: $pass  FAIL: $fail"
[ "$fail" -eq 0 ]
