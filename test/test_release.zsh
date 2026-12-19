#!/usr/bin/env zsh
# test_release.zsh -- the release tooling: build_id.zsh, release.zsh, publish_rewrite.zsh, the
# early refusals of publish.zsh, and the --version line of the built binary.
# test_release.zsh -- 出貨工具：build_id.zsh、release.zsh、publish_rewrite.zsh、publish.zsh 的前段
# 拒絕，以及建出的執行檔的 --version 行。
#
#   ./test/test_release.zsh
#
# release.zsh runs in a throwaway git repository holding a stand-in binary, so its refusals can
# each be provoked without a real build; publish_rewrite.zsh runs on copies of the real
# Formula/swift_tar.rb and bucket/swift_tar.json. Nothing here tags, pushes or publishes.
# release.zsh 在一個用完即丟、放著替身執行檔的 git repo 裡跑，不必真的建置就能逐一觸發它的拒絕；
# publish_rewrite.zsh 在真實 Formula/swift_tar.rb 與 bucket/swift_tar.json 的複本上跑。這裡不打
# tag、不推送、不發布。
set -euo pipefail

script_path="${0:A}"
if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,15p' "$script_path" | sed 's/^# \{0,1\}//'
  exit 0
fi
HERE="${script_path:h}"
ROOT="${HERE:h}"
case "$(uname -s)" in
  Darwin) OS=macos; PLAT=mac; ST="$ROOT/release/swift_tar" ;;
  Linux)  OS=linux; PLAT=linux; ST="$ROOT/release/swift_tar" ;;
  MSYS*|MINGW*|CYGWIN*) OS=windows; PLAT=win; ST="$ROOT/release/swift_tar.exe" ;;
  *) echo "error: unknown platform $(uname -s)" >&2; exit 1 ;;
esac
ARCH=$(uname -m)

TMP=$(mktemp -d "${TMPDIR:-/tmp}/.test_release.XXXXXX")
trap 'rm -rf -- "$TMP"' EXIT

pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass + 1)); }
bad() { echo "FAIL: $1"; fail=$((fail + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }
quiet_git() { git -c user.name=t -c user.email=t@t -c commit.gpgsign=false -c tag.gpgsign=false "$@" >/dev/null 2>&1; }

# ---------------------------------------------------------------------
# build_id.zsh
# ---------------------------------------------------------------------
. "$ROOT/build_id.zsh"
B=$TMP/bid
mkdir -p "$B"
( cd "$B" && quiet_git init -q && print a > a.txt && print v > version-mac.txt && quiet_git add . && quiet_git commit -qm one )
short=$(cd "$B" && git rev-parse --short=8 HEAD)
check "build id, untagged: the 8-character commit" "$(swift_tar_build_id "$B")" "$short"
# A chpwd hook that prints, as an interactive shell may have: build_id.zsh's directory changes
# must not run it, or its output joins the captured `git status` and a clean tree reads dirty.
# 一個會印東西的 chpwd hook，互動 shell 可能就有：build_id.zsh 切換目錄時不得執行它，否則它的輸出會
# 混進擷取到的 `git status`，乾淨的工作區會被讀成 dirty。
# Both shapes: a chpwd hook, and `cd` itself redefined as a function (the shape that was met).
# 兩種形狀都測：chpwd hook，以及 `cd` 本身被重新定義成函式（實際遇到的是這一種）。
chpwd() { print -r -- "hook: $PWD" }
cd() { builtin cd "$@" && print -r -- "listing: $PWD" }
check "build id: a printing chpwd hook or cd function does not make a clean tree dirty" "$(swift_tar_build_id "$B")" "$short"
unfunction chpwd cd
( cd "$B" && quiet_git tag -a v0.1.0 -m v0.1.0 )
check "build id, at a tag: the tag and the commit" "$(swift_tar_build_id "$B")" "v0.1.0 / $short"
print changed >> "$B/version-mac.txt"
check "build id: a rewritten version-*.txt does not make it dirty" "$(swift_tar_build_id "$B")" "v0.1.0 / $short"
print changed >> "$B/a.txt"
check "build id: any other tracked change does" "$(swift_tar_build_id "$B")" "v0.1.0 / $short-dirty"
( cd "$B" && quiet_git commit -qam two )
short2=$(cd "$B" && git rev-parse --short=8 HEAD)
check "build id, after the tag: describe's form" "$(swift_tar_build_id "$B")" "v0.1.0-1-g$short2"
rc=0; SWIFT_TAR_BUILD_ID="v0.1.0 / 00000000" swift_tar_build_id "$B" >/dev/null 2>&1 || rc=$?
check "build id: an inherited SWIFT_TAR_BUILD_ID that disagrees with git is refused" "$rc" 1
mkdir -p "$TMP/nogit"
check "build id outside git, nothing passed: unknown" "$(swift_tar_build_id "$TMP/nogit")" unknown
check "build id outside git: SWIFT_TAR_BUILD_ID" "$(SWIFT_TAR_BUILD_ID="v0.1.0 / 12345678" swift_tar_build_id "$TMP/nogit")" "v0.1.0 / 12345678"

# ---------------------------------------------------------------------
# stripped.zsh, on a small program built here with and without its symbols.
# stripped.zsh，對這裡建出的小程式，分別帶與不帶符號。
# ---------------------------------------------------------------------
. "$ROOT/stripped.zsh"
if ! command -v clang >/dev/null 2>&1 || ! command -v strip >/dev/null 2>&1 || ! NM=$(swift_tar_nm); then
  echo "SKIP: stripped.zsh cases (needs clang, strip and llvm-nm or nm)"
else
  SP=$TMP/strip
  mkdir -p "$SP"
  print -r -- 'int helper(int x) { return x + 1; } int main(void) { return helper(-1); }' > "$SP/p.c"
  # A clang that targets MSVC leaves no symbol table in the program, stripped or not, unless the
  # linker is asked for one. / 以 MSVC 為目標的 clang 不論 strip 與否都不會在程式裡留下符號表，除非
  # 要求連結器寫入。
  symtab=()
  [[ $(clang -print-target-triple) == *-windows-msvc* ]] && symtab=(-fuse-ld=lld -Wl,/debug:symtab)
  clang "$SP/p.c" -o "$SP/full" $symtab
  cp "$SP/full" "$SP/stripped"; strip "$SP/stripped"
  print -r -- 'not a binary' > "$SP/text"
  rc=0; swift_tar_unstripped "$NM" "$SP/full" > "$SP/out" || rc=$?
  check "stripped.zsh: a program with symbols is not stripped, and some are named" "$rc:$([ -s "$SP/out" ] && echo named)" "1:named"
  rc=0; swift_tar_unstripped "$NM" "$SP/stripped" >/dev/null || rc=$?
  check "stripped.zsh: the same program after strip is stripped" "$rc" 0
  rc=0; swift_tar_unstripped "$NM" "$SP/text" >/dev/null || rc=$?
  check "stripped.zsh: a file nm cannot read is an error, not stripped" "$rc" 2
fi

# ---------------------------------------------------------------------
# The built binary's --version: `swift_tar <VERSION> (<build id>) <stamp>`.
# 建出的執行檔的 --version：`swift_tar <VERSION> (<build id>) <戳記>`。
# ---------------------------------------------------------------------
if [ -x "$ST" ]; then
  line=$("$ST" --version | tr -d '\r')
  if [[ $line == "swift_tar $(<"$ROOT/VERSION") ("?*") "<->-<-> ]]; then ok "--version is swift_tar <VERSION> (<id>) <stamp>: $line"
  else bad "--version is swift_tar <VERSION> (<id>) <stamp> (got [$line])"; fi
else
  bad "--version: $ST is not built"
fi

# ---------------------------------------------------------------------
# release.zsh, in a throwaway repository with a stand-in binary.
# release.zsh，在用完即丟的 repo 裡，以替身執行檔進行。
# ---------------------------------------------------------------------
# Not on Windows: there release.zsh wants a PE swift_tar.exe whose imports reach swiftCore.dll,
# plus the Swift runtime licences, and a #!/bin/sh stand-in can be neither. The Windows-only part
# of release.zsh is covered by the win_dlls cases below and by a release rehearsal on Windows.
# Windows 上不跑：那裡 release.zsh 要的是 import 能走到 swiftCore.dll 的 PE swift_tar.exe 與 Swift
# runtime 授權，#!/bin/sh 替身兩者都當不了。release.zsh 只屬 Windows 的部分由下面的 win_dlls 案例與
# 在 Windows 上的發行預演涵蓋。
if [ "$OS" = windows ]; then
  echo "SKIP: release.zsh native cases (the stand-in binary is a shell script, not a PE; see win_dlls below)"
# On Linux too since 0.2.0: release.zsh packs a musl build made here as linux-<arch>-musl, and
# refuses a glibc one (Linux ships musl only). From f19c63a (2026-10-20) until then it refused
# every native build, and this place tested only that refusal. On Linux the stand-in is linked
# -static and recorded as musl.
# 自 0.2.0 起 Linux 上也跑：release.zsh 會把在這裡建的 musl 版打包成 linux-<arch>-musl，並拒絕 glibc 版
# （Linux 只出 musl）。從 f19c63a（2026-10-20）到那時為止它拒絕所有原生打包，這裡只測那個拒絕。Linux 上
# 的替身以 -static 連結並記為 musl。
elif ! command -v zstd >/dev/null 2>&1 || ! command -v clang >/dev/null 2>&1; then
  echo "SKIP: release.zsh cases (needs zstd and clang on PATH)"
elif [ "$OS" = linux ] && ! print -r -- 'int main(void){return 0;}' | clang -static -x c - -o "$TMP/static-probe" 2>/dev/null; then
  echo "SKIP: release.zsh native cases (clang cannot link -static here, and the Linux stand-in is static)"
else
  R=$TMP/rel
  mkdir -p "$R/release" "$R/zlib"
  cp "$ROOT/release.zsh" "$ROOT/build_id.zsh" "$ROOT/platform.zsh" "$ROOT/stripped.zsh" "$R/"
  print 0.1.0 > "$R/VERSION"
  print 'licence' > "$R/LICENSE"; print 'readme' > "$R/README.md"; print 'readme' > "$R/README.zh-TW.md"
  print 'zlib licence' > "$R/zlib/LICENSE"
  mkdir -p "$R/lzfse2"; print 'lzfse2 licence' > "$R/lzfse2/LICENSE"
  cp -R "$ROOT/licenses" "$R/"
  print -l 'swift_tar_version=20260101-000000' 'zlib_linkage=static' 'lzfse2=excluded' > "$R/version-$PLAT.txt"
  # Linux: the musl kind (see above), whose archive also carries every licence in licenses/.
  # Linux：musl 那一種（見上），其封存另外附上 licenses/ 裡的每一份授權。
  LIBC_SUFFIX=""
  if [ "$OS" = linux ]; then
    print -l 'swift_stdlib_linkage=static' 'libc=musl-1.2.5' >> "$R/version-$PLAT.txt"
    export FAKE_CFLAGS=-static
    LIBC_SUFFIX=-musl
  fi
  print -l '/release/' '/dist/' '/lzfse2/' > "$R/.gitignore"
  ( cd "$R" && quiet_git init -q && quiet_git add . && quiet_git commit -qm rel )
  # Without an attribute on a staged file, the pax-header check below cannot fail. Measured: it
  # passed against the release.zsh that still wrote them.
  # 被打包的檔案若沒有屬性，下面的 pax 標頭檢查就不可能失敗。實測：它對仍會寫出 pax 標頭的
  # release.zsh 也通過了。
  [ "$OS" = macos ] && xattr -w com.example.swift_tar_test 1 "$R/README.md"
  # make_fake <version> <id> [accept-anything]: answers --version, and does a gzip round trip
  # through the system tar; any other option fails unless asked to accept it. The LZFSE flag is
  # never written out here, because release.zsh searches the binary for it.
  # make_fake <版本> <id> [全部接受]：回答 --version，並經由系統 tar 做 gzip 往返；其他選項一律失敗，
  # 除非要求它全部接受。LZFSE 的旗標不寫在這裡，因為 release.zsh 會在執行檔裡搜尋它。
  # A compiled program that hands its arguments to that script through /bin/sh -c, not a #!/bin/sh
  # script itself: release.zsh strips and checks the binary, and strip and nm cannot read a script.
  # 是一個把引數經 /bin/sh -c 交給那段腳本的編譯程式，而不是 #!/bin/sh 腳本本身：release.zsh 會 strip
  # 並檢查執行檔，而 strip 與 nm 讀不了腳本。
  # FAKE_FULL=1: it also takes --other3-fast (as a gzip round trip), which writes the LZFSE codec's
  # name into the binary, as a full build carries it. / FAKE_FULL=1：它也接受 --other3-fast（以 gzip
  # 往返代替），這會把 LZFSE codec 的名稱寫進執行檔，與完整版一樣。
  make_fake() {
    local s codec_test='[ "$2" = --gzip ]'
    [ "${FAKE_FULL:-0}" = 1 ] && codec_test='{ [ "$2" = --gzip ] || [ "$2" = --other3-fast ]; }'
    # FAKE_NAMES_LZ=1: the name other3 is in the binary but the flag is not handled -- a binary that
    # names LZFSE without working. Inside the program, as appending to a Mach-O breaks strip.
    # FAKE_NAMES_LZ=1：執行檔裡有 other3 這個名稱，但不處理該旗標——名稱在、卻不能用。放在程式裡面，
    # 因為在 Mach-O 尾端附加東西會讓 strip 壞掉。
    local lz_name=':'
    [ "${FAKE_NAMES_LZ:-0}" = 1 ] && lz_name=': other3'
    s=$(print -l "$lz_name" \
      "if [ \"\$1\" = --version ]; then echo 'swift_tar $1 ($2) 20260101-000000'; exit 0; fi" \
      "if [ \"\$1\" = -c ] && $codec_test; then f=\$4; d=\$6; shift 6; exec tar -czf \"\$f\" -C \"\$d\" \"\$@\"; fi" \
      'if [ "$1" = -x ]; then exec tar -xzf "$3" -C "$5"; fi' \
      "exit ${3:-1}")
    s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\n'/\\n}
    print -r -- "#include <unistd.h>
static const char script[] = \"$s\";
int main(int argc, char **argv) {
  char *args[argc + 4];
  args[0] = \"sh\"; args[1] = \"-c\"; args[2] = (char *)script; args[3] = \"sh\";
  for (int i = 1; i <= argc; i++) args[i + 3] = argv[i];
  execv(\"/bin/sh\", args);
  return 127;
}" > "$TMP/fake.c"
    clang ${=FAKE_CFLAGS:-} "$TMP/fake.c" -o "$R/release/swift_tar"
  }
  rel() { rc=0; ( cd "$R" && ./release.zsh ) > "$TMP/rel.out" 2>&1 || rc=$?; }
  says() { grep -qF -- "$1" "$TMP/rel.out"; }
  STEM=swift_tar-0.1.0-$OS-$ARCH$LIBC_SUFFIX
  id=$(swift_tar_build_id "$R")

  make_fake 0.1.0 "$id"
  rel
  check "release.zsh: a clean public build is packaged" "$rc" 0
  if [ -s "$R/dist/$STEM.tar.zst" ] && [ -s "$R/dist/$STEM.tar.zst.sha256" ]; then ok "release.zsh: archive and .sha256 are in dist/"
  else bad "release.zsh: archive and .sha256 are in dist/ ($(tr '\n' '|' < "$TMP/rel.out"))"; fi
  if [ -s "$R/dist/$STEM.tar.zst" ]; then
    want=$(cd "$R/dist" && { sha256sum "$STEM.tar.zst" 2>/dev/null || openssl dgst -sha256 -r "$STEM.tar.zst" | sed 's/ \*/  /'; } | cut -d' ' -f1)
    check "release.zsh: the .sha256 is the archive's" "$(cut -d' ' -f1 < "$R/dist/$STEM.tar.zst.sha256")" "$want"
    listing=$(zstd -dq -c "$R/dist/$STEM.tar.zst" | tar -tf - | sed 's:/$::' | LC_ALL=C sort | tr '\n' ' ')
    want=$( { print -l "$STEM" "$STEM/README.md" "$STEM/README.zh-TW.md" "$STEM/swift_tar" "$STEM/swift_tar-LICENSE.txt" \
                "$STEM/version.txt" "$STEM/zlib-LICENSE.txt"
              if [ "$OS" = linux ]; then ( cd "$ROOT/licenses" && print -l *.txt | grep -v -x 'msvc-redist-NOTICE.txt' | sed "s:^:$STEM/:" ); fi
            } | LC_ALL=C sort | tr '\n' ' ')
    check "release.zsh: one directory holding the binary, version.txt and the licences" "$listing" "$want"
    # No pax headers: on macOS they carried com.apple.provenance on every file, which other
    # tars report on extraction. The fixture's README.md is given an attribute on macOS (see
    # the setup), so a regression shows there; elsewhere this passes either way.
    # 沒有 pax 標頭：在 macOS 上它們讓每個檔案都帶著 com.apple.provenance，別的 tar 解開時會回報。
    # 在 macOS 上夾具的 README.md 會被加上一個屬性（見設定處），所以回歸會在那裡現形；其他平台這項
    # 怎樣都會通過。
    pax=$(zstd -dq -c "$R/dist/$STEM.tar.zst" | LC_ALL=C grep -a -c 'PaxHeader' || true)
    check "release.zsh: no pax headers (xattrs, ACLs, file flags) in the archive" "$pax" 0
    # The archive's binary is stripped; release/swift_tar, the build, keeps its symbols.
    # 封存裡的執行檔已 strip；release/swift_tar（建置本身）保留符號。
    mkdir -p "$TMP/relx"
    zstd -dq -c "$R/dist/$STEM.tar.zst" | ( cd "$TMP/relx" && tar -xf - "$STEM/swift_tar" )
    rc=0; swift_tar_unstripped "$(swift_tar_nm)" "$TMP/relx/$STEM/swift_tar" >/dev/null || rc=$?
    check "release.zsh: the packaged binary is stripped" "$rc" 0
    rc=0; swift_tar_unstripped "$(swift_tar_nm)" "$R/release/swift_tar" >/dev/null || rc=$?
    check "release.zsh: release/swift_tar keeps its symbols" "$rc" 1
    rm -rf "$TMP/relx"
  fi
  rel
  check "release.zsh: an existing archive is not overwritten" "$rc" 1
  rm -rf "$R/dist"

  rel_refuses() {   # rel_refuses <what> <text in the refusal>
    rel
    if [ "$rc" = 1 ] && says "$2" && [ ! -e "$R/dist/$STEM.tar.zst" ]; then ok "release.zsh refuses $1"
    else bad "release.zsh refuses $1 (rc $rc; $(tr '\n' '|' < "$TMP/rel.out"))"; fi
    rm -rf "$R/dist"
  }
  make_fake 0.2.0 "$id";            rel_refuses "a binary whose version is not VERSION's" "expected [swift_tar 0.1.0 ("
  make_fake 0.1.0 "v0.1.0 / 0123abcd"; rel_refuses "a binary built from another commit" "rebuild before releasing"
  make_fake 0.1.0 "$id" 0;          rel_refuses "a binary that accepts the LZFSE flag" "not the public build"
  make_fake 0.1.0 "$id"
  print '# bvx3' >> "$R/release/swift_tar"; rel_refuses "a binary containing LZFSE format names" "bvx3/other3"
  make_fake 0.1.0 "$id"
  cp "$R/version-$PLAT.txt" "$TMP/vf"
  grep -v -x 'lzfse2=excluded' "$TMP/vf" > "$R/version-$PLAT.txt"
  print 'lzfse2_commit=0123456789' >> "$R/version-$PLAT.txt"
  rel_refuses "the full build (LZFSE compiled in)" "lzfse2=excluded"
  print 'xz_linkage=static' >> "$TMP/vf.xz"; cat "$TMP/vf" "$TMP/vf.xz" > "$R/version-$PLAT.txt"
  rel_refuses "a static library whose licence is missing" "xz/COPYING"
  cp "$TMP/vf" "$R/version-$PLAT.txt"
  print more >> "$R/LICENSE"
  rel_refuses "a dirty tree" "not clean"
  ( cd "$R" && git checkout -q -- LICENSE )
  # The hash is checked, not the tool (2026-10-30 review): a sha256sum that succeeds but prints
  # something other than a hash is refused with nothing left in dist/; the old release.zsh
  # wrote "not-a-hash" into the .sha256 and exited 0. One that fails is TRAPZERR's, already
  # refused before the review; kept so a change to the trap shows here.
  # 檢查的是雜湊，不是工具（2026-10-30 審查）：成功結束卻印出非雜湊內容的 sha256sum 要被拒絕且
  # dist/ 不留東西；舊的 release.zsh 把 "not-a-hash" 寫進 .sha256 並以 0 結束。失敗結束的工具由
  # TRAPZERR 處理，審查前就已被拒絕；保留這一項，讓 trap 的改動在這裡現形。
  mkdir -p "$TMP/badsum" "$TMP/failsum"
  printf '#!/bin/sh\necho "not-a-hash  $2"\n' > "$TMP/badsum/sha256sum"
  printf '#!/bin/sh\nexit 1\n' > "$TMP/failsum/sha256sum"
  chmod +x "$TMP/badsum/sha256sum" "$TMP/failsum/sha256sum"
  PATH="$TMP/badsum:$PATH" rel_refuses "a sha256 that is not 64 hex digits" "not 64 hex digits"
  PATH="$TMP/failsum:$PATH" rel_refuses "a sha256 tool that fails" "a command failed (rc=1 pipestatus=1):"
  # The openssl branch, with macOS's own openssl (LibreSSL) and no sha256sum on PATH. Every machine
  # that has sha256sum skips this branch, so the cases above never ran it: a `--` that LibreSSL
  # rejects stopped every release from a Mac without sha256sum and nothing failed (2026-10-31
  # review). Only on macOS, where sha256sum can be left off PATH without losing zstd.
  # openssl 分支：使用 macOS 自己的 openssl（LibreSSL），PATH 上沒有 sha256sum。有 sha256sum 的機器
  # 都不走這條分支，所以上面的案例從沒跑過它：一個 LibreSSL 不接受的 `--` 讓沒有 sha256sum 的 Mac
  # 全部無法出貨，而沒有任何測試失敗（2026-10-31 審查）。只在 macOS 跑，那裡可以把 sha256sum 移出
  # PATH 而不失去 zstd。
  if [ "$OS" = macos ] && [ -x /usr/bin/openssl ]; then
    mkdir -p "$TMP/libressl"; ln -sf /usr/bin/openssl "$TMP/libressl/openssl"
    nosum=("$TMP/libressl")
    for d in $path; do [ -x "$d/sha256sum" ] || nosum+=("$d"); done
    if PATH=${(j.:.)nosum} command -v zstd >/dev/null 2>&1; then
      PATH=${(j.:.)nosum} rel
      check "release.zsh: packages with LibreSSL's openssl when there is no sha256sum" "$rc" 0
      if [ -s "$R/dist/$STEM.tar.zst.sha256" ]; then
        want=$(openssl dgst -sha256 -r "$R/dist/$STEM.tar.zst"); want=${want%% *}
        check "release.zsh: the openssl branch writes the archive's sha256 in sha256sum -c form" \
          "$(<"$R/dist/$STEM.tar.zst.sha256")" "$want  $STEM.tar.zst"
      else bad "release.zsh: the openssl branch writes the archive's sha256 in sha256sum -c form (no .sha256; $(tail -3 "$TMP/rel.out" | tr '\n' '|'))"; fi
      rm -rf "$R/dist"
    else echo "SKIP: release.zsh openssl branch (zstd shares a directory with sha256sum)"; fi
  fi
  # Linux: only musl is released. A dynamic binary recorded as musl is refused, a glibc build
  # (libc=glibc, the default of compile_tar-linux.zsh) is refused, and a version file that names
  # no libc is refused rather than guessed (both modes write version-linux.txt).
  # Linux：只發布 musl。記為 musl 的動態執行檔會被拒絕；glibc 建置（libc=glibc，compile_tar-linux.zsh
  # 的預設）會被拒絕；沒寫明 libc 的 version 檔也會被拒絕，不做猜測（兩種模式都寫 version-linux.txt）。
  if [ "$OS" = linux ]; then
    FAKE_CFLAGS="" make_fake 0.1.0 "$id"
    rel_refuses "a dynamically linked binary recorded as musl" "it is not static"
    cp "$R/version-$PLAT.txt" "$TMP/vf.musl"
    { grep -v -E '^(libc|swift_stdlib_linkage)=' "$TMP/vf.musl"; print -l 'libc=glibc' 'swift_stdlib_linkage=dynamic'; } > "$R/version-$PLAT.txt"
    rel_refuses "a glibc build (Linux releases are musl only)" "Linux releases are musl only"
    make_fake 0.1.0 "$id"
    grep -v '^libc=' "$TMP/vf.musl" > "$R/version-$PLAT.txt"
    rel_refuses "a Linux build whose version file names no libc" "names no libc"
    cp "$TMP/vf.musl" "$R/version-$PLAT.txt"
  fi
  rc=0; ( cd "$R" && ./release.zsh --nope ) >/dev/null 2>&1 || rc=$?
  check "release.zsh refuses an argument" "$rc" 2
  rc=0; ( cd "$R" && ./release.zsh --full --full ) >/dev/null 2>&1 || rc=$?
  check "release.zsh refuses a second argument" "$rc" 2

  # --full: the full build (LZFSE in) for lzfse2's own packages, under a -full name. Every check
  # here has its public counterpart above; each refusal is paired with the case that passes.
  # --full：給 lzfse2 自己的套件用的完整版（含 LZFSE），檔名帶 -full。這裡每項檢查在上面都有公開版的
  # 對應；每個拒絕都與會通過的案例配對。
  relf() { rc=0; ( cd "$R" && ./release.zsh --full ) > "$TMP/rel.out" 2>&1 || rc=$?; }
  FSTEM=$STEM-full
  cp "$R/version-$PLAT.txt" "$TMP/vf.pub"
  { grep -v -x 'lzfse2=excluded' "$TMP/vf.pub"; print 'lzfse2_commit=5515fe6cc46c6e1af979a619ce7ca1273782dbf7'; } > "$R/version-$PLAT.txt"
  FAKE_FULL=1 make_fake 0.1.0 "$id"
  relf
  check "release.zsh --full: a full build is packaged" "$rc" 0
  if [ -s "$R/dist/$FSTEM.tar.zst" ] && [ -s "$R/dist/$FSTEM.tar.zst.sha256" ] && [ ! -e "$R/dist/$STEM.tar.zst" ]; then
    ok "release.zsh --full: the archive is named -full, never the public name"
    listing=$(zstd -dq -c "$R/dist/$FSTEM.tar.zst" | tar -tf - | sed 's:/$::' | grep -c -x "$FSTEM/lzfse2-LICENSE.txt" || true)
    check "release.zsh --full: lzfse2's licence ships as lzfse2-LICENSE.txt" "$listing" 1
  else bad "release.zsh --full: the archive is named -full, never the public name ($(tail -3 "$TMP/rel.out" | tr '\n' '|'))"; fi
  rm -rf "$R/dist"
  relf_refuses() {   # relf_refuses <what> <text in the refusal>
    relf
    if [ "$rc" = 1 ] && says "$2" && [ ! -e "$R/dist/$FSTEM.tar.zst" ]; then ok "release.zsh --full refuses $1"
    else bad "release.zsh --full refuses $1 (rc $rc; $(tr '\n' '|' < "$TMP/rel.out"))"; fi
    rm -rf "$R/dist"
  }
  cp "$TMP/vf.pub" "$R/version-$PLAT.txt"
  relf_refuses "a public build's version file (lzfse2=excluded)" "does not name an lzfse2_commit"
  { grep -v -x 'lzfse2=excluded' "$TMP/vf.pub"; print 'lzfse2_commit=0123456789abcdef'; } > "$R/version-$PLAT.txt"
  make_fake 0.1.0 "$id"
  relf_refuses "a binary without the LZFSE codecs" "contains no bvx3/other3 strings"
  FAKE_NAMES_LZ=1 make_fake 0.1.0 "$id"
  relf_refuses "a binary that names LZFSE but cannot round-trip it" "could not round-trip --other3-fast"
  FAKE_FULL=1 make_fake 0.1.0 "$id"
  # lzfse2/ is ignored in this fixture (it is a submodule in the real tree), so taking the licence
  # away leaves the tree clean and the id unchanged. / 這個夾具忽略 lzfse2/（真實的樹裡它是子模組），
  # 所以拿掉授權後工作區仍乾淨、id 不變。
  mv "$R/lzfse2/LICENSE" "$TMP/lzfse2-LICENSE"
  relf_refuses "a tree without lzfse2/LICENSE" "lzfse2/LICENSE is missing"
  mv "$TMP/lzfse2-LICENSE" "$R/lzfse2/LICENSE"
  cp "$TMP/vf.pub" "$R/version-$PLAT.txt"
  make_fake 0.1.0 "$id"
fi

# ---------------------------------------------------------------------
# release.zsh for a musl cross target, which it checks from the file. The stand-in is a small
# static aarch64 C program carrying the identity text, built with the Static Linux SDK's
# sysroot; without the SDK and the swift.org toolchain this part is skipped.
# release.zsh 處理 musl 交叉目標，它從檔案檢查。替身是一個帶著 identity 文字的小型靜態 aarch64 C
# 程式，用 Static Linux SDK 的 sysroot 建出；沒有 SDK 與 swift.org toolchain 時這一段略過。
# ---------------------------------------------------------------------
# The newest installed toolchain and the newest installed SDK, each on its own unless
# SWIFT_TOOLCHAIN / SWIFT_STATIC_SDK says otherwise. Only clang and the sysroot are used, to build
# a C stand-in, so the two need not be the same Swift version. Until 2026-11-25 both were fixed at
# 6.4.0, and once this Mac's toolchain became 6.4.3 these 8 cases were skipped without anyone
# noticing.
# 已安裝的最新 toolchain 與最新 SDK，各取各的，除非 SWIFT_TOOLCHAIN／SWIFT_STATIC_SDK 另外指定。
# 只用到 clang 與 sysroot 來建一個 C 替身，所以兩者的 Swift 版本不必相同。到 2026-11-25 為止兩者都
# 寫死 6.4.0，這台 Mac 的 toolchain 換成 6.4.3 之後，這 8 個案例就這樣被略過而沒人察覺。
if [[ -n ${SWIFT_TOOLCHAIN:-} ]]; then
  xtc_root=$SWIFT_TOOLCHAIN
else
  xtc_roots=( $HOME/Library/Developer/Toolchains/swift-<->.<->.<->-RELEASE.xctoolchain(N-/nOn) )
  xtc_root=${xtc_roots[1]:-}
fi
if [[ -n ${SWIFT_STATIC_SDK:-} ]]; then
  xsdk_root=$SWIFT_STATIC_SDK
else
  xsdk_roots=( $HOME/Library/org.swift.swiftpm/swift-sdks/swift-<->.<->.<->-RELEASE_static-linux-*.artifactbundle/swift-*-RELEASE_static-linux-*/swift-linux-musl(N-/nOn) )
  xsdk_root=${xsdk_roots[1]:-}
fi
XTC=$xtc_root/usr/bin
XSDK=()
[[ -n $xsdk_root ]] && XSDK=( $xsdk_root/musl-*.sdk/aarch64(N/) )
if [ "$OS" != macos ] || [ -z "$xtc_root" ] || [ ! -x "$XTC/clang" ] || (( ${#XSDK} != 1 )) || ! command -v zstd >/dev/null 2>&1; then
  echo "SKIP: release.zsh cross cases (needs macOS, the swift.org toolchain, the Static Linux SDK and zstd)"
else
  echo "cross cases: toolchain ${xtc_root:A:t}, SDK ${xsdk_root:h:t} / 交叉案例使用的 toolchain 與 SDK"
  X=$TMP/cross
  mkdir -p "$X/release/linux-aarch64" "$X/zlib"
  cp "$ROOT/release.zsh" "$ROOT/build_id.zsh" "$ROOT/platform.zsh" "$ROOT/stripped.zsh" "$X/"
  print 0.1.0 > "$X/VERSION"
  print 'licence' > "$X/LICENSE"; print 'readme' > "$X/README.md"; print 'readme' > "$X/README.zh-TW.md"
  print 'zlib licence' > "$X/zlib/LICENSE"
  cp -R "$ROOT/licenses" "$X/"
  print -l 'swift_tar_version=20260101-000000' 'zlib_linkage=static' 'lzfse2=excluded' \
    'swift_stdlib_linkage=static' 'libc=musl-1.2.5' > "$X/version-musl-aarch64.txt"
  print -l '/release/' '/dist/' > "$X/.gitignore"
  ( cd "$X" && quiet_git init -q && quiet_git add . && quiet_git commit -qm cross )
  xid=$(swift_tar_build_id "$X")
  xcc() {   # xcc <identity text> [keep] -- the stand-in binary, stripped like the real one unless keep
    local -a strip_flag=(-s)
    [[ ${2:-} == keep ]] && strip_flag=()
    print -r -- "const char id[] = \"$1\"; int main(void) { return id[0] == 0; }" > "$TMP/x.c"
    "$XTC/clang" --target=aarch64-unknown-linux-musl --sysroot="${XSDK[1]}" \
      -resource-dir "${XSDK[1]}/usr/lib/swift/clang" -fuse-ld=lld -rtlib=compiler-rt -static $strip_flag \
      "$TMP/x.c" -o "$X/release/linux-aarch64/swift_tar"
  }
  xrel() { rc=0; ( cd "$X" && SWIFT_TAR_PLATFORM=musl-aarch64 ./release.zsh ) > "$TMP/x.out" 2>&1 || rc=$?; }
  XSTEM=swift_tar-0.1.0-linux-aarch64-musl
  xcc "swift_tar 0.1.0 ($xid)"
  xrel
  if [ "$rc" = 0 ] && [ -s "$X/dist/$XSTEM.tar.zst" ] && [ -s "$X/dist/$XSTEM.tar.zst.sha256" ] && grep -q 'NOT RUN here' "$TMP/x.out"; then
    ok "release.zsh, cross: a static aarch64 binary carrying its identity is packed as $XSTEM and marked not run"
  else
    bad "release.zsh, cross: packs $XSTEM and marks it not run (rc $rc; $(tr '\n' '|' < "$TMP/x.out"))"
  fi
  # Every third-party licence in licenses/ ships in a Linux archive: the static musl binary links
  # all of them in (licenses/README.md).
  # licenses/ 裡的每一份第三方授權都隨 Linux 封存出貨：靜態 musl 執行檔把它們全部連入（licenses/README.md）。
  # msvc-redist-NOTICE.txt is Windows-only (Visual C++ runtime DLLs). / 只屬 Windows。
  want=$(cd "$ROOT/licenses" && print -l *.txt | grep -v -x 'msvc-redist-NOTICE.txt' | sort | tr '\n' ' ')
  got=$(zstd -dq -c "$X/dist/$XSTEM.tar.zst" | tar -tf - | sed -n "s:^$XSTEM/::p" | grep -E -v '^(swift_tar|version\.txt|README.*|swift_tar-LICENSE\.txt|zlib-LICENSE\.txt)?$' | sort | tr '\n' ' ')
  check "release.zsh, cross: the archive carries every licence in licenses/" "$got" "$want"
  rm -rf "$X/dist"
  # A cross binary is not stripped by release.zsh (it is compared byte for byte with the build),
  # so one linked without --strip-all is refused.
  # 交叉建置的執行檔不由 release.zsh strip（它要與建置逐位元組比對），所以沒以 --strip-all 連結的會被拒絕。
  xcc "swift_tar 0.1.0 ($xid)" keep
  xrel
  if [ "$rc" = 1 ] && grep -q 'is not stripped' "$TMP/x.out" && [ ! -e "$X/dist/$XSTEM.tar.zst" ]; then ok "release.zsh, cross: an unstripped binary is refused"
  else bad "release.zsh, cross: an unstripped binary is refused (rc $rc; $(tr '\n' '|' < "$TMP/x.out"))"; fi
  rm -rf "$X/dist"
  xcc "swift_tar 0.1.0 ($xid)"
  # The cross branch writes its .sha256 through the same write_sha256 (see the native cases).
  # Here, before the licence is dropped below, so the hash is the only thing wrong.
  # 交叉分支經由同一個 write_sha256 寫 .sha256（見原生案例）。放在下方移除授權之前，讓雜湊是唯一
  # 出錯的東西。
  for d in badsum failsum; do
    mkdir -p "$TMP/x$d"
    [ $d = badsum ] && printf '#!/bin/sh\necho "not-a-hash  $2"\n' > "$TMP/x$d/sha256sum" || printf '#!/bin/sh\nexit 1\n' > "$TMP/x$d/sha256sum"
    chmod +x "$TMP/x$d/sha256sum"
    PATH="$TMP/x$d:$PATH" xrel
    [ $d = badsum ] && why='not 64 hex digits' || why='a command failed'
    if [ "$rc" = 1 ] && grep -q "$why" "$TMP/x.out" && [ ! -e "$X/dist/$XSTEM.tar.zst" ]; then ok "release.zsh, cross: a bad sha256 ($d) is refused"
    else bad "release.zsh, cross: a bad sha256 ($d) is refused (rc $rc; $(tr '\n' '|' < "$TMP/x.out"))"; fi
    rm -rf "$X/dist"
  done
  # A licence missing from a committed tree is refused, and nothing is left in dist/.
  # 已提交的樹裡少了一份授權就拒絕，dist/ 也不留東西。
  ( cd "$X" && quiet_git rm -q licenses/musl-COPYRIGHT.txt && quiet_git commit -qm 'drop musl licence' )
  xcc "swift_tar 0.1.0 ($(swift_tar_build_id "$X"))"
  xrel
  if [ "$rc" = 1 ] && grep -q 'licenses/musl-COPYRIGHT.txt is missing' "$TMP/x.out" && [ ! -e "$X/dist/$XSTEM.tar.zst" ]; then ok "release.zsh, cross: a missing licence file is refused"
  else bad "release.zsh, cross: a missing licence file is refused (rc $rc; $(tr '\n' '|' < "$TMP/x.out"))"; fi
  rm -rf "$X/dist"
  xcc "swift_tar 0.1.0 (0123abcd)"
  xrel
  if [ "$rc" = 1 ] && grep -q 'does not carry' "$TMP/x.out" && [ ! -e "$X/dist/$XSTEM.tar.zst" ]; then ok "release.zsh, cross: a binary without this checkout's identity is refused"
  else bad "release.zsh, cross: a binary without this checkout's identity is refused (rc $rc; $(tr '\n' '|' < "$TMP/x.out"))"; fi
  rm -rf "$X/dist"
  rc=0; ( cd "$X" && SWIFT_TAR_PLATFORM=musl-sparc ./release.zsh ) > "$TMP/x.out" 2>&1 || rc=$?
  check "release.zsh, cross: an unknown SWIFT_TAR_PLATFORM is refused" "$rc" 1
fi

# ---------------------------------------------------------------------
# win_dlls.zsh: which runtime DLLs the Windows archive carries, with a stand-in objdump that
# prints <pe>.imports as llvm-objdump's "DLL Name:" lines (CRLF, as on Windows).
# win_dlls.zsh：Windows 封存帶哪些 runtime DLL。替身 objdump 把 <pe>.imports 印成 llvm-objdump 的
# 「DLL Name:」行（CRLF，與 Windows 上相同）。
# ---------------------------------------------------------------------
source "$ROOT/win_dlls.zsh"
W=$TMP/win
mkdir -p "$W/rt"
for d in swiftCore.dll Foundation.dll FoundationXML.dll msvcp140.dll vcruntime140.dll concrt140.dll; do : > "$W/rt/$d"; done
: > "$W/swift_tar.exe"
print -l KERNEL32.dll swiftCore.dll Foundation.dll > "$W/swift_tar.exe.imports"
print -l swiftCore.dll MSVCP140.dll api-ms-win-crt-runtime-l1-1-0.dll > "$W/rt/Foundation.dll.imports"
print -l VCRUNTIME140.dll KERNEL32.dll > "$W/rt/swiftCore.dll.imports"
print -l libxml2.dll concrt140.dll > "$W/rt/FoundationXML.dll.imports"
print -l '#!/bin/zsh' '[[ -r $2.imports ]] || exit 0' \
  'while IFS= read -r l; do printf "    DLL Name: %s\r\n" "$l"; done < "$2.imports"' > "$W/objdump"
chmod 755 "$W/objdump"
got=$(swift_tar_win_dlls "$W/objdump" "$W/swift_tar.exe" "$W/rt" | sed "s:^$W/rt/::" | sort | tr '\n' ' ')
check "win_dlls: only the import closure ships, under the directory's own spelling" "$got" \
  "Foundation.dll msvcp140.dll swiftCore.dll vcruntime140.dll "
# An objdump that fails is an error, not an empty import list (2026-10-31 review S3).
# objdump 失敗是錯誤，不是空的 import 清單（2026-10-31 審查 S3）。
print -l '#!/bin/zsh' 'exit 3' > "$W/objdump-fails"; chmod 755 "$W/objdump-fails"
rc=0; swift_tar_win_dlls "$W/objdump-fails" "$W/swift_tar.exe" "$W/rt" > "$TMP/wd.out" 2>&1 || rc=$?
check "win_dlls: a failing objdump makes it fail" "$rc" 1
# The notice decision must not depend on order (2026-10-20: it shipped only when an MSVC DLL came
# first). / 附說明與否不得取決於順序（2026-10-20：只有 MSVC DLL 排第一時才附）。
rc=0; swift_tar_ships_msvc_runtime "$W/rt/Foundation.dll" "$W/rt/swiftCore.dll" "$W/rt/msvcp140.dll" || rc=$?; check "win_dlls: an MSVC DLL that comes last still counts" "$rc" 0
rc=0; swift_tar_ships_msvc_runtime "$W/rt/Foundation.dll" "$W/rt/VCRUNTIME140.DLL" || rc=$?; check "win_dlls: an upper-case MSVC name counts" "$rc" 0
rc=0; swift_tar_ships_msvc_runtime "$W/rt/Foundation.dll" "$W/rt/swiftCore.dll" || rc=$?; check "win_dlls: no MSVC DLL, no notice" "$rc" 1
# swift_tar_win_unshipped, what verify_release-win.zsh asks of an extracted archive: every import is
# shipped, an API set, or in System32 -- and a Visual C++ runtime DLL counts only when shipped.
# Each verdict has a case on either side.
# swift_tar_win_unshipped，即 verify_release-win.zsh 對解開後封存的要求：每個 import 都有隨附、是 API
# set、或在 System32——Visual C++ runtime DLL 只有隨附才算數。每種判定兩邊各有一個案例。
U=$W/unshipped
mkdir -p "$U/pkg" "$U/sys"
for d in KERNEL32.dll ucrtbase.dll vcruntime140.dll; do : > "$U/sys/$d"; done
: > "$U/pkg/swift_tar.exe"; : > "$U/pkg/swiftCore.dll"; : > "$U/pkg/MSVCP140.dll"
print -l KERNEL32.dll swiftCore.dll msvcp140.dll api-ms-win-crt-runtime-l1-1-0.dll > "$U/pkg/swift_tar.exe.imports"
print -l ucrtbase.dll KERNEL32.DLL > "$U/pkg/swiftCore.dll.imports"
rc=0; swift_tar_win_unshipped "$W/objdump" "$U/pkg" "$U/sys" > "$TMP/wu.out" 2>&1 || rc=$?
check "win_unshipped: shipped, API set and System32 imports pass" "$rc:$(<$TMP/wu.out)" "0:"
print -l VCRUNTIME140.dll >> "$U/pkg/swiftCore.dll.imports"
rc=0; swift_tar_win_unshipped "$W/objdump" "$U/pkg" "$U/sys" > "$TMP/wu.out" 2>&1 || rc=$?
check "win_unshipped: a Visual C++ DLL found only in System32 fails" "$rc:$(grep -c 'VCRUNTIME140.dll: Visual C++' $TMP/wu.out)" "1:1"
: > "$U/pkg/vcruntime140.dll"
print -l Foundation.dll >> "$U/pkg/swift_tar.exe.imports"
rc=0; swift_tar_win_unshipped "$W/objdump" "$U/pkg" "$U/sys" > "$TMP/wu.out" 2>&1 || rc=$?
check "win_unshipped: an import neither shipped nor in System32 fails" "$rc:$(grep -c 'Foundation.dll: neither shipped' $TMP/wu.out)" "1:1"
rc=0; swift_tar_win_unshipped "$W/objdump-fails" "$U/pkg" "$U/sys" > "$TMP/wu.out" 2>&1 || rc=$?
check "win_unshipped: a failing objdump makes it fail" "$rc" 2
# The runtime that ships is the one recorded at build time, not the newest installed: with 6.4.0
# recorded and 6.5.0 beside it, release.zsh used to take 6.5.0 (2026-10-30 review, item 5).
# 出貨的 runtime 是建置時記下的那份，而非已安裝的最新版：記錄為 6.4.0、旁邊有 6.5.0 時，release.zsh
# 原本會拿 6.5.0（2026-10-30 審查第 5 項）。
mkdir -p "$W/Runtimes/6.4.0/usr/bin" "$W/Runtimes/6.5.0/usr/bin" "$W/Runtimes/6.3.0/usr/bin"
: > "$W/Runtimes/6.4.0/usr/bin/swiftCore.dll"; : > "$W/Runtimes/6.5.0/usr/bin/swiftCore.dll"
printf '%s\n' "$W/Runtimes/6.4.0/usr/bin" > "$W/swift_tar.exe.runtime"
rc=0; got=$(swift_tar_win_runtime "$W/swift_tar.exe") || rc=$?
check "win_runtime: the recorded runtime ships, not the newer one beside it" "$rc:$got" "0:$W/Runtimes/6.4.0/usr/bin"
printf '%s\n' "$W/Runtimes/6.3.0/usr/bin" > "$W/swift_tar.exe.runtime"
rc=0; swift_tar_win_runtime "$W/swift_tar.exe" >/dev/null || rc=$?
check "win_runtime: a recorded runtime without swiftCore.dll is refused" "$rc" 2
rm -f "$W/swift_tar.exe.runtime"
rc=0; swift_tar_win_runtime "$W/swift_tar.exe" >/dev/null || rc=$?
check "win_runtime: no record is refused, never guessed" "$rc" 1
# release.zsh itself must ask the record, not glob Runtimes/ again: the cases above prove nothing
# about a release.zsh that stopped calling the function.
# release.zsh 本身必須問紀錄，而不是再去 glob Runtimes/：若 release.zsh 不再呼叫該函式，上面的案例
# 什麼也證明不了。
calls=$(grep -c 'swift_tar_win_runtime "\$BIN"' "$ROOT/release.zsh" || true)  # 0 matches is the failure being checked / 0 筆正是要檢查的失敗
globs=$(grep -c 'Runtimes/\*' "$ROOT/release.zsh" || true)                     # 0 matches is the passing case / 0 筆才是通過
check "release.zsh: ships the recorded runtime and globs no Runtimes/" "$calls:$globs" "1:0"
# package_win.zsh had the same flaw the other way round: the first swiftCore.dll under Runtimes/**,
# the OLDEST installed (2026-10-30 review, finding I).
# package_win.zsh 有同一個缺陷、方向相反：Runtimes/** 底下第一個 swiftCore.dll，也就是「最舊」的
# 那份（2026-10-30 審查，發現 I）。
calls=$(grep -c 'swift_tar_win_runtime "\$exe"' "$ROOT/package_win.zsh" || true)  # 0 matches is the failure being checked / 0 筆正是要檢查的失敗
globs=$(grep -c 'Runtimes/\*' "$ROOT/package_win.zsh" || true)                     # 0 matches is the passing case / 0 筆才是通過
check "package_win.zsh: packages the recorded runtime and globs no Runtimes/" "$calls:$globs" "1:0"

# ---------------------------------------------------------------------
# publish_rewrite.zsh on copies of the real package files.
# publish_rewrite.zsh，在真實套件檔的複本上跑。
# ---------------------------------------------------------------------
FORMULA_SRC=$ROOT/Formula/swift_tar.rb
MANIFEST_SRC=${SWIFT_TAR_SCOOP_MANIFEST:-$ROOT/../bucket/swift_tar.json}
if [ ! -r "$MANIFEST_SRC" ]; then
  echo "SKIP: scoop manifest cases ($MANIFEST_SRC is not here; it lives in the parent lzfse2 repository)"
fi
P=$TMP/pub
mkdir -p "$P"
cp "$FORMULA_SRC" "$P/swift_tar.rb"
[ -r "$MANIFEST_SRC" ] && cp "$MANIFEST_SRC" "$P/swift_tar.json"
H1=$(printf 'a%.0s' {1..64}); H2=$(printf 'b%.0s' {1..64})
# Each rewrite runs in a subshell, as publish.zsh's die exits.
# 每次改寫都在子 shell 裡跑，因為 publish.zsh 的 die 會結束行程。
rw() {   # rw <version> <function> <args...>
  ( VERSION=$1; base_url=https://github.com/raliclo/swift_tar/releases/download/v$1
    say() { print -r -- "$1" }; die() { print -ru2 -- "$1"; exit 1 }
    . "$ROOT/publish_rewrite.zsh"; "${@:2}" ) > "$TMP/rw.out" 2>&1
}
# The version the Formula is at now, not a literal: this was 0.1.0, and once the Formula
# moved to 0.1.1 the first rewrite left the file holding both, which rewrite_version rightly
# refuses (2026-10-22 review). The history comment names it too, so that leaving the comment
# alone is something the rewrite could get wrong.
# Formula 目前的版本，而不是寫死的字面：這裡原本是 0.1.0，Formula 進到 0.1.1 之後，第一次改寫
# 讓檔案同時含有兩個版本，而 rewrite_version 正確地拒絕了（2026-10-22 審查）。history 註解也寫
# 這個版本，「註解保持不動」才是改寫有可能做錯的事。
CUR=$(sed -n 's/^  version "\(.*\)"$/\1/p' "$FORMULA_SRC")
# 改寫目標也由 CUR 推得（下一個 patch 版），不寫字面：原本寫死 0.2.0，04de5cc 把 Formula 發布到
# 0.2.0 之後改寫變成無作用，三項失敗；scoop 那段更糟——套件檔也已是 0.2.0，「含有 0.2.0」永遠成立，
# 成了不可能失敗的檢查。（2026-11-07 Swift_tar-W11 回報）
# The rewrite target is derived from CUR too (the next patch), not a literal: it was 0.2.0, so once
# 04de5cc published the Formula at 0.2.0 the rewrite did nothing and three checks failed; worse,
# the scoop manifest was at 0.2.0 as well, so "carries 0.2.0" held regardless and could not fail.
# (Reported 2026-11-07 by Swift_tar-W11.)
NEXT=${CUR%.*}.$(( ${CUR##*.} + 1 ))
check "Formula: its version is read" "$([[ $CUR == [0-9]*.[0-9]*.[0-9]* ]] && print ok || print "[$CUR]")" ok
rc=0; rw "$CUR" rewrite_pair "$P/swift_tar.rb" "swift_tar-$CUR-macos-arm64.tar.zst" "$H1" || rc=$?
check "Formula: the macOS arm64 url and sha256 are rewritten" "$rc:$(grep -c "$H1" "$P/swift_tar.rb")" "0:1"
print -r -- "  # history: $CUR shipped first" >> "$P/swift_tar.rb"
rc=0; rw $NEXT rewrite_version "$P/swift_tar.rb" rb || rc=$?
check "Formula: every data line moves to $NEXT" "$rc:$(grep -v '^ *#' "$P/swift_tar.rb" | grep -cF "$CUR")" "0:0"
check "Formula: the url, the version and the test line carry $NEXT" "$(grep -cF "$NEXT" "$P/swift_tar.rb")" 3
check "Formula: a comment naming $CUR as history is left alone" "$(grep -cF "history: $CUR shipped first" "$P/swift_tar.rb")" 1
rc=0; rw $NEXT rewrite_pair "$P/swift_tar.rb" swift_tar-$NEXT-macos-arm64.tar.zst "$H2" || rc=$?
check "Formula: then the new archive's hash replaces the old" "$rc:$(grep -c "$H2" "$P/swift_tar.rb"):$(grep -c "$H1" "$P/swift_tar.rb")" "0:1:0"
# Through a temp file: GNU grep refuses to append to its own input ("input file is also the
# output", exit 2), which ended this script on Windows; BSD grep allows it.
# 經由暫存檔：GNU grep 拒絕附加到自己的輸入（「input file is also the output」，exit 2），在 Windows
# 上讓這支腳本中途結束；BSD grep 允許。
grep '^  url ' "$P/swift_tar.rb" > "$TMP/url.line"
cat "$TMP/url.line" >> "$P/swift_tar.rb"
rc=0; rw $NEXT rewrite_pair "$P/swift_tar.rb" swift_tar-$NEXT-macos-arm64.tar.zst "$H1" || rc=$?
check "Formula: two urls for one platform are refused" "$rc:$(grep -c 'expected one url' "$TMP/rw.out")" "1:1"
# A two-digit major: the old glob read "10.2.3" as "0.2.3", rewrote it to "110.2.4" and then died
# on its own leftover check -- after gh release create, so the release was already public.
# 兩位數的主版號：舊的 glob 把 "10.2.3" 讀成 "0.2.3"，改寫成 "110.2.4" 後被自己的殘留檢查擋下——
# 而那發生在 gh release create 之後，release 已經公開。
sed "s/$CUR/10.2.3/g" "$FORMULA_SRC" > "$P/ten.rb"
rc=0; rw 10.2.4 rewrite_version "$P/ten.rb" rb || rc=$?
check "Formula: a two-digit major version is read whole" "$rc:$(grep -c '110\.2\.4' "$P/ten.rb"):$(grep -c '10\.2\.4' "$P/ten.rb")" "0:0:3"
if [ -r "$P/swift_tar.json" ]; then
  rc=0; rw $NEXT rewrite_version "$P/swift_tar.json" json || rc=$?
  check "scoop: version, url and extract_dir move to $NEXT" "$rc:$(grep -cF "$NEXT" "$P/swift_tar.json")" "0:3"
  check "scoop: the autoupdate template keeps its literal \$version" "$(grep -c 'v$version/swift_tar-$version-windows-x86_64' "$P/swift_tar.json")" 1
  rc=0; rw $NEXT rewrite_pair "$P/swift_tar.json" swift_tar-$NEXT-windows-x86_64.tar.zst "$H2" || rc=$?
  check "scoop: the Windows hash is rewritten, the template left alone" "$rc:$(grep -c "$H2" "$P/swift_tar.json")" "0:1"
  # sed alone, not grep | sed: with no match grep exits 1 and pipefail ended the script here,
  # instead of failing this one case (seen on Windows with a stale parent manifest).
  # 只用 sed，不用 grep | sed：沒有比對到時 grep exit 1，pipefail 會在這裡結束腳本，而不是只讓這一項
  # 失敗（在 Windows 上以過舊的上層套件檔遇到）。
  extract=$(sed -n 's/.*"extract_dir": "\(swift_tar-0[^"]*\)".*/\1/p' "$P/swift_tar.json")
  check "scoop: extract_dir names the archive's directory" "$extract" swift_tar-$NEXT-windows-x86_64
fi

# ---------------------------------------------------------------------
# publish.zsh: the refusals before anything outward-facing.
# publish.zsh：碰任何對外東西之前的拒絕。
# ---------------------------------------------------------------------
rc=0; "$ROOT/publish.zsh" 0.1 >/dev/null 2>&1 || rc=$?
check "publish.zsh refuses a two-part version" "$rc" 2
rc=0; "$ROOT/publish.zsh" --publish >/dev/null 2>&1 || rc=$?
check "publish.zsh refuses an option where the version goes" "$rc" 2
rc=0; out=$("$ROOT/publish.zsh" 9.9.9 2>&1) || rc=$?
if [ "$rc" = 1 ] && [[ $out == *"VERSION says"* ]]; then ok "publish.zsh refuses a version that is not VERSION's"
else bad "publish.zsh refuses a version that is not VERSION's (rc $rc: $out)"; fi
# An unpushed commit on a detached HEAD, which is what building at a tag looks like. The old guard
# asked `rev-list @{upstream}..HEAD 2>/dev/null`; a detached HEAD has no upstream, so it printed
# nothing and let the commit through. Run in a clone whose origin is this repository, so the
# fetch stays local and the commit never reaches it. Only the refusal is tested: past the guard
# publish.zsh goes on to gh.
# detached HEAD 上一個未推送的 commit——在 tag 上建置就是這個樣子。舊的檢查問的是
# `rev-list @{upstream}..HEAD 2>/dev/null`；detached HEAD 沒有 upstream，於是什麼都不印，讓那個
# commit 通過。在一個 origin 指向本 repo 的 clone 裡跑，fetch 留在本機，commit 也不會到達本 repo。
# 只測拒絕：通過這道檢查之後 publish.zsh 會接著去碰 gh。
# A fake gh comes first on PATH, so that a guard that regressed stops at "gh is not
# authenticated" instead of reaching GitHub. / PATH 最前面放一個假的 gh，退化的檢查就會停在
# 「gh 尚未登入」，而不會碰到 GitHub。
if [ -r "$MANIFEST_SRC" ]; then
  mkdir -p "$TMP/fakebin"
  printf '#!/bin/sh\necho "fake gh: $*" >&2\nexit 1\n' > "$TMP/fakebin/gh"; chmod +x "$TMP/fakebin/gh"
  C=$TMP/pubclone
  git clone -q --shared "$ROOT" "$C"
  git -C "$C" checkout -q --detach
  # The unpushed commit carries this tree's publish.zsh, so it is the script under test that
  # runs, not the committed one. / 未推送的 commit 帶著本工作區的 publish.zsh，所以跑的是受測的
  # 腳本，而不是已提交的那份。
  cp "$ROOT/publish.zsh" "$C/publish.zsh"
  git -C "$C" -c user.name=test -c user.email=test@invalid commit -q --allow-empty -am unpushed
  rc=0; out=$(PATH="$TMP/fakebin:$PATH" SWIFT_TAR_SCOOP_MANIFEST=$MANIFEST_SRC "$C/publish.zsh" "$(<"$C/VERSION")" 2>&1) || rc=$?
  if [ "$rc" = 1 ] && [[ $out == *"HEAD is on no origin branch"* ]]; then ok "publish.zsh refuses an unpushed commit on a detached HEAD"
  else bad "publish.zsh refuses an unpushed commit on a detached HEAD (rc $rc: $out)"; fi
  # The other side: the same detached commit once it is on an origin branch passes the guard and
  # stops at the fake gh. Without this a guard that refused everything would pass the case above.
  # The origin here is a bare copy, so the push never reaches this repository.
  # 另一側：同一個 detached commit 推上 origin 的分支之後要通過這道檢查，停在假的 gh。少了這一項，
  # 一道什麼都拒絕的檢查也會通過上面那個案例。這裡的 origin 是一份 bare 複本，push 不會到達本 repo。
  B=$TMP/pub.git; C2=$TMP/pubclone2
  git clone -q --bare --shared "$ROOT" "$B"
  git clone -q --shared "$B" "$C2"
  git -C "$C2" checkout -q --detach
  cp "$ROOT/publish.zsh" "$C2/publish.zsh"
  git -C "$C2" -c user.name=test -c user.email=test@invalid commit -q --allow-empty -am pushed
  git -C "$C2" push -q origin HEAD:refs/heads/pushed
  rc=0; out=$(PATH="$TMP/fakebin:$PATH" SWIFT_TAR_SCOOP_MANIFEST=$MANIFEST_SRC "$C2/publish.zsh" "$(<"$C2/VERSION")" 2>&1) || rc=$?
  if [ "$rc" = 1 ] && [[ $out == *"gh is not authenticated"* ]] && [[ $out != *"HEAD is on no origin branch"* ]]; then
    ok "publish.zsh lets a detached HEAD that is on an origin branch through"
  else bad "publish.zsh lets a detached HEAD that is on an origin branch through (rc $rc: $out)"; fi
  # A version without release-notes/<X.Y.Z>.md is refused before anything else is asked. The
  # cases above are the other side: their clones carry the notes and get past this check.
  # 沒有 release-notes/<X.Y.Z>.md 的版本，在問任何其他事之前就被拒絕。上面的案例就是另一側：它們的
  # clone 帶著 notes，通過了這道檢查。
  C3=$TMP/pubclone3
  git clone -q --shared "$ROOT" "$C3"
  cp "$ROOT/publish.zsh" "$C3/publish.zsh"
  # Committed, not just deleted: the clean-tree check comes first and would refuse a deletion.
  # 要提交，不能只刪：工作區乾淨檢查排在前面，會先拒絕未提交的刪除。
  git -C "$C3" rm -q "release-notes/$(<"$C3/VERSION").md"
  git -C "$C3" -c user.name=test -c user.email=test@invalid commit -q -am 'no notes'
  rc=0; out=$(PATH="$TMP/fakebin:$PATH" SWIFT_TAR_SCOOP_MANIFEST=$MANIFEST_SRC "$C3/publish.zsh" "$(<"$C3/VERSION")" 2>&1) || rc=$?
  if [ "$rc" = 1 ] && [[ $out == *"write the release notes for"* ]]; then ok "publish.zsh refuses a version without release notes"
  else bad "publish.zsh refuses a version without release notes (rc $rc: $out)"; fi
fi

# ---------------------------------------------------------------------
# publish_raw.zsh: the uncompressed assets, on archives shaped like the real ones.
# publish_raw.zsh：未壓縮資產，在形狀與真實封存相同的封存上跑。
# ---------------------------------------------------------------------
R=$TMP/raw
mkdir -p "$R"
# fake_archive <platform> <file...>: swift_tar-9.9.9-<platform>.tar.zst holding those files
# (each containing its own name) beside a licence and a README, as release.zsh lays them out.
# fake_archive <平台> <檔案...>：swift_tar-9.9.9-<平台>.tar.zst，內含那些檔案（內容是各自的檔名），
# 旁邊放授權與 README，與 release.zsh 的排列相同。
fake_archive() {
  local plat=$1 d=$R/src/swift_tar-9.9.9-$1 f
  rm -rf -- "$d"; mkdir -p -- "$d"
  for f in "${@:2}" swift_tar-LICENSE.txt README.md; do print -r -- "$f" > "$d/$f"; done
  (cd -- "$R/src" && tar -cf - "swift_tar-9.9.9-$plat") | zstd -q -o "$R/swift_tar-9.9.9-$plat.tar.zst" -f
}
raw() {   # raw <platform> [out]: runs raw_assets in a subshell; RAW_ASSETS' names go to $TMP/raw.out
  local out=${2:-$R/out}
  mkdir -p -- "$out"
  ( VERSION=9.9.9
    sha256_of() { if command -v sha256sum >/dev/null 2>&1; then sha256sum -- "$1" | cut -d' ' -f1
                  else openssl dgst -sha256 -r "$1" | cut -d' ' -f1; fi }
    die() { print -ru2 -- "$1"; exit 1 }
    . "$ROOT/publish_raw.zsh"; raw_assets "$R/swift_tar-9.9.9-$1.tar.zst" "$1" "$out"
    print -rl -- ${RAW_ASSETS:t} ) > "$TMP/raw.out" 2>&1
}

fake_archive windows-x86_64 swift_tar.exe swiftCore.dll vcruntime140.dll
rc=0; raw windows-x86_64 || rc=$?
check "raw: a Windows archive is taken apart" "$rc" 0
check "raw: Windows assets are the exe and every DLL, then the manifest, licences and README left out" \
  "$(tr '\n' ' ' < "$TMP/raw.out")" \
  "swift_tar-9.9.9-windows-x86_64-swiftCore.dll swift_tar-9.9.9-windows-x86_64-swift_tar.exe swift_tar-9.9.9-windows-x86_64-vcruntime140.dll swift_tar-9.9.9-windows-x86_64.files.sha256 "
check "raw: an asset holds the archive's bytes for that file" "$(<"$R/out/swift_tar-9.9.9-windows-x86_64-swiftCore.dll")" swiftCore.dll
check "raw: the manifest has one line per asset" "$(wc -l < "$R/out/swift_tar-9.9.9-windows-x86_64.files.sha256" | tr -d ' ')" 3
# The manifest must verify with the tool a consumer would use, from the directory holding the assets.
# 清單必須能用使用端會用的工具，在放資產的目錄裡驗證通過。
if command -v sha256sum >/dev/null 2>&1; then verify_cmd=(sha256sum -c); else verify_cmd=(shasum -a 256 -c); fi
rc=0; (cd -- "$R/out" && $verify_cmd swift_tar-9.9.9-windows-x86_64.files.sha256) >/dev/null 2>&1 || rc=$?
check "raw: the manifest verifies with ${verify_cmd[1]} -c" "$rc" 0
# Control for the check above: a changed asset must fail it. / 上面那項的對照：資產被改過就必須失敗。
print tampered >> "$R/out/swift_tar-9.9.9-windows-x86_64-swiftCore.dll"
rc=0; (cd -- "$R/out" && $verify_cmd swift_tar-9.9.9-windows-x86_64.files.sha256) >/dev/null 2>&1 || rc=$?
check "raw: control: a changed asset fails the manifest" "$rc" 1

fake_archive macos-arm64 swift_tar
rc=0; raw macos-arm64 || rc=$?
check "raw: a macOS archive gives the executable and the manifest" "$rc:$(tr '\n' ' ' < "$TMP/raw.out")" \
  "0:swift_tar-9.9.9-macos-arm64-swift_tar swift_tar-9.9.9-macos-arm64.files.sha256 "

fake_archive windows-arm64 swift_tar.exe
rc=0; raw windows-arm64 "$R/o2" || rc=$?
check "raw: refuses a Windows archive without DLLs" "$rc:$(grep -c 'without any DLL' "$TMP/raw.out")" "1:1"
fake_archive linux-x86_64-musl swift_tar stray.dll
rc=0; raw linux-x86_64-musl "$R/o3" || rc=$?
check "raw: refuses DLLs in a non-Windows archive" "$rc:$(grep -c 'DLLs in a non-Windows archive' "$TMP/raw.out")" "1:1"
fake_archive linux-aarch64-musl README.txt
rc=0; raw linux-aarch64-musl "$R/o4" || rc=$?
check "raw: refuses an archive with no executable" "$rc:$(grep -c 'expected one swift_tar' "$TMP/raw.out")" "1:1"

echo "-----------------------------------------"
echo "PASS: $pass  FAIL: $fail"
[ "$fail" -eq 0 ]
