#!/usr/bin/env zsh
# test_unreadable.zsh -- an unreadable directory or file is reported, left out, and exits 1.
# test_unreadable.zsh -- 讀不到的目錄或檔案會被回報、略過，並以 1 結束。
#
#   ./test/test_unreadable.zsh                          # release/swift_tar[.exe]
#   ST=/path/to/swift_tar ./test/test_unreadable.zsh    # a specific binary
#
# Until 2026-10-22 a `chmod 000` directory read as empty: its header went in, its contents
# vanished, nothing was printed and the exit status was 0. An unreadable file threw after its
# header was written and left a truncated archive. Now both are reported, left out, the rest is
# archived, and the run exits 1 -- what bsdtar does ("Couldn't visit directory: Permission
# denied", "Error exit delayed from previous errors"). Checked for -c, -cz, -r and -u. On POSIX it
# needs a non-root user, since root reads mode-000 entries. On Windows chmod denies nothing, so
# icacls denies "read data / list directory" instead (2026-12-22; skipped there until then).
# 2026-10-22 之前，`chmod 000` 的目錄被當成空的：標頭寫進去，內容消失，沒有任何訊息，結束碼 0。
# 讀不到的檔案在標頭寫出之後才擲出，留下一份不完整的封存。現在兩者都會被回報、略過，其餘照常
# 封存，並以 1 結束——與 bsdtar 相同。涵蓋 -c、-cz、-r、-u。POSIX 上需以非 root 執行，因為 root 讀得到
# 000 的項目。Windows 上 chmod 拒絕不了任何存取，改以 icacls 拒絕「讀取資料／列出目錄」（2026-12-22；
# 在那之前 Windows 上略過）。
set -euo pipefail

script_path="${0:A}"
if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,6p' "$script_path" | sed 's/^# \{0,1\}//'
  exit 0
fi
ROOT="${script_path:h:h}"
IS_WIN=0 EXE=""
case "$(uname -s)" in MSYS*|MINGW*|CYGWIN*) IS_WIN=1 EXE=.exe ;; esac
if [ "$IS_WIN" = 0 ] && [ "$(id -u)" = 0 ]; then
  echo "SKIP: root reads mode-000 entries / root 讀得到 000 的項目"
  exit 0
fi
ST="${ST:-$ROOT/release/swift_tar$EXE}"
[ -x "$ST" ] || { echo "error: build first — missing $ST" >&2; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass + 1)); }
bad() { echo "FAIL: $1"; fail=$((fail + 1)); }

TMP="$(mktemp -d)"
# Restore permissions first, or rm cannot clear the locked directory.
# 先恢復權限，否則 rm 清不掉被鎖住的目錄。
cleanup() {
  if [ "$IS_WIN" = 1 ]; then unlock; else chmod -R u+rwx "$TMP" 2>/dev/null; fi
  cd /
  rm -rf "$TMP"
}
cd "$TMP"

# On Windows an elevated shell gets past a deny: MSYS turns SeBackupPrivilege on in every process
# it starts for an administrator (the GitHub runner is one), and a directory listing or an open
# with FILE_FLAG_BACKUP_SEMANTICS then ignores the ACL. nobackup.exe removes that privilege from
# its own token and runs the command, so swift_tar meets the deny as an ordinary user does.
# Windows 上提升權限的 shell 會越過拒絕：MSYS 會替管理員（GitHub runner 即是）啟動的每個行程開啟
# SeBackupPrivilege，此時列目錄、或以 FILE_FLAG_BACKUP_SEMANTICS 開檔都不理會 ACL。nobackup.exe
# 從自己的 token 移除該權限再執行命令，讓 swift_tar 像一般使用者那樣遇到拒絕。
RUN=()
if [ "$IS_WIN" = 1 ] && MSYS2_ARG_CONV_EXCL='*' /c/Windows/System32/whoami.exe /groups | grep -qF 'S-1-16-12288'; then
  cat > nobackup.c <<'EOF'
