# patch/ — 對 vendored 上游的例外 / exceptions to the vendored upstreams

**規則是「vendored 的上游不改」。這個資料夾是那條規則的例外處。**

例外必須是明示的、可稽核的、且不會靜默消失。這裡的每一份 patch 都要能回答三個問題:
改了什麼、為什麼、以及**上游哪天修好了要怎麼知道**。

The rule is that vendored upstreams are not edited; this folder is where that rule has
exceptions. Each one must say what it changes, why, and how anyone will find out when
upstream makes it unnecessary.

---

## 為什麼需要一個資料夾,而不是直接改 submodule

直接改在 submodule 裡的修正,會在下一次 `sync_all.zsh --update` 時**無聲消失**——那道
指令會把 submodule 切到分支 tip,覆蓋工作區。而消失之後:

- 建置照樣成功
- 測試照樣通過(除非剛好有一項釘住那個行為)
- 只有那個被修掉的行為悄悄回來了

把修改放在這裡、由 `apply_patches.zsh` 重貼,是為了讓「它還在不在」變成**一道可以執行
的指令**,而不是一件要有人記得的事。

An edit made directly inside a submodule disappears at the next `sync_all.zsh --update`,
and after it disappears the build still succeeds and the tests still pass — only the
behaviour is back. Keeping the change here makes "is it still there?" a command.

---

## 平常不必手動執行:建置會自己處理

`build_libarchive.zsh` 會**套用 → 建置 → 還原**,所以 submodule 只在編譯期間是「髒」的,
建置結束後 `git status` 是乾淨的,而剛建好的靜態庫仍帶著修正。

還原用 `trap`,**建置失敗時也會還原**——否則一次失敗的建置會把工作區留在髒狀態,而下一個
人分不出那是 patch 還是自己改的。

這樣安全的理由是:**每一次建置都先套用再還原**,不存在「還原之後某次增量編譯偷偷用到未
修正原始碼」的空隙。

實測:自乾淨工作區跑 `./build.zsh` → 建置過程印出「已套用」→ 結束後
`git -C libarchive status --porcelain` 為 0 行 → 而產出的 ZIP 仍存 NFC,三項正規化斷言
全過。**原始碼已還原,產物仍帶修正。**

`build_libarchive.zsh` applies, builds, then reverts, so the submodule is dirty only while
compiling. The revert runs from a trap so a failed build reverts too. Safe because every
build applies first: there is no window where an incremental compile silently uses unpatched
sources. Verified: after a full build the submodule shows zero changes and the resulting ZIP
still stores NFC.

### 沒有 git 的原始碼包 / A source drop without git

Windows 的 `patch/tool.zsh` 優先選 MSYS2 或 Git for Windows 的 `patch.exe`，跳過
Perl、BusyBox 安裝目錄與 Scoop shim；找不到時明確失敗。macOS／Linux 使用 PATH 上的
`patch`，同樣排除這些來源。測試與建置共用此選擇，不修改使用者的 PATH。
雜湊工具使用 `sha256sum` 或 OpenSSL，不使用 Perl 寫的 `shasum`。

On Windows, `patch/tool.zsh` prefers MSYS2 or Git for Windows' `patch.exe`, excluding
Perl/BusyBox install directories and Scoop shims; it fails explicitly if none is found.
macOS/Linux use patch from PATH with the same exclusions. Tests and builds share this
selection without modifying the user's PATH. Hashing uses sha256sum or OpenSSL, not
the Perl-based shasum.

原始碼包沒有 `.git`，也可能落在完全沒有 git 的機器上（Linux VM 的 guest 就是）。那裡
`apply_patches.zsh` 仍然可用：狀態由腳本自己比對 patch 的文字判斷——patch 新增的每一行都在
檔案裡就是已套用；不全在、而它移除的每一行都還在，就是未套用；其餘為過期——`patch` 指令只
用來做出修改，做完再比對一次。原始碼包沒有會被擋住的升級，所以 `build_libarchive.zsh` 在那裡
套用後**不還原**。

