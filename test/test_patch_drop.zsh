#!/usr/bin/env zsh
# test_patch_drop.zsh -- patch/apply_patches.zsh on a source drop: no .git, state read from
# the patch text.
# test_patch_drop.zsh -- 在原始碼包上執行 patch/apply_patches.zsh：沒有 .git，狀態由 patch
# 的文字讀出。
#
#   zsh test/test_patch_drop.zsh          run / 執行
#   zsh test/test_patch_drop.zsh --help   print this synopsis and exit / 印出說明後結束
#
# Why: a drop is built where there may be no git (the Linux VM's guest), so the script must
# tell patched sources from unpatched ones by itself. The first attempt asked
# `patch -R --dry-run`, and on macOS that answered "applied" for untouched sources -- Apple's
# patch 2.0 applies a reversed patch forward and exits 0 -- after which --revert rewrote
# them (2026-10-13). Each state is checked here on a copy of the files the patches touch,
# and the copy is compared byte for byte with the submodule after the round trip.
# 為什麼：原始碼包可能在沒有 git 的地方建置（Linux VM 的 guest），腳本必須自己分辨 patch 過
# 與沒 patch 過的原始碼。第一版去問 `patch -R --dry-run`，而它在 macOS 上對沒動過的原始碼
# 回答「已套用」——Apple 的 patch 2.0 會把反向 patch 正向套用並以 0 結束——接著 --revert 把
# 檔案改寫了（2026-10-13）。這裡對 patch 所碰到的檔案的副本逐一檢查每種狀態，並在來回一趟
# 之後與 submodule 逐位元組比較。
set -euo pipefail

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,8p' "${0:A}" | sed 's/^# \{0,1\}//'
  exit 0
fi

ROOT="${0:A:h:h}"
IS_WIN=0
case "$(uname -s)" in MSYS*|MINGW*|CYGWIN*) IS_WIN=1 ;; esac
pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass + 1)); }
bad() { echo "FAIL: $1"; fail=$((fail + 1)); }