#include <windows.h>
#include <stdio.h>
int main(void) {
    wchar_t *cmd = GetCommandLineW();
    HANDLE token;
    TOKEN_PRIVILEGES tp;
    STARTUPINFOW si;
    PROCESS_INFORMATION pi;
    DWORD rc = 1;

    /* The rest of our own command line is the command to run, quoted as it came. */
    if (*cmd == L'"') { ++cmd; while (*cmd && *cmd != L'"') ++cmd; if (*cmd) ++cmd; }
    else while (*cmd && *cmd != L' ' && *cmd != L'\t') ++cmd;
    while (*cmd == L' ' || *cmd == L'\t') ++cmd;

    tp.PrivilegeCount = 1;
    tp.Privileges[0].Attributes = SE_PRIVILEGE_REMOVED;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_ADJUST_PRIVILEGES | TOKEN_QUERY, &token) ||
        !LookupPrivilegeValueW(NULL, L"SeBackupPrivilege", &tp.Privileges[0].Luid) ||
        !AdjustTokenPrivileges(token, FALSE, &tp, 0, NULL, NULL) || GetLastError() != ERROR_SUCCESS) {
        fprintf(stderr, "nobackup: cannot remove SeBackupPrivilege: %lu\n", GetLastError());
        return 97;
    }
    ZeroMemory(&si, sizeof(si));
    si.cb = sizeof(si);
    si.dwFlags = STARTF_USESTDHANDLES;
    si.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
    si.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE);
    si.hStdError = GetStdHandle(STD_ERROR_HANDLE);
    if (!CreateProcessW(NULL, cmd, NULL, NULL, TRUE, 0, NULL, NULL, &si, &pi)) {
        fprintf(stderr, "nobackup: cannot start the command: %lu\n", GetLastError());
        return 98;
    }
    WaitForSingleObject(pi.hProcess, INFINITE);
    GetExitCodeProcess(pi.hProcess, &rc);
    return (int)rc;
}
EOF
  if ! command -v clang >/dev/null 2>&1; then
    cd /; rm -rf "$TMP"
    echo "SKIP: elevated, and no clang to build the wrapper that drops SeBackupPrivilege / 已提升權限，且沒有 clang 可建置移除 SeBackupPrivilege 的包裝程式"
    exit 0
  fi
  clang -O2 -o nobackup.exe nobackup.c -ladvapi32
  RUN=("$TMP/nobackup.exe")
fi
st() { "${RUN[@]}" "$ST" "$@"; }

mkdir -p src/locked src/ok
echo a > src/ok/a.txt
echo b > src/locked/b.txt
echo c > src/ok/c.txt
echo h > src/ok/h1
ln src/ok/h1 src/ok/h2
# (RD) is "read data" on a file and "list directory" on a directory, and leaves the attributes
# readable, as mode 000 does. Conversion off: /deny would be rewritten as a path otherwise.
# (RD) 對檔案是「讀取資料」、對目錄是「列出目錄」，屬性仍讀得到，與模式 000 相同。關閉轉換：否則
# /deny 會被改寫成路徑。
acl() { MSYS2_ARG_CONV_EXCL='*' icacls "$(cygpath -w "$1")" "${@:2}" >/dev/null; }
deny()  { local p; for p in "$@"; do acl "$p" /deny "${USERNAME}:(RD)"; done; }
allow() { local p; for p in "$@"; do acl "$p" /remove:d "$USERNAME"; done; }
lock_dir() { if [ "$IS_WIN" = 1 ]; then deny src/locked; else chmod 000 src/locked; fi; }
lock()   {
  lock_dir
  if [ "$IS_WIN" = 1 ]; then deny src/ok/c.txt src/ok/h1; else chmod 000 src/ok/c.txt src/ok/h1; fi
}
unlock() {
  if [ "$IS_WIN" = 1 ]; then allow src/locked src/ok/c.txt src/ok/h1
  else chmod 755 src/locked; chmod 644 src/ok/c.txt src/ok/h1; fi
}
trap cleanup EXIT

# Members, one per line, sorted -- as far as the listing gets. Whether it gets to the end is
# its own check below, so a truncated archive fails that case and does not end the run.
# 成員，一行一個，已排序——列到哪裡就到哪裡。能否列到結尾是下方另一項檢查，所以不完整的封存
# 只讓那一項失敗，不會中途結束整支測試。
members() {
  local rc=0
  st -tf "$1" > "$TMP/list" 2>/dev/null || rc=$?
  LC_ALL=C sort "$TMP/list"
}
EXPECTED=$'src/\nsrc/locked/\nsrc/ok/\nsrc/ok/a.txt'
# The tar path on Windows stops one step earlier. Foundation's attributesOfItem opens the entry
# for reading, so both are refused there and reported "Cannot stat", and the directory's own
# header is left out along with its contents. Nothing is silent and the run still exits 1. --zip
# reads the attributes through libarchive, which does not need read access, and matches POSIX.
# Windows 的 tar 路徑早一步停下：Foundation 的 attributesOfItem 會以讀取方式開啟該項目，所以兩者都在
# 那裡被拒絕，回報為「Cannot stat」，而目錄自身的標頭也隨內容一起不收入。沒有任何靜默，仍以 1 結束。
# --zip 經由 libarchive 讀屬性，不需要讀取權，所以與 POSIX 相同。
if [ "$IS_WIN" = 1 ]; then
  DIR_MSG='src/locked: Cannot stat' FILE_MSG='src/ok/c.txt: Cannot stat'
  LOCKED=""