狀態不交給 `patch -R --dry-run` 判斷：Apple 的 patch 2.0 遇到「反向 patch 對上未 patch 的原始碼」
會改為正向套用並以 0 結束，於是沒動過的原始碼會被回報為已套用，接著的 `--revert` 會改寫檔案。只刪不增的 patch 無法用文字比對分辨，會被歸為過期交給人看。

Without git the script reads the state from the patch text itself -- applied when every
added line is in the file, missing when not all are while every removed line still is,
stale otherwise -- uses `patch` only to make the change, and reads the text again
afterwards. A source drop is left patched after the build. The state is not asked of
`patch -R --dry-run`: Apple's patch 2.0 applies a reversed patch forward against
unpatched sources and exits 0. A patch that only deletes cannot be judged this way and is
reported stale.

---

## 手動用法 / Manual usage

```zsh
./patch/apply_patches.zsh            # 套用全部(已套用者略過)
./patch/apply_patches.zsh --check    # 只檢查,不改任何東西;缺任何一份就以 1 結束
./patch/apply_patches.zsh --revert   # 還原全部
./patch/apply_patches.zsh [--check|--revert] libarchive/0004-windows-name-unstatable-entry.patch
                                     # 只處理列出的 patch;名稱對不上就以 2 結束(Windows 建置只用 0004)
                                     # only the listed patches; an unknown name exits 2 (the Windows build uses 0004 alone)
```

`--check` 適合放進提交前的檢查或 CI:**它在 patch 沒套用時以 1 結束**。不過既然建置會
自己套用,`--check` 在建置之外的時機通常會回報「未套用」——那是正常的,不是警訊。它真正
的用途是在**編譯當下**確認,以及檢查 patch 是否已經對不上上游(見下一節的第三種狀態)。

---

## 升級 submodule 的順序

因為建置會自己還原,平常工作區是乾淨的,所以升級通常可以直接:

```zsh
./sync_all.zsh --update libarchive       # 移動 pin
./build.zsh                              # 建置(自動套用 → 建置 → 還原)
# 然後照 sync_all.zsh 印出的六個步驟重測
```

**但若工作區當下是髒的**(例如有人手動套了 patch、或上一次建置被中斷),`sync_all.zsh`
**會跳過那個 submodule**——那是刻意的,它不覆蓋別人未提交的工作。此時要先還原:

```zsh
./patch/apply_patches.zsh --revert       # 先讓工作區乾淨
./sync_all.zsh --update libarchive
```

**跳過還原的後果不是失敗,是什麼都沒發生**:`sync_all.zsh` 印一行「跳過:有本地修改」,
升級沒有進行,而畫面上只是一行提示。

Because the build reverts for you, the tree is normally clean and an upgrade is just
`sync_all.zsh --update` followed by a build. If the tree *is* dirty — someone applied by
hand, or a build was interrupted — sync_all skips that submodule on purpose, so revert
first. Skipping the revert is not a failure; it is nothing happening.

---

## `apply_patches.zsh` 分辨的三種狀態

腳本對每一份 patch 問兩個問題(套得上嗎、反向套得上嗎),得到三種狀態,而**三種要人做
的事完全不同**:

| 狀態 | 意思 | 該做什麼 |
|---|---|---|
| 反向套得上 | 已經在裡面了 | 什麼都不用做 |
| 套得上 | 還沒貼 | 貼上(或 `--check` 時回報缺少) |
| 兩者皆否 | **上游動了** | **需要人判斷** |

第三種是這個腳本存在的主要理由。它可能代表:

- **上游自己修好了** → 該刪掉這份 patch
- **周邊程式碼變了** → 該重做這份 patch

這兩者要做的事相反,腳本不猜,**也絕不用 `--force` 硬套**——硬套出來的結果沒有人驗證過,
而它會看起來像成功。

The third state is why this script exists. It means upstream moved, and whether that calls
for deleting the patch or redoing it is a judgement the script does not make. It never
forces: a forced apply produces something nobody verified and it looks like success.

---

## 目前的 patch / Current patches

### `libarchive/0001-no-apple-nfd-normalisation.patch`

