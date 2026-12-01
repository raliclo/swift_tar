#!/usr/bin/env zsh
# test_blind_findings.zsh -- regression tests for the defects found by the
# read_easy blind documentation test (rounds 1-16, 2026-08-18).
# test_blind_findings.zsh -- read_easy 盲測（2026-08-18，round 1-16）所發現
# 缺陷的回歸測試。
#
#   ./test/test_blind_findings.zsh          # run against release/swift_tar[.exe]
#   ST=/path/to/swift_tar ./test/test_blind_findings.zsh   # or a specific binary
#   ./test/test_blind_findings.zsh --help
#
# Each case below reproduced a real defect before its fix. Two of them are the
# reason this file uses `timeout` at all: a hang is the failure mode, and a test
# that hangs alongside the program it is testing reports nothing.
# 以下每個案例在修復前都能重現真實缺陷。其中兩項正是本檔必須使用 `timeout` 的
# 原因：失敗形態就是卡死，而與受測程式一起卡死的測試什麼也回報不了。
set -euo pipefail

script_path="${0:A}"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,14p' "$script_path" | sed 's/^# \{0,1\}//'
  exit 0
fi

HERE="${script_path:h}"
ROOT="${HERE:h}"
if [ -z "${ST:-}" ]; then
  case "$(uname -s)" in
    MSYS*|MINGW*|CYGWIN*) ST="$ROOT/release/swift_tar.exe" ;;
    *) ST="$ROOT/release/swift_tar" ;;
  esac
fi
if [ ! -x "$ST" ]; then
  echo "error: build first — missing swift_tar release binary" >&2
  exit 1
fi

# 參考用的 tar 由實測選出，而不是假設 `tar` 這個名字就等於可用的實作。
#
# Buildroot guest 的 /usr/bin/tar 是包在 BusyBox 外面、只支援 `-f -`（串流）的前端，對
# `-f <檔案>` 會直接拒絕，於是這支測試在該節點上以
# `tar: this wrapper only supports -f - (stream)` 失敗——那讀起來像 swift_tar 產出的封存
# 有問題，實際上是參考實作根本沒跑起來。探測方式是真的請它寫出一個封存，而不是看
# uname：重點在於這個 tar 能不能寫檔，不在於底下是哪個核心。bsdtar（libarchive）在該
# guest 上本來就有。
#
# The reference tar is chosen by measurement rather than by assuming the name
# `tar` is a usable implementation.
#
# On the Buildroot guest /usr/bin/tar is a stream-only front end over BusyBox: it
# takes `-f -` and refuses `-f <file>`, so this test failed there with
# `tar: this wrapper only supports -f - (stream)` -- which reads as a problem
# with the archive swift_tar produced, when the reference never ran at all. The
# probe asks it to write a real archive rather than branching on uname: what
# matters is whether this tar can write a file, not which kernel is underneath.
# bsdtar (libarchive) is already present on that guest.
if [ -z "${SYS_TAR:-}" ]; then
  probe="$(mktemp -d)"
  : > "$probe/f"
  for candidate in tar bsdtar; do
    command -v "$candidate" >/dev/null 2>&1 || continue
    # A `tar` that is swift_tar itself is no reference: every comparison against it passes
    # or fails for reasons that say nothing about the binary under test. The Buildroot
    # guest's /usr/bin/tar is an older swift_tar (2026-10-12: four checks here failed on
    # the two versions disagreeing with each other).
    # 本身就是 swift_tar 的 `tar` 不能當參考：與它的每一項比較，通過或失敗都說明不了受測
    # 執行檔的任何事。Buildroot guest 的 /usr/bin/tar 是較舊的 swift_tar（2026-10-12：此處
    # 有四項檢查因新舊兩版彼此不一致而失敗）。
    "$candidate" --version 2>&1 | grep -q swift_tar && continue
    if ( cd "$probe" && "$candidate" -cf probe.tar f ) >/dev/null 2>&1 && [ -s "$probe/probe.tar" ]; then
      SYS_TAR="$candidate"
      break
    fi
    rm -f "$probe/probe.tar"
  done
  rm -rf "$probe"
fi
if [ -z "${SYS_TAR:-}" ]; then
  echo "error: no reference tar can write an archive (tried tar, bsdtar) / 找不到能寫出封存的參考 tar" >&2
  exit 1
fi
TMP="$(mktemp -d)"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

pass=0
fail=0
ok()  { echo "PASS: $1"; pass=$((pass + 1)); }
bad() { echo "FAIL: $1"; fail=$((fail + 1)); }

# 有時限地執行。此處的時限本身就是斷言——沒有它，一旦退化整個套件會直接卡死——因此它必須
# 在每個節點上都成立，而不是只在裝了 coreutils 的節點上。
#
# Buildroot guest 沒有 `timeout`，連 BusyBox applet 都沒有，於是三項檢查以 rc=127
# （command not found）失敗。那讀起來像 swift_tar 以錯誤的碼結束，實際上是這台機器少了
# 一個工具。有 `timeout` 就用它，讓已經是綠燈的節點維持原本走過的路徑；沒有就用 zsh 的
# 背景程序加看門狗。逾時的結束碼兩者不同（124 對 137），但這裡的斷言是「等於 1」，兩個
# 值都不是 1，因此卡死一樣攔得下來。
#
# Bounded execution. The bound here is itself the assertion -- without it a
# regression hangs the suite -- so it has to hold on every node, not only on
# nodes that ship coreutils.
#
# The Buildroot guest has no `timeout`, not even as a BusyBox applet, so three
# checks failed with rc=127 (command not found). That reads as swift_tar exiting
# with the wrong code when it means this machine is missing a tool. Use
# `timeout` where it exists, so nodes that are already green keep the path they
# were proven on, and fall back to a zsh background process plus a watchdog. The
# two report a timeout differently (124 vs 137), but the assertion here is
# "equals 1" and neither value is 1, so a hang is still caught.
bounded() { # <秒 / seconds> <指令 / command...>
  local seconds="$1"; shift
  local rc=0
  if command -v timeout >/dev/null 2>&1; then
    timeout "$seconds" "$@" || rc=$?
    return $rc
  fi
  "$@" &
  local pid=$!
  ( sleep "$seconds"; kill -9 "$pid" 2>/dev/null ) &
  local watcher=$!
  wait "$pid" || rc=$?
  kill "$watcher" 2>/dev/null || true
  return $rc
}

eq() {
  local desc="$1" want="$2" got="$3"
  if [ "$want" = "$got" ]; then ok "$desc"; else bad "$desc (want '$want', got '$got')"; fi
}

SRC="$TMP/src"
mkdir -p "$SRC/tree/sub"
printf 'alpha\n' > "$SRC/tree/a.txt"
printf 'bravo\n' > "$SRC/tree/sub/b.txt"
# zstd needs enough redundancy for the level to change the output size.
# zstd 需要足夠的重複性，壓縮等級才會改變輸出大小。
for i in $(seq 1 400); do printf 'the quick brown fox jumps over the lazy dog %s\n' "$i"; done > "$SRC/tree/bulk.txt"

# ---- round 1 / 8: a trailing slash must not double the separator ----
# A trailing slash is what shell tab-completion produces, so this is the common
# spelling, not an exotic one. Unfixed it doubled every stored name, which broke
# name matching rather than merely looking wrong.
# 尾隨斜線正是 shell tab 補全產生的形式，故屬常見寫法而非罕例。未修復時它會使
# 每個檔內名稱加倍，破壞的是名稱比對，而不只是看起來怪。
( cd "$SRC" && "$ST" -c -f "$TMP/slash.tar" tree/ )
( cd "$SRC" && "$SYS_TAR" -cf "$TMP/ref.tar" tree/ )
mine="$("$ST" -t -f "$TMP/slash.tar" | sort | tr '\n' ' ')"
theirs="$("$SYS_TAR" -tf "$TMP/ref.tar" | sort | tr '\n' ' ')"
eq "trailing slash: entry names match system tar" "$theirs" "$mine"

case "$mine" in
  *//*) bad "trailing slash: no doubled separator in stored names" ;;
  *) ok "trailing slash: no doubled separator in stored names" ;;
esac

# --delete must match the name the user types, which is the name on disk --
# not the doubled spelling that only appears in -t output.
# --delete 必須比對使用者鍵入的名稱（即磁碟上的名稱），而非只出現在 -t 輸出中
# 的加倍寫法。
n_before="$("$ST" -t -f "$TMP/slash.tar" | wc -l | tr -d ' ')"
if "$ST" --delete -f "$TMP/slash.tar" tree/a.txt >/dev/null 2>&1; then
  eq "--delete matches a name spelled as on disk" "$((n_before - 1))" \
     "$("$ST" -t -f "$TMP/slash.tar" | wc -l | tr -d ' ')"
else
  bad "--delete matches a name spelled as on disk"
fi

# The listing must be LF, like system tar's. Windows opens the CRT stdout in
# text mode, so print() used to emit CRLF and every line of a diff against a
# bsdtar listing differed by one invisible byte. Counted with tr, never grep:
# MSYS tools read in text mode and strip CR before the regex ever runs.
# 列表必須與系統 tar 一樣是 LF。Windows 的 CRT stdout 預設文字模式，故 print()
# 曾送出 CRLF，使得與 bsdtar 列表做 diff 時每一行都差一個看不見的位元組。以 tr
# 計數而非 grep：MSYS 工具以文字模式讀檔，在正則執行前就已剝除 CR。
eq "-t listing has no CR bytes" "0" "$("$ST" -t -f "$TMP/slash.tar" | tr -dc '\r' | wc -c | tr -d ' ')"
eq "--identify has no CR bytes" "0" "$("$ST" --identify -f "$TMP/slash.tar" | tr -dc '\r' | wc -c | tr -d ' ')"

# -u across two spellings of the same tree must not re-append every member.
# Unfixed, 4 entries became 8 with nothing modified: every member was judged
# absent because the stored name did not match.
# 以兩種拼法對同一棵樹做 -u，不可重新追加所有成員。未修復時在零修改的情況下
# 4 筆會變成 8 筆：所有成員都因檔內名稱不符而被判為不存在。
( cd "$SRC" && "$ST" -c -f "$TMP/upd.tar" tree/ )
before="$("$ST" -t -f "$TMP/upd.tar" | wc -l | tr -d ' ')"
( cd "$SRC" && "$ST" -u -f "$TMP/upd.tar" tree )
after="$("$ST" -t -f "$TMP/upd.tar" | sort -u | wc -l | tr -d ' ')"
eq "-u across spellings does not duplicate members" "$before" "$after"

# ---- round 4: non-terminal stdin must refuse, not block ----
# Both shapes matter and they used to differ: a pipe was caught, `< /dev/null`
# was not, because Windows _isatty() is true for the NUL character device.
# The timeout is the assertion -- without it a regression hangs the suite.
# 兩種形態都重要且曾有差異：管線擋得住，`< /dev/null` 擋不住，因為 Windows 的
# _isatty() 對 NUL 字元裝置為真。timeout 本身就是斷言——沒有它，一旦退化整個
# 測試套件會直接卡死。
rc=0; bounded 20 "$ST" -c --encrypt -f "$TMP/np.enc" -C "$SRC" tree < /dev/null >/dev/null 2>&1 || rc=$?
eq "--encrypt refuses stdin from /dev/null (no hang)" "1" "$rc"
[ ! -e "$TMP/np.enc" ] && ok "--encrypt writes no archive when it refuses" \
  || bad "--encrypt writes no archive when it refuses"

rc=0; printf '' | bounded 20 "$ST" -c --encrypt -f "$TMP/pp.enc" -C "$SRC" tree >/dev/null 2>&1 || rc=$?
eq "--encrypt refuses stdin from a pipe (no hang)" "1" "$rc"

# ---- round: inline --opt=value must be read, not ignored ----
# Validation accepts `--flag=value` by comparing only the name before "=", so
# every value reader has to understand it. When they did not, --keyfile=PATH
# fell through to the interactive prompt and hung with no archive.
# 驗證層只比對 "=" 之前的名稱因而接受 `--flag=value`，故每個讀值端都必須認得它。
# 當它們不認得時，--keyfile=PATH 會落到互動式提示並卡死，且毫無產出。
head -c 64 /dev/urandom > "$TMP/k.bin"
rc=0; bounded 20 "$ST" -c --encrypt --keyfile="$TMP/k.bin" -f "$TMP/inline.enc" -C "$SRC" tree >/dev/null 2>&1 || rc=$?
eq "--keyfile=PATH is honoured (no prompt, no hang)" "0" "$rc"

mkdir -p "$TMP/out"
if bounded 20 "$ST" -x --keyfile="$TMP/k.bin" -f "$TMP/inline.enc" -C "$TMP/out" >/dev/null 2>&1 \
   && diff -r "$SRC/tree" "$TMP/out/tree" >/dev/null 2>&1; then
  ok "--keyfile=PATH round-trips"
else
  bad "--keyfile=PATH round-trips"
fi

# --zstd-level=N was the silent one: the archive came out byte-identical to the
# default while the command exited 0, so a benchmark recorded the wrong level.
# --zstd-level=N 是靜默的那個：產出的封存與預設完全相同，指令卻以 0 結束，於是
# benchmark 記下的是另一個等級的數字。
"$ST" -c --zstd --zstd-level 19 -f "$TMP/space.tzst" -C "$SRC" tree
"$ST" -c --zstd --zstd-level=19 -f "$TMP/inline.tzst" -C "$SRC" tree
"$ST" -c --zstd            -f "$TMP/default.tzst" -C "$SRC" tree
cmp -s "$TMP/space.tzst" "$TMP/inline.tzst" \
  && ok "--zstd-level=N matches --zstd-level N" \
  || bad "--zstd-level=N matches --zstd-level N"
cmp -s "$TMP/inline.tzst" "$TMP/default.tzst" \
  && bad "--zstd-level=N is not silently ignored" \
  || ok "--zstd-level=N is not silently ignored"

# ---- round 6: one failure status, not two ----
# --zstd-level held the only exit(2) in the program against sixteen exit(1),
# so a caller branching on the value got an answer no other error path gives.
# --zstd-level 曾是全程式唯一的 exit(2)，對比十六處 exit(1)；依離開碼分支的
# 呼叫端會得到其他錯誤路徑都不會給的答案。
rc=0; "$ST" -c --zstd --zstd-level 99 -f "$TMP/bad.tzst" -C "$SRC" tree >/dev/null 2>&1 || rc=$?
eq "--zstd-level out of range exits 1" "1" "$rc"
rc=0; "$ST" -c --zstd --zstd-level=99 -f "$TMP/bad.tzst" -C "$SRC" tree >/dev/null 2>&1 || rc=$?
eq "--zstd-level=N out of range exits 1" "1" "$rc"

# ---- round 19: extraction must survive a path past Windows MAX_PATH ----
# swift_tar could write archives it could not extract: the pax long-name
# encoding on create is fine and GNU tar reads it, but extraction created
# directories through Foundation, which fails past MAX_PATH -- and the failure
# was discarded by `try?`, so the first symptom was errno 2 on the *file*.
# The bug was deterministic but NOT monotonic in path length: 36 of 97 target
# lengths failed, in bands 12 wide repeating every 31 characters -- one path
# segment. A single length proves nothing, which is why this sweeps.
# swift_tar 曾能寫出自己解不開的封存：建立端的 pax 長檔名編碼正確，GNU tar 也讀得
# 到，但解壓端透過 Foundation 建目錄，而它在超過 MAX_PATH 後即失敗——且該失敗被
# `try?` 丟棄，故最先出現的症狀是**檔案**的 errno 2。此缺陷雖為決定性，卻不隨路徑
# 長度單調變化：97 個目標長度中有 36 個失敗，呈寬 12、每 31 字元重複一次的帶狀
# ——恰為一個路徑分段。單一長度證明不了任何事，故此處採掃描。
DEEP="$TMP/deep/longpath"
mkdir -p "$DEEP"
d="$DEEP"
for i in $(seq 1 10); do d="$d/segment_of_thirty_chars_long_$i"; done
mkdir -p "$d"
printf 'deep\n' > "$d/file_with_a_reasonably_long_name_too.txt"
( cd "$TMP/deep" && "$ST" -c -f "$TMP/deep.tar" longpath )

lp_fail=0
for pad in 8 12 17 23 43 50 74 80 85 96; do
  target="$TMP/$(printf 't%.0s' $(seq 1 $pad))"
  rm -rf "$target"; mkdir -p "$target"
  "$ST" -x -f "$TMP/deep.tar" -C "$target" >/dev/null 2>&1 || lp_fail=$((lp_fail + 1))
  rm -rf "$target"
done
eq "long paths extract at every target length" "0" "$lp_fail"

# And the extracted tree must match what system tar makes of the same archive.
# 且解出的樹必須與系統 tar 對同一封存的結果一致。
rm -rf "$TMP/lpm" "$TMP/lpg"; mkdir -p "$TMP/lpm" "$TMP/lpg"
"$ST" -x -f "$TMP/deep.tar" -C "$TMP/lpm" >/dev/null 2>&1 || true
"$SYS_TAR" -xf "$TMP/deep.tar" -C "$TMP/lpg" >/dev/null 2>&1 || true
eq "long-path tree matches system tar" \
   "$(find "$TMP/lpg" -type d | wc -l | tr -d ' ')" \
   "$(find "$TMP/lpm" -type d | wc -l | tr -d ' ')"

# ---- round 22: the ZIP backend must accept the names tar already accepts ----
# A Traditional Chinese filename round-trips through tar and every stream codec,
# but --zip failed the whole write with "Can't translate pathname to current
# locale" and left a partial .zip behind. libarchive was translating names into
# the process locale; bsdtar avoids this by calling setlocale() at startup,
# which a library must not do, so the backend now names the charset instead.
# 繁體中文檔名在 tar 與各串流 codec 中都能正常往返，--zip 卻會讓整個寫入失敗於
# "Can't translate pathname to current locale" 並留下半個 .zip。原因是 libarchive
# 正把名稱轉換為行程 locale；bsdtar 靠啟動時呼叫 setlocale() 迴避，而函式庫不應
# 這麼做，故本後端改為明確指定字元集。
UNI="$TMP/uni"
mkdir -p "$UNI"
printf 'unicode\n' > "$UNI/繁體.txt"
rc=0; "$ST" -c --zip -f "$TMP/uni.zip" -C "$TMP" uni >/dev/null 2>&1 || rc=$?
eq "--zip accepts a non-ASCII filename" "0" "$rc"

rm -rf "$TMP/uzx"; mkdir -p "$TMP/uzx"
if "$ST" -x -f "$TMP/uni.zip" -C "$TMP/uzx" >/dev/null 2>&1 \
   && diff -r "$UNI" "$TMP/uzx/uni" >/dev/null 2>&1; then
  ok "--zip round-trips a non-ASCII filename"
else
  bad "--zip round-trips a non-ASCII filename"
fi

# -C's documented auto-create must hold for ZIP too, not only for tar. The two
# backends reach the destination differently -- tar joins -C into each entry
# path, ZIP hands it to libarchive to chdir() into -- and only tar created it.
# `-C` 記載的自動建立行為必須同樣適用於 ZIP，而不只是 tar。兩個後端抵達目的地的
# 方式不同——tar 是把 -C 併入每個項目路徑，ZIP 則交給 libarchive 去 chdir()——而
# 過去只有 tar 會建立它。
rm -rf "$TMP/znd"
rc=0; "$ST" -x -f "$TMP/uni.zip" -C "$TMP/znd/a/b" >/dev/null 2>&1 || rc=$?
eq "-x -C creates a missing directory for ZIP too" "0" "$rc"
eq "-x -C ZIP into a missing directory extracts" "1" \
   "$(find "$TMP/znd" -type f 2>/dev/null | wc -l | tr -d ' ')"

# ---- round 23: --zip must never accept an encryption flag it ignores ----
# The ZIP backend writes through libarchive straight to the file, bypassing the
# encrypting sink. --encrypt was accepted and had NO effect: exit 0, plain PK
# magic, and `unzip` recovered the plaintext with no key at all -- the exact
# outcome the design exists to prevent. Refusing is the safe answer, so these
# cases assert the refusal, and the last one asserts that nothing was written:
# a partial file would be worse than none, since it would look like output.
# ZIP 後端經由 libarchive 直接寫檔，繞過加密 sink。--encrypt 曾被接受且毫無作用：
# 離開碼 0、PK magic、`unzip` 完全無金鑰即可取回明文——正是本設計要防止的結果。
# 拒絕才是安全的答案，故以下案例斷言該拒絕，最後一項斷言未寫出任何檔案：半個檔案
# 比沒有更糟，因為它看起來像產出。
# Every case supplies a key. `--zip --encrypt` *without* one is a confounded
# test: it is refused even by a broken build, because the passphrase prompt
# rejects non-terminal stdin first. Measured -- that variant passed against the
# vulnerable binary, for the wrong reason. Only a keyed invocation reaches the
# ZIP path and proves anything.
# 每個案例都提供金鑰。不帶金鑰的 `--zip --encrypt` 是被混淆的測試：即使在有缺陷的
# 建置上也會被拒絕，因為密語提示會先擋下非終端機的 stdin。實測顯示該變體在有漏洞的
# binary 上「通過」了，但理由是錯的。只有帶金鑰的呼叫才會走到 ZIP 路徑並證明什麼。
for flags in "--zip --encrypt --keyfile $TMP/k.bin" "--zip --keyfile $TMP/k.bin" "--zip64 --encrypt --keyfile $TMP/k.bin"; do
  rm -f "$TMP/z.out"
  rc=0
  # shellcheck disable=SC2086
  "$ST" -c ${=flags} -f "$TMP/z.out" -C "$SRC" tree < /dev/null >/dev/null 2>&1 || rc=$?
  eq "'$flags' is refused" "1" "$rc"
  [ ! -e "$TMP/z.out" ] && ok "'$flags' writes no file" || bad "'$flags' writes no file"
done