else
  DIR_MSG='src/locked/: cannot read directory' FILE_MSG='src/ok/c.txt: cannot open'
  LOCKED=$'src/locked/\n'
fi
EXPECTED_TAR=$'src/\n'"$LOCKED"$'src/ok/\nsrc/ok/a.txt'

# check <label> <rc> <archive> <stderr file> / 檢查一次執行的結果
check() {
  local label=$1 rc=$2 archive=$3 err=$4 got
  if [ "$rc" = 1 ]; then ok "$label: exit 1"; else bad "$label: exit 1 (got $rc)"; fi
  if grep -qF "$DIR_MSG" "$err"; then ok "$label: reports the directory"
  else bad "$label: reports the directory ($(head -1 "$err"))"; fi
  if grep -qF "$FILE_MSG" "$err"; then ok "$label: reports the file"
  else bad "$label: reports the file ($(head -1 "$err"))"; fi
  # Readable to the end -- no truncation -- and holding exactly the readable members. h2 is
  # absent too: a hardlink to a file left out would point at nothing.
  # 讀得到結尾——沒有截斷——而且剛好含讀得到的成員。h2 也不在：指向被略過檔案的硬連結會指向空無。
  if st -tf "$archive" >/dev/null 2>&1; then ok "$label: archive reads to the end"
  else bad "$label: archive reads to the end"; fi
  got=$(members "$archive")
  if [ "$got" = "$EXPECTED_TAR" ]; then ok "$label: holds the readable members only"
  else bad "$label: holds the readable members only (got: ${got//$'\n'/ })"; fi
}

lock
rc=0; st -cf c.tar src 2>c.err || rc=$?
check "-c" "$rc" c.tar c.err

rc=0; st -czf cz.tgz src 2>cz.err || rc=$?
check "-cz" "$rc" cz.tgz cz.err

# -r onto an archive that already holds a.txt, then -u onto that: each adds nothing new, and
# each must still report and exit 1. / -r 加到已含 a.txt 的封存上，再對它 -u：兩者都不會加入
# 新東西，但都仍須回報並以 1 結束。
unlock; st -cf r.tar src/ok/a.txt; lock
rc=0; st -rf r.tar src 2>r.err || rc=$?
if [ "$rc" = 1 ] && grep -qF "$DIR_MSG" r.err; then ok "-r: reports and exits 1"
else bad "-r: reports and exits 1 (got rc $rc)"; fi
if st -tf r.tar >/dev/null 2>&1; then ok "-r: archive reads to the end"; else bad "-r: archive reads to the end"; fi
rc=0; st -uf r.tar src 2>u.err || rc=$?
if [ "$rc" = 1 ] && grep -qF "$FILE_MSG" u.err; then ok "-u: reports and exits 1"
else bad "-u: reports and exits 1 (got rc $rc)"; fi

# --zip goes through libarchive (libarchive_zip_bridge.c), not TarWriter, so it is checked on
# its own, in each of its three paths: sorted with worker threads, --zip-unsorted, and -n 1
# (one thread, which is also how Windows always writes). Until 2026-10-22 it stopped at the
# first unreadable entry and left an empty ZIP. The unsorted walk reports the file in
# libarchive's words (`Can't open 'c.txt'`), so the file is matched by its base name.
# --zip 走的是 libarchive（libarchive_zip_bridge.c）而不是 TarWriter，所以分開檢查，三條路徑
# 各一次：排序加工作執行緒、--zip-unsorted、-n 1（單執行緒，Windows 一向如此寫出）。2026-10-22
# 之前，它在第一個讀不到的項目就停下，留下空的 ZIP。unsorted 走訪以 libarchive 的措辭回報該檔
# （`Can't open 'c.txt'`），所以只比對檔名。
for v in "" "--zip-unsorted" "-n 1"; do
  label="--zip${v:+ $v}"
  rm -f z.zip
  rc=0; st -cf z.zip --zip ${=v} src 2>z.err || rc=$?
  got=$(members z.zip)
  if [ "$rc" = 1 ]; then ok "$label: exit 1"; else bad "$label: exit 1 (got $rc)"; fi
  if grep -q "src/locked: Couldn't visit directory" z.err && grep -q 'c\.txt' z.err; then
    ok "$label: reports the directory and the file"
  else bad "$label: reports the directory and the file ($(tr '\n' ' ' < z.err))"; fi
  if st -tf z.zip >/dev/null 2>&1 && [ "$got" = "$EXPECTED" ]; then
    ok "$label: a complete ZIP holding the readable members only"
  else bad "$label: a complete ZIP holding the readable members only (got: ${got//$'\n'/ })"; fi