**改什麼**:停用 `archive_string.c` 中 `#if defined(__APPLE__)` 之下的兩處
`SCONV_NORMALIZATION_D`。

**為什麼**:libarchive 在 Apple 平台把檔名正規化為 NFD,其註解說明的理由是
「On Mac OS X, although its filesystem layer automatically convert filenames to NFD...」
——**那描述的是 HFS+**。APFS 不會:它查找時對正規化不敏感、儲存時原樣保留。

實測(本樹,APFS):先建 `caf\xc3\xa9.txt`(NFC)再建 `cafe\xcc\x81.txt`(NFD),磁碟上
只剩**一個**檔案,名稱是 NFC 那一種。**libarchive 轉換了一個檔案系統並未轉換的名稱。**

**後果**:沒有此 patch 時,同一支 swift_tar 的兩條路徑對同一個檔案給出不同的名稱——

```
磁碟      63 61 66 c3 a9        NFC
tar       63 61 66 c3 a9        NFC   （純 Swift,忠實)
zip       63 61 66 65 cc 81     NFD   （經 libarchive)
```

macOS 本機看不出差別(APFS 兩種寫法都找得到同一個檔),但封存的用途是離開這台機器,而
**ext4 對正規化是敏感的**:這種 ZIP 解到 Linux 上會得到一個與原始檔名不同的檔案。

**為什麼不在 bridge 端解**:bridge 端的做法無效——以 `set_pathname_utf8` 從 `pathname`
設回、停用 `hdrcharset=UTF-8`、改從 `sourcepath` 取值,存出來的名稱都仍是 NFD。能清掉
該旗標的 `SCONV_SET_OPT_NORMALIZATION_C` 是內部 API,只有 tar reader 用得到。細節見
`todo/todo.md`。

**上游修好了要怎麼知道**:`apply_patches.zsh` 會在這份 patch 套不上也反套不上時,以
「需要人看」回報並以 1 結束。屆時請先確認上游是否已移除該正規化——若是,刪掉這份
patch,並在 `todo/todo.md` 把該條目結案。

Disables the two Apple-only NFD normalisation sites in libarchive, whose justifying comment
describes HFS+ behaviour that APFS does not have. Without it, swift_tar's tar and ZIP paths
name the same file differently, and the ZIP form is the lossy one once the archive reaches a
normalisation-sensitive filesystem. Bridge-level fixes do not work; the option that would
clear the flag is internal to libarchive.

### `libarchive/0002-zip-store-fifo.patch`

**改什麼**:兩處。
- `archive_write_set_format_zip.c`:型別白名單加入 `AE_IFIFO`。FIFO 不帶資料,所以走與目錄
  相同的分支——大小 0、STORE、Unix 模式(含型別位元)存在外部屬性中。
- `archive_read_support_format_zip.c`:原本把**每個** FIFO 項目都轉成一般檔案;改為只在項目
  帶有資料(串流位元、壓縮後或壓縮前大小非 0)時才轉換,不帶資料的保留為 FIFO。

**為什麼**:讓 ZIP 往返和 tar 一樣保留 FIFO。未修改的 libarchive ZIP 寫出端不接受 FIFO,
而同一棵樹以任何 tar codec 往返都會保留它。

讀取端的轉換是上游刻意的變通:Info-ZIP 從管線讀取時,會把**管線本身**的 stat 當成項目型別
記錄下來,而那個項目帶有管線讀到的資料。這份 patch 保留該變通,只排除「不帶任何資料」的
項目——那不可能是 Info-ZIP 讀管線的結果,**唯一的例外是 Info-ZIP 讀到一條空管線**,那種
項目會解成 FIFO 而非空檔案。已接受此邊界情形。

**相容性**:Info-ZIP `unzip` 與原版 libarchive(實測系統 bsdtar 3.5.3 / libarchive 3.7.4)
都會把這種項目解成空的一般檔案。只有 swift_tar 解回 FIFO。

**上游修好了要怎麼知道**:同 0001——`apply_patches.zsh` 回報「需要人看」時,先確認上游的
ZIP 寫出端是否已接受 FIFO、讀取端是否已區分空項目。若兩者皆是,刪掉這份 patch;
`test/test_zip_fidelity.zsh` 的 FIFO 項目會確認行為仍在。

