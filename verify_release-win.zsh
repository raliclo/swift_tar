#!/usr/bin/env zsh
# =====================================================================
# verify_release-win.zsh -- run a Windows release archive on a Windows machine without Swift
# verify_release-win.zsh -- 在沒有安裝 Swift 的 Windows 機器上執行一份 Windows 正式版封存
#
#   zsh ./verify_release-win.zsh swift_tar-0.2.3-windows-x86_64.tar.zst
#   zsh ./verify_release-win.zsh --help
#
# release.zsh already runs the packed exe on the machine that built it, with PATH cut down to the
# Windows directories; that machine has Swift installed, though, and the Visual C++ runtime in
# System32. This is the run on a machine with neither: under MSYS2 zsh it checks the .sha256
# beside the archive, extracts it, checks that the exe's architecture is the archive's, checks
# that every DLL the exe and its DLLs import is shipped, an api-ms-* set, or in System32 (a
# Visual C++ runtime DLL only counts when shipped), then runs the exe with only the Windows
# directories on PATH: --version, .tar.gz, .tar.zst and .zip round trips, LZFSE refused, and the
# built-in crypto self-test. Needs the archive, its .sha256, win_dlls.zsh beside this script,
# zstd, tar and llvm-objdump; no Swift.
# release.zsh 已在建置它的那台機器上執行打包好的 exe，PATH 只留 Windows 目錄；但那台機器裝了 Swift，
# System32 也有 Visual C++ runtime。這支腳本是在兩者都沒有的機器上執行：在 MSYS2 zsh 下核對封存旁的
# .sha256、解開、確認 exe 的架構與封存相符、確認 exe 及其 DLL 匯入的每個 DLL 都有隨附、是 api-ms-*
# set、或在 System32（Visual C++ runtime DLL 只有隨附才算數），接著只留 Windows 目錄在 PATH 上執行 exe：
# --version、.tar.gz／.tar.zst／.zip 往返、拒絕 LZFSE，以及內建的加密自我測試。需要封存、它的 .sha256、
# 與本腳本同目錄的 win_dlls.zsh、zstd、tar 與 llvm-objdump；不需要 Swift。
# =====================================================================
emulate -L zsh
setopt no_unset pipe_fail errexit extended_glob

case ${1:-} in
  -h|--help) sed -n '3,25p' ${0:A} | sed 's/^# \{0,1\}//'; exit 0 ;;
  '') print -ru2 -- "usage: zsh ./verify_release-win.zsh <archive.tar.zst> / 用法"; exit 2 ;;
esac
A=${1:A}
die() { print -ru2 -- "FAIL: $1"; [[ -z ${2:-} ]] || print -ru2 -- "失敗：$2"; exit 1 }