. "$ROOT/patch/tool.zsh"
PATCH_TOOL=$(swift_tar_patch_tool) || exit 1
print -r -- "patch: $PATCH_TOOL"
[ -f "$ROOT/libarchive/CMakeLists.txt" ] || { echo "SKIP: libarchive/ is not checked out"; exit 0; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/patch"
cp -R "$ROOT/patch/." "$TMP/patch/"

# The files the patches name, copied without .git. / patch 指名的檔案，複製時不帶 .git。
files=()
for p in "$ROOT"/patch/libarchive/*.patch(N); do
  while IFS= read -r line; do
    [[ $line == '+++ b/'* ]] && files+=("${line#+++ b/}")
  done < "$p"
done
files=(${(u)files})
(( ${#files} )) || { echo "SKIP: no libarchive patches"; exit 0; }
# A shape busybox's patch cannot apply, read from the patch text so that it is caught on a
# machine that has another patch(1). apply_patches.zsh passes -N, and with -N busybox takes a
# hunk for already applied the moment the file line that follows an insertion equals one of
# the lines being inserted. 0003 first put a function whose definition starts with a line
# holding just `int` in front of another such line: it applied on macOS, and the Linux
# guest, whose patch is busybox's, reported "Hunk 2 FAILED" and built nothing (2026-10-14).
# busybox 的 patch 套不上的一種形狀，直接從 patch 的文字判斷，這樣在裝著別種 patch(1) 的機器上
# 也抓得到。apply_patches.zsh 會帶 -N，而 busybox 在 -N 之下，只要插入點之後的那一行與被插入的
# 任何一行相同，就把該 hunk 當成已經套用。0003 起初把一個「定義以單獨一行 `int` 開頭」的函式放在
# 另一個同樣開頭的函式之前：macOS 上套得上，而 patch 是 busybox 版的 Linux guest 回報
# 「Hunk 2 FAILED」，什麼都沒建出來（2026-10-14）。
for p in "$ROOT"/patch/libarchive/*.patch(N); do
  clash=$(awk '/^@@/ { body = 1; split("", run); inrun = 0; next }
               !body { next }
               /^diff / { body = 0; next }
               /^\+/ { run[substr($0, 2)] = 1; inrun = 1; next }
               { if (inrun && (substr($0, 2) in run)) print "[" substr($0, 2) "]"; split("", run); inrun = 0 }' "$p")
  [ -z "$clash" ] && ok "${p:t}: no inserted line equals the line after the insertion" \
    || bad "${p:t}: no inserted line equals the line after the insertion (${clash//$'\n'/ })"
done

# The submodule must be unpatched for the copy to start unpatched. / submodule 須為未 patch 狀態。
# --check exits 1 when a patch is missing, which is the state wanted here; under pipefail
# that would fail the pipeline, so the output is taken first.
# 有 patch 未套用時 --check 以 1 結束，而那正是這裡要的狀態；在 pipefail 下那會讓整條
# pipeline 失敗，所以先把輸出取出來。
sub_state=$( cd "$ROOT" && ./patch/apply_patches.zsh --check 2>&1 || true )
if [ "$(print -r -- "$sub_state" | grep -c '未套用')" != "$(print -l "$ROOT"/patch/libarchive/*.patch(N) | wc -l | tr -d ' ')" ]; then
  echo "SKIP: libarchive/ is not in its unpatched state (a build is running, or this is a source drop left patched after one)"
  exit 0
fi
for f in $files; do mkdir -p "$TMP/libarchive/${f:h}"; cp "$ROOT/libarchive/$f" "$TMP/libarchive/$f"; done

run() { ( cd "$TMP" && ./patch/apply_patches.zsh "$@" ) > "$TMP/out" 2>&1; }
npatch=$(print -l "$ROOT"/patch/libarchive/*.patch(N) | wc -l | tr -d ' ')

rc=0; run --check || rc=$?
[ "$rc" = 1 ] && ok "unpatched drop: --check exits 1" || bad "unpatched drop: --check exits 1 (got $rc)"
[ "$(grep -c '未套用' "$TMP/out")" = "$npatch" ] && ok "unpatched drop: every patch reported not applied" \
  || bad "unpatched drop: every patch reported not applied ($(tr '\n' '|' < "$TMP/out"))"
unchanged=1
for f in $files; do cmp -s "$TMP/libarchive/$f" "$ROOT/libarchive/$f" || unchanged=0; done
(( unchanged )) && ok "--check changes nothing" || bad "--check changes nothing"

rc=0; run || rc=$?
[ "$rc" = 0 ] && ok "apply exits 0" || bad "apply exits 0 (got $rc; $(tr '\n' '|' < "$TMP/out"))"
rc=0; run --check || rc=$?
[ "$rc" = 0 ] && ok "patched drop: --check exits 0" || bad "patched drop: --check exits 0 (got $rc)"
changed=0
for f in $files; do cmp -s "$TMP/libarchive/$f" "$ROOT/libarchive/$f" || changed=$((changed + 1)); done
[ "$changed" = "${#files}" ] && ok "apply changed every file the patches name" \
  || bad "apply changed every file the patches name ($changed of ${#files})"

rc=0; run --revert || rc=$?
[ "$rc" = 0 ] && ok "revert exits 0" || bad "revert exits 0 (got $rc)"
same=1
for f in $files; do cmp -s "$TMP/libarchive/$f" "$ROOT/libarchive/$f" || same=0; done
(( same )) && ok "after the round trip the drop is byte-identical to the submodule" \
  || bad "after the round trip the drop is byte-identical to the submodule"

# A drop copied with only the .git/ directories excluded keeps each submodule's .git *file*,
# which points at a .git/modules/... that is not there. It must read as a drop: until
# 2026-12-21 the script took it for a checkout, `git apply` failed, and every patch was reported
# "neither applies nor reverses", telling the reader that upstream had changed.
# 只排除 .git/ 目錄複製出來的原始碼包，會留著各 submodule 的 .git **檔案**，它指向一個不存在的
# .git/modules/...。這必須被當成原始碼包：2026-12-21 之前腳本把它當成 checkout，`git apply` 失敗，
# 每個 patch 都被回報「既套不上也反套不上」，讓讀的人以為上游改了。
print -r -- 'gitdir: ../.git/modules/libarchive' > "$TMP/libarchive/.git"
rc=0; run --check || rc=$?
[ "$rc" = 1 ] && [ "$(grep -c '未套用' "$TMP/out")" = "$npatch" ] && ! grep -q 'neither applies nor reverses' "$TMP/out" \
  && ok "a drop with a broken libarchive/.git file reads as a drop: every patch not applied" \
  || bad "a drop with a broken libarchive/.git file reads as a drop: every patch not applied (rc $rc; $(tr '\n' '|' < "$TMP/out"))"
grep -q 'libarchive/.git' "$TMP/out" \
  && ok "and the broken .git is named, with the reason it was not used" \
  || bad "and the broken .git is named, with the reason it was not used ($(tr '\n' '|' < "$TMP/out"))"
rm -f "$TMP/libarchive/.git"

# Neither state: one line a patch adds is present and one it removes is gone.
# 兩者皆非：patch 新增的某一行在、移除的某一行不在。
f=${files[1]}
# The last patch that removes a line: one that only adds (0003) has no line to take away.
# 取最後一份有移除行的 patch：只新增的 patch（0003）沒有可以拿掉的行。
p=("$ROOT"/patch/libarchive/*.patch(N))
last=""
for candidate in "${(@Oa)p}"; do
  if grep -q -E '^-[^-]' "$candidate"; then last=$candidate; break; fi
done
gone=$(grep -m1 -E '^-[^-]' "$last" | cut -c2-)
target="$TMP/libarchive/${$(grep -m1 '^+++ b/' "$last")#+++ b/}"
grep -vFx -- "$gone" "$target" > "$target.new" && mv "$target.new" "$target"
rc=0; run --check || rc=$?
grep -q 'neither applies nor reverses' "$TMP/out" && [ "$rc" = 1 ] \
  && ok "a file matching neither state is reported stale, exit 1" \
  || bad "a file matching neither state is reported stale, exit 1 (rc $rc; $(tr '\n' '|' < "$TMP/out"))"

# A patch whose only added line is already somewhere else in the file. Until 2026-10-14 the
# state was read one line at a time anywhere in the file, so this was "applied" on sources
# nobody had touched. In a drop of its own, with one made-up patch, so that nothing above
# is counted twice.
# 一份 patch，它唯一新增的那一行本來就在檔案的別處。2026-10-14 之前，狀態是逐行在檔案任何
# 位置找出來的，所以對沒人動過的原始碼，這會是「已套用」。放在自己的一份原始碼包裡，只帶一份
# 編出來的 patch，免得上面的東西被重複計數。
DUP="$TMP/dup"
mkdir -p "$DUP/patch/demo" "$DUP/demo"
cp "$ROOT/patch/apply_patches.zsh" "$ROOT/patch/tool.zsh" "$ROOT/patch/git_checkout.zsh" "$DUP/patch/"
print -l 'int first(void) {' '    return 1;' '}' 'int second(void) {' '    int ret;' '    return 2;' '}' > "$DUP/demo/a.c"
cp "$DUP/demo/a.c" "$DUP/a.c.orig"
print -rl -- '--- a/a.c' '+++ b/a.c' '@@ -1,3 +1,4 @@' ' int first(void) {' '+    int ret;' '     return 1;' ' }' \
  > "$DUP/patch/demo/0001-dup.patch"
drun() { ( cd "$DUP" && ./patch/apply_patches.zsh "$@" ) > "$DUP/out" 2>&1; }
rc=0; drun --check || rc=$?
grep -q '未套用' "$DUP/out" && [ "$rc" = 1 ] \
  && ok "a patch adding a line found elsewhere in the file is reported not applied" \
  || bad "a patch adding a line found elsewhere in the file is reported not applied (rc $rc; $(tr '\n' '|' < "$DUP/out"))"
rc=0; drun || rc=$?
[ "$rc" = 0 ] && [ "$(grep -c 'int ret;' "$DUP/demo/a.c")" = 2 ] \
  && ok "and applying it changes the file" \
  || bad "and applying it changes the file (rc $rc; $(tr '\n' '|' < "$DUP/out"))"
rc=0; drun --check || rc=$?
[ "$rc" = 0 ] && ok "after which --check exits 0" || bad "after which --check exits 0 (got $rc)"

# A patch that cannot be applied says why. The reason used to be thrown away, leaving
# "failed to apply" and nothing to act on. The file is put back and made unwritable along
# with its directory: the text still reads as not applied, and `patch` cannot write.
# 套不上的 patch 要說出原因。原因原本被丟掉，只剩「套用失敗」而沒有可以著手的東西。把檔案放
# 回去，連同它的目錄設成不可寫：文字讀起來仍是未套用，而 `patch` 寫不進去。
# The premise is that chmod 444/555 stops the write. It holds for neither root nor Windows: NTFS
# does not enforce POSIX write bits against the owner, so `patch` wrote the file, the patch
# "applied" and rc was 0 (2026-10-19) -- the reason test_strict and test_same_permissions skip
# their read-only cases there. / 前提是 chmod 444/555 擋得住寫入。對 root 與 Windows 都不成立：
# NTFS 不對 owner 強制 POSIX 寫入位，於是 `patch` 照樣寫入、patch「已套用」、rc 為 0
# （2026-10-19）——與 test_strict、test_same_permissions 在 Windows 跳過唯讀案例同因。
if [ "$(id -u)" != 0 ] && [ "$IS_WIN" = 0 ]; then
  cp "$DUP/a.c.orig" "$DUP/demo/a.c"
  chmod 444 "$DUP/demo/a.c"; chmod 555 "$DUP/demo"
  rc=0; drun || rc=$?
  chmod 755 "$DUP/demo"; chmod 644 "$DUP/demo/a.c"
  said=$(grep -v -e '^  ' -e '^$' -e '^已套用' "$DUP/out" || true)
  [ "$rc" = 1 ] && grep -q 'failed to apply' "$DUP/out" && [ -n "$said" ] \
    && ok "a patch that fails to apply shows what patch said" \
    || bad "a patch that fails to apply shows what patch said (rc $rc; $(tr '\n' '|' < "$DUP/out"))"
elif [ "$IS_WIN" = 1 ]; then
  echo "SKIP: failed-apply case (Windows does not enforce POSIX write bits against the owner)"
else
  echo "SKIP: failed-apply case (root can write anywhere)"
fi

# A patch that creates a file. Its hunk is `@@ -0,0 +1,N @@` and the file is not there yet,
# so there is no old text to find; from f5b5499 until this test that read as stale ("neither
# applies nor reverses") and a drop needing such a patch stopped before building.
# 新增檔案的 patch。它的 hunk 是 `@@ -0,0 +1,N @@`，檔案還不存在，所以沒有舊文字可找；從
# f5b5499 到這項測試之前，這被讀成過期（「既套不上也反套不上」），需要這種 patch 的原始碼包
# 會在建置前停下來。
NEW="$TMP/new"
mkdir -p "$NEW/patch/demo" "$NEW/demo"
cp "$ROOT/patch/apply_patches.zsh" "$ROOT/patch/tool.zsh" "$ROOT/patch/git_checkout.zsh" "$NEW/patch/"
print -l 'int a;' > "$NEW/demo/a.c"
print -rl -- '--- /dev/null' '+++ b/b.c' '@@ -0,0 +1,2 @@' '+int x;' '+int y;' \
  > "$NEW/patch/demo/0001-new-file.patch"
nrun() { ( cd "$NEW" && ./patch/apply_patches.zsh "$@" ) > "$NEW/out" 2>&1; }
rc=0; nrun --check || rc=$?
grep -q '未套用' "$NEW/out" && ! grep -q 'neither applies' "$NEW/out" && [ "$rc" = 1 ] \
  && ok "a patch creating a file is reported not applied, not stale" \
  || bad "a patch creating a file is reported not applied, not stale (rc $rc; $(tr '\n' '|' < "$NEW/out"))"
rc=0; nrun || rc=$?
[ "$rc" = 0 ] && [ "$(cat "$NEW/demo/b.c" 2>/dev/null)" = "$(print -l 'int x;' 'int y;')" ] \
  && ok "and applying it creates the file" \
  || bad "and applying it creates the file (rc $rc; $(tr '\n' '|' < "$NEW/out"))"
rc=0; nrun --check || rc=$?
[ "$rc" = 0 ] && ok "after which --check exits 0" || bad "after which --check exits 0 (got $rc)"

# A git checkout under a git configured with core.autocrlf=true. git apply then wrote the
# patched file back with CRLF and the revert kept it so: the submodule read " M" with an empty
# diff, and release.zsh refused to pack on both Windows CI jobs (run 43402267112, 2026-11-13),
# whose msys2 shell saw Git for Windows' system autocrlf=true, not the workflow's --global false.
# The same happens on macOS, so the case runs everywhere. The setting comes from a global file
# of our own, with the system file and the user's own left out.
# 在設定 core.autocrlf=true 的 git 下的 git checkout。git apply 於是把被 patch 的檔以 CRLF 寫回，
# 還原後依舊：submodule 顯示「 M」而 diff 是空的，兩個 Windows CI job 的 release.zsh 因此拒絕打包
# （run 43402267112，2026-11-13）——它們的 msys2 shell 看到的是 Git for Windows 系統設定的
# autocrlf=true，不是 workflow 以 --global 設的 false。macOS 上也一樣，所以這項到處都跑。設定由
# 我們自己的 global 檔給，系統與使用者自己的設定都排除。
if command -v git >/dev/null 2>&1; then
  CR="$TMP/crlf"
  mkdir -p "$CR/patch/demo" "$CR/demo"
  cp "$ROOT/patch/apply_patches.zsh" "$ROOT/patch/tool.zsh" "$ROOT/patch/git_checkout.zsh" "$CR/patch/"
  print -l 'int a;' 'int b;' 'int c;' > "$CR/demo/a.c"
  cp "$CR/demo/a.c" "$CR/a.c.orig"
  print -rl -- '--- a/a.c' '+++ b/a.c' '@@ -1,3 +1,3 @@' ' int a;' '-int b;' '+int B;' ' int c;' \
    > "$CR/patch/demo/0001-crlf.patch"
  print -l '[core]' '	autocrlf = true' > "$CR/gitconfig"
  crgit() { GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$CR/gitconfig" git -C "$CR/demo" "$@"; }
  crgit init -q && crgit add a.c \
    && crgit -c user.name=test -c user.email=test@example.invalid commit -q -m init
  crrun() { ( cd "$CR" && GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$CR/gitconfig" ./patch/apply_patches.zsh "$@" ) > "$CR/out" 2>&1; }
  rc=0; crrun || rc=$?
  [ "$rc" = 0 ] && grep -q 'int B;' "$CR/demo/a.c" && ok "autocrlf=true checkout: the patch applies" \
    || bad "autocrlf=true checkout: the patch applies (rc $rc; $(tr '\n' '|' < "$CR/out"))"
  rc=0; crrun --revert || rc=$?
  [ "$rc" = 0 ] && ok "autocrlf=true checkout: revert exits 0" \
    || bad "autocrlf=true checkout: revert exits 0 (rc $rc; $(tr '\n' '|' < "$CR/out"))"
  cmp -s "$CR/demo/a.c" "$CR/a.c.orig" && ok "autocrlf=true checkout: after the round trip the bytes are the original's" \
    || bad "autocrlf=true checkout: after the round trip the bytes are the original's ($(crgit ls-files --eol a.c))"
  left=$(crgit status --porcelain --untracked-files=no)
  [ -z "$left" ] && ok "autocrlf=true checkout: git status is clean after the round trip" \
    || bad "autocrlf=true checkout: git status is clean after the round trip (got [$left])"
else
  echo "SKIP: autocrlf=true checkout (no git)"
fi

echo "-----------------------------------------"
echo "PASS: $pass  FAIL: $fail"
[ "$fail" = 0 ]