Lets the ZIP writer store a FIFO as a zero-length entry with its Unix mode, and makes the
reader keep a FIFO entry a FIFO when it carries no data, instead of turning every FIFO entry
into a regular file. The upstream conversion works around Info-ZIP recording a pipe it read
from; such entries carry data and are still converted. The one edge case is an Info-ZIP
entry from an empty pipe, which extracts as a FIFO. Info-ZIP `unzip` and stock bsdtar
extract these entries as empty regular files.

### `libarchive/0003-zip-write-deflated.patch`

**改什麼**:只動 `archive_write_set_format_zip.c`,只增不減。新增一個函式
`archive_write_zip_data_deflated(archive, 資料, 長度, crc32, 未壓縮長度)`:在
`archive_write_header` 之後、取代 `archive_write_data` 呼叫一次,交給它一條**已經壓好的**
raw deflate 串流。它把串流原樣寫出,並記下呼叫端給的 CRC-32 與未壓縮長度——這兩個數字本來是
寫出端自己邊壓邊算的。另加一個旗標 `entry_deflated`,讓 `finish_entry` 不再對沒用到的
壓縮器做 `Z_FINISH`(否則會多寫出一個空的 deflate 區塊)。

**為什麼**:讓 ZIP 以多核心壓縮。libarchive 的 ZIP 寫出端是在寫出每個
成員時才 deflate,只用一個執行緒。ZIP 的每個成員各是一條獨立的 deflate 串流,所以可以由
工作執行緒先壓好,寫出端只負責依序放進去;但 libarchive 沒有「接收已壓縮資料」的入口,
`archive_write_data` 一律會再壓一次。這份 patch 就是那個入口。

**位元組不變**:呼叫端(`libarchive_zip_bridge.c`)用同一份 zlib、同樣的參數(raw deflate、
window 15、memLevel 8、預設策略、等級 6)壓縮,得到的串流與寫出端自己壓的相同。實測
claw-code:`-n 1`(走原本的路徑)與 `-n 2`、`4`、`8`、`10`、`16` 的 sha256 全部相同,也與
不帶這份 patch 的執行檔相同。

**宣告不放進 `archive.h`**:改 `archive.h` 會讓每次建置把整個 libarchive 重新編譯一遍(建置是
「套用 → 建置 → 還原」)。所以原型寫在 `.c` 檔內、函式定義之前,bridge 自己也宣告一次。

**沒有這份 patch 的建置**:bridge 的多執行緒路徑由 `-DSWIFT_TAR_ZIP_PARALLEL` 開啟,只有連結
本樹建出的靜態庫時才會帶(`build_libarchive.zsh` 與 `compile_tar-linux.zsh` 的靜態分支)。
Windows 與「連結 sysroot 共享 libarchive」的 Linux 建置不帶這個旗標,`-c --zip` 維持單一
執行緒,不論 `-n` 為何。`test/test_zip_parallel.zsh` 的最後一項會分辨這兩種建置。

**上游修好了要怎麼知道**:同 0001。若上游的 ZIP 寫出端有了自己的多執行緒 deflate 或
「寫入已壓縮資料」的 API,就該改用它並刪掉這份 patch。

Adds one function to the ZIP writer, `archive_write_zip_data_deflated`, which takes an
entry's data as a finished raw deflate stream plus its CRC-32 and uncompressed length, and
a flag that stops `finish_entry` from flushing the unused compressor. It is what lets the
bridge compress members on worker threads; libarchive's writer deflates on one thread and
has no entry point for data that is already compressed. With the same zlib and settings the
archive is byte-identical (measured across `-n 1` to `16`, and against a binary built
without the patch). The prototype lives in the `.c` file, not `archive.h`, so that a build
does not recompile the whole library. Builds without the patch (Windows, a sysroot's shared
libarchive on Linux) do not define `SWIFT_TAR_ZIP_PARALLEL` and compress on one thread.

### `libarchive/0004-windows-name-unstatable-entry.patch`