[[ $(uname -s) == (MSYS|MINGW|CYGWIN)* ]] || die "run this under MSYS2 on Windows" "請在 Windows 的 MSYS2 下執行"
base=${A:t}
[[ $base == (#b)swift_tar-(<->.<->.<->)-windows-(x86_64|arm64).tar.zst ]] \
  || die "$base is not named swift_tar-<X.Y.Z>-windows-<arch>.tar.zst" "$base 的名稱不是 swift_tar-<X.Y.Z>-windows-<arch>.tar.zst"
VERSION=$match[1] ARCH=$match[2]
source "${0:A:h}/win_dlls.zsh"
for t in zstd tar sha256sum cmp seq; do command -v $t >/dev/null 2>&1 || die "$t is not on PATH" "PATH 上沒有 $t"; done
OBJDUMP=""
for t in llvm-objdump "/c/Program Files/LLVM/bin/llvm-objdump.exe"; do
  command -v $t >/dev/null 2>&1 && { OBJDUMP=$t; break; }
done
[[ -n $OBJDUMP ]] || die "llvm-objdump is not on PATH or in C:\\Program Files\\LLVM\\bin" "PATH 與 C:\\Program Files\\LLVM\\bin 都沒有 llvm-objdump"

# The checksum the packing machine wrote, recomputed here.
# 打包機器寫下的校驗和，在這裡重算。
[[ -r $A.sha256 ]] || die "no $base.sha256 beside it" "旁邊沒有 $base.sha256"
h=$(sha256sum "$A" | cut -d' ' -f1)
[[ $h == $(awk '{print $1}' "$A.sha256" | tr -d '\r') ]] || die "$base hashes to $h, its .sha256 says otherwise" "$base 算出 $h，與 .sha256 不符"

# Relative names inside the work directory: the exe is a native program and is handed no MSYS path.
# 在工作目錄內用相對名稱：exe 是原生程式，不交給它 MSYS 路徑。
W=$(mktemp -d)
trap 'rm -rf -- "$W"' EXIT
stem=${base%.tar.zst}
cp -- "$A" "$W/$base"
( cd -- "$W" && zstd -dq -o .verify.tar "$base" && tar -xf .verify.tar && rm -f -- .verify.tar "$base" )
D=$W/$stem
[[ -f $D/swift_tar.exe ]] || die "the archive has no $stem/swift_tar.exe" "封存裡沒有 $stem/swift_tar.exe"

# The exe's own architecture, read from the PE: an x64 MSYS2 on an arm64 machine reports x86_64.
# exe 自己的架構，從 PE 讀出：arm64 機器上的 x64 MSYS2 會回報 x86_64。
fmt=$("$OBJDUMP" -f "$D/swift_tar.exe" | tr -d '\r') || die "llvm-objdump -f failed on the exe" "llvm-objdump -f 讀 exe 失敗"
case $ARCH in
  x86_64) [[ $fmt == *coff-x86-64* ]] ;;
  arm64)  [[ $fmt == *coff-arm64* || $fmt == *coff-aarch64* ]] ;;
esac || die "the exe is not $ARCH: ${${(f)fmt}[-1]}" "exe 不是 $ARCH：${${(f)fmt}[-1]}"

# Every import is shipped, a Windows API set, or in System32; a Visual C++ runtime DLL only when shipped.
# 每個 import 都有隨附、是 Windows API set、或在 System32；Visual C++ runtime DLL 只有隨附才算數。
rc=0
missing=$(swift_tar_win_unshipped "$OBJDUMP" "$D" /c/Windows/System32) || rc=$?
(( rc != 2 )) || die "llvm-objdump -p failed while reading the imports" "讀 import 時 llvm-objdump -p 失敗"
(( rc == 0 )) || { print -ru2 -- "$missing"; die "the archive does not carry every DLL it needs" "封存沒有帶齊它需要的 DLL"; }
shipped=(${D}/*.(#i)dll(N:t))

# Run with only the Windows directories on PATH, so nothing installed on this machine can stand in.
# 只留 Windows 目錄在 PATH 上執行，這台機器上安裝的任何東西都無法頂替。
run() { ( cd -- "$W" && PATH=/c/Windows/System32:/c/Windows "./$stem/swift_tar.exe" "$@" ) }
line=$(run --version | tr -d '\r') || die "--version failed" "--version 失敗"
[[ $line == "swift_tar $VERSION ("*") "* ]] || die "--version printed [$line], expected swift_tar $VERSION (<id>) <stamp>" \
                                                  "--version 印出 [$line]，預期 swift_tar $VERSION (<id>) <戳記>"
mkdir -p "$W/in"
print -r -- "pkg,license" > "$W/in/a.txt"
seq 1 2000 > "$W/in/b.txt"
for codec ext in --gzip tar.gz --zstd tar.zst --zip zip; do
  mkdir -p "$W/out-$ext"
  { run -c $codec -f p.$ext -C in a.txt b.txt && run -x -f p.$ext -C out-$ext \
    && cmp -s "$W/in/a.txt" "$W/out-$ext/a.txt" && cmp -s "$W/in/b.txt" "$W/out-$ext/b.txt"; } \
    || die "the exe could not round-trip a .$ext" "exe 無法完成 .$ext 往返"
done
if run -c --bvx3-fast -f l.bin -C in a.txt >/dev/null 2>&1; then
  die "the exe accepted --bvx3-fast; it is not the public build" "exe 接受了 --bvx3-fast；不是公開版"
fi
if ! run --crypto-selftest > "$W/selftest.out" 2>&1; then
  tail -20 "$W/selftest.out" >&2
  die "--crypto-selftest failed" "--crypto-selftest 失敗"
fi

print -r -- "VERIFIED $base"
print -r -- "  sha256  $h"
print -r -- "  version $line"
print -r -- "  machine $(uname -srm)"
print -r -- "  DLLs    ${shipped[*]}"
print -r -- "  checks  PE $ARCH, every import shipped or Windows' own, ran with only the Windows directories on PATH, .tar.gz/.tar.zst/.zip round trips, LZFSE refused, --crypto-selftest"
