#!/usr/bin/env zsh
# test_loopback_probe.zsh -- on Linux, -test refuses at once when 127.0.0.1 cannot be reached, and only then.
# test_loopback_probe.zsh -- Linux 上，連不上 127.0.0.1 時 -test 立刻拒絕，而且只有那時才拒絕。
#
#   ./test/test_loopback_probe.zsh                          # release/swift_tar
#   ST=/path/to/swift_tar ./test/test_loopback_probe.zsh    # a specific binary
#
# Foundation's Process waits forever on Linux when the loopback interface is down, so
# loopbackConnects in swift_tar.swift probes 127.0.0.1 before -test starts a subprocess
# (2026-10-12: -test sat for 18 minutes on a guest booted with init=/bin/sh). The 2026-10-14
# review (item 2) narrowed a "no" to a connection that does not complete or 127.0.0.1 not being
# bindable; that code is Linux-only and was never run on Linux until this test (2026-12-21).
# Covered here: lo down, in a new network namespace (unshare -n), refuses within seconds with the
# loopback message; lo up never shows it; and the fixed branch itself, a probe that cannot be set
# up, provoked with a seccomp filter (a small C program built here with clang) that makes
# socket(AF_INET) or bind() fail with EACCES. There the probe must not refuse: a `tar` on PATH
# that leaves a marker shows the subprocess was started, and the loopback message must be
# absent. What happens after is Foundation's: its CFSocket needs the same calls and the process
# dies of SIGSEGV (rc 139, measured 2026-12-21), so the exit status is not asserted.
# Shrinking ulimit -n was tried first and failed elsewhere (the loader, CFSocket) before the probe.
#
# Linux 上 loopback 介面未啟用時，Foundation 的 Process 會永久等待，所以 swift_tar.swift 的
# loopbackConnects 在 -test 啟動子行程前先探測 127.0.0.1（2026-10-12：-test 在以 init=/bin/sh 開機的
# guest 上停了 18 分鐘）。2026-10-14 審查（第 2 項）把「不行」收窄為連線沒有完成、或 127.0.0.1 無法 bind；
# 這段程式只在 Linux 編譯，直到本測試（2026-12-21）才在 Linux 上執行。這裡涵蓋：在新的網路命名空間
# （unshare -n）裡 lo 未啟用時，數秒內以 loopback 訊息拒絕；lo 正常時從不出現該訊息；以及修正的那個分支
# 本身——探測架不起來——以 seccomp 過濾器（這裡用 clang 建的小 C 程式）讓 socket(AF_INET) 或 bind() 以
# EACCES 失敗來觸發。此時探測不得拒絕：PATH 上會留下標記的 `tar` 證明子行程有啟動，且不得出現 loopback
# 訊息。之後的事屬於 Foundation：它的 CFSocket 需要同樣的呼叫，行程以 SIGSEGV 結束（rc 139，2026-12-21
# 實測），所以不斷言結束碼。先試過縮小 ulimit -n，它在探測之前就在別處（載入器、CFSocket）失敗。
set -euo pipefail

script_path="${0:A}"
if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,30p' "$script_path" | sed 's/^# \{0,1\}//'
  exit 0
fi
HERE="${script_path:h}"
ROOT="${HERE:h}"
[ "$(uname -s)" = Linux ] || { echo "SKIP: loopbackConnects is Linux-only code"; exit 0; }
ST=${ST:-$ROOT/release/swift_tar}
[ -x "$ST" ] || { echo "error: build first — missing $ST" >&2; exit 1; }

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass + 1)); }
bad() { echo "FAIL: $1"; fail=$((fail + 1)); }
MSG='no TCP connection to 127.0.0.1'

TMP=$(mktemp -d "${TMPDIR:-/tmp}/.test_loopback.XXXXXX")
trap 'rm -rf -- "$TMP"' EXIT

# A new network namespace has only lo, and it is down. unshare needs root or user namespaces;
# a container without them skips this part rather than failing it.
# 新的網路命名空間只有 lo，而且未啟用。unshare 需要 root 或 user namespace；沒有的容器略過這一段，
# 而不是判它失敗。
if command -v unshare >/dev/null 2>&1 && unshare -n true 2>/dev/null; then
  # timeout: a hang is exactly the failure this guards against, so it must not hang the suite.
  # timeout：卡住正是這裡要防的失敗，所以它不能讓整套測試卡住。
  rc=0; timeout 60 unshare -n "$ST" -test > "$TMP/down.out" 2>&1 || rc=$?
  if [ "$rc" = 1 ] && grep -qF "$MSG" "$TMP/down.out"; then ok "lo down: -test exits 1 at once with the loopback message"
  else bad "lo down: -test exits 1 at once with the loopback message (rc $rc; $(head -3 "$TMP/down.out" | tr '\n' '|'))"; fi
