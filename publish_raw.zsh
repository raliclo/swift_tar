#!/usr/bin/env zsh
# publish_raw.zsh -- the uncompressed assets that publish.zsh adds beside each archive, sourced by
# publish.zsh and by test/test_release.zsh. The caller defines VERSION, sha256_of and die.
# publish_raw.zsh -- publish.zsh 在每份封存旁加上的未壓縮資產；由 publish.zsh 與
# test/test_release.zsh 共同 source。呼叫端要定義 VERSION、sha256_of 與 die。
#
# For a consumer that cannot unpack anything yet: swift-cross-ui's CI opens every archive with
# swift_tar, so swift_tar itself has to arrive without needing zstd and tar (requested by
# Swift-Cross-UI-M4 on 2026-12-19; user's decision: from the next release on, v0.2.2 stays as it
# is). Each file the program needs at run time becomes one asset, named
# swift_tar-<version>-<platform>-<file name>: the executable, and on Windows every DLL beside it.
# Licences and READMEs stay in the archive only. A manifest per platform,
# swift_tar-<version>-<platform>.files.sha256, lists them in sha256sum format, one
# "<sha256>  <asset name>" line each, sorted by asset name.
# 給還不能解開任何東西的使用端：swift-cross-ui 的 CI 一律用 swift_tar 開封存，所以 swift_tar 自己
# 必須不靠 zstd 與 tar 就能取得（Swift-Cross-UI-M4 於 2026-12-19 提出；使用者決定：從下一版起，
# v0.2.2 維持原樣）。程式執行時需要的每個檔案各成一個資產，名稱為
# swift_tar-<版本>-<平台>-<檔名>：執行檔，以及 Windows 上與它放在一起的每個 DLL。授權與 README
# 只留在封存裡。每個平台一份清單 swift_tar-<版本>-<平台>.files.sha256，以 sha256sum 格式逐行列出
# "<sha256>  <資產名稱>"，依資產名稱排序。
#
# Taken from the archive publish.zsh has already checked, never from a build directory, so the
# raw files are byte for byte the ones in the archive that CI verified and attested.
# 取自 publish.zsh 已檢查過的封存，從不取自建置目錄，所以這些檔案與 CI 驗證並簽署來源證明的封存
# 裡的檔案逐 byte 相同。

typeset -ga RAW_ASSETS

raw_assets() {   # raw_assets <archive.tar.zst> <platform> <outdir>; appends to RAW_ASSETS
  setopt local_options extended_glob
  local archive=$1 plat=$2 out=$3
  local stem=swift_tar-$VERSION-$plat
  local work=$out/.raw-$plat
  rm -rf -- "$work"
  mkdir -p -- "$work"
  zstd -dq -c -- "$archive" | (cd -- "$work" && tar -xf -) \
    || die "${archive:t}: cannot unpack it for the raw assets" "${archive:t}：無法為未壓縮資產解開它"
  [[ -d $work/$stem ]] || die "${archive:t} holds no $stem/ directory" "${archive:t} 裡沒有 $stem/ 目錄"

  local -a exes dlls
  # One pattern that reads the directory, not two literal names: under MSYS a stat of
  # "swift_tar" finds swift_tar.exe, so the literal pair counted that file twice (run 50439780085).
  # 用一個會讀目錄的樣式，而不是兩個字面名稱：MSYS 下 stat "swift_tar" 會找到 swift_tar.exe，
  # 於是字面的兩個名稱把同一個檔案算了兩次（run 50439780085）。
  exes=( $work/$stem/swift_tar(|.exe)(.N) )
  dlls=( $work/$stem/*.(#i)dll(.N) )
  (( ${#exes} == 1 )) || die "${archive:t}: expected one swift_tar or swift_tar.exe, found ${#exes}" \
                             "${archive:t}：預期恰好一個 swift_tar 或 swift_tar.exe，找到 ${#exes} 個"
  # A Windows archive without DLLs, or another with some, means the archive is not what this
  # step was written for; say so rather than publish a set that cannot run.
  # Windows 封存沒有 DLL，或其他平台有 DLL，表示封存不是這一步所預期的形狀；直接說出來，而不是發布
  # 一組跑不起來的檔案。
  if [[ $plat == windows-* ]]; then
    [[ ${exes[1]:t} == swift_tar.exe ]] || die "${archive:t}: a Windows archive without swift_tar.exe" "${archive:t}：Windows 封存裡沒有 swift_tar.exe"
    (( ${#dlls} > 0 )) || die "${archive:t}: a Windows archive without any DLL" "${archive:t}：Windows 封存裡沒有任何 DLL"
  else
    (( ${#dlls} == 0 )) || die "${archive:t}: DLLs in a non-Windows archive: ${dlls:t}" "${archive:t}：非 Windows 封存裡有 DLL：${dlls:t}"
  fi

  local manifest=$out/$stem.files.sha256 f name
  local -a names
  # Byte order, so the manifest is the same on every machine: zsh's (o) follows the locale, which
  # put swift_tar.exe before swiftCore.dll under en_US.UTF-8.
  # 依 byte 排序，讓清單在每台機器上都相同：zsh 的 (o) 依 locale 排序，在 en_US.UTF-8 下把
  # swift_tar.exe 排在 swiftCore.dll 之前。
  local LC_ALL=C
  : > "$manifest"
  for f in $exes $dlls; do names+=("$stem-${f:t}"); cp -- "$f" "$out/$stem-${f:t}"; done
  for name in ${(o)names}; do
    print -r -- "$(sha256_of "$out/$name")  $name" >> "$manifest"
    RAW_ASSETS+=("$out/$name")
  done
  RAW_ASSETS+=("$manifest")
  rm -rf -- "$work"
}