# ...while each half on its own must still work.
# ……而兩者單獨使用時都必須仍然正常。
rc=0; "$ST" -c --zip -f "$TMP/plain.zip" -C "$SRC" tree >/dev/null 2>&1 || rc=$?
eq "--zip alone still works" "0" "$rc"
rc=0; "$ST" -c --encrypt --keyfile "$TMP/k.bin" -f "$TMP/tar.enc" -C "$SRC" tree >/dev/null 2>&1 || rc=$?
eq "tar --encrypt alone still works" "0" "$rc"

# And the encrypted tar must genuinely be unreadable without the key, which is
# the property the ZIP path silently lacked.
# 且加密後的 tar 必須真的在無金鑰時無法讀取——那正是 ZIP 路徑無聲缺少的性質。
rm -rf "$TMP/nokey"; mkdir -p "$TMP/nokey"
if "$ST" -x -f "$TMP/tar.enc" -C "$TMP/nokey" < /dev/null >/dev/null 2>&1; then
  bad "encrypted tar cannot be extracted without a key"
else
  ok "encrypted tar cannot be extracted without a key"
fi

# ---- round 24: reading a ZIP from stdin lost entries silently ----
# The README documents --zip as the way to read ZIP from a non-seekable stream.
# It did not work, and the damage varied with the input: a small archive failed
# outright, while a 300 KB one holding three files listed two entries and
# extracted exactly one -- exit 0 both times. libarchive was choosing its
# seekable ZIP reader, which wants a central directory it cannot seek to on a
# pipe. Both sizes are tested because one of them looked like a clean error and
# the other like success.
# README 記載 --zip 是從不可 seek 的串流讀取 ZIP 的方法。它並不管用，且損害隨輸入而
# 異：小型封存直接失敗，而一個含三個檔案的 300 KB 封存列出兩個項目、只解出一個檔案
# ——兩次離開碼皆為 0。原因是 libarchive 選用了 seekable ZIP reader，它需要 central
# directory，而在 pipe 上無法 seek 過去。兩種大小都要測，因為其中一種看起來像乾淨的
# 錯誤，另一種看起來像成功。
ZS="$TMP/zs"
mkdir -p "$ZS/s/sub"
printf 'a\n' > "$ZS/s/a.txt"
printf 'b\n' > "$ZS/s/sub/b.txt"
head -c 300000 /dev/urandom > "$ZS/s/big.bin"
( cd "$ZS" && "$ST" -c --zip -f "$TMP/big.zip" s ) >/dev/null 2>&1
mkdir -p "$ZS/small/sub"
printf 'a\n' > "$ZS/small/a.txt"
printf 'b\n' > "$ZS/small/sub/b.txt"
( cd "$ZS" && "$ST" -c --zip -f "$TMP/small.zip" small ) >/dev/null 2>&1

for z in big small; do
  want="$("$ST" -t --zip -f "$TMP/$z.zip" | wc -l | tr -d ' ')"
  got="$(cat "$TMP/$z.zip" | "$ST" -t --zip -f - | wc -l | tr -d ' ')"
  eq "-t --zip from stdin lists every entry ($z)" "$want" "$got"
done

# Extraction must produce the same tree from stdin as from a path. Counting
# entries is not enough on its own -- the listing could be right while the
# writes are not.
# 從 stdin 解出的樹必須與從路徑解出的相同。只數項目數並不足夠——列表可能正確而寫出
# 的內容不正確。
rm -rf "$TMP/zf" "$TMP/zp"; mkdir -p "$TMP/zf" "$TMP/zp"
"$ST" -x --zip -f "$TMP/big.zip" -C "$TMP/zf" >/dev/null 2>&1
cat "$TMP/big.zip" | "$ST" -x --zip -f - -C "$TMP/zp" >/dev/null 2>&1
if diff -r "$TMP/zf" "$TMP/zp" >/dev/null 2>&1; then
  ok "-x --zip from stdin matches extraction from a path"
else
  bad "-x --zip from stdin matches extraction from a path"
fi

# ---- reproducible output / 可重現的輸出 ----
# Not a defect -- a documented property that would break silently. The corpus
# must span more than one 4 MiB chunk or the -n arms have nothing to reorder and
# the check proves nothing. Encryption is asserted to be the opposite: an
# encrypted archive identical across runs would mean a reused nonce.
# 這不是缺陷，而是一項會無聲失效的既載性質。語料必須橫跨一個以上的 4 MiB 分塊，
# 否則各 -n 組別根本沒有東西可重排，該檢查也就證明不了任何事。加密則斷言相反的
# 性質：跨執行相同的加密封存意味著 nonce 被重複使用。
REPRO="$TMP/repro"
mkdir -p "$REPRO"
head -c 9000000 /dev/urandom > "$REPRO/big.bin"
printf 'small\n' > "$REPRO/a.txt"

for codec in "" "--zstd" "--gzip"; do
  base=""
  differing=0
  for n in 1 4 16; do
    # shellcheck disable=SC2086
    "$ST" -c ${=codec} -n "$n" -f "$TMP/r.out" -C "$REPRO" . >/dev/null 2>&1
    h="$(sha256sum < "$TMP/r.out" | cut -d' ' -f1)"
    if [ -z "$base" ]; then base="$h"; elif [ "$base" != "$h" ]; then differing=$((differing + 1)); fi
  done
  eq "output is byte-identical across -n (${codec:-plain tar})" "0" "$differing"
done

"$ST" -c --zstd -f "$TMP/run1" -C "$REPRO" . >/dev/null 2>&1
"$ST" -c --zstd -f "$TMP/run2" -C "$REPRO" . >/dev/null 2>&1
cmp -s "$TMP/run1" "$TMP/run2" \
  && ok "output is byte-identical across runs" \
  || bad "output is byte-identical across runs"

"$ST" -c --encrypt --keyfile "$TMP/k.bin" --zstd -f "$TMP/e1" -C "$REPRO" . >/dev/null 2>&1
"$ST" -c --encrypt --keyfile "$TMP/k.bin" --zstd -f "$TMP/e2" -C "$REPRO" . >/dev/null 2>&1
cmp -s "$TMP/e1" "$TMP/e2" \
  && bad "encrypted output differs across runs (nonce is not reused)" \
  || ok "encrypted output differs across runs (nonce is not reused)"

"$ST" --cat --keyfile "$TMP/k.bin" -f "$TMP/e1" > "$TMP/p1" 2>/dev/null
"$ST" --cat --keyfile "$TMP/k.bin" -f "$TMP/e2" > "$TMP/p2" 2>/dev/null
cmp -s "$TMP/p1" "$TMP/p2" \
  && ok "both encrypted runs decrypt to the same plaintext" \
  || bad "both encrypted runs decrypt to the same plaintext"

# ---- non-ASCII names must carry a pax "path" record ----
# pax records are defined to be UTF-8, so the record is what tells a reader the
# name is UTF-8 rather than bytes in some local code page. Without it a short
# non-ASCII name travels as bare ustar bytes and readers disagree: GNU tar passes
# them through, bsdtar on Windows decodes through the active code page and
# produced "unicode-Φ│çµûÖσñ╛" from "unicode-資料夾". The name is deliberately
# SHORT -- a long one gets a pax record anyway, and would pass without the fix.
# pax 記錄依規範即為 UTF-8，故該記錄正是「這個名稱是 UTF-8，而非某個本地碼頁的
# 位元組」的宣告。若缺少它，短的非 ASCII 名稱會以裸 ustar 位元組傳遞，各讀取器結論
# 不一：GNU tar 原樣通過，Windows 上的 bsdtar 以當前碼頁解碼，把 "unicode-資料夾"
# 解成 "unicode-Φ│çµûÖσñ╛"。此處的名稱刻意取短——長名稱本來就會附上 pax 記錄，
# 未修正時也會通過。
UNI2="$TMP/u2"
mkdir -p "$UNI2/src/unicode-資料夾"
printf 'unicode filename\n' > "$UNI2/src/unicode-資料夾/檔案.txt"
"$ST" -c -f "$TMP/u2.tar" -C "$UNI2" src >/dev/null 2>&1

rm -rf "$TMP/u2s"; mkdir -p "$TMP/u2s"
if "$ST" -x -f "$TMP/u2.tar" -C "$TMP/u2s" >/dev/null 2>&1 \
   && diff -r "$UNI2/src" "$TMP/u2s/src" >/dev/null 2>&1; then
  ok "non-ASCII names round-trip through swift_tar"
else
  bad "non-ASCII names round-trip through swift_tar"
fi

# The interoperability half: read it back with whichever system tar is present.
# On Windows prefer the OS-bundled bsdtar, which is the reader that used to get
# this wrong; a bare `tar` there is GNU tar, which passed even before the fix.
# 互通性的另一半：以現場可用的系統 tar 讀回。Windows 上優先採用作業系統內建的
# bsdtar，它正是過去會解錯的那個讀取器；該平台上的裸 `tar` 是 GNU tar，未修正前
# 也會通過。
# Note: no MSYS2_ARG_CONV_EXCL here. bsdtar is a native Windows binary, so it
# needs the MSYS runtime to rewrite these POSIX paths into Windows form; with
# conversion disabled it is handed "/tmp/..." and cannot open anything, which
# looks exactly like the interoperability failure this case is testing for.
# 注意：此處不設 MSYS2_ARG_CONV_EXCL。bsdtar 是原生 Windows 執行檔，需要 MSYS
# runtime 把這些 POSIX 路徑改寫為 Windows 形式；若停用轉換，它收到的是 "/tmp/…"
# 而完全開不了檔，其外觀與本案例要偵測的互通性失敗一模一樣。
ref_tar="$SYS_TAR"
[ -x /c/Windows/System32/tar.exe ] && ref_tar=/c/Windows/System32/tar.exe
rm -rf "$TMP/u2b"; mkdir -p "$TMP/u2b"
# The Windows bsdtar cannot handle names outside the ANSI code page at all: archiving them it
# crashes (139), extracting them it skips them (measured on 3.8.9 with 한글 under code page 950;
# the GitHub runner fails the same way with Chinese names). It can judge this archive only if it can archive
# the same tree itself.
# Windows 的 bsdtar 完全處理不了 ANSI 字碼頁以外的名稱：建立封存時當掉（139），解開時略過（以 3.8.9 在
# 950 字碼頁下用 한글 實測；GitHub runner 對中文名稱同樣失敗）。它自己能封存同一棵樹時，才能拿來判斷。
if ! "$ref_tar" -cf "$TMP/u2probe.tar" -C "$UNI2" src >/dev/null 2>&1; then
  echo "SKIP: non-ASCII names by the system tar (it cannot archive these names itself)"
elif "$ref_tar" -xf "$TMP/u2.tar" -C "$TMP/u2b" >/dev/null 2>&1 \
   && diff -r "$UNI2/src" "$TMP/u2b/src" >/dev/null 2>&1; then
  ok "non-ASCII names survive extraction by the system tar"
else
  bad "non-ASCII names survive extraction by the system tar"
fi


# ---- macOS round 7: ZIP must work at all, and flag its UTF-8 names ----
# Two failures in one place. `hdrcharset=UTF-8` was added to fix a Windows
# defect but was fatal when it failed, and libarchive implements it through
# iconv, which both build scripts disable -- so every ZIP write on macOS exited
# 1 producing nothing. Making it non-fatal restored writing but left general
# purpose bit 11 clear, because libarchive's other route to that flag asks
# nl_langinfo(CODESET), and a C program starts in the "C" locale. The names were
# correct UTF-8 either way; without the flag a reader has to guess, and Python's
# zipfile guessed wrong.
# 同一處的兩個失敗。`hdrcharset=UTF-8` 原是為修 Windows 缺陷而加，但失敗時視為致命，
# 而 libarchive 以 iconv 實作該選項、兩支建置腳本又都停用 iconv——於是 macOS 上所有
# ZIP 寫入都 exit 1 且不產生檔案。改為非致命後可寫了，但 general purpose bit 11 仍未
# 設定，因為 libarchive 通往該旗標的另一條路徑查的是 nl_langinfo(CODESET)，而 C 程式
# 啟動於 "C" locale。兩種情況下名稱都是正確的 UTF-8；少了旗標，讀取端只能猜，而
# Python 的 zipfile 猜錯了。
ZIPU="$TMP/zipu"
mkdir -p "$ZIPU/src"
printf 'x' > "$ZIPU/src/中文檔名.txt"
echo plain > "$ZIPU/src/a.txt"

if "$ST" -c --zip -f "$TMP/u.zip" -C "$ZIPU" src >/dev/null 2>&1; then
  ok "--zip produces an archive at all"
else
  bad "--zip produces an archive at all"
fi
if "$ST" -c --zip64 -f "$TMP/u64.zip" -C "$ZIPU" src >/dev/null 2>&1; then
  ok "--zip64 produces an archive at all"
else
  bad "--zip64 produces an archive at all"
fi