**改什麼**:只動 `archive_read_disk_windows.c` 兩處,只增不減。`next_entry` 在 stat 不到檔案、
回傳 `"%ls: Cannot stat"` 之前,先 `archive_entry_copy_pathname_w(entry, tree_current_path(t))`
——同一個函式裡的 `"Couldn't open %ls"` 本來就是先命名再失敗。2026-12-22 起,回傳
`"%ls: Couldn't visit directory"` 之前也這樣做(路徑為空,即運算元本身找不到時除外):目錄在
libarchive 的堆疊上後進先出,`--zip-unsorted` 的 bridge 猜不出是哪一個,曾把讀不到的 `src/locked`
報成 `src/ok`(`test/test_unreadable.zsh`)。

**為什麼**:libarchive 以 `%ls` 把名稱格式化進錯誤字串,在 Windows 上會經 "C" locale 轉換,
大於 U+00FF 的字元各變成一個 `?`。2026-11-07 實測(字碼頁 950):`한글.txt` 與 `😀.txt` 讀不到時,
`-c --zip` 在 0.1.4 與 0.2.0 都回報成 `src/??.txt`,兩者無從分辨;tar 路徑印得對。bridge
(`next_header_action`)改以項目自己的名稱(`entry_sort_name`,UTF-8)組訊息,而 stat 失敗時
項目原本沒有名稱——這份 patch 就是讓它有。

**為什麼不在 bridge 端解**:失敗時 libarchive 不交出任何其他形式的名稱,bridge 只拿得到
已被轉壞的錯誤字串。

**只有 Windows 套用,而且只套這一份**:`build_libarchive-win.zsh` 以
`apply_patches.zsh libarchive/0004-…` 指名套用,建置後在 trap 中還原,還原失敗則讓建置失敗。
0001–0003 不進 Windows:0001 只作用於 Apple;0003 只在
`SWIFT_TAR_ZIP_PARALLEL` 下被呼叫,Windows 不定義它;0002 會讓 ZIP 中不帶資料的 FIFO 項目
維持 FIFO,而 Windows 建不了 FIFO,那種成員在 Windows 解壓時就會從「空檔案」改成「回報略過」。
POSIX 建置照舊套用全部,0004 在那裡改的檔案不會被編譯。

**上游修好了要怎麼知道**:同 0001。若上游在 stat 失敗時已為項目命名,或錯誤字串改以 UTF-8
格式化名稱,刪掉這份 patch;`test/test_zip_fidelity.zsh` 的「unreadable non-ANSI names」
一段(只在 Windows 執行)會確認行為仍在。**要在未提升權限的 shell 執行**:以系統管理員身分執行時
(GitHub runner 即是,run 46664482851)走不到 `Cannot stat` 與 `Couldn't open`,該段會印 SKIP,
即使通過也不能作為刪除這份 patch 的依據(2026-12-01)。

Names the entry before libarchive's Windows disk reader fails with "Cannot stat", as its
"Couldn't open" path already does, so the bridge can report the file under its UTF-8 name;
libarchive formats the name with %ls through the "C" locale, and `한글.txt` and `😀.txt` both
came out as `src/??.txt`. Since 2026-12-22 it does the same before "Couldn't visit directory"
(unless the path is empty: the operand itself was not found), because directories wait on a stack
and the bridge guessed wrong for `--zip-unsorted`, blaming `src/ok` for an unreadable `src/locked`
(`test/test_unreadable.zsh`). Windows applies this patch alone, naming it to `apply_patches.zsh`
and reverting it in a trap; 0001-0003 stay off Windows -- 0001 acts only on Apple, 0003 is
called only under `SWIFT_TAR_ZIP_PARALLEL`, which Windows does not define, and 0002 would turn a data-less FIFO member from an empty file into a skipped one there. POSIX
builds apply everything as before; the file 0004 touches is not compiled on them. Run the
"unreadable non-ANSI names" section of `test/test_zip_fidelity.zsh` unelevated before dropping
this patch: elevated, as on the GitHub runner (run 46664482851), neither message is reached and
the section prints a SKIP, so its pass is no evidence (2026-12-01).