done

# An unreadable file named as the operand: an empty but valid archive, exit 1.
# 以讀不到的檔案當操作元：一份空但有效的封存，以 1 結束。
rc=0; st -cf one.tar src/ok/c.txt 2>one.err || rc=$?
if [ "$rc" = 1 ] && st -tf one.tar >/dev/null 2>&1 && [ -z "$(members one.tar)" ]; then
  ok "unreadable operand: empty valid archive, exit 1"
else bad "unreadable operand: empty valid archive, exit 1 (rc $rc, members: $(members one.tar))"; fi

# The case as reported: only a directory is unreadable. Before the fix this one exited 0 with
# no message -- the cases above exited 1 only because the unreadable file aborted the run.
# 使用者回報的情況：只有目錄讀不到。修正前這一項以 0 結束且沒有任何訊息——上方各案例會以 1
# 結束，只是因為讀不到的檔案中止了執行。
unlock; lock_dir
rc=0; st -cf dir.tar src 2>dir.err || rc=$?
got=$(members dir.tar)
if [ "$rc" = 1 ] && grep -qF "$DIR_MSG" dir.err \
   && [ "$got" = $'src/\n'"$LOCKED"$'src/ok/\nsrc/ok/a.txt\nsrc/ok/c.txt\nsrc/ok/h1\nsrc/ok/h2' ]; then
  ok "directory only: reported, exit 1, the rest archived"
else bad "directory only: reported, exit 1, the rest archived (rc $rc, got: ${got//$'\n'/ })"; fi

# An empty file that cannot be read must not end the run either, whichever way the walk meets it.
# Leaving it out must be said and exit 1; storing it (an empty file loses nothing) may exit 0.
# Until 2026-12-22 the sorted --zip walk on Windows stopped here.
# 讀不到的空檔案同樣不得中止整次執行，不論走訪以哪種方式遇到它。不收入就必須說出來並以 1 結束；
# 收入（空檔案沒有損失任何東西）則可以 0 結束。2026-12-22 之前 Windows 上排序的 --zip 會停在這裡。
unlock
mkdir -p empty
: > empty/a.txt
echo b > empty/b.txt
if [ "$IS_WIN" = 1 ]; then deny empty/a.txt; else chmod 000 empty/a.txt; fi
for v in "" "--zip" "--zip --zip-unsorted" "--zip -n 1"; do
  label="empty unreadable file, -c${v:+ $v}"
  rm -f e.arc
  rc=0; st -cf e.arc ${=v} empty 2>e.err || rc=$?
  got=$(members e.arc)
  if st -tf e.arc >/dev/null 2>&1 \
     && { { [ "$got" = $'empty/\nempty/a.txt\nempty/b.txt' ] && [ "$rc" = 0 ]; } \
          || { [ "$got" = $'empty/\nempty/b.txt' ] && [ "$rc" = 1 ] && grep -q 'empty/a\.txt' e.err; }; }; then
    ok "$label: the rest is archived"
  else bad "$label: the rest is archived (rc $rc; $(tr '\n' ' ' < e.err | head -c 300))"; fi
done
if [ "$IS_WIN" = 1 ]; then allow empty/a.txt; fi

# Control: everything readable gives exit 0 and every member.
# 對照組：全部讀得到時以 0 結束，且含所有成員。
unlock
rc=0; st -cf all.tar src 2>all.err || rc=$?
got=$(members all.tar)
if [ "$rc" = 0 ] && [ ! -s all.err ] && [ "$got" = $'src/\nsrc/locked/\nsrc/locked/b.txt\nsrc/ok/\nsrc/ok/a.txt\nsrc/ok/c.txt\nsrc/ok/h1\nsrc/ok/h2' ]; then
  ok "control: all readable, exit 0, every member"
else bad "control: all readable, exit 0, every member (rc $rc, got: ${got//$'\n'/ })"; fi

echo "-----------------------------------------"
echo "PASS: $pass  FAIL: $fail"
[ "$fail" = 0 ]