# 直接自 ZIP 的位元組讀出 general purpose bit 11，且 local file header 與 central
# directory 兩處都驗——後者才是讀取端實際查閱的那一份。
#
# 這裡原本是兩段 python3：一段做同樣的位元組解析，另一段拿 Python 的 zipfile 當「獨立讀
# 取器」。兩段都移除了，而且不只是為了避開 python3。整個區塊原本被
# `command -v python3` 包住，所以在沒有 python3 的節點上這兩項檢查是**靜默不執行**的
# ——Buildroot guest 上從未跑過其中任何一項。現在它無條件執行。
#
# 「獨立讀取器」那一項沒有換成別的讀取器，而是換成多驗一個 header。實測：Info-ZIP
# UnZip 6.00 會把這個名稱印成亂碼，無論 bit 11 是否正確，因此它無法充當判別式，拿它來
# 驗只會產生與事實相反的失敗；bsdtar 讀得正確，但四個節點中只有兩個裝了它。既然本修正
# 的重點本來就是「檔案裡實際存了什麼」，那就再讀一個 header，而不是再問一個讀不準的程式。
#
# 位移不是用 `grep -abo` 找的：BusyBox 的 grep 不支援 `-b`。改以 od 的十六進位傾印做字串
# 比對，只需要 od 與 tr，四個節點都有。
#
# Read general purpose bit 11 straight out of the ZIP's bytes, and check it in
# both the local file header and the central directory -- the latter being the
# copy readers actually consult.
#
# This was two python3 blocks: one doing the same byte parsing, and one using
# Python's zipfile as an "independent reader". Both are gone, and not only to
# avoid python3. The whole section sat behind `command -v python3`, so on a node
# without it these checks did not run *silently* -- neither of them had ever run
# on the Buildroot guest. They now run unconditionally.
#
# The independent-reader check was not swapped for another reader but for a
# second header. Measured: Info-ZIP UnZip 6.00 renders this name as mojibake
# whether or not bit 11 is correct, so it cannot discriminate and would only
# produce failures that contradict the file; bsdtar reads it correctly but is
# installed on two of the four nodes. Since the point of the fix is what is IN
# the file, read one more header rather than ask one more unreliable program.
#
# The offsets are not found with `grep -abo`: BusyBox grep has no `-b`. A hex
# dump from od is string-searched instead, which needs only od and tr -- present
# on all four nodes.
if [ -f "$TMP/u.zip" ]; then
  zip_hex=$(od -An -tx1 -v "$TMP/u.zip" | tr -d ' \n')
  zip_needle=$(printf '%s' 'src/中文檔名.txt' | od -An -tx1 -v | tr -d ' \n')
  sig_at()  { print -- "${zip_hex:$(( $1 * 2 )):8}" }
  le16_at() { print -- $(( 16#${zip_hex:$(( $1 * 2 )):2} + 16#${zip_hex:$(( ($1 + 1) * 2 )):2} * 256 )) }

  local_flag=""; central_flag=""
  scan=$zip_hex; consumed=0
  while [[ $scan == *$zip_needle* ]]; do
    pre=${scan%%$zip_needle*}
    off=$(( consumed + ${#pre} / 2 ))
    # local file header: PK\x03\x04, name at +30, flag at +6
    if (( off >= 30 )) && [ "$(sig_at $(( off - 30 )))" = "504b0304" ]; then
      local_flag=$(le16_at $(( off - 24 )))
    fi
    # central directory header: PK\x01\x02, name at +46, flag at +8
    if (( off >= 46 )) && [ "$(sig_at $(( off - 46 )))" = "504b0102" ]; then
      central_flag=$(le16_at $(( off - 38 )))
    fi
    consumed=$(( off + ${#zip_needle} / 2 ))
    scan=${zip_hex:$(( consumed * 2 ))}
  done

  if [ -n "$local_flag" ] && (( (local_flag & 0x800) != 0 )); then
    ok "ZIP sets general purpose bit 11 on a non-ASCII name"
  else
    bad "ZIP sets general purpose bit 11 on a non-ASCII name"
  fi
  if [ -n "$central_flag" ] && (( (central_flag & 0x800) != 0 )); then
    ok "the ZIP central directory sets bit 11 on the same name"
  else
    bad "the ZIP central directory sets bit 11 on the same name"
  fi
fi

# swift_tar must be able to read back what it wrote. Setting the flag only on
# the write side produced archives bsdtar could read and swift_tar could not.
# swift_tar 必須讀得回自己寫出的東西。只在寫入端設定旗標，會產出 bsdtar 讀得開而
# swift_tar 讀不開的封存。
rm -rf "$TMP/uz"; mkdir -p "$TMP/uz"
if "$ST" -x -f "$TMP/u.zip" -C "$TMP/uz" >/dev/null 2>&1 \
   && diff -r "$ZIPU/src" "$TMP/uz/src" >/dev/null 2>&1; then
  ok "swift_tar round-trips its own ZIP with a non-ASCII name"
else
  bad "swift_tar round-trips its own ZIP with a non-ASCII name"
fi

# ---- a missing -f archive: created by the appenders, refused by the rest ----
# Documented as a rule rather than two facts, so the test asserts the rule. The
# split is what makes a typo in the archive path catchable in one mode and
# silent in the other, which is the part a reader needs.
# 這是以規則而非兩則事實記載，故測試也斷言該規則。此分野決定了封存路徑打錯時，在某些
# 模式會被擋下、在另一些模式則無聲通過——那才是讀者需要知道的部分。
MA="$TMP/missing"
mkdir -p "$MA"
printf 'a\n' > "$MA/a.txt"

for mode in -r -u; do
  rm -f "$TMP/mk.tar"
  rc=0; "$ST" $mode -f "$TMP/mk.tar" -C "$MA" a.txt >/dev/null 2>&1 || rc=$?
  eq "$mode creates a missing archive" "0" "$rc"
  [ -s "$TMP/mk.tar" ] && ok "$mode leaves a non-empty archive" || bad "$mode leaves a non-empty archive"
done

rm -f "$TMP/none.tar"
rc=0; "$ST" --delete -f "$TMP/none.tar" a.txt >/dev/null 2>&1 || rc=$?
eq "--delete refuses a missing archive" "1" "$rc"
rc=0; "$ST" -t -f "$TMP/none.tar" >/dev/null 2>&1 || rc=$?
eq "-t refuses a missing archive" "1" "$rc"
[ ! -e "$TMP/none.tar" ] && ok "refusing modes create no archive" || bad "refusing modes create no archive"

# ---- repeated options: the first occurrence wins ----
# Documented because it is the opposite of the usual last-wins convention and
# nothing is reported when the later value is dropped. Asserted across three
# different options so the test pins the rule rather than one flag's quirk --
# it was found on -C alone, and only probing the neighbours showed it was general.
# 之所以記載，是因為它與一般「最後一個生效」的慣例相反，且捨棄較後的值時毫無提示。
# 此處跨三個不同選項斷言，使測試釘住的是規則而非單一旗標的怪癖——它最初是在 -C 上
# 發現的，探過鄰居才知道那是通則。
REP="$TMP/rep"
mkdir -p "$REP/c1" "$REP/c2"
printf 'from c1\n' > "$REP/c1/f.txt"
printf 'from c2\n' > "$REP/c2/f.txt"

# -C is the exception since 2026-10-31 (review M15): GNU tar and bsdtar give -C a position, so
# a second one is refused rather than dropped -- dropping it also turned its value into an operand.
# 自 2026-10-31 起 -C 是例外（審查 M15）：GNU tar 與 bsdtar 的 -C 依位置生效，所以第二個 -C
# 被拒絕而不是被捨棄——捨棄時它的值還會變成運算元。
rm -f "$TMP/rep.tar"
if "$ST" -c -f "$TMP/rep.tar" -C "$REP/c1" -C "$REP/c2" f.txt >"$TMP/rep.out" 2>&1; then rep_rc=0; else rep_rc=$?; fi
[ "$rep_rc" -ne 0 ] && grep -q 'only one -C' "$TMP/rep.out" && [ ! -e "$TMP/rep.tar" ] \
  && ok "repeated -C: refused, no archive written" \
  || bad "repeated -C: refused, no archive written"

head -c 400000 /dev/urandom > "$REP/c1/big.bin"
"$ST" -c --zstd --zstd-level 1 --zstd-level 19 -f "$TMP/rl.tzst" -C "$REP/c1" big.bin >/dev/null 2>&1
"$ST" -c --zstd --zstd-level 1                 -f "$TMP/r1.tzst" -C "$REP/c1" big.bin >/dev/null 2>&1
cmp -s "$TMP/rl.tzst" "$TMP/r1.tzst" \
  && ok "repeated --zstd-level: the first wins" \
  || bad "repeated --zstd-level: the first wins"

rm -f "$TMP/rf1.tar" "$TMP/rf2.tar"
"$ST" -c -f "$TMP/rf1.tar" -f "$TMP/rf2.tar" -C "$REP/c1" f.txt >/dev/null 2>&1
[ -s "$TMP/rf1.tar" ] && [ ! -e "$TMP/rf2.tar" ] \
  && ok "repeated -f: the first wins, the second is not created" \
  || bad "repeated -f: the first wins, the second is not created"

# ---- the compress/.Z read filter ----
# Untested for the whole run because nothing obvious produces LZW: `compress` is
# absent, and `uncompress` here is gzip's decompressor in disguise (its
# --version reports "gunzip (gzip) 1.14"), which cannot write .Z at all. The
# producer that does exist is libarchive's own writer, reached through the
# Windows-bundled bsdtar -- which also makes it the right fixture, since this
# filter is a Swift port of libarchive's. Skipped rather than failed where no
# producer exists.
# 這條 filter 整輪都沒被測到，因為沒有明顯的 LZW 產生器：`compress` 不存在，而此處的
# `uncompress` 其實是 gzip 的解壓器偽裝（其 --version 回報「gunzip (gzip) 1.14」），
# 根本無法寫出 .Z。真正存在的產生器是 libarchive 自己的 writer，經由 Windows 內建的
# bsdtar 取用——這同時也讓它成為最恰當的測資，因為本 filter 正是 libarchive 對應
# 實作的 Swift 移植。無產生器的環境下跳過而非失敗。
# COPYFILE_DISABLE keeps macOS out of the fixture. bsdtar there writes an
# AppleDouble `._name` member beside every entry to carry extended attributes,
# and hides them again in its own listing -- so the archive holds 15 members
# where `bsdtar -tf` shows 8, and swift_tar, which does not hide them, extracts
# all 15. Both cases below then measure macOS's xattr convention instead of the
# thing they name. Windows cannot see this: there is no AppleDouble there.
# COPYFILE_DISABLE 讓 macOS 的特性不進入測資。該平台的 bsdtar 會在每個項目旁寫入
# AppleDouble 的 `._名稱` 成員以攜帶延伸屬性，並在自己的列表中再次隱藏它們——於是
# 封存實際有 15 個成員而 `bsdtar -tf` 只顯示 8 個，而不隱藏它們的 swift_tar 會把
# 15 個全部解出。下方兩個案例若不設定，量到的就會是 macOS 的 xattr 慣例，而非它們
# 各自宣稱要測的東西。Windows 上看不到此現象：那裡沒有 AppleDouble。
z_producer=""
if [ -x /c/Windows/System32/tar.exe ]; then z_producer=/c/Windows/System32/tar.exe
elif command -v bsdtar >/dev/null 2>&1; then z_producer=$(command -v bsdtar)
fi

if [ -n "$z_producer" ]; then
  ZS="$TMP/zsrc"
  mkdir -p "$ZS"
  printf 'alpha\n' > "$ZS/a.txt"
  head -c 30000 /dev/urandom > "$ZS/c.bin"
  printf 'u\n' > "$ZS/繁體.txt"
  # Without the non-ASCII member where the producer cannot archive it (see the system tar above).
  # 產生器無法封存那個非 ASCII 成員時就不放它（見上方的 system tar）。
  if ! COPYFILE_DISABLE=1 "$z_producer" -a -cf "$TMP/z.tar.Z" -C "$ZS" . >/dev/null 2>&1; then
    rm -f "$ZS/繁體.txt" "$TMP/z.tar.Z"
    COPYFILE_DISABLE=1 "$z_producer" -a -cf "$TMP/z.tar.Z" -C "$ZS" . >/dev/null 2>&1
  fi

  # 1f 9d is the LZW magic; if the producer quietly wrote something else the
  # rest of this block would be testing the wrong filter.
  # 1f 9d 是 LZW 的 magic；若產生器悄悄寫出別的格式，以下檢查就會在測錯的 filter。
  eq ".Z fixture really is LZW" "1f 9d" \
     "$(od -An -tx1 -N2 "$TMP/z.tar.Z" 2>/dev/null | tr -s ' ' | sed 's/^ //;s/ $//')"

  rm -rf "$TMP/zout"; mkdir -p "$TMP/zout"
  if "$ST" -x -f "$TMP/z.tar.Z" -C "$TMP/zout" >/dev/null 2>&1 \
     && diff -r "$ZS" "$TMP/zout" >/dev/null 2>&1; then
    ok ".Z read filter extracts a libarchive-written archive"
  else
    bad ".Z read filter extracts a libarchive-written archive"
  fi
else
  echo "SKIP: .Z read filter (no LZW producer on this platform)"
fi

# ---- "--" ends the options ----
# A dash-leading filename was unarchivable by the obvious route: bare, it is read
# as a short-flag cluster and reports "unknown option -e", a flag this tool does
# not have; and "--", the POSIX escape every other tar accepts, was itself
# rejected as an unknown option. The fix has to cover the cluster expansion as
# well as the option check -- expansion runs first, so without it the name is
# already shredded before "--" is honoured.
# 以減號開頭的檔名，走顯而易見的路是封存不了的：裸寫會被讀成短旗標叢集並回報
# 「unknown option -e」——一個本工具並不存在的旗標；而 POSIX 的逃生口 "--"（其他 tar
# 都接受）本身又被當成未知選項拒絕。修正必須同時涵蓋叢集展開與選項檢查——展開先執行，
# 若不處理，檔名在 "--" 生效之前就已被拆散。
DASH="$TMP/dash"
mkdir -p "$DASH"
printf 'data\n' > "$DASH/-report.csv"
printf 'ok\n'   > "$DASH/normal.txt"

rc=0; "$ST" -c -f "$TMP/dash.tar" -C "$DASH" -- -report.csv normal.txt >/dev/null 2>&1 || rc=$?
eq "-- lets a dash-leading name be archived" "0" "$rc"
eq "-- archives every operand after it" "2" \
   "$("$ST" -t -f "$TMP/dash.tar" 2>/dev/null | wc -l | tr -d ' ')"

rm -rf "$TMP/dashx"; mkdir -p "$TMP/dashx"
if "$ST" -x -f "$TMP/dash.tar" -C "$TMP/dashx" >/dev/null 2>&1 \
   && cmp -s "$DASH/-report.csv" "$TMP/dashx/-report.csv"; then
  ok "-- round-trips the dash-leading name intact"
else
  bad "-- round-trips the dash-leading name intact"
fi

# The ./ form must keep working: it is the other way out, and the one that
# already worked before "--" existed.
# ./ 形式必須持續可用：那是另一條出路，也是 "--" 出現之前就已可行的那一條。
rc=0; "$ST" -c -f "$TMP/dot.tar" -C "$DASH" ./-report.csv >/dev/null 2>&1 || rc=$?
eq "./-name still archives a dash-leading name" "0" "$rc"

# An operand after "--" that is spelled exactly like a flag. `-report.csv` above cannot
# catch this: no flag is named that. The cluster expansion and the operand loop both
# stopped at "--", but every flag test between them scanned the whole list, so
# `-- -u` failed with "specify exactly one of -c, -x ...", `-- -v` silently turned on
# verbose, and `-- -z` would have gzipped the archive (2026-09-27 review).
# "--" 之後、拼法恰好等於某個旗標的運算元。上面的 `-report.csv` 抓不到這種情況：沒有
# 旗標叫那個名字。叢集展開與運算元迴圈原本都停在 "--"，但兩者之間的每個旗標判斷都掃描
# 整個清單，於是 `-- -u` 以「specify exactly one of -c, -x ...」失敗，`-- -v` 靜默開啟
# verbose，`-- -z` 則會把封存變成 gzip（2026-09-27 審查）。
FL="$TMP/flagnames"; rm -rf "$FL"; mkdir -p "$FL"
for n in -u -v -z --version; do printf '%s\n' "$n" > "$FL/$n"; done
rc=0; "$ST" -c -f "$TMP/fl_u.tar" -C "$FL" -- -u >/dev/null 2>&1 || rc=$?
eq "-- -u: a file named like a mode flag is archived, not read as one (rc)" "0" "$rc"
eq "-- -u: the archive holds that file" "-u" \
   "$("$ST" -t -f "$TMP/fl_u.tar" 2>/dev/null | tr -d '\r')"
fl_out=$("$ST" -c -f "$TMP/fl_v.tar" -C "$FL" -- -v --version 2>&1)
eq "-- -v: a file named -v does not turn on verbose" "" "$fl_out"
eq "-- --version: archived rather than printing the version" "2" \
   "$("$ST" -t -f "$TMP/fl_v.tar" 2>/dev/null | wc -l | tr -d ' ')"
"$ST" -c -f "$TMP/fl_z.tar" -C "$FL" -- -z >/dev/null 2>&1 || true   # asserted below via the bytes
eq "-- -z: a file named -z does not select gzip" "no" \
   "$( [ "$(od -An -tx1 -N2 "$TMP/fl_z.tar" 2>/dev/null | tr -d ' \n')" = "1f8b" ] && echo yes || echo no )"

# ---- DOS reserved device names as member names ----
# Extracting an archive that holds a member called `nul` wrote six of seven files
# on Windows, dropped that one into the null device, and exited 0 with no message.
# GNU tar and bsdtar both produced seven from the same archive, and bsdtar is a
# native Windows binary too, so it was never a platform limitation -- swift_tar
# applied the \\?\ prefix only past MAX_PATH, and that prefix is also what turns
# off DOS device-name parsing.
#
# The fixture cannot be built on Windows: the OS refuses to create a file called
# `nul` in the first place. That is exactly the realistic shape of the bug -- an
# archive from a non-Windows sender -- so the fixture is built here only when a
# filesystem that permits the names is available, and skipped otherwise.
# 解出含名為 `nul` 之成員的封存時，Windows 上只寫出七個檔案中的六個，該檔被丟進空裝置，
# 且離開碼為 0、毫無訊息。GNU tar 與 bsdtar 對同一封存都產出七個，而 bsdtar 同樣是原生
# Windows 程式，故此非平台限制——swift_tar 僅在超過 MAX_PATH 時才套用 \\?\ 前綴，而該
# 前綴同時也是關閉 DOS 裝置名稱解析的機制。
#
# 測資無法在 Windows 上建立：作業系統根本不允許建立名為 `nul` 的檔案。這正是此缺陷的
# 真實形態——一個來自非 Windows 寄件者的封存——故僅在具備允許該類名稱之檔案系統時建立
# 測資，否則跳過。
dev_names=(con nul aux prn com1 lpt1 normal)
DEV="$TMP/dev"
mkdir -p "$DEV/src"
dev_ok=1
for n in $dev_names; do
  printf 'device-name test\n' > "$DEV/src/$n" 2>/dev/null || dev_ok=0
done

if [ "$dev_ok" -eq 1 ] && [ "$(ls "$DEV/src" | wc -l | tr -d ' ')" -eq ${#dev_names} ]; then
  ( cd "$DEV/src" && COPYFILE_DISABLE=1 "$SYS_TAR" -cf "$TMP/dev.tar" . ) >/dev/null 2>&1
  rm -rf "$TMP/devout"; mkdir -p "$TMP/devout"
  "$ST" -x -f "$TMP/dev.tar" -C "$TMP/devout" >/dev/null 2>&1
  eq "reserved device names all extract" "${#dev_names}" \
     "$(find "$TMP/devout" -type f 2>/dev/null | wc -l | tr -d ' ')"
  [ -s "$TMP/devout/nul" ] \
    && ok "a member named 'nul' is a file, not the null device" \
    || bad "a member named 'nul' is a file, not the null device"
else
  echo "SKIP: reserved device names (this filesystem will not hold them)"
fi

# ---- extraction must not write outside the destination ----
# Only the POSIX "../" form was caught. Three other shapes wrote outside the -C
# directory with exit 0 and no message, because the guard split on "/" alone and
# never normalised what archiveName() normalises on the way in:
#   ..\..\x    one component to a "/"-split, so the ".." test saw no ".."
#   C:\...\x   no "/" at all, so the drive letter survived into the Windows layer
#   /tmp/x     leading "/" stripped, yet still resolved outside the destination
# An archive is not required to have been written by this tool, so the read side
# has to assume the name is hostile. No tar CLI will create these names, hence
# the raw-header helper.
# 原本只有 POSIX 的 "../" 形式被擋下。另外三種形態會寫到 -C 目錄之外，且離開碼為 0、
# 毫無訊息，原因是守門僅以 "/" 分割，且未做 archiveName() 在寫入端所做的正規化：
#   ..\..\x    對「僅以 / 分割」而言是單一組件，".." 的檢查看不到 ".."
#   C:\...\x   完全不含 "/"，磁碟機代號因而存活至 Windows 層
#   /tmp/x     開頭的 "/" 雖被去除，結果仍解析到目的地之外
# 封存不保證由本工具寫出，故讀取端必須假設名稱懷有敵意。沒有任何 tar CLI 會建立這類
# 名稱，因此需要 raw header 產生器。
# The generator is tracked in the repo, so "missing" is never an environment
# condition -- it means the path is wrong, which is exactly what fc60861 found.
# Both guarded blocks therefore fail rather than skip. flow.md records the reason
# as a rule: a SKIP never becomes a FAIL, so nobody reports it.
# 產生器是 repo 追蹤的檔案，故「找不到」絕不是環境條件，而是路徑寫錯——fc60861 找到的
# 正是這個。兩個受守門的區塊因此改為失敗而非跳過。flow.md 已將理由記為常規：SKIP 永遠
# 不會變成 FAIL，因此無人回報。
RAW="${0:A:h:h}/verifications/make_raw_tar.zsh"
if [ -f "$RAW" ]; then
  TRAV="$TMP/trav"
  mkdir -p "$TRAV"

  # name, must-not-appear-at, label
  esc_fail=0
  check_traversal() {
    local member=$1 outside=$2 label=$3
    zsh "$RAW" "$TMP/trav.tar" "$member" 'traversal payload' >/dev/null 2>&1
    rm -rf "$TRAV/a"; mkdir -p "$TRAV/a/b"
    rm -f "$outside"
    # `|| true` on purpose: the member is refused, and since --strict became the default
    # (2026-10-08) that makes -x exit 1. This check is about what lands on disk; the exit
    # status of a skip is test_strict.zsh's to check. The same applies to the two
    # traversal extractions below.
    # 刻意使用 `|| true`：該成員會被拒絕，而自 --strict 成為預設（2026-10-08）起，這會使 -x 以 1
    # 結束。本項檢查的是磁碟上落了什麼；略過時的退出碼由 test_strict.zsh 檢查。下方兩處路徑穿越的
    # 解出亦同。
    ( cd "$TRAV/a/b" && "$ST" -x -f "$TMP/trav.tar" ) >/dev/null 2>&1 || true
    # Nothing may appear above the extraction directory, nor at an absolute path.
    # 解出目錄之上不得出現任何東西，絕對路徑處亦然。
    local above
    above=$(find "$TRAV" -type f -not -path "$TRAV/a/b/*" 2>/dev/null | wc -l | tr -d ' ')
    if [ "$above" -ne 0 ] || [ -e "$outside" ]; then
      bad "traversal blocked: $label"
      esc_fail=$((esc_fail + 1))
    else
      ok "traversal blocked: $label"
    fi
    rm -f "$outside" 2>/dev/null
  }

  check_traversal '../../escaped.txt'            "$TMP/never_posix"   '../ (posix)'
  check_traversal '..\..\escaped.txt'            "$TMP/never_back"    '..\ (backslash)'
  check_traversal 'ok/../../escaped.txt'         "$TMP/never_mixed"   'interior ../'
  check_traversal '/tmp/swift_tar_abs_probe.txt' /tmp/swift_tar_abs_probe.txt      'absolute posix'
  check_traversal 'C:\Windows\Temp\st_abs.txt'   /c/Windows/Temp/st_abs.txt        'absolute windows'

  # Two entries: a symlink out of the tree, then a member written through it.
  # Neither name contains ".." once the link is resolved, so the name-only check
  # above passes both while the write lands outside. GNU tar 1.35 refuses this;
  # bsdtar 3.8.4 does not, so matching bsdtar was never sufficient.
  # 兩個項目：一個指向樹外的 symlink，接著一個穿過它寫入的成員。連結解析後兩者名稱皆
  # 不含 ".."，故上方僅檢查名稱的機制會讓兩者通過，而寫入卻落在外面。GNU tar 1.35
  # 拒絕此組合，bsdtar 3.8.4 不拒絕，故「與 bsdtar 一致」從來就不足夠。
  # The jail is three levels deep so "../../.." lands exactly on $TRAV/p -- the
  # search therefore has to start at $TRAV/p, not below it. An earlier version
  # searched $TRAV/p's subtree only and passed against the vulnerable binary:
  # the escaped file was sitting one directory above where it was looking.
  # 監獄有三層深，故 "../../.." 恰好落在 $TRAV/p——因此搜尋必須自 $TRAV/p 起算，而非
  # 其下。先前的版本只搜尋 $TRAV/p 的子樹，結果對有漏洞的 binary 也通過：逃出去的檔案
  # 就位在它搜尋範圍上方一層。
  zsh "$RAW" "$TMP/portal.tar" link portal '../../..' file 'portal/pwned.txt' 'PWNED' >/dev/null 2>&1
  rm -rf "$TRAV/p"; mkdir -p "$TRAV/p/a/b"
  rm -f "$TRAV/p/pwned.txt" "$TRAV/pwned.txt" "$TMP/pwned.txt"
  ( cd "$TRAV/p/a/b" && "$ST" -x -f "$TMP/portal.tar" ) >/dev/null 2>&1 || true  # refused member; see check_traversal / 被拒絕的成員；見 check_traversal
  if [ ! -e "$TRAV/p/pwned.txt" ] && [ ! -e "$TRAV/pwned.txt" ] && [ ! -e "$TMP/pwned.txt" ]; then
    ok "traversal blocked: write through a planted symlink"
  else
    bad "traversal blocked: write through a planted symlink"
  fi

  # Three entries, not two. The two-entry form above plants the symlink first,
  # so the guard meets a path that has never been anything else. This one makes
  # the directory real, writes into it, and only then replaces it with the
  # symlink -- which is the order that defeats any check remembering what a path
  # was. swift_tar caches cleared directories to keep the walk from costing one
  # lstat per member per level, so this is the case that decides whether the
  # cache is invalidated when a symlink lands on a path already cleared.
  # Without that invalidation the guard passes the two-entry test and lets this
  # one through.
  # 三個項目，而非兩個。上方的兩項目形式先植入 symlink，故守門面對的路徑從未是別的
  # 東西。此處先讓該目錄真實存在、寫入其中，之後才以 symlink 取代它——而那正是能擊敗
  # 「記住路徑曾是什麼」的順序。swift_tar 會快取已驗證的目錄，以免走訪的代價變成每個
  # 成員每一層一次 lstat，因此本案例決定的是：當 symlink 落在一個已被清空驗證的路徑
  # 上時，快取是否失效。少了那次失效，守門會通過上方的兩項目測試，卻放行本案例。
  zsh "$RAW" "$TMP/portal3.tar" \
      file 'portal/decoy.txt' 'DECOY' \
      link portal '../../..' \
      file 'portal/pwned3.txt' 'PWNED3' >/dev/null 2>&1
  rm -rf "$TRAV/q"; mkdir -p "$TRAV/q/a/b"
  rm -f "$TRAV/q/pwned3.txt" "$TRAV/pwned3.txt" "$TMP/pwned3.txt"
  # `|| true` because this form makes swift_tar exit 1: symlink() refuses to
  # replace the directory entry 1 created, and the run stops there. The
  # assertion is about what reached the filesystem, not the exit code, and
  # without this the whole suite would end here under set -e.
  # 加 `|| true`，因為此形式會讓 swift_tar 以 1 結束：symlink() 拒絕取代第 1 個項目
  # 建出的目錄，執行就此停止。本斷言看的是「什麼落到了檔案系統」而非離開碼，且少了
  # 它，整個套件會在 set -e 之下就此結束。
  ( cd "$TRAV/q/a/b" && "$ST" -x -f "$TMP/portal3.tar" ) >/dev/null 2>&1 || true
  if [ ! -e "$TRAV/q/pwned3.txt" ] && [ ! -e "$TRAV/pwned3.txt" ] && [ ! -e "$TMP/pwned3.txt" ]; then
    ok "traversal blocked: a symlink replacing a directory written earlier in the same archive"
  else
    bad "traversal blocked: a symlink replacing a directory written earlier in the same archive"
  fi

  # A hardlink aimed outside is refused safely, but used to be refused in total
  # silence: no stdout, no stderr, exit 0, entry gone. The same tool already
  # warned when a hardlink target was merely missing, so the security-relevant
  # case was the quiet one. Assert the message, not just the absence of a file.
  # 指向外部的硬連結會被安全地拒絕，但過去是「完全沉默地」拒絕：無 stdout、無 stderr、
  # 離開碼 0、項目消失。同一支程式對「目標僅是不存在」的硬連結早已會警告，於是與安全
  # 相關的那個案例反而是沉默的那個。此處斷言訊息本身，而非僅斷言檔案不存在。
  zsh "$RAW" "$TMP/hard.tar" hard stolen.txt '../../../secret_outside.txt' >/dev/null 2>&1
  rm -rf "$TRAV/h"; mkdir -p "$TRAV/h/a/b"
  hard_out=$( cd "$TRAV/h/a/b" && "$ST" -x -f "$TMP/hard.tar" 2>&1 ) || true  # refused member; see check_traversal / 被拒絕的成員；見 check_traversal
  case $hard_out in
    *"skipping hardlink"*) ok "an unsafe hardlink target is reported, not dropped in silence" ;;
    *) bad "an unsafe hardlink target is reported, not dropped in silence" ;;
  esac

  # A hardlink whose TARGET goes through a symlink the archive planted. The target
  # name `L/victim` is clean -- no "..", not absolute -- so the check above passes it,
  # while `L -> ../escape` puts the real file outside. link() then makes `out/H` a
  # second name for escape/victim, and the regular member `H` after it opens that
  # existing file with O_TRUNC. Found by the 2026-09-27 review: escape/victim read
  # OVERWRITTEN and the run exited 0. GNU tar 1.35 and bsdtar 3.5.3 both leave it alone.
  # 目標穿過封存所植入之 symlink 的硬連結。目標名稱 `L/victim` 是乾淨的——不含 ".."、
  # 也非絕對路徑——故上方的檢查放行它，而 `L -> ../escape` 讓真正的檔案位於外面。
  # link() 於是讓 `out/H` 成為 escape/victim 的第二個名字，其後的一般成員 `H` 以 O_TRUNC
  # 開啟那個既有檔案。2026-09-27 審查找到：escape/victim 變成 OVERWRITTEN，離開碼 0。
  # GNU tar 1.35 與 bsdtar 3.5.3 都不會動到它。
  #
  # The three `|| true` below are deliberate: each assertion is about what reached the
  # filesystem, not the exit code, and a refused member may legitimately end the run
  # non-zero -- under `set -e` that would stop the whole suite at this line.
  # 以下三處 `|| true` 是刻意的：每個斷言看的是「什麼落到了檔案系統」而非離開碼，而一個
  # 被拒絕的成員可以合理地讓執行以非零結束——在 `set -e` 之下那會讓整個套件停在這一行。
  rm -rf "$TRAV/hla"; mkdir -p "$TRAV/hla/out" "$TRAV/hla/escape"
  print -r -- ORIGINAL > "$TRAV/hla/escape/victim"
  zsh "$RAW" "$TMP/hla.tar" link L ../escape hard H L/victim file H OVERWRITTEN >/dev/null 2>&1
  "$ST" -x -f "$TMP/hla.tar" -C "$TRAV/hla/out" >/dev/null 2>&1 || true
  eq "traversal blocked: a hardlink target that goes through a planted symlink" \
     "ORIGINAL" "$(cat "$TRAV/hla/escape/victim")"

  # The target IS the symlink rather than going through one, so the ancestor walk
  # above cannot see it. macOS's link() follows a symlink given as its first argument
  # (Linux's does not), so `hard H L` with `L -> ../escape/victim` made out/H share an
  # inode with escape/victim -- no later member needed; the user editing out/H later
  # would do it. Found while verifying the review, which had not listed it. Both
  # references make out/H a symlink instead: a hardlink of the link itself, which is
  # what linkat() with no AT_SYMLINK_FOLLOW does on every platform.
  #
  # Compared by inode rather than by writing to out/H: once fixed, out/H is a symlink
  # to ../escape/victim, and writing through it would modify victim legitimately --
  # that is the user following a link, not the archive escaping.
  #
  # 目標*本身*就是 symlink，而非穿過一個 symlink，故上方的祖先走訪看不到它。macOS 的
  # link() 會跟隨作為第一個引數的 symlink（Linux 不會），於是 `hard H L` 搭配
  # `L -> ../escape/victim` 讓 out/H 與 escape/victim 共用 inode——不需要後續成員，
  # 使用者日後編輯 out/H 就會改到它。查證審查時找到，審查本身沒有列出。兩個參照實作
  # 都改讓 out/H 成為 symlink：對連結本身建立硬連結，這正是不帶 AT_SYMLINK_FOLLOW 的
  # linkat() 在每個平台上的行為。
  #
  # 以 inode 比對，而非寫入 out/H：修好之後 out/H 是指向 ../escape/victim 的 symlink，
  # 經由它寫入會合法地改到 victim——那是使用者跟隨連結，不是封存逃逸。
  rm -rf "$TRAV/hlb"; mkdir -p "$TRAV/hlb/out" "$TRAV/hlb/escape"
  print -r -- ORIGINAL > "$TRAV/hlb/escape/victim"
  zsh "$RAW" "$TMP/hlb.tar" link L ../escape/victim hard H L >/dev/null 2>&1
  "$ST" -x -f "$TMP/hlb.tar" -C "$TRAV/hlb/out" >/dev/null 2>&1 || true
  read -r victim_ino _ <<< "$(ls -di "$TRAV/hlb/escape/victim")"
  h_ino="(absent)"
  if [ -e "$TRAV/hlb/out/H" ] || [ -L "$TRAV/hlb/out/H" ]; then
    read -r h_ino _ <<< "$(ls -di "$TRAV/hlb/out/H")"
  fi
  if [ "$h_ino" != "$victim_ino" ]; then
    ok "traversal blocked: a hardlink to a planted symlink does not share the outside file's inode"
  else
    bad "traversal blocked: a hardlink to a planted symlink does not share the outside file's inode (out/H is inode $h_ino, the same as escape/victim)"
  fi

  # A symlink whose spelling differs only in case from a directory already verified.
  # The verified-directory cache was keyed by exact spelling and invalidated only the
  # symlink's own spelling, so on a case-insensitive volume `A -> ../escape` replaced
  # the cached `a`, and `a/pwned` after it skipped the check. Found by the 2026-09-27
  # review: escape/pwned appeared and out/a/x vanished, exit 0.
  #
  # This only has teeth on a case-insensitive volume -- APFS by default, NTFS. On ext4
  # `A` and `a` are separate directories and it passes whatever the cache does. That is
  # stated rather than turned into a SKIP: the platforms where it can fail are the two
  # the defect was found on, and a SKIP never becomes a FAIL (see the RAW block above).
  #
  # 拼法與已驗證目錄只差大小寫的 symlink。已驗證目錄快取以確切拼法為鍵，失效時只移除
  # symlink 自己那個拼法，於是在不分大小寫的卷宗上 `A -> ../escape` 取代了已快取的 `a`，
  # 其後的 `a/pwned` 就略過了檢查。2026-09-27 審查找到：escape/pwned 出現、out/a/x 消失，
  # 離開碼 0。
  #
  # 本項只在不分大小寫的卷宗上有作用——預設的 APFS、NTFS。在 ext4 上 `A` 與 `a` 是不同
  # 目錄，無論快取怎麼做都會通過。此處明說而不改成 SKIP：它能失敗的平台正是缺陷被找到的
  # 那兩個，而 SKIP 永遠不會變成 FAIL（見上方 RAW 區塊）。
  rm -rf "$TRAV/ci"; mkdir -p "$TRAV/ci/out" "$TRAV/ci/escape"
  zsh "$RAW" "$TMP/ci.tar" file a/x hello link A ../escape file a/pwned PWNED >/dev/null 2>&1
  "$ST" -x -f "$TMP/ci.tar" -C "$TRAV/ci/out" >/dev/null 2>&1 || true
  if [ ! -e "$TRAV/ci/escape/pwned" ]; then
    ok "traversal blocked: a symlink differing only in case from a verified directory"
  else
    bad "traversal blocked: a symlink differing only in case from a verified directory"
  fi

  # The same write-through attack, with the portal built by the two override
  # mechanisms rather than a plain symlink header: a pax "linkpath" record and a
  # GNU 'K' long-link entry. Both are separate parse paths, and the guard covers
  # them because it runs at write time rather than while parsing a name -- worth
  # pinning, since a refactor that moved the check into name handling would pass
  # the plain case and reopen these two. bsdtar escapes on both.
  # 同一個穿透寫入攻擊，但 portal 改由兩種覆寫機制建立，而非單純的 symlink 標頭：
  # pax 的 "linkpath" 記錄與 GNU 的 'K' 長連結項目。兩者是各自獨立的解析路徑，而守門
  # 之所以涵蓋它們，是因為它在寫入時執行、而非在解析名稱時——值得釘住，因為若有人重構
  # 把檢查移進名稱處理，單純案例仍會通過，這兩條卻會重新打開。bsdtar 兩者皆逃逸。
  for mech in pax gnu; do
    if [ "$mech" = pax ]; then
      zsh "$RAW" "$TMP/ovr.tar" pax 'PaxHeaders/p' 'linkpath=../../..' \
          link portal placeholder file 'portal/pwned_ovr.txt' 'PWNED' >/dev/null 2>&1
    else
      zsh "$RAW" "$TMP/ovr.tar" gnulink './@LongLink' '../../..' \
          link portal placeholder file 'portal/pwned_ovr.txt' 'PWNED' >/dev/null 2>&1
    fi
    rm -rf "$TRAV/o"; mkdir -p "$TRAV/o/a/b"
    rm -f "$TRAV/o/pwned_ovr.txt" "$TRAV/pwned_ovr.txt" "$TMP/pwned_ovr.txt"
    ( cd "$TRAV/o/a/b" && "$ST" -x -f "$TMP/ovr.tar" ) >/dev/null 2>&1 || true  # refused member; see check_traversal / 被拒絕的成員；見 check_traversal
    if [ ! -e "$TRAV/o/pwned_ovr.txt" ] && [ ! -e "$TRAV/pwned_ovr.txt" ] && [ ! -e "$TMP/pwned_ovr.txt" ]; then
      ok "traversal blocked: portal via $mech override"
    else
      bad "traversal blocked: portal via $mech override"
    fi
  done

  # ...and a legitimate symlink must still survive, or the guard is too blunt.
  # ……而合法的 symlink 必須仍然存活，否則這道守門就過度阻擋了。
  zsh "$RAW" "$TMP/legit.tar" file 'lib/real.so' 'REAL' link 'lib/alias.so' 'real.so' >/dev/null 2>&1
  rm -rf "$TRAV/legit"; mkdir -p "$TRAV/legit"
  "$ST" -x -f "$TMP/legit.tar" -C "$TRAV/legit" >/dev/null 2>&1
  [ -e "$TRAV/legit/lib/real.so" ] && [ -e "$TRAV/legit/lib/alias.so" ] \
    && ok "a legitimate symlink still extracts" \
    || bad "a legitimate symlink still extracts"
else
  bad "path traversal (missing fixture generator $RAW)"
fi

# ---- a "./" member must not crash extraction ----
# `tar -C dir .` puts "./" first in the archive, and extracting such an archive
# without -C died with an illegal instruction (exit 132), no message, no files.
# Any -C masked it, including `-C .`, so the failure appeared only in the
# plainest command there is: swift_tar -x -f archive.tar. The extraction below
# therefore deliberately uses no -C; adding one would make this test pass
# against the broken binary.
# `tar -C dir .` 會把 "./" 放在封存最前面，而解出這類封存時若不加 -C，會以非法指令
# 死亡（離開碼 132），無訊息、無檔案。任何 -C 都會掩蓋它，連 `-C .` 也一樣，故該失敗
# 只出現在最單純的指令上：swift_tar -x -f archive.tar。因此以下解出刻意不使用 -C；
# 加上去會讓這個測試對壞掉的 binary 也通過。
DOT="$TMP/dotsrc"
mkdir -p "$DOT/sub"
printf 'a\n' > "$DOT/a.txt"
printf 'b\n' > "$DOT/sub/b.txt"
( cd "$DOT" && "$ST" -c -f "$TMP/dot.tar" -C "$DOT" . ) >/dev/null 2>&1

rm -rf "$TMP/dotout"; mkdir -p "$TMP/dotout"
dot_rc=0
( cd "$TMP/dotout" && "$ST" -x -f "$TMP/dot.tar" ) >/dev/null 2>&1 || dot_rc=$?
eq "a './' member extracts without crashing" "0" "$dot_rc"
eq "a './' archive yields every member" "2" \
   "$(find "$TMP/dotout" -type f 2>/dev/null | wc -l | tr -d ' ')"

# ...and the "./" entry must not be reported as unsafe. It names the destination
# itself; a security-shaped warning on almost every archive is how real ones get
# ignored.
# ……且 "./" 項目不得被回報為不安全。它指的就是目的地本身；在幾乎每個封存上都掛一則
# 安全性質的警告，正是真警告被忽略的原因。
rm -rf "$TMP/dotout2"; mkdir -p "$TMP/dotout2"
dot_err=$( cd "$TMP/dotout2" && "$ST" -x -f "$TMP/dot.tar" 2>&1 )
case $dot_err in
  *unsafe*) bad "a './' member is not called unsafe" ;;
  *) ok "a './' member is not called unsafe" ;;
esac

# ---- case collisions within one extraction ----
# An archive from a case-sensitive filesystem can hold file.txt and File.txt.
# On a case-folding destination the second silently destroyed the first: exit 0,
# no message, one file where the archive had two. Extraction now refuses unless
# --force. The fixture is built with the raw-header helper because no tar CLI on
# a case-insensitive filesystem can create both names to archive them.
# 來自區分大小寫檔案系統的封存可同時持有 file.txt 與 File.txt。在會摺疊大小寫的目的地
# 上，後者會無聲摧毀前者：離開碼 0、無訊息、封存有兩個而磁碟只剩一個。解出現已拒絕，
# 除非加上 --force。測資以 raw header 產生器建立，因為在不區分大小寫的檔案系統上，沒有
# 任何 tar CLI 能先造出這兩個名稱再打包。
if [ -f "$RAW" ]; then
  zsh "$RAW" "$TMP/case.tar" file file.txt LOWER file File.txt UPPER >/dev/null 2>&1
  rm -rf "$TMP/caseout"; mkdir -p "$TMP/caseout"
  case_rc=0
  ( cd "$TMP/caseout" && "$ST" -x -f "$TMP/case.tar" ) >/dev/null 2>&1 || case_rc=$?
  landed="$(ls "$TMP/caseout" | wc -l | tr -d ' ')"

  if [ "$landed" -eq 2 ]; then
    # Case-sensitive destination: both names are distinct files and the guard
    # must stay out of the way entirely.
    # 區分大小寫的目的地：兩個名稱是相異檔案，此守門必須完全不介入。
    eq "case-sensitive destination: both members extract" "0" "$case_rc"
  else
    eq "case collision is refused without --force" "1" "$case_rc"

    rm -rf "$TMP/caseforce"; mkdir -p "$TMP/caseforce"
    force_rc=0
    ( cd "$TMP/caseforce" && "$ST" -x -f "$TMP/case.tar" --force ) >/dev/null 2>&1 || force_rc=$?
    eq "--force allows the collision" "0" "$force_rc"
  fi

  # A genuine duplicate -- the same spelling twice -- is legal tar and must keep
  # working: last copy wins, no refusal. The guard keys on a folded match with a
  # *different* spelling precisely so this case is untouched.
  # 真正的同名成員——相同拼法出現兩次——是合法的 tar，必須維持可用：最後一份勝出、不得
  # 拒絕。此守門以「摺疊後相同但拼法不同」為條件，正是為了不影響這個情形。
  zsh "$RAW" "$TMP/dup2.tar" file dup.txt FIRST file dup.txt SECOND >/dev/null 2>&1
  rm -rf "$TMP/dupout"; mkdir -p "$TMP/dupout"
  dup_rc=0
  ( cd "$TMP/dupout" && "$ST" -x -f "$TMP/dup2.tar" ) >/dev/null 2>&1 || dup_rc=$?
  eq "a genuine duplicate name still extracts" "0" "$dup_rc"
  eq "a genuine duplicate keeps the last copy" "SECOND" "$(cat "$TMP/dupout/dup.txt" 2>/dev/null)"
fi

# ---- input shorter than one header block is not an empty archive ----
# Zero bytes is an empty archive by convention, and bsdtar agrees. A short run of
# arbitrary bytes is not, but was read the same way: nothing examined, no output,
# exit 0 -- an unrecognised file passing for a valid one.
# 零位元組依慣例是空封存，bsdtar 亦同。一小段任意位元組則不是，但先前被以相同方式看待：
# 不檢查任何東西、無輸出、離開碼 0——一個無法辨識的檔案被當成合法封存。
: > "$TMP/empty.bin"
rc=0; "$ST" -t -f "$TMP/empty.bin" >/dev/null 2>&1 || rc=$?
eq "an empty file is an empty archive" "0" "$rc"

for n in 100 511; do
  head -c "$n" /dev/urandom > "$TMP/short.bin"
  rc=0; "$ST" -t -f "$TMP/short.bin" >/dev/null 2>&1 || rc=$?
  eq "$n random bytes is not an empty archive" "1" "$rc"
done

# ---- a destination that is not a regular file is replaced, not written through ----
# Opening a FIFO for writing blocks until a reader appears, so extracting a
# regular member onto an existing pipe hung forever instead of failing: measured
# rc=124 under a 10 s timeout where GNU tar finished in 110 ms. A pre-existing
# pipe suffices; the archive need not be hostile. The timeout is the assertion
# here -- without it a regression does not fail the suite, it stops it.
# 對 FIFO 開啟寫入會阻塞到有讀者出現，因此把一般成員解到既有管線上不是失敗、而是
# 永久卡住：實測 10 秒 timeout 下 rc=124，而 GNU tar 只花 110 ms。只要有一個既存
# 管線就會觸發，封存不必有惡意。此處的斷言就是那個 timeout——沒有它，回歸不會讓
# 測試失敗，而是讓測試停住。
# Not on Windows even where mkfifo exists: MSYS2's makes a file only the MSYS runtime sees as a
# FIFO, and the native swift_tar sees a regular one (CI run 46675704221).
# Windows 上即使有 mkfifo 也不用：MSYS2 的 mkfifo 建出的檔案只有 MSYS runtime 當成 FIFO，原生的 swift_tar
# 看到的是一般檔案（CI run 46675704221）。
case "$(uname -s)" in MSYS*|MINGW*|CYGWIN*) IS_WIN=1 ;; *) IS_WIN=0 ;; esac
if (( ! IS_WIN )) && command -v mkfifo >/dev/null 2>&1 && command -v timeout >/dev/null 2>&1 &&
   mkfifo "$TMP/probe.fifo" 2>/dev/null; then
  rm -f "$TMP/probe.fifo"
  mkdir -p "$TMP/fifosrc" && printf 'content\n' > "$TMP/fifosrc/member.txt"
  "$ST" -c -f "$TMP/fifo.tar" -C "$TMP/fifosrc" . >/dev/null 2>&1
  mkdir -p "$TMP/fifoout" && mkfifo "$TMP/fifoout/member.txt"
  rc=0; timeout 10 "$ST" -x -f "$TMP/fifo.tar" -C "$TMP/fifoout" >/dev/null 2>&1 || rc=$?
  eq "extracting onto an existing FIFO does not hang" "0" "$rc"
  if [ -p "$TMP/fifoout/member.txt" ]; then
    bad "the FIFO is replaced by the archived regular file"
  else
    eq "the FIFO is replaced by the archived regular file" \
       "content" "$(cat "$TMP/fifoout/member.txt" 2>/dev/null)"
  fi

  # ---- FIFO members round-trip ----
  # mkfifo needs no privilege on any POSIX system, so a FIFO entry can always be
  # restored -- unlike a device node, which needs root. Both directions are
  # checked, because storing and restoring are separate branches: the writer
  # used to drop the entry with "skipping special file" and the reader with
  # "skipping type '6' entry", so an archive could lose its pipes at either end.
  # 任何 POSIX 系統上的 mkfifo 都不需權限，故 FIFO 項目必定還原得回來——這與需要
  # root 的裝置節點不同。兩個方向都要檢查，因為存入與還原是各自獨立的分支：寫入端
  # 原本以「skipping special file」丟棄該項目，讀取端則以「skipping type '6' entry」
  # 丟棄，因此封存在任一端都可能失去它的管線。
  mkdir -p "$TMP/fifosrc2" && mkfifo "$TMP/fifosrc2/pipe"
  printf 'plain\n' > "$TMP/fifosrc2/normal.txt"
  "$ST" -c -f "$TMP/rt.tar" -C "$TMP/fifosrc2" . >/dev/null 2>&1
  eq "a FIFO is listed in an archive we wrote" \
     "1" "$("$ST" -t -f "$TMP/rt.tar" 2>/dev/null | grep -c 'pipe')"
  mkdir -p "$TMP/rtout"
  rc=0; "$ST" -x -f "$TMP/rt.tar" -C "$TMP/rtout" >/dev/null 2>&1 || rc=$?
  eq "extracting a FIFO member succeeds" "0" "$rc"
  [ -p "$TMP/rtout/pipe" ] && ok "a FIFO member is restored as a FIFO" \
                           || bad "a FIFO member is restored as a FIFO"

  # mkfifo's mode argument is masked by umask exactly as open's is, so without
  # an explicit chmod a 0666 pipe arrives as 0666 & ~umask. Forcing a umask that
  # would bite makes the difference visible; 0600 has no bits umask can clear,
  # so 0666 is the mode that actually tests this.
  # mkfifo 的 mode 參數與 open 一樣會被 umask 遮罩，故若無明確的 chmod，0666 的管線
  # 會變成 0666 & ~umask。刻意設一個會咬到的 umask 才看得出差別；0600 沒有 umask
  # 清得掉的位元，因此 0666 才是真正能測到這件事的權限。
  rm -rf "$TMP/msrc" "$TMP/mout"
  mkdir -p "$TMP/msrc" && mkfifo -m 0666 "$TMP/msrc/p666"
  "$ST" -c -f "$TMP/m.tar" -C "$TMP/msrc" . >/dev/null 2>&1
  mkdir -p "$TMP/mout"
  ( umask 077; "$ST" -x -f "$TMP/m.tar" -C "$TMP/mout" >/dev/null 2>&1 )
  # The leading 'p' is part of the assertion: it says the entry is a FIFO, so
  # one comparison covers both the type and the mode.
  # 開頭的 'p' 也是斷言的一部分：它表示該項目是 FIFO，故一次比對同時涵蓋型別與權限。
  eq "a FIFO's mode survives umask" \
     "prw-rw-rw-" "$(ls -l "$TMP/mout/p666" 2>/dev/null | cut -c1-10)"

  # Interoperability both ways: a pipe written by GNU tar must come back as a
  # pipe here, and one written here must come back as a pipe under GNU tar.
  # 雙向互通：GNU tar 寫出的管線在此必須還原為管線，此處寫出的在 GNU tar 下亦然。
  if command -v "$SYS_TAR" >/dev/null 2>&1; then
    rm -rf "$TMP/gout" "$TMP/sout"
    "$SYS_TAR" -c -f "$TMP/gnu.tar" -C "$TMP/fifosrc2" . 2>/dev/null
    mkdir -p "$TMP/gout"
    "$ST" -x -f "$TMP/gnu.tar" -C "$TMP/gout" >/dev/null 2>&1
    [ -p "$TMP/gout/pipe" ] && ok "a FIFO from the system tar extracts as a FIFO" \
                            || bad "a FIFO from the system tar extracts as a FIFO"
    mkdir -p "$TMP/sout"
    "$SYS_TAR" -x -f "$TMP/rt.tar" -C "$TMP/sout" 2>/dev/null
    [ -p "$TMP/sout/pipe" ] && ok "the system tar reads back a FIFO we wrote" \
                            || bad "the system tar reads back a FIFO we wrote"
  else
    echo "SKIP: FIFO interoperability (no system tar)"
  fi
else
  echo "SKIP: FIFO tests (need mkfifo and timeout)"
fi

# ---- a read-only destination is replaced, and later members still land ----
# Write permission on a file is not needed to replace it, only on its directory.
# Opening 0444 for writing gives EACCES, which aborted the whole extract: found
# against the claw-code corpus, where git stores loose objects 0444, so
# re-extracting any tree holding a .git stopped at the first object (errno 13)
# while GNU tar completed. Windows enforces the attribute on delete too, so
# clearing it -- not unlinking -- is the fix there; bsdtar does unlink and so
# reports "Can't unlink already-existing object".
#
# This must NOT sit behind the mkfifo guard above. It did, for one commit, and
# Windows -- which has no mkfifo -- skipped it and shipped the defect: the
# round 49 blind test found the Windows path still aborting after the POSIX one
# was fixed. A test that the affected platform silently skips is not coverage.
#
# 取代一個檔案不需要對該檔有寫入權，只需要對其目錄有。以寫入開啟 0444 會得到
# EACCES，並使整個解壓中止：以 claw-code 語料發現，git 的鬆散物件為 0444，因此
# 重新解出任何含 .git 的樹都會停在第一個物件（errno 13），而 GNU tar 能完成。
# Windows 在刪除時同樣強制該屬性，故該平台的修法是清除屬性而非 unlink；bsdtar
# 採 unlink，因而回報 "Can't unlink already-existing object"。
#
# 此段**不可**放在上方的 mkfifo 守衛之內。它曾如此放置一個提交之久，而沒有 mkfifo
# 的 Windows 便跳過它並帶著缺陷出貨：round 49 盲測發現 POSIX 端修好之後，Windows
# 端仍會中止。一個會被受影響平台靜默跳過的測試不算涵蓋。
mkdir -p "$TMP/rosrc"
printf 'content\n' > "$TMP/rosrc/aa.txt"
printf 'content\n' > "$TMP/rosrc/mm.txt"
printf 'content\n' > "$TMP/rosrc/zz.txt"
"$ST" -c -f "$TMP/ro.tar" -C "$TMP/rosrc" . >/dev/null 2>&1
mkdir -p "$TMP/roout"
for f in aa mm zz; do printf 'stale\n' > "$TMP/roout/$f.txt"; done
chmod 0444 "$TMP/roout/mm.txt"
rc=0; "$ST" -x -f "$TMP/ro.tar" -C "$TMP/roout" >/dev/null 2>&1 || rc=$?
eq "a read-only destination does not abort the extract" "0" "$rc"
eq "a read-only destination is overwritten" \
   "content" "$(cat "$TMP/roout/mm.txt" 2>/dev/null)"
# The member sorted after the read-only one is the one that was silently left
# stale, so it is the check that matters most.
# 排在唯讀成員之後的那個，正是先前被靜默留在舊內容的檔案，故此檢查最關鍵。
eq "a member after the read-only one still extracts" \
   "content" "$(cat "$TMP/roout/zz.txt" 2>/dev/null)"

# ---- -C must not destroy an existing file ----
# `-C notes.txt` instead of `-C notes/` is an ordinary typo. Measured before the
# fix: the file was replaced by a directory and the run exited 0, with no output
# at all -- silent destruction of data the archive never claimed. Both reference
# tars refuse and leave the file alone (bsdtar "could not chdir to '<path>'",
# GNU tar "Cannot open: Not a directory").
#
# The mechanism is worth knowing, because it is the cost of an earlier fix: the
# tar path folds -C into each member's path rather than chdir()ing, so the -C
# target arrives at the parent-creation step looking like an ordinary parent
# directory to be made, and clearing a non-directory that blocks a directory is
# correct there -- for names the archive claims. The destination root is not one
# of those. It is checked up front now, and ensureDirectory additionally refuses
# to clear the root itself.
#
# `-C notes/` 打成 `-C notes.txt` 是尋常的打字錯誤。修正前實測：該檔案被目錄取代、
# 執行以 0 結束、完全沒有輸出——無聲地摧毀了封存從未聲稱過的資料。兩個參照實作都拒絕
# 並保留該檔案（bsdtar 為 "could not chdir to '<path>'"，GNU tar 為
# "Cannot open: Not a directory"）。
#
# 其成因值得記，因為它是先前一項修正的代價：tar 路徑是把 -C 併入每個成員的路徑而非
# chdir()，故 -C 目標會以「一個待建立的普通父目錄」的樣貌抵達父目錄建立那一步，而在
# 該處清除擋住目錄的非目錄是正確的——對封存所聲稱的名稱而言。目的地根目錄不屬於那一類。
# 現在於前方檢查，且 ensureDirectory 另外拒絕清除根目錄本身。
mkdir -p "$TMP/cdest"
printf 'PRECIOUS\n' > "$TMP/cdest/victim.txt"
"$ST" -c -f "$TMP/cdest/src.tar" -C "$TMP/fdsrc" . >/dev/null 2>&1 || \
  { mkdir -p "$TMP/cdsrc" && printf 'payload\n' > "$TMP/cdsrc/p.txt" && \
    "$ST" -c -f "$TMP/cdest/src.tar" -C "$TMP/cdsrc" . >/dev/null 2>&1; }
rc=0; "$ST" -x -f "$TMP/cdest/src.tar" -C "$TMP/cdest/victim.txt" >/dev/null 2>&1 || rc=$?
[ "$rc" -ne 0 ] && ok "-C pointing at a file ends the run non-zero" \
                || bad "-C pointing at a file ends the run non-zero (got rc=0)"
[ -f "$TMP/cdest/victim.txt" ] && ok "-C pointing at a file leaves the file alone" \
                               || bad "-C pointing at a file leaves the file alone (it was destroyed)"
eq "the file's content is untouched" \
   "PRECIOUS" "$(cat "$TMP/cdest/victim.txt" 2>/dev/null)"
# The documented behaviour on the other side of the same flag must survive:
# a -C directory that does not exist is still created.
# 同一個旗標另一側的既有文件行為必須維持：不存在的 -C 目錄仍會被建立。
rc=0; "$ST" -x -f "$TMP/cdest/src.tar" -C "$TMP/cdest/made/deep" >/dev/null 2>&1 || rc=$?
eq "a missing -C directory is still created" "0" "$rc"
[ -d "$TMP/cdest/made/deep" ] && ok "the missing -C directory really exists" \
                              || bad "the missing -C directory really exists"

# ---- a plain file where the archive holds a directory is replaced ----
# A project whose `config` file becomes a `config/` directory is an ordinary
# event, not an edge case. Both reference tars replace the file: measured on one
# archive, bsdtar and GNU tar each ended 0 with `config` a directory, while this
# tool ended 1 with the member unwritten, reporting errno 2 -- ENOENT, which
# named neither the occupied path nor the fact that anything occupied it.
# Refusing was an omission rather than a policy: extraction already replaces a
# read-only file, a FIFO and a symlink at a destination.
# The members either side of the conflict are checked too, because "the rest of
# the archive still lands" is the half a failing extraction most often loses.
#
# 一個專案的 `config` 檔案演變成 `config/` 目錄是尋常事件，不是邊界案例。兩個參照實作
# 都會取代該檔案：以同一份封存實測，bsdtar 與 GNU tar 皆以 0 結束且 `config` 成為目錄，
# 而本工具以 1 結束、成員未寫入，並回報 errno 2——ENOENT，既沒指出被占用的路徑，也沒
# 說明有東西占用了它。拒絕並非政策而是遺漏：解出時本就會取代目的地上的唯讀檔案、FIFO
# 與 symlink。衝突兩側的成員一併檢查，因為「封存其餘部分仍會落地」正是失敗的解出最常
# 丟掉的那一半。
mkdir -p "$TMP/fdsrc/config"
printf 'new aa\n'     > "$TMP/fdsrc/aa.txt"
printf 'new conf\n'   > "$TMP/fdsrc/config/a.conf"
printf 'new zz\n'     > "$TMP/fdsrc/zz.txt"
"$ST" -c -f "$TMP/fd.tar" -C "$TMP/fdsrc" . >/dev/null 2>&1
mkdir -p "$TMP/fdout"
printf 'old aa\n'     > "$TMP/fdout/aa.txt"
printf 'old config\n' > "$TMP/fdout/config"     # a plain FILE where a dir is wanted
printf 'old zz\n'     > "$TMP/fdout/zz.txt"
rc=0; "$ST" -x -f "$TMP/fd.tar" -C "$TMP/fdout" >/dev/null 2>&1 || rc=$?
eq "a file where a directory is wanted does not fail the run" "0" "$rc"
[ -d "$TMP/fdout/config" ] && ok "the blocking file becomes a directory" \
                           || bad "the blocking file becomes a directory"
eq "the directory's member is written" \
   "new conf" "$(cat "$TMP/fdout/config/a.conf" 2>/dev/null)"
eq "the member before the conflict is refreshed" \
   "new aa" "$(cat "$TMP/fdout/aa.txt" 2>/dev/null)"
eq "the member after the conflict is refreshed" \
   "new zz" "$(cat "$TMP/fdout/zz.txt" 2>/dev/null)"

# The same conflict one level up: the blocker is an interior component, so the
# exact-name check does not see it and the component walk has to.
# 同樣的衝突發生在上一層：阻礙者是中間段，逐名比對看不到它，必須靠逐段走訪處理。
mkdir -p "$TMP/deepsrc/a/b"
printf 'deep\n' > "$TMP/deepsrc/a/b/c.txt"
"$ST" -c -f "$TMP/deep.tar" -C "$TMP/deepsrc" . >/dev/null 2>&1
mkdir -p "$TMP/deepout"
printf 'blocker\n' > "$TMP/deepout/a"           # a FILE two levels above the member
rc=0; "$ST" -x -f "$TMP/deep.tar" -C "$TMP/deepout" >/dev/null 2>&1 || rc=$?
eq "an interior blocking file does not fail the run" "0" "$rc"
eq "a member below an interior blocker is written" \
   "deep" "$(cat "$TMP/deepout/a/b/c.txt" 2>/dev/null)"

# ---- a symlink at the final component is replaced, not written through ----
# The traversal tests above cover a symlink among the *parent* components. A
# symlink at the member's own name is a different case: `open` follows it, so
# without the unlink the member's bytes land on the link's target, outside the
# destination, while the destination keeps a link that looks harmless.
# 上方的穿透測試涵蓋的是位於**上層**元件的 symlink。位於成員自身名稱上的 symlink
# 是另一回事：`open` 會跟隨它，因此若不先 unlink，成員的內容會落在連結目標上——
# 在目的地之外——而目的地留下的是一個看似無害的連結。
mkdir -p "$TMP/lnout"
printf 'untouched\n' > "$TMP/lntarget.txt"
if ln -s "$TMP/lntarget.txt" "$TMP/lnout/mm.txt" 2>/dev/null; then
  rc=0; "$ST" -x -f "$TMP/ro.tar" -C "$TMP/lnout" >/dev/null 2>&1 || rc=$?
  eq "a symlink destination does not divert the member" \
     "untouched" "$(cat "$TMP/lntarget.txt" 2>/dev/null)"
  eq "a symlink destination receives the member itself" \
     "content" "$(cat "$TMP/lnout/mm.txt" 2>/dev/null)"
else
  echo "SKIP: symlink destination test (cannot create symlinks here)"
fi

# ---- a directory in the way fails that member only ----
# The one row of the README table that stops anything. It must stop exactly one
# member: earlier the read-only case aborted the whole extract, leaving every
# later member stale, which is the failure this guards against recurring.
# README 表格中唯一會中止東西的一列。它必須恰好只中止一個成員：先前唯讀那個情形
# 會中止整次解出，使其後所有成員停在舊內容，此檢查即為防止該失敗重演。
mkdir -p "$TMP/dirout/mm.txt"
rc=0; dirmsg=$("$ST" -x -f "$TMP/ro.tar" -C "$TMP/dirout" 2>&1) || rc=$?
[ "$rc" -ne 0 ] && ok "a directory in the way ends the run non-zero" \
                || bad "a directory in the way ends the run non-zero (got rc=0)"
# The message must name the cause, not an errno. Windows reports EACCES (13) here
# and POSIX EISDIR, and a reader given only the number goes to look at
# permissions. bsdtar says "Can't remove already-existing dir: Directory not
# empty" and GNU tar says "Cannot open: File exists"; ours was the least
# informative of the three until it named the directory outright.
# 訊息必須指出成因而非 errno。Windows 於此回報 EACCES（13）、POSIX 回報 EISDIR，只拿到
# 數字的讀者會跑去查權限。bsdtar 說 "Can't remove already-existing dir: Directory not
# empty"、GNU tar 說 "Cannot open: File exists"；在我們明白指出「那是個目錄」之前，
# 本工具的訊息是三者中最不具資訊量的。
case "$dirmsg" in
  *"a directory is already there"*) ok "the message says a directory is in the way" ;;
  *) bad "the message says a directory is in the way (got: $(printf '%s' "$dirmsg" | grep -i error | head -1 | cut -c1-70))" ;;
esac
eq "a member before the blocked one still extracts" \
   "content" "$(cat "$TMP/dirout/aa.txt" 2>/dev/null)"
eq "a member after the blocked one still extracts" \
   "content" "$(cat "$TMP/dirout/zz.txt" 2>/dev/null)"

# ---- a trailing slash on an operand does not break the ZIP backend ----
# `-c --zip -f out.zip src/` failed with libarchive's "Couldn't visit directory"
# and left a 22-byte empty ZIP behind, while `src` and `.` both worked. The tar
# codecs were unaffected, because TarWriter.archiveName strips the trailing
# slash before the walk -- only the ZIP backend saw the raw operand.
#
# It matters more than an odd operand form would suggest: the README's own ZIP
# examples are written WITH the trailing slash, so copying either line verbatim
# failed. Sixteen expert blind-test rounds never hit it, because they typed their
# own commands; a newcomer following the document hit it on the first run. The
# forms below are therefore the documented ones, not invented ones.
#
# The 22-byte leftover is the second half of the problem: `-t` reads it at exit 0
# with zero entries, so the README's own "confirm with -t" advice showed a clean
# empty archive rather than a failure.
#
# `-c --zip -f out.zip src/` 會以 libarchive 的 "Couldn't visit directory" 失敗，並留下
# 一個 22 位元組的空 ZIP，而 `src` 與 `.` 都正常。tar 各編碼器不受影響，因為
# TarWriter.archiveName 在走訪前就去掉了尾隨斜線——只有 ZIP 後端看得到原始運算元。
#
# 其重要性超過「一種奇怪的運算元寫法」：README 自己的 ZIP 範例就帶著尾隨斜線，因此照抄
# 任一行都會失敗。十六個熟練盲測回合從未碰到，因為它們打的是自己的指令；一個照著文件走
# 的新手第一輪就中。故下列形式取自文件本身，而非自行編造。
#
# 那個 22 位元組的殘骸是問題的另一半：`-t` 讀它會以 0 結束且零個項目，於是 README 自己
# 「用 -t 確認」的建議，顯示的是一個乾淨的空封存而不是一次失敗。
mkdir -p "$TMP/zipsrc/sub"
printf 'a\n' > "$TMP/zipsrc/a.txt"
printf 'b\n' > "$TMP/zipsrc/sub/b.txt"
# The suffix drives both the operand and its label. An earlier version built the
# label with `$([ ... ] && printf /)`, which under this file's `set -e` aborted
# the whole suite the moment the test was false: the substitution exited
# non-zero, so the assignment did, so the script stopped -- silently, with no
# summary line and no failure reported.
# 由後綴同時決定運算元與其標籤。先前的版本以 `$([ ... ] && printf /)` 組出標籤，在本檔
# 的 `set -e` 之下，只要該測試為假就會中止整個套件：替換回傳非 0，賦值即非 0，腳本便停
# 住——而且是靜默停住，沒有總結行，也沒有回報任何失敗。
for suffix in "" "/"; do
  form="$TMP/zipsrc$suffix"
  label="zipsrc$suffix"
  for codec in --zip --zip64; do
    rm -f "$TMP/z.zip"
    rc=0; "$ST" -c "$codec" -f "$TMP/z.zip" "$form" >/dev/null 2>&1 || rc=$?
    eq "$codec with operand '$label' succeeds" "0" "$rc"
    # Name the members rather than counting them: a ZIP listing includes the
    # directory entries too, so a count encodes an assumption about how many of
    # those there are. The first version asserted 3 and failed against a correct
    # archive holding 4.
    # 指名成員而不是數數：ZIP 的列表也包含目錄項目，故數量等於把「有幾個目錄項目」這個
    # 假設寫死。第一版斷言 3，結果在一份正確、含 4 個項目的封存上失敗。
    eq "$codec with operand '$label' stores the nested file" \
       "1" "$("$ST" -t -f "$TMP/z.zip" 2>/dev/null | grep -c 'sub/b.txt')"
    eq "$codec with operand '$label' stores the top-level file" \
       "1" "$("$ST" -t -f "$TMP/z.zip" 2>/dev/null | grep -c 'zipsrc/a.txt')"
  done
done

# ---- the archive does not end up inside itself ----
# `tar -cf backup.tar .` run inside the directory being backed up is a standing
# footgun: the output is created first, the walk then finds it, and a truncated
# snapshot of the archive is stored in the archive. Measured on one tree before
# the fix -- GNU tar refuses it ("archive cannot contain itself; not dumped"),
# while bsdtar and this tool both stored it. The embedded copy is useless and
# grows with the archive, so this follows the reference that guards.
# Identity is compared, not the path string, so a second check uses a different
# spelling of the same file to prove a path-equality shortcut would not pass.
#
# 在要備份的目錄內執行 `tar -cf backup.tar .` 是長年的陷阱：輸出先被建立，走訪隨後找到
# 它，於是封存的一份截斷快照被存進封存。修正前以同一棵樹實測——GNU tar 會拒絕
# （"archive cannot contain itself; not dumped"），而 bsdtar 與本工具都會存進去。內嵌的
# 副本無用且會隨封存變大，故此處跟隨會防守的那個參照實作。比對的是身分而非路徑字串，
# 因此第二項檢查以同一檔案的不同寫法驗證「只比字串」的作法無法通過。
SELF="$TMP/selfref"
mkdir -p "$SELF"
printf 'alpha\n' > "$SELF/a.txt"
printf 'beta\n'  > "$SELF/b.txt"
( cd "$SELF" && "$ST" -c -f backup.tar . >/dev/null 2>&1 )
eq "the archive is not stored inside itself" \
   "" "$("$ST" -t -f "$SELF/backup.tar" 2>/dev/null | grep 'backup.tar')"
eq "the other members are all still stored" \
   "3" "$("$ST" -t -f "$SELF/backup.tar" 2>/dev/null | wc -l | tr -d ' ')"

# The same file reached by a different spelling must still be recognised.
# 以不同寫法走到的同一個檔案，仍必須被辨識出來。
SELF2="$TMP/selfref2"
mkdir -p "$SELF2"
printf 'alpha\n' > "$SELF2/a.txt"
( cd "$SELF2" && "$ST" -c -f "./out/../backup2.tar" . >/dev/null 2>&1 || \
  "$ST" -c -f "$SELF2/backup2.tar" -C "$SELF2" . >/dev/null 2>&1 )
eq "a differently spelled path to the archive is still excluded" \
   "" "$("$ST" -t -f "$SELF2/backup2.tar" 2>/dev/null | grep 'backup2.tar')"

# Guard against over-triggering: an unrelated .tar inside the tree must still be
# archived. Excluding "the archive" must mean this archive, not any archive.
# 防止過度觸發：樹內不相關的 .tar 仍必須被收進去。排除「該封存」必須指這一個封存，
# 而非任何封存。
mkdir -p "$TMP/selfsrc"
printf 'alpha\n' > "$TMP/selfsrc/a.txt"
"$ST" -c -f "$TMP/selfsrc/unrelated.tar" -C "$SELF" a.txt >/dev/null 2>&1
"$ST" -c -f "$TMP/outside.tar" -C "$TMP/selfsrc" . >/dev/null 2>&1
eq "an unrelated tar inside the tree is still archived" \
   "1" "$("$ST" -t -f "$TMP/outside.tar" 2>/dev/null | grep -c 'unrelated.tar')"

# ---- the ZIP backend: skip the archive, do not abandon the walk ----
# The ZIP path does not compare identity in Swift -- libarchive walks the tree
# itself and detects the case, returning ARCHIVE_FAILED from archive_write_header
# with "Can't add archive to itself". The bridge used to test `status <
# ARCHIVE_OK`, which lumped that in with ARCHIVE_FATAL: the walk stopped at the
# archive file, and every member not yet visited was missing from a file that had
# still been created.
#
# The fixture needs a *subdirectory*, and that is not decoration. A flat tree
# does not reproduce the loss: libarchive emits the current level in readdir
# order, the archive is the newest file there, and on APFS it came out last in
# every trial -- so nothing followed it and every member survived even unfixed.
# Descent is different: `sub/` and its contents are always emitted after the
# top-level entries, so they always follow the archive. Measured against the
# unfixed binary, three trials out of three: flat tree kept all eight members,
# `sub/` tree kept only `./`. Exit status and the stderr line are the assertions
# that discriminate in either shape; the member checks are the guarantee, and
# they only bite in this one.
#
# ZIP 路徑不在 Swift 端比對身分——走訪由 libarchive 自行進行，它自己偵測得到這個情況，
# 並自 archive_write_header 回傳 ARCHIVE_FAILED 與 "Can't add archive to itself"。
# bridge 原本以 `status < ARCHIVE_OK` 判斷，把它與 ARCHIVE_FATAL 混為一談：走訪停在
# 封存檔，尚未走到的成員全部缺席，而檔案仍被建立出來。
#
# 這個 fixture 需要一層**子目錄**，而那不是裝飾。扁平的樹重現不出損失：libarchive 以
# readdir 順序輸出當層項目，封存檔是該層最新的檔案，在 APFS 上每次實測都排在最後——
# 其後沒有東西，故即使未修正也不會少任何成員。下降則不同：`sub/` 及其內容一律在頂層
# 項目**之後**輸出，因此必定排在封存檔之後。對未修正的執行檔實測三次三中：扁平樹八個
# 成員全在，`sub/` 樹只剩 `./`。離開碼與 stderr 那一行在兩種形狀下都有鑑別力；成員檢查
# 是要釘住的保證，而它只在這一種形狀下咬得住。
ZSELF="$TMP/zipself"
mkdir -p "$ZSELF/sub"
printf 'alpha\n' > "$ZSELF/a.txt"
printf 'zeta\n'  > "$ZSELF/sub/z.txt"
# `set -e` is on, and the whole point of this case is that the unfixed build
# exits 1 here -- so capture the status instead of letting it abort the suite.
# 本檔開了 `set -e`，而這個案例的重點正是未修正的版本會在此以 1 結束，故必須把狀態接住，
# 不能讓它中止整個套件。
zself_rc=0
( cd "$ZSELF" && "$ST" -c --zip -f m.zip . >/dev/null 2>"$TMP/zipself.err" ) || zself_rc=$?
eq "--zip self-reference: creating the archive still succeeds" "0" "$zself_rc"
eq "--zip: the archive is not stored inside itself" \
   "" "$("$ST" -t -f "$ZSELF/m.zip" 2>/dev/null | grep 'm.zip')"
eq "--zip: a top-level member survives" \
   "1" "$("$ST" -t -f "$ZSELF/m.zip" 2>/dev/null | grep -c 'a.txt')"
eq "--zip: a member below the archive in walk order survives" \
   "1" "$("$ST" -t -f "$ZSELF/m.zip" 2>/dev/null | grep -c 'sub/z.txt')"
# Skipping silently would be the other half of the defect: say why, on stderr.
# 無聲略過會是這個缺陷的另一半：要在 stderr 說出原因。
eq "--zip: the skipped entry is reported on stderr" \
   "1" "$(grep -c 'Can.t add archive to itself' "$TMP/zipself.err")"
# And the archive must actually be readable afterwards, not merely listable.
# 且封存事後必須真的解得開，而不只是列得出來。
mkdir -p "$TMP/zipself_x"
( cd "$TMP/zipself_x" && "$ST" -x -f "$ZSELF/m.zip" >/dev/null 2>&1 )
eq "--zip: the resulting archive extracts both members" \
   "2" "$(find "$TMP/zipself_x" -type f | grep -c -e 'a\.txt' -e 'z\.txt')"

# ---- tar and ZIP must spell a name the same way ----
# macOS only, because the divergence is: libarchive normalises filenames to NFD
# under `#if defined(__APPLE__)`, justified by a comment describing HFS+, which
# APFS is not -- it preserves the bytes it is given. Left alone, the same file
# came out of the tar path as NFC and the ZIP path as NFD, and the ZIP form is
# the lossy one: ext4 is normalisation-sensitive, so such an archive extracted on
# Linux yields a differently named file.
#
# This is pinned by a test and not only by patch/apply_patches.zsh --check,
# because the patch that fixes it lives in a vendored submodule and
# `sync_all.zsh --update` overwrites the working tree. When that happens the build
# still succeeds and every other test still passes; only this one notices.
#
# The comparison is on bytes, deliberately. The two spellings are identical on a
# terminal, which is exactly why the original round-trip failure looked like data
# loss rather than a naming difference.
#
# 僅 macOS，因為分歧的來源是：libarchive 在 `#if defined(__APPLE__)` 下把檔名正規化為
# NFD，其理由的註解描述的是 HFS+，而 APFS 並非如此——它原樣保留收到的位元組。放著不管
# 時，同一個檔案經 tar 路徑出來是 NFC、經 ZIP 路徑出來是 NFD，而後者是有損的那一個：
# ext4 對正規化敏感，故這種封存解到 Linux 上會得到不同的檔名。
#
# 以測試釘住而不只靠 patch/apply_patches.zsh --check，是因為修正它的 patch 位於
# vendored submodule 內，而 `sync_all.zsh --update` 會覆蓋工作區。那發生時建置仍會成功、
# 其他測試也全數通過，只有這一項會察覺。
#
# 刻意比對位元組：兩種寫法在終端機上完全相同，這正是當初往返失敗看起來像資料遺失、而非
# 命名差異的原因。
if [ "$(uname -s)" = "Darwin" ]; then
  NRM="$TMP/nrm"
  mkdir -p "$NRM/src"
  # An NFC name: 'caf' + U+00E9. Written as explicit bytes so the fixture cannot
  # be silently re-normalised by whatever edited this file.
  # NFC 名稱：'caf' + U+00E9。以明確位元組寫出，使 fixture 不會被編輯此檔的工具靜默改寫。
  printf 'payload\n' > "$NRM/src/$(printf 'caf\xc3\xa9').txt"
  disk_bytes=$(ls "$NRM/src" | od -An -tx1 | tr -d ' \n')
  "$ST" -c -f "$NRM/a.tar" -C "$NRM" src >/dev/null 2>&1
  "$ST" -c --zip -f "$NRM/a.zip" -C "$NRM" src >/dev/null 2>&1
  tar_bytes=$("$ST" -t -f "$NRM/a.tar" 2>/dev/null | grep caf | od -An -tx1 | tr -d ' \n')
  zip_bytes=$("$ST" -t -f "$NRM/a.zip" 2>/dev/null | grep caf | od -An -tx1 | tr -d ' \n')

  # The fixture must be NFC on disk for the rest to mean anything: c3a9 present,
  # and the NFD spelling (65cc81) absent. If APFS ever starts normalising, this
  # says so instead of the assertions below quietly comparing two NFD strings.
  # 磁碟上必須是 NFC，其餘斷言才有意義：要有 c3a9，且不得有 NFD 寫法 65cc81。若 APFS
  # 哪天開始正規化，這一項會說出來，而不是讓下面兩項安靜地比較兩個 NFD 字串。
  eq "normalisation: the fixture is NFC on disk" \
     "yes" "$(case "$disk_bytes" in *c3a9*) case "$disk_bytes" in *65cc81*) echo no;; *) echo yes;; esac;; *) echo no;; esac)"
  eq "normalisation: tar stores the on-disk spelling" \
     "yes" "$(case "$tar_bytes" in *63616663a9*|*636166c3a9*) echo yes;; *) echo no;; esac)"
  eq "normalisation: zip stores the same spelling as tar" \
     "$tar_bytes" "$zip_bytes"
fi

# ---- a typeflag '6' entry from a raw fixture ----
# This runs on every platform, including Windows, which is the point: the
# platform that cannot create a FIFO is the one whose branch would otherwise
# never be executed by any test. The fixture is a raw ustar stream, so no
# mkfifo is needed to produce a FIFO *entry* -- only to produce a FIFO on disk.
# Either way the run must end 0 and the ordinary member beside it must land.
# 本段在每個平台上都會執行，Windows 亦然，而這正是重點：無法建立 FIFO 的那個平台，
# 正是其分支否則永遠不會被任何測試執行到的平台。此 fixture 是原始 ustar 位元流，
# 因此產生一個 FIFO **項目**不需要 mkfifo——只有在磁碟上產生 FIFO 才需要。無論
# 哪個平台，該次執行都必須以 0 結束，且其旁的一般成員必須落地。
if [ -f "$RAW" ]; then
  zsh "$RAW" "$TMP/rawfifo.tar" fifo pipe '' file beside.txt 'hello' 2>/dev/null
  mkdir -p "$TMP/rawout"
  # --no-strict: Windows skips the FIFO, and under the strict default (2026-10-08) that
  # exits 1 -- test_strict.zsh checks that. What this block checks is that the run
  # completes and the member beside it lands. `|| rc=$?`, not `; rc=$?`, which set -e
  # never let reach a non-zero status.
  # --no-strict：Windows 會略過 FIFO，在嚴格預設（2026-10-08）下會以 1 結束——那由
  # test_strict.zsh 檢查。本區檢查的是整次執行跑完、旁邊的成員落地。用 `|| rc=$?` 而非
  # `; rc=$?`：後者在 set -e 下根本拿不到非 0 的狀態。
  rc=0; out=$("$ST" -x --no-strict -f "$TMP/rawfifo.tar" -C "$TMP/rawout" 2>&1) || rc=$?
  eq "a typeflag '6' entry does not fail the run" "0" "$rc"
  eq "the member beside a FIFO entry still extracts" \
     "hello" "$(cat "$TMP/rawout/beside.txt" 2>/dev/null)"
  case "$(uname -s)" in
    MSYS*|MINGW*|CYGWIN*)
      case "$out" in
        *"skipping FIFO"*) ok "Windows names the FIFO it skipped" ;;
        *) bad "Windows names the FIFO it skipped (got: $(printf '%s' "$out" | head -1))" ;;
      esac ;;
    *)
      [ -p "$TMP/rawout/pipe" ] && ok "a raw typeflag '6' entry becomes a FIFO" \
                               || bad "a raw typeflag '6' entry becomes a FIFO" ;;
  esac