else
  echo "SKIP: lo down (unshare -n is not permitted here)"
fi

# lo up: whatever -test concludes, it is not the loopback refusal.
# lo 正常：不論 -test 的結論是什麼，都不是 loopback 的拒絕。
rc=0; timeout 600 "$ST" -test > "$TMP/up.out" 2>&1 || rc=$?
if [ "$rc" != 124 ] && ! grep -qF "$MSG" "$TMP/up.out"; then ok "lo up: -test does not report the loopback refusal (rc $rc)"
else bad "lo up: -test does not report the loopback refusal (rc $rc; $(grep -F "$MSG" "$TMP/up.out" | head -1))"; fi

# A probe that cannot be set up: seccomp makes socket(AF_INET) or bind() fail with EACCES.
# 探測架不起來：以 seccomp 讓 socket(AF_INET) 或 bind() 以 EACCES 失敗。
cat > "$TMP/deny.c" <<'EOF'
#include <errno.h>
#include <linux/audit.h>
#include <linux/filter.h>
#include <linux/seccomp.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <unistd.h>
#if defined(__x86_64__)
#define ARCH AUDIT_ARCH_X86_64
#elif defined(__aarch64__)
#define ARCH AUDIT_ARCH_AARCH64
#endif
/* deny socket|bind cmd... -- run cmd with socket(AF_INET, ...) or every bind() failing with EACCES. */
int main(int argc, char **argv) {
    struct sock_filter sock_f[] = {
        BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(struct seccomp_data, arch)),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, ARCH, 0, 5),
        BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(struct seccomp_data, nr)),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, __NR_socket, 0, 3),
        BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(struct seccomp_data, args[0])),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, AF_INET, 0, 1),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | EACCES),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW),
    };
    struct sock_filter bind_f[] = {
        BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(struct seccomp_data, arch)),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, ARCH, 0, 3),
        BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(struct seccomp_data, nr)),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, __NR_bind, 0, 1),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | EACCES),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW),
    };
    struct sock_fprog prog;
    if (argc < 3) return 2;
    if (strcmp(argv[1], "socket") == 0) { prog.len = sizeof sock_f / sizeof sock_f[0]; prog.filter = sock_f; }
    else { prog.len = sizeof bind_f / sizeof bind_f[0]; prog.filter = bind_f; }
    if (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0 || prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &prog) != 0) {
        perror("deny: seccomp"); return 3;
    }
    execvp(argv[2], argv + 2);
    perror("deny: exec"); return 4;
}
EOF
REAL_TAR=${commands[tar]:-}
if ! command -v clang >/dev/null 2>&1 || [ -z "$REAL_TAR" ]; then
  echo "SKIP: probe set-up failure (needs clang and a tar on PATH)"
elif ! clang -O2 -o "$TMP/deny" "$TMP/deny.c" 2> "$TMP/cc.out" || ! "$TMP/deny" bind true 2>> "$TMP/cc.out"; then
  echo "SKIP: probe set-up failure (no seccomp filter here: $(head -1 "$TMP/cc.out"))"
else
  # The tar -test runs first leaves a marker, so the subprocess is seen to start.
  # -test 先執行的 tar 會留下標記，於是看得到子行程有啟動。
  mkdir -p "$TMP/bin"
  print -l '#!/bin/sh' ": > \"$TMP/marker\"" "exec \"$REAL_TAR\" \"\$@\"" > "$TMP/bin/tar"
  chmod +x "$TMP/bin/tar"
  for what in socket bind; do
    rm -f "$TMP/marker"
    rc=0; PATH="$TMP/bin:$PATH" timeout 60 "$TMP/deny" $what "$ST" -test > "$TMP/$what.out" 2>&1 || rc=$?
    if [ -e "$TMP/marker" ] && ! grep -qF "$MSG" "$TMP/$what.out"; then
      ok "$what denied: the probe does not refuse, and the subprocess starts (rc $rc, Foundation's)"
    else
      bad "$what denied: the probe does not refuse, and the subprocess starts (rc $rc; marker $([ -e "$TMP/marker" ] && echo yes || echo no); $(grep -F "$MSG" "$TMP/$what.out" | head -1))"
    fi
  done
fi

echo "-----------------------------------------"
echo "PASS: $pass  FAIL: $fail"
[ "$fail" -eq 0 ]
