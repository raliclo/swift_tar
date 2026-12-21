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
# loopback message; lo up never shows it. Not covered: a probe that cannot be set up at all (no
# socket, bind denied by a sandbox), which needs seccomp to provoke; shrinking ulimit -n failed
# elsewhere first (the loader, CFSocket), so it says nothing about the probe.
#
# Linux 上 loopback 介面未啟用時，Foundation 的 Process 會永久等待，所以 swift_tar.swift 的
# loopbackConnects 在 -test 啟動子行程前先探測 127.0.0.1（2026-10-12：-test 在以 init=/bin/sh 開機的
# guest 上停了 18 分鐘）。2026-10-14 審查（第 2 項）把「不行」收窄為連線沒有完成、或 127.0.0.1 無法 bind；
# 這段程式只在 Linux 編譯，直到本測試（2026-12-21）才在 Linux 上執行。這裡涵蓋：在新的網路命名空間
# （unshare -n）裡 lo 未啟用時，數秒內以 loopback 訊息拒絕；lo 正常時從不出現該訊息。未涵蓋：探測本身
# 架不起來（拿不到 socket、沙箱拒絕 bind），要用 seccomp 才觸發得了；縮小 ulimit -n 會先在別處失敗
# （載入器、CFSocket），對探測什麼都說明不了。
set -euo pipefail

script_path="${0:A}"
if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,28p' "$script_path" | sed 's/^# \{0,1\}//'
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

echo "-----------------------------------------"
echo "PASS: $pass  FAIL: $fail"
[ "$fail" -eq 0 ]