else
  bad "raw typeflag '6' fixture (missing fixture generator $RAW)"
fi


# ---- a truncated .tar.gz is not an empty archive ----
# The short-input guard above catches a source that ends mid-header, but a
# .tar.gz cut inside its gzip header never reaches the tar layer at all: it
# decodes to zero bytes, and zero bytes is what a legal empty archive also
# looks like. gzipDecodeStream returned success for it, so `-t` printed nothing
# and exited 0 where bsdtar exits 1. The boundary was where the deflate data
# became long enough for inflate itself to object.
# 上方的短輸入守門擋得住「在標頭中途結束」的來源，但在 gzip 標頭內就被切斷的 .tar.gz
# 根本到不了 tar 層：它解出零位元組，而零位元組正是合法空封存的樣子。
# gzipDecodeStream 為其回報成功，於是 `-t` 不印任何內容並以 0 結束，而 bsdtar 為 1。
# 分界點落在 deflate 資料長到足以讓 inflate 自身提出異議之處。
TG="$TMP/truncgz"
mkdir -p "$TG/src"
printf 'alpha\n' > "$TG/src/a.txt"
"$ST" -c --gzip -f "$TG/full.tgz" -C "$TG" src >/dev/null 2>&1
full=$(wc -c < "$TG/full.tgz" | tr -d ' ')

# Every cut must be rejected. 10 bytes is the gzip header alone -- the case that
# used to pass -- and the largest cut still has to lose the trailing CRC.
# 每一種截斷都必須被拒絕。10 位元組僅為 gzip 標頭，正是先前會通過的案例；最大的截斷
# 也仍須缺少結尾的 CRC。
for cut in 10 20 30 50; do
  [ "$cut" -lt "$full" ] || continue
  head -c "$cut" "$TG/full.tgz" > "$TG/cut.tgz"
  if "$ST" -t -f "$TG/cut.tgz" >/dev/null 2>&1; then
    bad "a .tar.gz truncated to $cut bytes is rejected"
  else
    ok "a .tar.gz truncated to $cut bytes is rejected"
  fi
done

# The two shapes that must NOT be caught by that: an empty file is a legal empty
# archive, and an intact archive obviously still reads.
# 該檢查絕不能誤傷的兩種形狀：空檔案是合法的空封存，而完好的封存當然仍須讀得出來。
: > "$TG/empty"
"$ST" -t -f "$TG/empty" >/dev/null 2>&1 \
  && ok "an empty file is still a legal empty archive" \
  || bad "an empty file is still a legal empty archive"
eq "an intact .tar.gz still lists its members" "2" \
   "$("$ST" -t -f "$TG/full.tgz" 2>/dev/null | wc -l | tr -d ' ')"


# ---- `.` as the operand keeps its "./" prefix ----
# `-C src .` stored `a.txt` until 2026-09-20 while the reference tar, bsdtar and this
# tool's own ZIP backend all store `./a.txt`. Since `-u` keys on the member name, an
# update across two tools re-added every member once, measured in both directions, and
# settled only on the second run once both spellings were in the archive. Within one
# tool nothing showed: create and update agreed with each other while agreeing with
# nobody else, so every existing check passed throughout.
#
# The cross-tool `-u` is the assertion that would have caught it, so it is the one kept
# here; the spelling comparison beside it says *why* when it fails. An explicit operand
# was never affected and is checked too, because a fix that simply prefixed everything
# would pass the first assertion and break this one.
#
# 在 2026-09-20 之前，`-C src .` 在此存成 `a.txt`，而參考 tar、bsdtar、以及本工具自己的
# ZIP 後端都存成 `./a.txt`。由於 `-u` 以成員名為鍵，跨兩種工具的更新會把每個成員各重新
# 加入一次（雙向皆已實測），且要到第二次執行、封存中同時存在兩種拼法時才穩定。單一工具
# 內部看不出任何異狀：建立與更新彼此一致，卻與其他所有人都不一致，因此既有檢查全數通過。
#
# 能抓到它的斷言是「跨工具的 -u」，故以它為主；旁邊的拼法比對則在它失敗時說明*為何*。
# 明確運算元從未受影響，亦一併檢查——因為一個「無腦全部加前綴」的修法會通過第一項斷言，
# 卻會弄壞這一項。
DS="$TMP/dotslash"
mkdir -p "$DS/src/sub"
printf 'a\n' > "$DS/src/a.txt"
printf 'b\n' > "$DS/src/sub/b.txt"
# Whole-second mtimes, so the -u checks below see only the name spelling. macOS 27.2
# stamps every new file with a `com.apple.provenance` xattr, which makes the system
# bsdtar write pax records -- including a sub-second `mtime=` -- and `._` members. Its
# own archive then carried .325339628 while swift_tar's carried whole seconds, and -u
# re-added swift_tar's files for that reason alone: two checks here failed on a system
# update, with swift_tar unchanged (HEAD's test file failed identically). The xattr
# cannot be removed -- `xattr -c` exits 0 and leaves it there -- so the fixture is made
# precision-neutral instead. Measured both ways on 2026-09-27: a binary rebuilt from
# ad285c3~1 still fails both -u checks, and the current one passes them.
# 設為整秒 mtime，使下方的 -u 檢查只看得到名稱拼法。macOS 27.2 會替每個新建檔案加上
# `com.apple.provenance` 延伸屬性，使系統 bsdtar 寫出 pax 記錄（含子秒精度的 `mtime=`）與
# `._` 成員。於是它自己的封存帶有 .325339628，swift_tar 的只有整秒，-u 僅僅因此就重新加入
# swift_tar 的檔案：這裡有兩條檢查因一次系統更新而失敗，swift_tar 本身沒有變（HEAD 版本的
# 測試檔也同樣失敗）。該屬性移不掉——`xattr -c` 以 0 結束而屬性仍在——所以改讓測資與精度
# 無關。2026-09-27 雙向實測：以 ad285c3~1 重建的執行檔兩條 -u 檢查仍然失敗，目前版本則通過。
touch -t 202601011200.00 "$DS/src/a.txt" "$DS/src/sub/b.txt" "$DS/src/sub" "$DS/src"

( cd "$DS" && "$ST" -c -f sw.tar -C src . ) >/dev/null 2>&1
( cd "$DS" && "$SYS_TAR" -c -f ref.tar -C src . ) >/dev/null 2>&1
sw_list="$("$ST" -t -f "$DS/sw.tar" | tr -d '\r' | sort | tr '\n' ' ')"
ref_list="$("$SYS_TAR" -t -f "$DS/ref.tar" | tr -d '\r' | sort | tr '\n' ' ')"
eq "a '.' operand is spelled as the reference tar spells it" "$ref_list" "$sw_list"

( cd "$DS" && "$ST" -c --zip -f sw.zip -C src . ) >/dev/null 2>&1
zip_list="$("$ST" -t -f "$DS/sw.zip" | tr -d '\r' | sort | tr '\n' ' ')"
eq "the tar and ZIP backends spell a '.' operand alike" "$sw_list" "$zip_list"

( cd "$DS" && "$ST" -c -f exp.tar -C src a.txt ) >/dev/null 2>&1
eq "an explicit operand carries no prefix" "a.txt" \
   "$("$ST" -t -f "$DS/exp.tar" | tr -d '\r' | tr -d '\n')"

# The archives are unchanged on disk, so -u must add nothing -- each tool over the
# other's archive, then each over its own.
# 磁碟上的檔案未變動，故 -u 不得加入任何東西——先以各自更新對方的封存，再更新自己的。
# The `-c --zip` step above used to change src/ and src/sub/'s mtime to "now", which made
# every -u below re-add the directories; a re-touch here worked around it. That cause is
# fixed in the ZIP backend and pinned by its own check further down, so there is nothing
# to undo here -- this block passing is a second witness to that fix.
# 上方的 `-c --zip` 原本會把 src/ 與 src/sub/ 的 mtime 改成「現在」，使下方每一個 -u 都重新
# 加入目錄；這裡原本以重設 mtime 繞過。成因已在 ZIP 後端修好，並由下方另一條檢查釘住，所以
# 這裡沒有東西需要還原——本區通過，就是該修正的第二個證人。

# Listed with the reference tar on both sides, not swift_tar on one. ref.tar may hold
# `._` AppleDouble members (see the mtime note above); bsdtar's -t folds them away and
# swift_tar's -t shows them, so comparing one lister's output with the other's reported
# a difference that had nothing to do with -u. One lister on both sides measures only
# what -u added. An empty archive cannot slip through: the spelling check above would
# already have failed.
# 兩邊都用參照 tar 列表，而不是一邊用 swift_tar。ref.tar 可能含有 `._` AppleDouble 成員
# （見上方 mtime 的說明）；bsdtar 的 -t 會把它們收起來，swift_tar 的 -t 會列出，於是拿兩種
# 列表工具的輸出互比，會回報一個與 -u 無關的差異。兩邊用同一個列表工具，量到的就只有 -u
# 加入的東西。空的封存也混不過去：上方的拼法檢查會先失敗。
( cd "$DS" && "$ST" -u -f ref.tar -C src . ) >/dev/null 2>&1
eq "-u over the reference tar's archive adds nothing" "$ref_list" \
   "$("$SYS_TAR" -t -f "$DS/ref.tar" | tr -d '\r' | sort | tr '\n' ' ')"
cp "$DS/sw.tar" "$DS/sw_self.tar"
( cd "$DS" && "$ST" -u -f sw_self.tar -C src . ) >/dev/null 2>&1
eq "-u over this tool's own archive adds nothing" "$sw_list" \
   "$("$ST" -t -f "$DS/sw_self.tar" | tr -d '\r' | sort | tr '\n' ' ')"

# The reverse direction cannot assert "adds nothing", because on this leg that is a
# property of the reference tar rather than of the archive handed to it.
#
# macOS ships bsdtar 3.5.3 (libarchive 3.7.4) as /usr/bin/tar, and its `-u` is not
# idempotent over its OWN archive. Measured 2026-09-20, reference tar on both sides:
#
#   /usr/bin/tar -c -f ref.tar -C src .   ./ ./a.txt ./sub/ ./sub/b.txt
#   /usr/bin/tar -u -f ref.tar -C src .   ./ ./ ./a.txt ./a.txt ./sub/ ./sub/ ./sub/b.txt ./sub/b.txt
#
# Two layers, each measured separately: directories duplicate even at whole-second
# mtimes, and regular files duplicate at natural sub-second mtimes because neither tool
# writes a pax mtime record here, so the stored value is truncated and 3.5.3 reads the
# on-disk file as newer. So the old spelling of this check could not pass on macOS no
# matter what swift_tar wrote, and it did not -- it was the one FAIL in an otherwise
# green suite while Windows and WSL, on bsdtar 3.8.8, saw nothing.
#
# Comparing against the control instead of against a constant keeps the defect this
# entry was written for. If the `./` prefix regressed, the reference tar would add
# `./`-spelled members to sw.tar that its own archive never receives, and the two lists
# would differ on 3.5.3 and on 3.8.8 alike. A SKIP was the other option and is worse:
# this file already records, at the traversal block, that a SKIP never becomes a FAIL
# and so nobody reports it.
#
# 反方向不能斷言「不得加入任何東西」，因為在這一段上那是**參照 tar 的**性質，而非交給它的
# 封存的性質。macOS 的 /usr/bin/tar 是 bsdtar 3.5.3（libarchive 3.7.4），它的 `-u` 對自己的
# 封存並非冪等（2026-09-20 實測，上方兩行兩端皆為參照 tar）。兩層分別量過：目錄即使在整秒
# mtime 下仍重複；一般檔案在自然子秒 mtime 下重複，因為此處兩邊都只寫 ustar、沒有 pax mtime
# 記錄，磁碟上的值被截斷後 3.5.3 便判定磁碟較新。因此這條檢查的舊寫法在 macOS 上無論
# swift_tar 寫出什麼都不會通過——它確實成為整套唯一的 FAIL，而 Windows 與 WSL 用的是
# bsdtar 3.8.8，什麼都沒看到。
#
# 改為與對照組比對而非與常數比對，保留了本條目原本要抓的缺陷：若 `./` 前綴退化，參照 tar 會
# 往 sw.tar 加入它自己的封存不會收到的 `./` 拼法成員，兩份清單在 3.5.3 與 3.8.8 上都會不同。
# 另一個選項是 SKIP，而它更差：本檔在 traversal 區塊已經記下「SKIP 永遠不會變成 FAIL，
# 因此無人回報」。
cp "$DS/ref.tar" "$DS/ref_ctl.tar"
( cd "$DS" && "$SYS_TAR" -u -f ref_ctl.tar -C src . ) >/dev/null 2>&1
( cd "$DS" && "$SYS_TAR" -u -f sw.tar -C src . ) >/dev/null 2>&1
eq "the reference tar's -u cannot tell this archive from its own" \
   "$("$SYS_TAR" -t -f "$DS/ref_ctl.tar" | tr -d '\r' | sort | tr '\n' ' ')" \
   "$("$SYS_TAR" -t -f "$DS/sw.tar" | tr -d '\r' | sort | tr '\n' ' ')"


# ---- mtime beyond the ustar field: pax in, pax out, no crash ----
# Three defects in one family, all found 2026-09-17 and all ending rc=0 or in a crash:
#
#   reader   a pax `mtime` record was parsed and dropped: a fixture with
#            `mtime=1700000000` over a zero header field extracted as 1970.
#   writer   the 11-digit field was cut to its last eleven digits: a file dated 3237
#            was archived as 2148, and GNU tar read 2148 too.
#   range    `time_t(mtime)` trapped past Int64.max: a base-256 field of 0x80 and
#            eleven 0xff bytes ended extraction with rc=132 on WSL. The reader fix
#            opens a second route to the same trap, through a pax record.
#
# The dates used are chosen to be representable everywhere this runs: 2286 is past the
# field's 2242 ceiling but inside ext4 (2446), NTFS and APFS. mtimes are read with
# zsh/stat rather than an external stat, for the reason recorded in test_touch_alias.zsh.
#
# 同一族的三個缺陷，皆於 2026-09-17 發現，結局都是 rc=0 或崩潰：
#
#   讀取端   pax 的 `mtime` 記錄被解析後丟棄：零標頭欄位上帶 `mtime=1700000000` 的
#            fixture 解出為 1970 年。
#   寫入端   11 位數欄位被截成最後 11 位：日期為 3237 年的檔案被寫成 2148 年，GNU tar
#            也讀成 2148 年。
#   範圍     `time_t(mtime)` 超過 Int64.max 時 trap：0x80 後接十一個 0xff 的 base-256
#            欄位，在 WSL 上以 rc=132 中斷解壓。讀取端的修正會經由 pax 記錄再開一條通往
#            同一個 trap 的路。
#
# 所選日期在本測試會執行的每個平台上都可表示：2286 年超過欄位的 2242 年上限，但仍在
# ext4（2446 年）、NTFS 與 APFS 之內。mtime 以 zsh/stat 讀取而非外部 stat，理由見
# test_touch_alias.zsh。
zmodload zsh/stat
mtime_of() {
  local -A st
  if zstat -H st +mtime -- "$1" 2>/dev/null; then printf '%s' "${st[mtime]}"
  else printf 'STAT_FAILED'; fi
}

if [ -f "$RAW" ]; then
  # Reader. Both entries carry 1600000000 (octal 13727410000, from `printf '%o'`) in the
  # header; the pax record in front of the first must override it there and nowhere else.
  # The fraction is the form GNU tar writes.
  # 讀取端。兩個項目的標頭都是 1600000000（八進位 13727410000，由 `printf '%o'` 算出）；
  # 第一個項目前的 pax 記錄必須只在該處覆寫它。小數是 GNU tar 寫出的形式。
  PM="$TMP/paxmtime"
  mkdir -p "$PM/out"
  RAW_TAR_MTIME=13727410000 zsh "$RAW" "$PM/p.tar" \
    pax '' 'mtime=1700000000.75' file a.txt a file b.txt b >/dev/null
  rc=0; "$ST" -x -f "$PM/p.tar" -C "$PM/out" >/dev/null 2>&1 || rc=$?
  eq "an archive with a pax mtime record extracts" "0" "$rc"
  eq "a pax mtime record sets its entry's mtime, fraction dropped" \
     "1700000000" "$(mtime_of "$PM/out/a.txt")"
  eq "a pax mtime record does not carry into the next entry" \
     "1600000000" "$(mtime_of "$PM/out/b.txt")"

  # Range. 2^64-1 fits the UInt64 the reader parses into and nothing the kernel or CRT
  # takes. It must be this member's reported error, not a crash, and the member after
  # it must still land. rc < 128 separates "failed" from "killed by a signal" on POSIX;
  # a crash on Windows exits with an NTSTATUS far above that too.
  # 範圍。2^64-1 放得進讀取端解析用的 UInt64，卻放不進核心或 CRT 接受的任何型別。它必須是
  # 該成員被回報的錯誤而非崩潰，且其後的成員仍須落地。在 POSIX 上 rc < 128 區分「失敗」與
  # 「被訊號終止」；Windows 上的崩潰以 NTSTATUS 結束，同樣遠大於此。
  mkdir -p "$PM/huge"
  zsh "$RAW" "$PM/huge.tar" \
    pax '' 'mtime=18446744073709551615' file h.txt h file after.txt after >/dev/null
  rc=0; out=$("$ST" -x -f "$PM/huge.tar" -C "$PM/huge" 2>&1) || rc=$?
  if [ "$rc" -ne 0 ] && [ "$rc" -lt 128 ]; then
    ok "an out-of-range mtime is an error, not a crash"
  else
    bad "an out-of-range mtime is an error, not a crash (rc=$rc)"
  fi
  case "$out" in
    *"cannot restore mtime"*h.txt*"out of range"*) ok "the out-of-range mtime names the file" ;;
    *) bad "the out-of-range mtime names the file (got: $(printf '%s' "$out" | head -1))" ;;
  esac
  eq "the member after an out-of-range mtime still lands" \
     "after" "$(cat "$PM/huge/after.txt" 2>/dev/null)"
else
  bad "pax mtime fixtures (missing fixture generator $RAW)"
fi

# Writer. swift_tar archives a file dated 2286 and must get 2286 back. The source
# mtime is checked first: a filesystem or touch that cannot hold the date is a
# statement about this machine, not about swift_tar, and is reported as a skip.
# 寫入端。swift_tar 封存一個日期為 2286 年的檔案，並必須取回 2286 年。先檢查來源 mtime：
# 存不下該日期的檔案系統或 touch，說明的是這台機器而非 swift_tar，故以略過回報。
WM="$TMP/farwrite"
mkdir -p "$WM/src" "$WM/out"
printf 'late\n' > "$WM/src/late.txt"
# `|| true` is deliberate: a touch that rejects the date must reach the skip below, not
# end the suite under set -e. Its message is left visible. / `|| true` 是刻意的：拒絕該日期
# 的 touch 必須走到下方的略過，而不是在 set -e 下結束整個套件。其訊息保留可見。
touch -d '2286-11-20T17:46:40Z' "$WM/src/late.txt" || true
if [ "$(mtime_of "$WM/src/late.txt")" = "10000000000" ]; then
  rc=0; "$ST" -c -f "$WM/late.tar" -C "$WM/src" late.txt >/dev/null 2>&1 || rc=$?
  eq "a file dated past 2242 archives" "0" "$rc"
  rc=0; "$ST" -x -f "$WM/late.tar" -C "$WM/out" >/dev/null 2>&1 || rc=$?
  eq "a file dated past 2242 extracts" "0" "$rc"
  eq "a file dated past 2242 keeps its mtime through create and extract" \
     "10000000000" "$(mtime_of "$WM/out/late.txt")"
else
  echo "SKIP: this filesystem or touch cannot hold 2286-11-20 (got $(mtime_of "$WM/src/late.txt"))"
fi


# ---- a failed mtime restore is not a success, and 3237 is not a failure (Windows) ----
# 0614a89 stopped posixWriteFile discarding fchmod/futimens failures, but Windows extracts
# through winWriteFile, which kept `_ = _futime64(...)`: an mtime the CRT rejects left the
# file with its extraction time and the run still ended 0 with no output.
#
# The boundary moved once since. _futime64 refused everything past 3000-12-31, so year 3237
# was the natural trigger; that backend now calls SetFileTime, which NTFS backs to year
# 30828, so 3237 is restored here exactly as bsdtar restores it. What remains unrepresentable
# is past 30828, and that is what must still be reported rather than passed off as success.
# Both halves are checked, because a fix that reports everything would pass the first.
#
# Windows only, deliberately. Elsewhere the kernel clamps an out-of-range time and reports
# success (ext4 stops at 2446), so swift_tar has no failure to report. `-m` is the control:
# the same archive must extract cleanly without the mtime step, which proves the fixture is
# valid and the failure is that step and nothing else.
#
# 0614a89 讓 posixWriteFile 不再丟棄 fchmod／futimens 的失敗，但 Windows 解壓走的是
# winWriteFile，那裡仍是 `_ = _futime64(...)`：CRT 拒絕的 mtime 會讓檔案留著解壓當下的時間，
# 而整次執行仍以 0 結束且無任何輸出。
#
# 其後分界移動過一次。_futime64 拒絕 3000-12-31 之後的一切，故 3237 年曾是自然的觸發點；該
# 後端現已改呼叫 SetFileTime，而 NTFS 支援到 30828 年，於是 3237 年在此能被還原，與 bsdtar
# 一致。仍然表示不了的是 30828 年之後，那才是必須回報、不得充作成功的部分。兩半都檢查，因為
# 一個「全部都回報」的修法會通過前半。
#
# 刻意只在 Windows 斷言。其他平台上核心會夾限超出範圍的時間並回報成功（ext4 止於 2446 年），
# swift_tar 沒有失敗可報。`-m` 是對照組：同一份封存略過 mtime 步驟時必須順利解出，藉此證明
# fixture 有效、且失敗確實來自該步驟而非其他。
case "$(uname -s)" in
  MSYS*|MINGW*|CYGWIN*)
    if [ -f "$RAW" ]; then
      FM="$TMP/farmtime"
      mkdir -p "$FM/ok" "$FM/out" "$FM/out-m"
      # Representable: 452013710000 octal = 40000000000 s = 3237-07-20, inside NTFS.
      # 可表示：八進位 452013710000 = 40000000000 秒 = 3237-07-20，在 NTFS 範圍內。
      RAW_TAR_MTIME=452013710000 zsh "$RAW" "$FM/y3237.tar" file far.txt far >/dev/null
      rc=0; "$ST" -x -f "$FM/y3237.tar" -C "$FM/ok" >/dev/null 2>&1 || rc=$?
      eq "a year-3237 mtime extracts cleanly on NTFS" "0" "$rc"
      eq "a year-3237 mtime is restored, not dropped" \
         "40000000000" "$(mtime_of "$FM/ok/far.txt")"

      # Unrepresentable: 1000000000000 s is year 33658, past FILETIME's 30828. Carried as a
      # pax record because a twelve-digit octal field stops at year 4147.
      # 表示不了：1000000000000 秒為 33658 年，超過 FILETIME 的 30828 年。以 pax 記錄攜帶，
      # 因為 12 位數的八進位欄位最多只到 4147 年。
      zsh "$RAW" "$FM/far.tar" pax '' 'mtime=1000000000000' file far.txt far >/dev/null
      rc=0; out=$("$ST" -x -f "$FM/far.tar" -C "$FM/out" 2>&1) || rc=$?
      if [ "$rc" -ne 0 ]; then
        ok "an mtime past FILETIME's range does not exit 0"
      else
        bad "an mtime past FILETIME's range does not exit 0"
      fi
      case "$out" in
        *"cannot restore mtime"*far.txt*) ok "the failed mtime restore names the file" ;;
        *) bad "the failed mtime restore names the file (got: $(printf '%s' "$out" | head -1))" ;;
      esac
      rc=0; "$ST" -x -m -f "$FM/far.tar" -C "$FM/out-m" >/dev/null 2>&1 || rc=$?
      eq "the same archive extracts cleanly with -m" "0" "$rc"
      eq "the member lands with -m" "far" "$(cat "$FM/out-m/far.txt" 2>/dev/null)"
    else
      bad "far-future mtime fixture (missing fixture generator $RAW)"
    fi ;;
esac

# ---- -h/--dereference on every create path ----
# Before 2026-09-27 nothing in the tree tested that -h follows a link at all -- the one
# dereference check (test_same_permissions) asserts only that -p does NOT turn it on. And
# two of the three paths ignored it: the ZIP backend always walked physically, and -r/-u
# built their TarWriter without passing the flag. Each case reads what lands on disk after
# extraction; a listing cannot tell a link from a file here (see test_same_permissions).
# The `|| true` on each command is deliberate: the assertion is about the extracted
# result, not the exit status, and under `set -e` a failure would end the suite here.
#
# 2026-09-27 之前，整棵樹沒有任何測試驗證 -h 真的會跟隨連結——唯一的 dereference 檢查
# （test_same_permissions）只斷言 -p「不會」順帶開啟它。而三條路徑中有兩條忽略它：ZIP 後端
# 一律以 physical 走訪，-r/-u 建構 TarWriter 時沒有傳這個旗標。每一項都看解出後落在磁碟上
# 的東西；在這裡列表分不出連結與檔案（見 test_same_permissions）。每個指令後的 `|| true` 是
# 刻意的：斷言看的是解出的結果而非離開碼，而在 `set -e` 之下一次失敗會讓整個套件停在這裡。
DR="$TMP/deref"; rm -rf "$DR"; mkdir -p "$DR/t"
print -r -- TARGET > "$DR/target.txt"
ln -s ../target.txt "$DR/t/link.txt" 2>/dev/null || true
if [[ -L "$DR/t/link.txt" ]]; then
  deref_kind() {  # <archive> -> link | file:<content> | absent
    rm -rf "$DR/out"; mkdir -p "$DR/out"
    "$ST" -x -f "$1" -C "$DR/out" >/dev/null 2>&1 || true
    local p="$DR/out/t/link.txt"
    if [[ -L $p ]]; then print -r -- link
    elif [[ -f $p ]]; then print -r -- "file:$(cat "$p")"
    else print -r -- absent; fi
  }
  ( cd "$DR" && "$ST" -c -h -f h.tar t ) >/dev/null 2>&1 || true
  eq "-h: tar stores what a symlink points to" "file:TARGET" "$(deref_kind "$DR/h.tar")"
  ( cd "$DR" && "$ST" -c --zip -h -f h.zip t ) >/dev/null 2>&1 || true
  eq "-h: --zip stores what a symlink points to" "file:TARGET" "$(deref_kind "$DR/h.zip")"
  ( cd "$DR" && "$ST" -c --zip -f p.zip t ) >/dev/null 2>&1 || true
  eq "--zip without -h still stores the link itself" "link" "$(deref_kind "$DR/p.zip")"
  print -r -- seed > "$DR/seed.txt"
  ( cd "$DR" && "$ST" -c -f r.tar seed.txt ) >/dev/null 2>&1 || true
  ( cd "$DR" && "$ST" -r -h -f r.tar t ) >/dev/null 2>&1 || true
  eq "-h: -r stores what a symlink points to" "file:TARGET" "$(deref_kind "$DR/r.tar")"
  # 連結目標以 `/` 存入。Windows 的 destinationOfSymbolicLink 傳回 `..\target.txt`，2026-10-07
  # 之前原樣寫入，在 Linux／macOS 解出成斷掉的連結。在其他平台這條本來就會通過，只有 Windows
  # 驗得到。直接看封存位元組，因為 -t 不顯示目標，而解出後的連結在 Windows 上兩種寫法都能讀。
  # The target is stored with `/`. On Windows destinationOfSymbolicLink returns
  # `..\target.txt`, written verbatim until 2026-10-07 and broken once extracted on Linux or
  # macOS. Only Windows can fail this. Checked in the archive bytes: -t does not show
  # targets, and on Windows an extracted link resolves either way.
  ( cd "$DR" && "$ST" -c -f plain.tar t ) >/dev/null 2>&1 || true
  # `|| true`：grep -c 零相符時印 0 並以 1 結束，在 pipefail 之下會讓管線失敗；此處要的正是那個 0。
  # grep -c prints 0 and exits 1 on no match, which fails the pipeline under pipefail; the 0 is the answer.
  eq "a stored symlink target uses '/', not '\\'" "0" \
     "$(tr -d '\0' < "$DR/plain.tar" | grep -c -F '..\' || true)"
  eq "the stored symlink target is the POSIX spelling" "1" \
     "$(tr -d '\0' < "$DR/plain.tar" | grep -c -F '../target.txt' || true)"
else
  echo "SKIP: -h/--dereference (no real symlink here)"
fi

# ---- ZIP extraction skips a member it cannot write, like ZIP creation does ----
# The ZIP read loop stopped at any status below ARCHIVE_OK, so one member that could not
# be written left every member after it unextracted: `a` (file), `a/b`, `c` extracted
# only `a`, rc=1. The create side has skipped an ARCHIVE_FAILED entry and gone on since
# 5af2a12, and bsdtar does the same on extraction; decided 2026-09-27 that both sides
# match. The fixture needs a ZIP with a file and a path under it of the same name, which
# only bsdtar builds (--format zip with several -C), so a tool that calls itself bsdtar is
# looked for, and the block is skipped with the reason when there is none.
# ZIP 讀取迴圈原本遇到任何小於 ARCHIVE_OK 的狀態就停止，於是一個寫不進去的成員會讓其後所有
# 成員都沒被解出：`a`（檔案）、`a/b`、`c` 只解出 `a`，rc=1。建立端自 5af2a12 起就是略過
# ARCHIVE_FAILED 的項目並繼續，bsdtar 解壓時也是如此；2026-09-27 決定兩端一致。測資需要一個
# 同時含有檔案與「以它為上層」之路徑的 ZIP，只有 bsdtar 做得出來（--format zip 加上多個
# -C），所以會找一個自稱 bsdtar 的工具，沒有時以原因略過本區。
# Windows 內建的 bsdtar 在 System32，不在 MSYS 的 PATH 上（那裡的 tar 是 GNU tar）。2026-10-07
# 之前候選只有前兩個，於是本區在 Windows 上一直以「no bsdtar here」略過——而正是在 Windows 上，
# 擋路的檔案會被無聲換成目錄、內容遺失。
# Windows ships bsdtar in System32, off MSYS's PATH (where `tar` is GNU tar). Until
# 2026-10-07 only the first two candidates were tried, so this block was always skipped
# on Windows -- the one platform where the blocking file was silently replaced.
ZBSD=""
for cand in "$SYS_TAR" bsdtar /c/Windows/System32/tar.exe; do
  if command -v "$cand" >/dev/null 2>&1 && "$cand" --version 2>&1 | grep -q bsdtar; then ZBSD=$cand; break; fi
done
if [ -n "$ZBSD" ]; then
  ZF="$TMP/zipfail"; rm -rf "$ZF"; mkdir -p "$ZF/d1" "$ZF/d2/a" "$ZF/out" "$ZF/out2"
  print -r -- A > "$ZF/d1/a"; print -r -- C > "$ZF/d1/c"; print -r -- B > "$ZF/d2/a/b"
  ( cd "$ZF" && COPYFILE_DISABLE=1 "$ZBSD" --format zip -cf z.zip -C d1 a -C ../d2 a/b -C ../d1 c ) >/dev/null 2>&1 || true
  zf_rc=0; "$ST" -x -f "$ZF/z.zip" -C "$ZF/out" >"$ZF/x.out" 2>&1 || zf_rc=$?
  eq "ZIP extraction: the member after an unwritable one still lands" "C" "$(cat "$ZF/out/c" 2>/dev/null)"
  # 資料本身：擋住 a/b 的檔案 a 必須原樣留下。2026-10-07 在 Windows 上它被換成目錄、內容
  # 遺失，而其他三條斷言只看 c、離開碼與 stderr，沒有一條會直接指出資料不見了。
  # The data itself: the file `a` that blocks `a/b` must survive unchanged. On Windows on
  # 2026-10-07 it became a directory and its content was lost, and none of the other three
  # checks looks at it directly.
  eq "ZIP extraction: the earlier file in the way is not replaced" "A" \
     "$( [ -f "$ZF/out/a" ] && cat "$ZF/out/a" 2>/dev/null || print -r -- '(not a file)' )"
  # The policy changed on 2026-10-08: a skipped member makes -x exit non-zero by default
  # (--strict), and --no-strict keeps the earlier exit 0. The skip itself, and every other
  # member landing, are unchanged -- the checks around this one still hold.
  # 政策於 2026-10-08 改變：略過成員時 -x 預設以非 0 結束（--strict），--no-strict 維持原本的 0。
  # 略過本身、以及其他成員照常落地都沒有變——前後各項檢查依然成立。
  eq "ZIP extraction: a skipped member fails the run under the strict default" "1" "$zf_rc"
  zf_rc2=0; "$ST" -x --no-strict -f "$ZF/z.zip" -C "$ZF/out2" >/dev/null 2>&1 || zf_rc2=$?
  eq "ZIP extraction: with --no-strict a skipped member does not fail the run" "0" "$zf_rc2"
  case $(cat "$ZF/x.out") in
    *"a/b"*) ok "ZIP extraction: the skipped member is named on stderr" ;;
    *) bad "ZIP extraction: the skipped member is named on stderr" ;;
  esac
else
  echo "SKIP: ZIP extraction skip test (no bsdtar here to build the fixture)"
fi

# ---- ZIP extraction: a file already on disk where a directory is needed ----
# 上一區擋路的檔案是同一個封存稍早寫出的；這一區是解出前就在磁碟上的。POSIX 上 libarchive
# 兩者都拒絕（逐層 lstat 得到 ENOTDIR），Windows 上 2026-10-07 之前兩者都被無聲換成目錄。
# 2026-10-07 決定 ZIP 路徑在各平台一致：拒絕，不取代。注意這與 swift_tar 自己的 tar 解出器
# 不同——後者會把既有的擋路檔案換成目錄（見「a file where a directory is wanted」那幾條）。
# 測資由 swift_tar 自己做出，不需要 bsdtar，所以每個平台都會跑。
# The previous block's blocker was written earlier by the same archive; this one was on
# disk before the run. POSIX libarchive refuses both (lstat gives ENOTDIR); on Windows both
# were silently replaced until 2026-10-07. Decided then: the ZIP path refuses on every
# platform. Unlike swift_tar's own tar extractor, which replaces a pre-existing blocker.
# The fixture is made by swift_tar itself, so this runs everywhere.
#
# 只有「位於檔案之下」的成員會被拒絕。若封存帶有目錄項目 `a/`，那一項就是 `a` 本身，
# libarchive 的預設覆寫會把檔案換成目錄（bsdtar 與 tar 解出器亦同）。所以測資刻意以
# `a/b` 這個檔案操作元建立，不帶 `a/` 項目；第二組則帶 `a/`，確認 Windows 沒有擋過頭——
# 第一版修正就連 `a/` 項目也拒絕了，與其他平台不一致。2026-10-07 於 WSL 實測兩種情形。
# Only a member *below* a file is refused. A directory entry `a/` is `a` itself, and
# libarchive's default overwrite replaces the file with a directory (as bsdtar and the
# tar extractor do). So the first fixture is built from the file operand `a/b`, with no
# `a/` entry; the second carries `a/`, checking Windows does not over-refuse -- the first
# version of the fix refused that entry as well. Both measured on WSL on 2026-10-07.
ZE="$TMP/zipexisting"; rm -rf "$ZE"; mkdir -p "$ZE/src/a" "$ZE/out" "$ZE/out2"
print -r -- B > "$ZE/src/a/b"
( cd "$ZE/src" && "$ST" -c --zip -f "$ZE/nodir.zip" a/b ) >/dev/null 2>&1 || true
( cd "$ZE/src" && "$ST" -c --zip -f "$ZE/withdir.zip" a ) >/dev/null 2>&1 || true
print -r -- KEEP > "$ZE/out/a"
ze_rc=0; "$ST" -x -f "$ZE/nodir.zip" -C "$ZE/out" >"$ZE/x.out" 2>&1 || ze_rc=$?
eq "ZIP extraction: a file already on disk in the way is not replaced" "KEEP" \
   "$( [ -f "$ZE/out/a" ] && cat "$ZE/out/a" 2>/dev/null || print -r -- '(not a file)' )"
# Strict by default since 2026-10-08; see the block above. / 自 2026-10-08 起預設嚴格；見上一區。
eq "ZIP extraction: a pre-existing blocker fails the run under the strict default" "1" "$ze_rc"
case $(cat "$ZE/x.out") in
  *"a/b"*) ok "ZIP extraction: the member blocked by a pre-existing file is named on stderr" ;;
  *) bad "ZIP extraction: the member blocked by a pre-existing file is named on stderr" ;;
esac
print -r -- OLD > "$ZE/out2/a"
"$ST" -x -f "$ZE/withdir.zip" -C "$ZE/out2" >/dev/null 2>&1 || true
eq "ZIP extraction: an explicit 'a/' entry replaces a file 'a', as on every platform" "B" \
   "$(cat "$ZE/out2/a/b" 2>/dev/null)"

# ---- a pax record whose length field is too small does not crash ----
# A length smaller than its own digits plus the space made the record slice upside down,
# and -t / -x ended with SIGTRAP (rc=133) and no message; the system bsdtar reports the
# record as malformed and carries on. The same parse exists in scanTarEntries (-r/-u) and
# runDelete and got the same guard. The fixture is a pax archive from the reference tar
# with its first record's length field replaced by "1" and spaces. (2026-09-27 review.)
# 長度小於自身位數加空白時，記錄的切片會上下顛倒，-t／-x 以 SIGTRAP（rc=133）結束且沒有
# 訊息；系統 bsdtar 則回報該記錄格式錯誤並繼續。同樣的解析也在 scanTarEntries（-r/-u）與
# runDelete，已加上同一個守門。測資是參照 tar 寫出的 pax 封存，把第一筆記錄的長度欄位改成
# "1" 加空白。（2026-09-27 審查）
PX="$TMP/paxlen"; rm -rf "$PX"; mkdir -p "$PX/src"; print -r -- n > "$PX/src/n.txt"
( cd "$PX" && COPYFILE_DISABLE=1 "$SYS_TAR" --format pax -cf pax.tar -C src n.txt ) >/dev/null 2>&1 || true
px_hit=$(grep -abo '[0-9][0-9]* [A-Za-z.]*=' "$PX/pax.tar" 2>/dev/null | head -1 || true)
if [ -n "$px_hit" ]; then
  px_off=${px_hit%%:*}; px_digits=${${px_hit#*:}%% *}
  printf '1%*s' $(( ${#px_digits} - 1 )) '' | dd of="$PX/pax.tar" bs=1 seek="$px_off" conv=notrunc 2>/dev/null
  px_rc=0; px_list=$("$ST" -t -f "$PX/pax.tar" 2>/dev/null) || px_rc=$?
  eq "a too-small pax record length: -t is not killed by a signal" "yes" "$( (( px_rc < 128 )) && echo yes || echo "no (rc=$px_rc)" )"
  eq "a too-small pax record length: the member is still listed" "n.txt" "$(print -r -- "$px_list" | tr -d '\r')"
  px_rc=0; mkdir -p "$PX/out"; "$ST" -x -f "$PX/pax.tar" -C "$PX/out" >/dev/null 2>&1 || px_rc=$?
  eq "a too-small pax record length: -x is not killed by a signal" "yes" "$( (( px_rc < 128 )) && echo yes || echo "no (rc=$px_rc)" )"
  # The other two parsers: -u reads the archive through scanTarEntries, --delete through
  # runDelete. Each on its own copy, since both rewrite the file.
  # 另外兩處解析：-u 經由 scanTarEntries 讀取封存，--delete 經由 runDelete。各用一份副本，
  # 因為兩者都會改寫檔案。
  cp "$PX/pax.tar" "$PX/u.tar"; cp "$PX/pax.tar" "$PX/d.tar"
  px_rc=0; ( cd "$PX" && "$ST" -u -f u.tar -C src n.txt ) >/dev/null 2>&1 || px_rc=$?
  eq "a too-small pax record length: -u is not killed by a signal" "yes" "$( (( px_rc < 128 )) && echo yes || echo "no (rc=$px_rc)" )"
  px_rc=0; "$ST" --delete -f "$PX/d.tar" n.txt >/dev/null 2>&1 || px_rc=$?
  eq "a too-small pax record length: --delete is not killed by a signal" "yes" "$( (( px_rc < 128 )) && echo yes || echo "no (rc=$px_rc)" )"
else
  echo "SKIP: pax record length test (the reference tar wrote no pax record to alter)"
fi

# ---- -c --zip leaves the source tree's timestamps alone ----
# Creating a ZIP changed the mtime of every directory it walked to "now". Found
# 2026-09-27 while fixing the `./` block's -u checks, which it made re-add directories.
# Bisected with a probe that only walks (no archive written) against the vendored
# libarchive: libarchive's default disk-read flag ARCHIVE_READDISK_MAC_COPYFILE causes it,
# and nothing else does. The tar path never had it. Compared with -nt against a reference
# file given the same timestamp, so no platform-specific stat format is needed.
# 建立 ZIP 會把它走訪的每個目錄的 mtime 改成「現在」。2026-09-27 修 `./` 區塊的 -u 檢查時
# 發現，它讓那裡重新加入目錄。以一個只走訪、不寫封存的探針對內附的 libarchive 二分：成因是
# libarchive 預設的讀取旗標 ARCHIVE_READDISK_MAC_COPYFILE，別無其他。tar 路徑從未有此問題。
# 以 -nt 與一個設成相同時間的參考檔比較，因此不需要各平台不同的 stat 格式。
ZM="$TMP/zipmtime"; rm -rf "$ZM"; mkdir -p "$ZM/src/sub"
print -r -- a > "$ZM/src/a.txt"; print -r -- b > "$ZM/src/sub/b.txt"; print -r -- r > "$ZM/ref"
touch -t 202601011200.00 "$ZM/src/a.txt" "$ZM/src/sub/b.txt" "$ZM/src/sub" "$ZM/src" "$ZM/ref"
( cd "$ZM" && "$ST" -c --zip -f z.zip -C src . ) >/dev/null 2>&1 || true
zm_touched=""
for d in "$ZM/src" "$ZM/src/sub"; do [[ $d -nt "$ZM/ref" ]] && zm_touched+="${d#$ZM/} "; done
eq "-c --zip does not change the mtime of the directories it reads" "" "$zm_touched"

# ---- sub-second mtime is stored, as bsdtar stores it ----
# swift_tar kept whole seconds only, so `bsdtar -u` over a swift_tar archive re-added
# every file whose mtime had a fraction -- on macOS 27.2 bsdtar's own archives carry the
# fraction for every file. Decided 2026-09-27 to follow bsdtar: a pax `mtime=` record with
# nine digits of nanoseconds whenever the fraction is non-zero, and nothing extra when it
# is zero. Asserted on what is written (a known fraction set with touch -d) rather than on
# a reference tar's -u, whose idempotence differs between versions.
# swift_tar 原本只存整秒，所以對 swift_tar 封存執行 `bsdtar -u`，凡 mtime 帶小數的檔案都會被
# 重新加入——而 macOS 27.2 上 bsdtar 自己的封存每個檔案都帶小數。2026-09-27 決定跟隨
# bsdtar：小數不為零時寫一筆九位奈秒的 pax `mtime=` 記錄，為零時不多寫任何東西。斷言的是
# 寫出的內容（以 touch -d 設定已知的小數），而不是參照 tar 的 -u——後者的冪等性因版本而異。
SUB="$TMP/subsec"; rm -rf "$SUB"; mkdir -p "$SUB/src"
print -r -- frac  > "$SUB/src/frac.txt"
print -r -- whole > "$SUB/src/whole.txt"
# `|| true` so a touch without -d support fails this block's first check, loudly (its
# error is not hidden), rather than ending the whole suite under `set -e`.
# 加 `|| true`：不支援 -d 的 touch 會讓本區第一條檢查失敗（錯誤訊息照常印出），而不是在
# `set -e` 之下結束整個套件。
touch -d '2026-01-01T12:00:00.123456789' "$SUB/src/frac.txt" || true
touch -t 202601011200.00 "$SUB/src/whole.txt"
# The fraction asserted is the one the file actually has, read back, rather than the one
# asked for. BusyBox touch rejects a fractional -d ("invalid date"), which left the file at
# its creation time and failed the check below on the Buildroot guest with nothing wrong in
# swift_tar (2026-10-12). A creation time carries a fraction of its own, and that serves
# as well: what is under test is that nine digits reach the archive, not which nine.
# 斷言的小數是檔案實際帶的那一個（讀回來），而不是要求設定的那一個。BusyBox 的 touch 不接受
# 帶小數的 -d（「invalid date」），檔案於是停在建立時間，使下方檢查在 Buildroot guest 上失敗，
# 而 swift_tar 並無問題（2026-10-12）。建立時間自己就帶小數，同樣可用：受測的是九位數有沒有
# 進到封存，不是哪九位。
zmodload zsh/stat
sub_ns=$(zstat -L -F '%N' +mtime "$SUB/src/frac.txt" 2>/dev/null || true)
"$ST" -c -f "$SUB/frac.tar"  -C "$SUB/src" frac.txt  >/dev/null 2>&1 || true
"$ST" -c -f "$SUB/whole.tar" -C "$SUB/src" whole.txt >/dev/null 2>&1 || true
if [[ $sub_ns != <-> || $sub_ns == 000000000 ]]; then
  echo "SKIP: sub-second mtime stored (no file with a fractional mtime could be made here; got '$sub_ns')"
else
  eq "sub-second mtime: stored as a pax record with nine digits of nanoseconds ($sub_ns)" "1" \
     "$(grep -a -c "mtime=[0-9]*\.$sub_ns" "$SUB/frac.tar" 2>/dev/null || true)"
fi
eq "whole-second mtime: no pax mtime record, so no extra header" "0" \
   "$(grep -a -c 'mtime=' "$SUB/whole.tar" 2>/dev/null || true)"
( cd "$SUB" && "$SYS_TAR" -u -f frac.tar -C src frac.txt ) >/dev/null 2>&1 || true
eq "sub-second mtime: the reference tar's -u does not re-add the file" "1" \
   "$("$SYS_TAR" -t -f "$SUB/frac.tar" 2>/dev/null | tr -d '\r' | grep -c '^frac.txt$' || true)"

# ---- extraction restores the sub-second mtime too ----
# The reader kept only whole seconds of a pax `mtime=` record, so everything came back at
# .000000000 even from archives that carry the fraction -- swift_tar's own since 46fc9b8,
# and bsdtar's. Decided 2026-09-27 that it needs a fix. Each kind of entry sets its time
# through a different path, so each is checked: a small file (write pool, futimens), a
# file over the 4 MiB pool limit (inline), a directory (set last), a symlink (the link
# itself) and a FIFO. Files, directory and FIFO are compared with -nt both ways against a
# reference touched to the same instant -- zsh's -nt resolves one nanosecond -- and the
# symlink with stat, since -nt follows links.
# 讀取端只保留 pax `mtime=` 記錄的整秒，所以即使封存帶有小數——swift_tar 自 46fc9b8 起自己
# 寫的、以及 bsdtar 寫的——解出後一律是 .000000000。2026-09-27 決定要修。不同種類的項目走
# 不同的設定路徑，所以逐一檢查：小檔（寫入池，futimens）、超過 4 MiB 門檻的檔案（inline）、
# 目錄（最後才設定）、symlink（連結本身）與 FIFO。檔案、目錄與 FIFO 以 -nt 雙向與設成同一
# 時刻的參考檔比較——zsh 的 -nt 分辨得出 1 ns——symlink 則用 stat，因為 -nt 會跟隨連結。
NS="$TMP/nsx"; rm -rf "$NS"; mkdir -p "$NS/src/d" "$NS/out"
ns_t='2026-01-01T12:00:00.123456789'
print -r -- small > "$NS/src/small.txt"
head -c $(( (4 << 20) + 1 )) /dev/zero > "$NS/src/big.bin"
print -r -- inner > "$NS/src/d/inner.txt"
ln -s small.txt "$NS/src/link" 2>/dev/null || true
(( ! IS_WIN )) && command -v mkfifo >/dev/null 2>&1 && mkfifo "$NS/src/fifo" 2>/dev/null || true
print -r -- ref > "$NS/ref"
# `|| true`: a touch without -d, or without -h for the link, fails the checks below with
# its own message visible, rather than ending the suite under `set -e`.
# `|| true`：不支援 -d、或對連結不支援 -h 的 touch，會讓下方檢查失敗並印出自己的訊息，而不是
# 在 `set -e` 之下結束整個套件。
touch -d "$ns_t" "$NS/src/small.txt" "$NS/src/big.bin" "$NS/src/d/inner.txt" "$NS/ref" || true
[ -p "$NS/src/fifo" ] && { touch -d "$ns_t" "$NS/src/fifo" || true; }
[ -L "$NS/src/link" ] && { touch -h -d "$ns_t" "$NS/src/link" || true; }
touch -d "$ns_t" "$NS/src/d" || true
# Where touch takes no fractional -d (BusyBox: "invalid date"), every entry is still at its
# own creation time and none equals the reference, so the checks below failed on the
# Buildroot guest for the fixture's sake (2026-10-12). Copy the reference file's time onto
# each entry instead: `-r` needs no date parsing, and a creation time has a fraction.
# touch 不接受帶小數的 -d 時（BusyBox：「invalid date」），每個項目都還停在各自的建立時間，
# 沒有一個等於參考檔，於是下方檢查在 Buildroot guest 上因測資而失敗（2026-10-12）。改把
# 參考檔的時間複製到每個項目上：`-r` 不必解析日期，而建立時間本身帶小數。
zmodload zsh/stat
if [[ "$(zstat -L -F '%s.%N' +mtime "$NS/src/small.txt")" != "$(zstat -L -F '%s.%N' +mtime "$NS/ref")" ]]; then
  touch -r "$NS/ref" "$NS/src/small.txt" "$NS/src/big.bin" "$NS/src/d/inner.txt" || true
  [ -p "$NS/src/fifo" ] && { touch -r "$NS/ref" "$NS/src/fifo" || true; }
  [ -L "$NS/src/link" ] && { touch -h -r "$NS/ref" "$NS/src/link" || true; }
  touch -r "$NS/ref" "$NS/src/d" || true
fi
( cd "$NS" && "$ST" -c -f ns.tar -C src . ) >/dev/null 2>&1 || true
"$ST" -x -f "$NS/ns.tar" -C "$NS/out" >/dev/null 2>&1 || true
# Times are read with zsh's own zstat, one syntax on every platform, rather than the
# external stat whose options differ between GNU and BSD. `zstat -L` reads the entry
# itself, so a symlink reports its own time, not its target's; `%s.%N` is seconds and
# nine digits of nanoseconds. Each extracted entry is compared with the reference file
# touched to the same instant, so a failure prints both values.
#
# An earlier version of this block called the external stat through GNU/BSD fallbacks.
# This file loads zsh/stat further up, which makes a bare `stat` the zsh builtin; it
# understood neither external form, printed nothing, and the symlink check compared "" with
# "" and passed against a binary that restored .000000000 -- caught because it passed before
# the fix as well as after. An empty reference value still fails outright here, so that
# shape cannot come back.
#
# 時間以 zsh 自己的 zstat 讀取，每個平台同一套語法，而不是選項在 GNU 與 BSD 之間不同的外部
# stat。`zstat -L` 讀項目本身，所以 symlink 回報的是它自己的時間而非目標的；`%s.%N` 是秒數
# 加九位奈秒。每個解出的項目都與設成同一時刻的參考檔比較，失敗時會印出兩邊的值。
#
# 本區較早的版本以 GNU／BSD 兩種寫法呼叫外部 stat。本檔稍早已載入 zsh/stat，使得單獨寫
# `stat` 時呼叫的是 zsh 內建版本；它兩種外部寫法都不認得、什麼也不印，於是 symlink 那條
# 比較的是 "" 與 ""，對一個只還原到 .000000000 的執行檔也通過了——之所以被發現，是因為它在
# 修正前後都通過。這裡參考值為空時仍直接判為失敗，那種形狀不會再出現。
zmodload zsh/stat
ns_of() { zstat -L -F '%s.%N' +mtime "$1" 2>/dev/null || print -r -- absent; }
ns_ref=$(ns_of "$NS/ref")
if [[ $ns_ref != <->.<-> ]]; then
  bad "sub-second mtime restored: could not read the reference time (got '$ns_ref')"
else
  eq "sub-second mtime restored: small file (write pool)" "$ns_ref" "$(ns_of "$NS/out/small.txt")"
  eq "sub-second mtime restored: file over the pool limit (inline)" "$ns_ref" "$(ns_of "$NS/out/big.bin")"
  eq "sub-second mtime restored: directory" "$ns_ref" "$(ns_of "$NS/out/d")"
  if [ -p "$NS/src/fifo" ]; then
    eq "sub-second mtime restored: FIFO" "$ns_ref" "$(ns_of "$NS/out/fifo")"
  fi
  if [ -L "$NS/src/link" ]; then
    eq "sub-second mtime restored: symlink (the link itself)" "$ns_ref" "$(ns_of "$NS/out/link")"
  fi
fi

# `-test` used to leave its working directory behind on every run: the clean-up was a
# `defer`, and the function ends through exit(), which never returns. Found on 2026-10-13
# with fourteen of them in the temp directory. `-test` prints the directory it works in,
# and that exact path is what is checked, so another `-test` running at the same moment
# cannot change the answer. Setting TMPDIR and listing it would not do: on macOS the
# directory does not follow TMPDIR, and a check written that way passed against the
# binary that still had the defect. An unreadable path fails outright.
#
# `-test` 原本每跑一次就留下它的工作目錄：清理寫在 `defer` 裡，而函式以 exit() 結束，不會
# 返回。2026-10-13 發現時暫存目錄裡已有 14 個。`-test` 會印出它的工作目錄，這裡檢查的就是
# 那個確切的路徑，所以同時在別處執行的 `-test` 不會改變結果。設定 TMPDIR 再列出內容是行不通
# 的：macOS 上那個目錄不跟著 TMPDIR 走，那樣寫的檢查對仍有缺陷的執行檔也通過了。讀不到路徑
# 時直接判為失敗。
stt_rc=0; stt_out=$("$ST" -test 2>&1) || stt_rc=$?
stt_dir=${${(M)${(f)stt_out}:#\[swift_tar -test\] working directory: *}#*directory: }
stt_dir=${stt_dir%$'\r'}
eq "-test exits 0" 0 "$stt_rc"
if [[ -z $stt_dir ]]; then
  bad "-test removes its working directory: could not read the path from its output (it ended with: ${${(f)stt_out}[-1]})"
elif [[ -e $stt_dir ]]; then
  bad "-test removes its working directory ($stt_dir is still there)"; rm -rf "$stt_dir"
else
  ok "-test removes its working directory"
fi

# The gzip member header carries an OS byte at offset 9, and zlib fills it in from the
# build host: 19 on macOS, 3 on Linux, 10 on Windows. So the same tree packed with --gzip
# gave a different file on each platform, while tar, zstd and LZFSE output was identical
# (measured on 2026-10-13 with a 1.4 GB tree, macOS against Linux). It is now 3 everywhere,
# which is what libarchive's own gzip filter writes. On Linux this check passes before the
# fix as well as after; macOS and Windows are where it fails against the old binary.
#
# gzip 成員檔頭在位移 9 有一個 OS 位元組，zlib 依建置主機填入：macOS 為 19、Linux 為 3、
# Windows 為 10。於是同一棵樹以 --gzip 打包，在每個平台得到不同的檔案，而 tar、zstd、
# LZFSE 的輸出是相同的（2026-10-13 以 1.4 GB 的樹實測，macOS 對 Linux）。現在一律為 3，
# 也就是 libarchive 自己的 gzip filter 寫入的值。在 Linux 上這項檢查修正前後都會通過；
# 對舊執行檔會失敗的是 macOS 與 Windows。
GZO="$TMP/gz-os"; mkdir -p "$GZO/src"; print -r -- "os byte" > "$GZO/src/a.txt"
"$ST" -c --gzip -f "$GZO/a.tar.gz" -C "$GZO" src >/dev/null 2>&1 || true
eq "--gzip: the member header's OS byte is 3 on every platform" "03" \
   "$(od -An -tx1 -j9 -N1 "$GZO/a.tar.gz" 2>/dev/null | tr -d ' \n')"

echo "-----------------------------------------"
echo "PASS: $pass  FAIL: $fail"
[ "$fail" -eq 0 ]
