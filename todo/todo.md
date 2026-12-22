# swift_tar TODO / 待辦

> **Fixed 2026-08-18 / 已修復.** Every defect the blind test turned up in the
> program itself is now fixed, verified, and covered by
> `test/test_blind_findings.zsh` (15 checks): the trailing-slash doubled separator and
> the `--delete` / `-u` breakage it caused, the `< /dev/null` encryption hang,
> the ignored inline `--flag=value` spellings, `--zstd-level`'s odd exit 2, and
> CRLF in the `-t` / `--identify` output on Windows. The suite fails 11 of its
> checks against the previous binary and passes all 15 against this one.
>
> **Nothing is open, 2026-09-06.** *(True as written; the current state is the 2026-10-14
> statement at the foot of this banner. This was the only "nothing is open" line here
> carrying no such marker, which is why the top of the file read as current for 38 days.)*
> The ZIP/tar normalisation split opened and closed
> on the same day: patched in the vendored libarchive, with patch/apply_patches.zsh to
> re-apply it after a submodule update and three byte-level assertions in
> test_blind_findings.zsh to notice if it ever goes missing. Both were checked against
> the unpatched build.
>
> **Still nothing open, 2026-09-17.** *(True as written; superseded on 2026-09-20 by the
> `./` prefix entry above. Kept because what it got wrong is instructive: it was written
> on the same day four mtime defects were being found in this tree, and it did not wait
> to see whether they closed.)* One entry was added and closed the same day:
> macOS was linking liblzma/liblz4/libzstd from homebrew while the tree carried
> submodule pins for all three that nothing built, so a `brew upgrade` could change
> what a release binary contains — and had. Now built statically from the pins by
> `build_codecs.zsh`. It carries two costs worth reading before relying on it.
>
> **2026-09-17：仍無未處理項目。** *（就其寫下當時為真；2026-09-20 已被上方的 `./` 前綴
> 條目取代。保留是因為它錯得有教育意義：它寫於這棵樹上正被找出四個 mtime 缺陷的同一天，
> 卻沒有等到它們是否結案就下了結論。）* 當日新增並同日結案一項：macOS 原本自 homebrew
> 連結 liblzma／liblz4／libzstd，而樹中三者皆有無人建置的 submodule pin，使得一次
> `brew upgrade` 就能改變發行執行檔的內容——而它確實發生過。現已由 `build_codecs.zsh`
> 依 pin 靜態建置。該項附帶兩點代價，依賴它之前請先讀過。
>
> **Opened and closed on 2026-09-20: the `./` prefix.** `swift_tar -cf a.tar -C src .`
> stored `a.txt` where GNU tar 1.35 and bsdtar 3.8.8 both store `./a.txt` -- and so
> does this tool's own ZIP backend, which does not go through the tar namer. `-u`
> keys on the member name, so an update across two tools re-added every member once,
> in both directions. Fixed the same day; five checks pin it. Nothing carries 🔴 as
> this is written, which is a statement about `grep -n '^## .*🔴' todo/todo.md`
> returning nothing, not a claim that the tree is clean -- three of the four defects
> above were found by looking at something else.
>
> **2026-09-20 當日開啟並結案：`./` 前綴。** `swift_tar -cf a.tar -C src .` 存成
> `a.txt`，而 GNU tar 1.35 與 bsdtar 3.8.8 都存成 `./a.txt`——本工具自己的 ZIP 後端亦然，
> 因為它不經過 tar 這邊的命名函式。`-u` 以成員名為鍵，故跨兩種工具的更新會把每個成員各
> 重新加入一次，雙向皆然。當日修正，並以 5 項檢查釘住。撰寫本段時無任何條目標著 🔴——
> 那說的是 `grep -n '^## .*🔴' todo/todo.md` 沒有回報，而不是宣稱這棵樹是乾淨的：上方
> 四個缺陷中有三個，是在查別的東西時撞見的。
>
> **One item open, end of 2026-09-27: verification on Windows and WSL.** Every other item
> opened that day is closed, each with a test shown to fail against the unfixed binary --
> fourteen in all, including two defects found while fixing others (the ZIP backend
> changing source directory mtimes, and an integer overflow beside the pax length check).
> All of it was measured on macOS only; the remaining item lists what each platform must
> rerun. macOS test_blind_findings reads 184/0.
>
> **2026-09-27 結束時：1 項未處理——在 Windows 與 WSL 上驗證。** 當日開啟的其他項目全部
> 結案，每一項都附有對修正前執行檔會失敗的測試——共 14 項，其中兩個是在修別的項目時發現的
> （ZIP 後端改動來源目錄 mtime，以及 pax 長度檢查旁的整數溢位）。這些全部只在 macOS 量過；
> 剩下的那一項列出了每個平台要重跑的內容。macOS 上 test_blind_findings 為 184/0。
>
> **Seven items open, 2026-09-27 (updated).** The three below, plus four added after the
> user's decisions that day: verify every fix on Windows and WSL (all were measured on macOS
> only), make build_zlib-win.zsh and ZIP extraction consistent with their counterparts, and
> store mtime precision the way bsdtar does (scope to be confirmed before implementing).
>
> **2026-09-27（更新）：7 項未處理。** 下方 3 項，加上當日依使用者決定新增的 4 項：在 Windows
> 與 WSL 上驗證所有修正（全部只在 macOS 量過）、讓 build_zlib-win.zsh 與 ZIP 解壓端和各自的
> 對應者一致、mtime 精度跟隨 bsdtar（實作前先確認範圍）。
>
> **Three items open, end of 2026-09-27.** Of the twelve opened that day (eleven from the
> review, one for the macOS 27.2 test failures), ten are closed, each with a test shown to
> fail against the unfixed binary. Still open: the pax record length (not attempted in
> that session), `-x`/`-t` ignoring `--exclude` (split off while fixing the ZIP side), and
> `-c --zip` changing source directory mtimes (found while fixing the 27.2 tests). macOS
> test_blind_findings reads 172/0.
>
> **2026-09-27 結束時：3 項未處理。** 當日開啟的 12 項（審查 11 項，加上 macOS 27.2 的測試
> 失敗 1 項）已結案 10 項，每一項都附有對修正前執行檔會失敗的測試。仍未處理：pax 記錄長度
> （該 session 未處理）、`-x`／`-t` 忽略 `--exclude`（修 ZIP 端時另立）、`-c --zip` 改動來源
> 目錄 mtime（修 27.2 測試時發現）。macOS 上 test_blind_findings 為 172/0。
>
> **Eleven items opened on 2026-09-27 by a whole-tree code review.** Two write outside
> `-C` with exit 0, two crash on crafted input, two silently do the wrong thing, four are
> scripts the same session wrote, and one is a Poly1305 reduction that never runs. Each was
> reproduced or read against the source before being recorded; see the review section
> below. Run `grep -n '^## .*🔴' todo/todo.md` for the current list.
>
> **2026-09-27：全樹程式碼審查開啟 11 項。** 兩項以 rc=0 寫到 `-C` 之外、兩項對構造的
> 輸入崩潰、兩項靜默給出錯誤結果、四項是同一 session 寫的腳本、一項是從不執行的 Poly1305
> 約簡。每一項記錄前都已重現或對照過原始碼，見下方審查一節。現況以
> `grep -n '^## .*🔴' todo/todo.md` 為準。
>
> **Opened 2026-09-20, closed 2026-09-21: a check that could not pass on macOS.** The
> `./` entry's new `the reference tar's -u over this archive adds nothing` asserted a
> property of the reference tar, not of the archive handed to it — macOS ships bsdtar
> 3.5.3, whose `-u` duplicates members over its **own** archive identically, so no
> output from swift_tar could satisfy it. It now compares against that control instead
> of a constant, passes on 3.5.3 and 3.8.8 alike, and still fails against a binary
> rebuilt from `ad285c3~1`, which was measured rather than assumed. macOS now reads
> `PASS: 160 FAIL: 0`; the Windows/WSL counts below predate both changes.
>
> **2026-09-20 開啟、2026-09-21 結案：一條在 macOS 上不可能通過的檢查。** `./` 那個條目新加的
> `the reference tar's -u over this archive adds nothing` 斷言的是**參照 tar 的**性質，而非交給
> 它的封存的性質——macOS 的 bsdtar 3.5.3 對自己的封存也會以相同方式重複成員，故 swift_tar
> 寫出什麼都無法滿足它。現改為與該對照組比對而非與常數比對，在 3.5.3 與 3.8.8 上都通過，且對
> 以 `ad285c3~1` 重建的 binary 仍會失敗——那是實測出來的，不是推論。macOS 現為
> `PASS: 160  FAIL: 0`；下方的 Windows／WSL 數字早於這兩次改動。
>
> **Everything else recorded below is fixed and under regression test** —
> `test/test_blind_findings.zsh` is at 157 checks on Windows and 156 on WSL, all
> passing, and it fails against every earlier binary. Re-derive rather than trust
> this pair — `zsh test/test_blind_findings.zsh | tail -1` on each platform — they
> were measured on 2026-09-20 after the `./` fix and they move whenever a defect is
> found; they read 152 and 151 earlier the same day, before that entry's checks.
> The count read "137 on Windows and 142 on Linux" until then, which was true when
> written on 2026-09-06 and wrong from 2026-09-17, when the mtime work added checks
> on both. "Linux" is this machine's WSL2/Ubuntu/glibc 2.43 build; the macOS figure
> is not restated here because nothing in this session ran it — `21ecf33` reported
> 148 for its own run, before those checks existed. The two
> entries that carried 🔴 on 2026-09-04 were both closed by that date's work:
> `release_matrix.csv2`
> exists (`ef97509`) and holds four rows, and the ZIP backend no longer stores its
> own output (`f0ef58e`). No entry is left marked "recorded, not actioned": the
> case-collision *warning* option was the last one, and it was actioned on
> 2026-08-19 — extraction now **refuses** the colliding member, with `--force` to
> override, which went further than the warning the note had proposed. This
> sentence claimed the opposite for sixteen days while the resolution sat in the
> same section.
>
> This banner said "Nothing is open, 2026-08-19" while two 🔴 entries sat below it,
> one written on 2026-08-26, and it counted 84 checks when the suite had passed
> 130. **A stale banner costs more than a stale entry**, because it is what stops
> anyone reading further: whoever trusts it never reaches the entries that would
> have corrected it. Update it whenever something opens or closes, and run
> `grep -n '^## .*🔴' todo/todo.md` rather than trusting this paragraph — that
> listing cannot go stale. Anchored at `^## ` on purpose: an unanchored grep also
> matches these very sentences, and advice that returns six false hits is advice
> nobody runs twice.
>
> **2026-08-18 已修復。** 盲測在程式本身找到的缺陷已全部修復、驗證，並由
> `test/test_blind_findings.zsh`（15 項檢查）涵蓋：尾隨斜線造成的分隔符加倍及其引發的
> `--delete`／`-u` 失效、`< /dev/null` 下的加密卡死、被忽略的內聯 `--flag=value`
> 寫法、`--zstd-level` 特立獨行的 exit 2，以及 Windows 上 `-t`／`--identify` 輸出
> 的 CRLF。該套件對舊 binary 有 11 項失敗，對新 binary 15 項全過。
>
> **2026-09-04：已無未處理項目。** *（當日為真；現況見上方 2026-09-20 的 `./` 前綴條目。）*
> 以下記錄的每一項缺陷皆已修復並納入回歸測試——
> `test/test_blind_findings.zsh` 現為 Windows 157 項、WSL 156 項（`./` 修正後量測；
> 同日稍早、該條目的檢查加入之前為 152 與 151），全數通過；請以
> `zsh test/test_blind_findings.zsh | tail -1` 在各平台重新取得，不要相信此處的數字——
> 它量於 2026-09-20 的 `f3b644b`，且每找到一個缺陷就會變動。本行原寫「Windows 137 項、
> Linux 142 項」，那在 2026-09-06 寫下時為真，自 2026-09-17 起為誤，因為 mtime 那一輪
> 在兩個平台都加了檢查。此處的「Linux」指本機的 WSL2／Ubuntu／glibc 2.43；macOS 的數字
> 不在此重述，因為本階段沒有執行過它——`21ecf33` 就其自身的執行回報 148 項，而那是在
> 上述檢查存在之前。原文接續：全數通過，
> 且對先前每一版 binary 都會失敗。原本標著 🔴 的兩項於本日一併結案：`release_matrix.csv2`
> 已存在（`ef97509`）並有四列，ZIP 後端也不再把自己的輸出收進封存（`f0ef58e`）。
> 已無任何條目仍標著「記錄，未處理」：大小寫碰撞的「警告」選項是最後一項，且已於
> 2026-08-19 處理——解出端現在對碰撞成員採**拒絕**，並以 `--force` 允許，比該註記原本
> 提議的「警告」更進一步。此句與事實相反地存在了十六天，而其解決方案就寫在同一節內。
>
> 本橫幅曾寫著「2026-08-19：已無未處理項目」，而其下就掛著兩個 🔴 條目，其中一個寫於
> 08-26；它也還在報 84 項檢查，當時套件早已跑到 130 項。**過期的橫幅比過期的條目代價更大**，
> 因為它正是讓人停止往下讀的那一段：相信它的人永遠不會讀到能糾正它的條目。開啟或關閉任何
> 一項時就要一併更新，並以 `grep -n '^## .*🔴' todo/todo.md` 為準而非相信本段——那份清單
> 不會過期。特意錨定在 `^## `：不錨定的話連這幾句話本身都會被撈進去，而一個會回報六筆假
> 命中的建議，沒有人會執行第二次。
>
> **The `read_easy` blind test is past round 49 of a planned 100 and continues.**
> Rounds that found something are recorded below with the measurement; rounds
> that found nothing are not, because a clean round adds no fact to check — which
> is also why the count cannot be read off the entries. The highest round *named*
> below is 49, so that is a floor, not a total. This line said "17 rounds" until
> 2026-09-04, by which point entries for rounds 33, 42 and 49 sat beneath it.
> **`read_easy` 盲測已過第 49 回合（計畫 100），仍在繼續。** 有發現的回合連同實測記
> 於下方；沒有發現的回合不記錄，因為乾淨的回合並未新增任何可供查核的事實——也正因如此，
> 回合數無法由下方條目推得：下方**具名**的最大回合為 49，那是下限而非總數。本行在
> 2026-09-04 之前一直寫著「17 回合」，而其下早已列有第 33、42、49 回合的條目。
>
> **Opened and closed on 2026-10-14: sub-second mtime on Windows.** The 6 findings from the
> `4d24b8d` code review all closed today, verified on Windows and WSL (readahead 16/0 and
> 23/0 strict on Windows; 17/0 and 23/0 on WSL). Closing them meant running
> `test_blind_findings.zsh` on Windows for the first time since the sub-second mtime work
> landed, and it reads **192 pass, 5 fail** there -- not 157 passing, as this banner said
> above since 2026-09-20. All 5 are sub-second mtime, both the writer and the reader are
> unimplemented on Windows by construction, and it is not a regression from today: both
> features landed 2026-09-27, *after* that 157 was measured, so the checks never passed
> here. The entry has the measurements. **The 157/156 pair above is therefore stale for
> Windows and unverified for WSL** -- re-derive with
> `zsh test/test_blind_findings.zsh | tail -1` on each platform rather than reading either
> number off this banner. This is the same shape the paragraph above warns about: the count
> was true when written and nobody re-ran it for 24 days. **macOS now reads 200/0** (M4
> session, same day), which also replaces the "the macOS figure is not restated here" note
> above and the 148 it cites from `21ecf33`. **WSL reads 192/0** the same day, against the
> same `/mnt/c` tree on the same NTFS volume as the Windows run -- which is what rules the
> filesystem out as the cause. All three platforms now have a figure from this round:
> **197 checks on Windows (192/5), 192 on WSL (192/0), 200 on macOS (200/0)**. The totals
> differ by platform branches and were not reconciled.
>
> **Fixed the same day: Windows now reads 197/0.** Both sides were implemented -- the writer
> reads `ftLastWriteTime` out of the `GetFileAttributesExW` call `winStat` was already
> making, and the reader sets times through `SetFileTime` instead of a Date. WSL is unchanged
> at 192/0, because every executable line of the fix is inside `#if os(Windows)`. macOS was
> re-measured on a binary rebuilt from the fix commit itself: 200/0.
>
> **One item opened as that work closed, and was closed 2026-10-19: the version stamp.**
> Confirming which binary a
> measurement belonged to turned out to be the hard part of this round, and
> `swift_tar --version` cannot answer it -- the stamp keys on the linked-library set, not on
> the sources, so a pre-fix and a post-fix binary report the same string on both Windows and
> macOS. It is a consequence of a deliberate design, so it is recorded with the measurements
> and left for a decision rather than changed. The user decided on 2026-10-19 to key the stamp
> on the sources too; `generate_version.zsh` now hashes the three first-party sources. Run
> `grep -n '^## .*🔴' todo/todo.md` rather than trusting this paragraph.
>
> **2026-10-14 當日開啟並結案：Windows 上的子秒 mtime。** `4d24b8d` code review 的 6 項今日
> 全部結案，Windows 與 WSL 皆驗（Windows readahead 16/0、strict 23/0；WSL 17/0、23/0）。
> 結案過程中，`test_blind_findings.zsh` 自子秒 mtime 那批工作落地以來第一次在 Windows 上
> 跑，量得 **192 通過、5 失敗**——不是本橫幅上方自 2026-09-20 起寫著的「157 項全過」。
> 失敗的 5 條全屬子秒 mtime，寫入端與讀取端在 Windows 上都是**從結構上**未實作，且不是
> 今天的回歸：兩個功能都在 2026-09-27 落地，**晚於**那個 157 的量測日，所以這些檢查在此
> 從未通過過。實測記於條目中。**因此上方的 157／156 這一組對 Windows 已過期、對 WSL 未
> 驗證**——請以 `zsh test/test_blind_findings.zsh | tail -1` 在各平台重新取得，不要從本
> 橫幅讀這兩個數字。這正是上一段警告的同一種形狀：數字寫下時為真，而 24 天沒有人重跑。
> **macOS 現為 200/0**（M4 session，同日），這同時取代上方「macOS 的數字不在此重述」那句
> 以及它引用的 `21ecf33` 的 148。**WSL 同日為 192/0**，跑的是與 Windows 那一輪同一個
> `/mnt/c` 工作區、同一塊 NTFS——這正是排除檔案系統成因的依據。三個平台本輪都有數字了：
> **Windows 197 條（192/5）、WSL 192 條（192/0）、macOS 200 條（200/0）**。總數差異來自
> 平台分支，本輪未核對。
>
> **當日修好：Windows 現為 197/0。** 兩端都補上了——寫入端從 `winStat` 原本就在呼叫的
> `GetFileAttributesExW` 取回 `ftLastWriteTime`，讀取端改以 `SetFileTime` 而非 Date 設定
> 時間。WSL 維持 192/0，因為修正的每一行可執行碼都在 `#if os(Windows)` 之內。macOS 已改以
> 修正那一筆 commit 本身重建的執行檔重新量過：200/0。
>
> **該項結案時另有 1 項開啟，並於 2026-10-19 結案：版本戳。** 本輪最難的部分其實是「確認某次
> 量測屬於哪一個執行
> 檔」，而 `swift_tar --version` 答不出來——戳記以連結的函式庫集合為 key，不以原始碼為 key，
> 故修正前與修正後的執行檔在 Windows 與 macOS 上都回報同一個字串。它是一個刻意設計的後果，
> 因此連同實測一起記錄、留待決定，而非逕行更動。使用者 2026-10-19 決定戳記也納入原始碼：
> `generate_version.zsh` 現在雜湊三個 first-party 原始碼。請跑
> `grep -n '^## .*🔴' todo/todo.md`，不要相信本段。

Tracked issues that are known, reproduced, and deliberately not fixed yet.
`verifications/bsdtar_compat.zsh:385` already points here for its XFAIL, so this
file has to exist for that reference to mean anything.

已知、已重現、且刻意尚未修復的問題。`verifications/bsdtar_compat.zsh:385` 的 XFAIL
已指向本檔，故本檔必須存在，該引用才有意義。

## CI 的 macos-x86_64 在 release.zsh 以 141（SIGPIPE）失敗一次，重跑通過 ▸ ✅ 已關閉（2026-11-25） / CI's macos-x86_64 failed once in release.zsh with 141 (SIGPIPE); the re-run passed ▸ closed (2026-11-25)

**處置（2026-11-25）**：
1. **消除最可疑的管線競態**：`release.zsh` 驗證解壓改由 `zstd -dq -f -o "${CHECK:t}/.verify.tar" "$STEM.tar.zst"` 寫入暫存檔後再 `tar -xf .verify.tar` 並刪除暫存檔（兩邊皆維持相對路徑以相容 Windows 原生 `zstd`/`tar`），不再以 `zstd | tar` 管線在 `pipe_fail` 下承擔 `bsdtar` 提早收尾造成 `SIGPIPE (141)` 的風險。
2. **補齊診斷缺口**：新增 `TRAPDEBUG() { LAST_CMD=$ZSH_DEBUG_CMD; }`，並在 `TRAPZERR` 以單行 `local rc=$? ps_str="${pipestatus[*]}"` 一次記下退出碼、`pipestatus` 與失敗命令；若未來任何命令再失敗，CI 日誌會直接指出命令與各段退出碼。
3. **驗證**：`test/test_release.zsh`（macOS arm64，含 `failsum` 驗證 `TRAPZERR` 輸出 `rc=1 pipestatus=1` 與 Swift 6.4.3 musl 交叉案例）全過：**PASS: 69  FAIL: 0**；獨立驗證 `(exit 141) | true` 時 `TRAPZERR` 正確印出 `rc=141 ps=141 0`。

Closed 2026-11-25: replaced the `zstd | tar` verification pipe in `release.zsh` with a relative-path temp file inside `$CHECK` (removing the `pipe_fail` SIGPIPE race while staying compatible with native Windows `zstd`/`tar`), and added `TRAPDEBUG` + single-statement `rc`/`pipestatus` capture in `TRAPZERR` so any future failure names the command and per-stage exit codes. Verified on macOS arm64: `test/test_release.zsh` PASS 69 / FAIL 0.

**實測**：run 43444059488（workflow_dispatch，`ddefee8`）第 1 次嘗試，macos-x86_64 建置成功、`[INFO] swift_tar version:
0.2.1 …` 之後，release.zsh 的 TRAPZERR 印出兩次「a command failed」，job 以 141 結束；第 2 次嘗試（只重跑失敗的
job）通過。同一天前三次 run 這個平台都過，release.zsh 未改。
**已排除（macOS arm64 本機）**：release.zsh 與它 source 的 platform／build_id／stripped 裡的管線只有六條（156、209、
238、408、427、447 行）。427 行 `zstd -dq -c … | tar -xf -` 最像：但以同樣的 TAR_OPTS 打包時，bsdtar 3.5.3 解開會把
stdin 讀完（剩 0 bytes；只有 `-b 2048` 打包時才留下 897,024 bytes），300 次 pipe_fail 迴圈 0 次失敗。
**缺口**：TRAPZERR 不說是哪個指令失敗（註解寫明 $LINENO 在 trap 裡無用），所以日誌指不出是哪一條。下一步若再發生：
讓 TRAPZERR 印出失敗的指令（例如以 DEBUG trap 記下 $ZSH_DEBUG_CMD），或在 427 行兩端各自記下退出碼。
Once, in release.zsh on the macos-x86_64 runner, a command died of SIGPIPE; the re-run passed and nothing
changed. Locally the likeliest pipeline (zstd | tar -xf) reads to the end and never failed in 300 runs.
TRAPZERR does not name the command, which is the gap to close if it recurs.

## `-c --zip` 的錯誤訊息把非 ANSI 名稱印成 `??`（Windows）▸ ✅ 已修（2026-11-13，master c7c296b） / `-c --zip` messages print a non-ANSI name as `??` on Windows ▸ fixed (master c7c296b)

**修法（2026-11-13，分支 `fix/win-zip-unreadable-names-w11`）**：`next_header_action` 多收 `entry`，Windows 上遇到
`"<名稱>: Cannot stat"` 與 `"Couldn't open <名稱>"` 時改以 `entry_sort_name(entry)`（UTF-8）組訊息。stat 失敗時
libarchive 原本不為項目命名，由 `patch/libarchive/0004-windows-name-unstatable-entry.patch` 補上。Windows 建置
只套 0004（使用者決定，0001–0003 不進 Windows，理由見 `patch/README.md` 的 0004 一節）。
測試：`test_zip_fidelity.zsh` 的「unreadable non-ANSI names」，預設與 `--zip-unsorted` 各 5 項，只在 Windows 執行；
😀 以十六進位位元組比對，因為 Windows 的 zsh port 中 `[[ x😀y == *😀* ]]` 為假。不另測 `-n 1`：Windows 不定義
`SWIFT_TAR_ZIP_PARALLEL`，`-n 1` 與預設走同一條程式。
Windows（Swift 6.4.2）：建置 0 警告；87b97d9 的舊執行檔在新段失敗 6 項，新執行檔 `test_zip_fidelity` 66/0；c7c296b 複驗結果相同。
Fixed in the bridge from the entry's own UTF-8 name, with patch 0004 (Windows only) naming the entry before
"Cannot stat". The old binary fails the new Windows section and the new one passes, on Windows with Swift 6.4.2.

**涵蓋落差（2026-12-01）**：Windows CI 以提升的權限執行，icacls 的拒絕擋不住 libarchive 的 stat 與開啟，兩個檔都改由
bridge 自己的「cannot open, left out」指名（run 46664482851），而那條訊息本來就沒有 `??` 的問題。因此 CI 全綠不代表這個
修正或 patch 0004 仍有效；只有未提升權限的本機執行驗得到。測試在提升權限時會印 SKIP 說明。
Coverage gap: the Windows CI runs elevated, where the denies stop neither libarchive's stat nor its open, and both
files are named by the bridge's own message, which never had the bug. Only an unelevated run checks this fix and
patch 0004; the test prints a SKIP when elevated.

**實測 2026-11-07（Windows，ANSI 字碼頁 950）**：`src/` 內放 `plain.txt`、`中文.txt`、`한글.txt`、`😀.txt`，後兩者以
`icacls <檔> /deny <user>:(R)`（stat 失敗）或 `(RD)`（開啟失敗）設為讀不到，再 `swift_tar -c --zip -f u.zip src`：

```
swift_tar: src/??.txt: Cannot stat: left out: Permission denied / 未收入：Permission denied      (R)
swift_tar: Couldn't open src/??.txt: left out: Permission denied / 未收入：Permission denied     (RD)
```

0.1.4（`706c09bc`）與 0.2.0（`v0.2.0-2-g761a0169`）輸出相同，`-n 1` 亦同；rc=1、「2 unreadable item(s)」計數
正確，只有名稱壞掉。兩個檔都顯示為 `src/??.txt`，使用者無從分辨是哪一個。同一情境的 tar 路徑（`-c`）印出
`swift_tar: src/한글.txt: Cannot stat`，名稱正確。

**成因（讀碼）**：bridge 在 `ARCHIVE_FAILED` 時以 `note_unreadable(&pipeline->unreadable, archive_reason(disk), …)`
回報，名稱是 libarchive 自己格式化進錯誤字串的，它在 Windows 上把寬字元路徑以 ANSI 字碼頁轉成窄字串，非 ANSI
字元變成 `?`。2026-10-31 審查的 `(null)` 修正（`entry_sort_name` 先取 UTF-8）只涵蓋 bridge 自己組名稱的訊息，
碰不到這兩條。同一形狀的已知問題：libarchive Windows read_disk 的 TREE_ERROR_DIR 命名（8c9100c 以
`visiting` 參數改寫了「Couldn't visit directory」那一條）。

**可能修法**：比照 `visiting`，在 Windows 上 `ARCHIVE_FAILED` 時以 bridge 已知的寬字元路徑轉 UTF-8 組訊息，不用
`archive_reason(disk)` 內的名稱。測試可放 `test_zip_fidelity.zsh` 的 CJK 段：以 `icacls` 設為讀不到，斷言 stderr
含 `한글.txt` 而非 `??`（對 0.2.0 會失敗）。

On Windows (ANSI code page 950), `-c --zip` reports an unreadable `한글.txt` or `😀.txt` as `src/??.txt`, on 0.1.4
and 0.2.0 alike; the count and rc=1 are right, only the name is lost, and two such files are indistinguishable.
The tar path prints the real name. The name comes from libarchive's error string (`archive_reason(disk)`), which
libarchive builds by converting the wide path through the ANSI code page; the 2026-10-31 `(null)` fix
(`entry_sort_name`, UTF-8 first) covers only the messages the bridge names itself. A fix would name the entry
from the bridge's own wide path, as `visiting` already does for "Couldn't visit directory".

## 2026-10-31 全樹程式碼審查（v0.1.4，`4c68c05`）▸ ✅ 程式端全修（H1–H10、M1–M17、S1–S3、N1–N5、低風險項）；~~待 Windows／Linux 驗證~~ Windows 與 WSL 已驗 2026-11-07（`(null)` 一項驗證不出來，實際缺陷另立為上方 `??` 條目）/ Whole-tree code review of v0.1.4 ▸ fixed; verified on Windows and WSL, the "(null)" item moved to the `??` entry above

**進度 / Progress**
- ✅ H1–H7 已修（macOS）：`test/test_review_20261031.zsh` 27 項，對 0.1.4 失敗 22 項（H7 的競態在 0.1.4 上兩次執行皆
  重現外洩），對修正後連跑 3 次皆 27/0。Windows／Linux 未驗。H3 一併修正：清除迴圈對絕對路徑丟掉開頭的 `/`，
  改看工作目錄下的相對路徑。H6 一併修正：不滿一個區塊的檔案會被截成 0 位元組。
  Fixed on macOS; the new test fails 22 checks on 0.1.4 and passes 27/27 three runs in a row.
- ✅ H9、H10、M1、M2、M3、M5 已修（macOS）：同一支測試再加 12 項，對 0.1.4 全部失敗、對修正後通過（38/0，H9 僅
  Windows 而略過）。M1 的「讀取中檔案縮小」改為以零補齊並計數，沒有可穩定重現的測試，只讀碼確認。H9 只能在
  Windows 上驗證。Fixed on macOS; 12 more checks, all failing on 0.1.4. H9 needs Windows; M1's
  shrinking-file half has no deterministic test.
- ✅ M4、M6、M7、M8 已修（macOS）：同一支測試再加 15 項，對 0.1.4 失敗 10 項（其餘為對照組），修正後 53/0
  （H9、M6 略過）。M7 依 bsdtar 3.8.8 實測統一成一條規則（目錄與類型 1–6 的 size 不帶資料），`-t`、`-O`、每個
  守門、每個型別分支共用；GNU tar 1.35 對類型 2、6 不同（會略過資料）。M6 在本機無法 `sudo chown`，**未執行**，
  需 Linux 端以 root 跑。
  Fixed on macOS; 15 more checks, 10 fail on 0.1.4 (the rest are controls). M7 follows
  bsdtar 3.8.8 as measured; GNU tar differs on types 2 and 6. M6 is NOT run here (no
  passwordless `sudo chown`); it needs a root run on Linux.
- ✅ M13、M15、M16、M17、S1、S2 已修（macOS）：再加 9 項，對 0.1.4 失敗 5 項，修正後 62/0。
  - M15 不實作依位置生效的 `-C`，改為出現兩個以上即報錯。
  - **M17 降級**：macOS 上 0.1.4 實測不受影響，因為 FileManager 拒絕含 NUL 的路徑，目錄在 chmod 前就被略過。
    修正讓檢查與 C 呼叫看到同一個名稱；Linux 的 Foundation 未量。
  - S1 三條分支都驗過：真編碼器、故意失敗的假執行檔、公開版。
  - S2 本機沒有 readelf，只做了 `zsh -n` 與構造示範，需 Linux 端實跑。
  Fixed on macOS. M15 refuses a second -C instead of implementing positional -C. M17 is
  downgraded: 0.1.4 on macOS is not hurt (FileManager refuses a NUL path before any chmod);
  the fix makes the check and the C calls see one name. S2 needs a Linux run (no readelf here).
- ✅ M9、M10 已修，另修審查中新發現的 **N1**（macOS）：再加 6 項，對 0.1.4 失敗 3 項（其餘為對照），修正後 68/0。
  - **M9 升級**：0.1.4 上不只錯位，header 大於 64 KiB 的 RPM 直接解不開（`gzip decode failed`）；
    `Data.removeFirst` 之後 `subdata(in: 0..<2)` 在獨立程式中會 trap。
  - M10：0.1.4 以 `--zstd-parallel` 解一個 33 KB、解開為 1 GiB 的 frame，RSS 達 3.2 GB；修正後 13 MB。
  - **N1**：循序 zstd 解碼把高度可壓縮、解開後恰為 4 MiB 倍數的合法 frame 判為失敗。frame 結束時輸出
    緩衝剛好填滿，多出的一次呼叫回傳下一個 frame 標頭的提示（非 0），蓋掉了 0。0.1.4 的 `-x` 預設就走這條。
  M9 upgraded: an RPM with a header over 64 KiB failed outright on 0.1.4. M10: 3.2 GB RSS →
  13 MB. N1 (new): the sequential zstd decoder failed a valid, highly compressible frame whose
  decoded size is a multiple of 4 MiB, because a no-progress call's hint overwrote the final 0.
- ✅ N2、N3、M14 與兩個低風險項已修（macOS）：再加 11 項，對 0.1.4 失敗 7 項（其餘為對照），修正後 77/0。
  - N2：`-x`、`-t`、`-O` 依成員名稱選取（完全相符或目錄前綴，不展開萬用字元，同 GNU tar）；找不到的名稱
    一律以 1 結束。ZIP 後端尚不支援選取，有運算元時拒絕。
  - N3：`--no-same-permissions` 也去掉 setuid／setgid／sticky。
    原本的 N3 檢查用 `stat -f %Lp`，而它會丟掉 setuid 位元，所以在 0.1.4 上也會通過；改用 `fperm` 後
    才在 0.1.4 上失敗。
  - M14：暫存檔以 0600 建立、替換前套用原檔權限；POSIX 上以 `rename(2)` 原子替換。原子性本身沒有測試。
  - 低風險：`--zstd-level` 不搭配 `--zstd` 時拒絕；symlink 目標讀不到時計入退出碼（需要競態，無測試）。
  N2: member operands select on -x/-t/-O, a missing name exits 1, ZIP refuses operands. N3:
  setuid/setgid/sticky dropped too (the first N3 check used `stat -f %Lp`, which hides setuid,
  so it could not fail; `fperm` fixes that). M14: 0600 temp, original mode, rename(2).
- ✅ 第二輪（macOS 已驗；M12、S3 與 Windows 部分待 Windows 端驗證）：N4、N5、M12、S3 與其餘低風險項。
  test_review 新增 11 項，對 0.1.4 全部失敗（對照組除外），修正後 88/0；test_release 新增 1 項，
  對舊 win_dlls.zsh 失敗。
  - N4：`--delete dir` 連同其下成員。N5：`-c ../x` 去掉到最後一個 `..` 的前綴並警告一次；`--help` 改正。
  - M12：Windows 上不加 `-h` 也做目錄迴圈偵測；test_dereference 新增 Windows 案例，**本機無法執行**。
  - S3：`win_dlls.zsh` 檢查 objdump 退出碼；`release.zsh` 不再在陣列賦值裡吃掉失敗，Windows 上以只含系統
    目錄的 PATH 執行解開後的 exe。**release.zsh 的 Windows 分支本機無法執行。**
  - 低風險：`-u` 比到奈秒；`-t`／`-v` 跳脫控制字元；`-c --zip` 運算元改以 heap 複製（0.1.4 在 60000 個時
    SIGSEGV）；`-test` 以 mkdtemp 建暫存目錄（POSIX）；`--identify --zip` 開檔判斷；1970 前的 mtime 以 pax
    負值寫出（**讀取端尚未還原負的時間**）；ZIP 建立時檔案縮小會回報並計入結束碼（兩條路徑，無穩定測試）；
    橋接層訊息以 UTF-8 名稱取代 `(null)`（Windows，無測試）。
  Second round: N4, N5, M12, S3 and the remaining low items. M12 and S3's Windows paths are not
  run here. The reader does not restore a negative mtime yet.
- ✅ v0.1.5 之前補完（macOS）：
  - 讀取端還原 1970 年以前的時間：pax 負值（含小數借位）與 GNU 負的 base-256 欄位。解出端的時間型別一律改為 `Int64`；
    Windows 的 FILETIME 可回溯到 1601。swift_tar 與 GNU tar 1.35 互相解出時逐奈秒相同。bsdtar 3.5.3 對帶小數的
    負時間採不同寫法（`-301266000.25` 對應 timespec(-301266000, 250000000)），與 GNU 和本工具差不到 1 秒，屬 bsdtar 端。
  - ZIP 檔案縮小：兩條路徑都已實跑，各 3 次皆回報、rc=1、`unzip -t` 通過；0.1.4 兩者皆 rc=0 且不作聲。已做成測試，
    截斷時程序若已結束則 SKIP。
  - ~~M12、S3 的 Windows 分支與 `(null)` 訊息：仍待 Windows 端（Swift_tar-W11）實跑。~~ 2026-11-07 Windows 端實跑
    （`release/swift_tar.exe` = `0.2.0 (v0.2.0-2-g761a0169) 20261106-141906`，Swift 6.4.1）：
    - ✅ M12：`zsh test/test_dereference.zsh` → 21/0、SKIP 1（unlistable directory：Windows 不對擁有者強制 POSIX
      權限位元）；`junction cycle without -h` 三項（rc 0、走訪有界 6 項、回報為迴圈）通過。
    - ✅ S3：`release.zsh` 的 Windows 分支在發布 0.1.5 Windows 封存時實跑（e3b6e0e，sha256 `68c762fb…`，Mac 端
      `shasum` OK）。當次輸出未保留，故此為「跑過且產出被驗證」，不是逐行輸出的記錄。
    - 🟡 `(null)`：**驗證不出來，而實際可見的缺陷是 `??`，不是 `(null)`。** 系統 ANSI 字碼頁 950（Big5）下，
      `한글.txt`、`😀.txt` 不在 ANSI 內。`-c --zip -v` 的 `a <名稱>` 在 0.1.4 與 0.2.0 都印對，故該檢查無法失敗，
      不算驗證。以 `icacls /deny <user>:(R)`（stat 失敗）與 `(RD)`（開啟失敗）使檔案讀不到時，`-c --zip`
      （含 `-n 1`）在 **0.1.4 與 0.2.0 都印** `swift_tar: src/??.txt: Cannot stat: left out: …` 與
      `swift_tar: Couldn't open src/??.txt: left out: …`；同一情境下 tar 路徑（`-c`）印出正確的
      `src/한글.txt`、`src/😀.txt`。名稱來自 libarchive 自己的錯誤字串（`archive_reason(disk)`，bridge
      `note_unreadable(&pipeline->unreadable, archive_reason(disk), …)`），它在 Windows 上以 ANSI 轉換路徑，
      不經 `entry_sort_name`，所以那項修正碰不到這兩條訊息。見下方「`-c --zip` 的錯誤訊息把非 ANSI 名稱印成
      `??`」條目。
    Verified on Windows 2026-11-07: M12 (test_dereference 21/0, SKIP 1) and S3 (ran when the 0.1.5 Windows
    archive was made). "(null)" could not be verified: `-v` prints the names right on 0.1.4 too, so that check
    cannot fail; and with the file made unreadable, `-c --zip` prints `src/??.txt` on both 0.1.4 and 0.2.0,
    because the name comes from libarchive's own ANSI-converted error string, not from entry_sort_name.
  - ✅ WSL：整套測試（含 `test_review_20261031.zsh`）在 `8c9100c` 為 1007/0（2026-10-31，Swift 6.4.1），在
    `7fae15d` 的 glibc 與 `--musl` 建置各為 1035/0（2026-11-06，Swift 6.4.1）。Windows 整套在 `8c9100c` 為 989/0。
    WSL: the whole suite, test_review_20261031 included, read 1007/0 at 8c9100c and 1035/0 for both the glibc
    and the --musl build at 7fae15d; Windows read 989/0 at 8c9100c.
  Pre-1970 times are restored (pax negatives with the fraction borrow, GNU negative base-256);
  swift_tar and GNU tar agree to the nanosecond, bsdtar differs on negative fractions. ZIP
  shrink is now run and tested on both paths. M12, S3 and "(null)" still await Windows.
- ✅ H8、M11 由 Windows 端修於 `82e7e7a`（橋接層祖先走訪改用 `\\?\`，無法檢查時拒絕；`winSetPathMtime` 經
  `winUcrtPath`）；UNC 路徑（`dcf0a94`）與 `package_win.zsh` 的 runtime 選擇（`82e7e7a`）亦同。
  Fixed by the Windows side in 82e7e7a / dcf0a94.

七段並行審查後逐條複核。「重現」＝以已安裝的 0.1.4（`20261030-150730`，macOS）實際跑過；「讀碼」＝追過
程式路徑、未執行。行號以 `4c68c05` 為準。每一條修好時，在該條加上 ✅、commit 與測試名稱。
Reviewed in seven parallel parts, then each item re-checked. "Reproduced" = run against the
installed 0.1.4 on macOS; "read" = code path traced, not run. Line numbers are at `4c68c05`.

### 高：安全或資料遺失 / High: security or data loss

- **H1 重現** symlink／hardlink／FIFO 成員以 `removeItem` 遞迴刪掉同名的非空目錄（`swift_tar.swift:5836`、
  `6014`、`5948`）。只含 symlink `Documents -> /nonexistent` 的封存解進含 `Documents/file` 的目錄：目錄被刪、
  rc=0。bsdtar：`Can't replace existing directory with non-directory: Directory not empty`，rc=1。
  A link/FIFO member recursively deletes a non-empty directory of the same name.
- **H2 重現** 目錄成員穿過先前的 symlink 成員，chmod `-C` 之外的目錄（`5818–5826`：`passesThroughSymlink`
  只查上層，`fileExists` 跟隨連結，`chmod` 也跟隨）。`l -> <外部>` 後接 `l/`（0777）：外部目錄變
  `drwxrwxrwx`，rc=0。A directory member chmods the target of an earlier symlink member, outside -C.
- **H3 重現** `ensureDirectory` 的阻擋物清除迴圈從路徑第一段開始刪非目錄（`3312–3321`），不限於 `-C` 之下。
  `-x -C thesis.docx/restore`：`thesis.docx` 被刪、換成目錄，rc=0。The blocker sweep deletes a file above -C.
- **H4 重現** mode ≥ 0x10000 在 macOS 上當掉（`5532` 未 `& 0o7777`，Darwin 的 `mode_t` 是 UInt16）。mode 欄位
  寫 `0200000` 的 ustar 成員：rc=133。A mode >= 0x10000 traps on macOS.
- **H5 重現** 需要值的選項放在最後、值不見時無聲忽略（`7446–7470`、`optValue` `7620`）。
  `-c --zstd -f s.tar.zst d --keyfile`（`$KEY` 為空）寫出**未加密**的 zstd，rc=0；`-C $DEST` 為空亦同。
  A trailing value option with no value is dropped; with --keyfile the archive is written in plaintext.
- **H6 重現** `-r`/`-u` 對非 tar 檔截斷後追加（`scanTarEntries` `8124–8226` 不驗 checksum／magic，
  `runAppend` `8252` 先截斷）。`-rf notes.txt d/a.txt`：692 → 4096 bytes、原尾段遺失，rc=0。
  -r/-u on a non-tar file truncates it and appends.
- **H7 讀碼**（兩段審查各自找到）寫入池競態：`d/x`（≤4 MiB）已排入 `FileWriterPool`，其後的 symlink 成員
  `d -> <外部>` 只在 `submitted.contains(dest)` 時排空（`5835`），worker 稍後 `open(O_CREAT)` 穿過連結寫到外部。
  A queued write below a path can land through a symlink that later replaces the path.
- **H8 讀碼，僅 Windows** ZIP 解壓：路徑 ≥ 1040 寬字元時 `blocking_ancestor` 回傳 0「沒有阻擋」
  （`libarchive_zip_bridge.c:1614–1634`、`1902`），fb86de8 的 junction 防護被繞過。
  Long ZIP member paths skip the junction check.
- **H9 讀碼，僅 Windows** 無 `-C` 時 `/C:/Windows/x`、`\C:\x`、`C:C:/x` 經 `safeRelativePath`（`5181–5188`）
  變成絕對磁碟路徑。Drive prefixes survive sanitising when stripped only once.
- **H10 讀碼** crypto：解密不檢查標頭 `kdf` 與使用者密碼種類一致（`crypto.swift:543–571`、`810`）；`kdf=2` 時
  logN/r/p 不受限，passphrase 下 `r=0` 使 `blockMix` 當掉、logN 過大吃光記憶體，皆在驗證之前。`kdf=1` 的上限
  `logN=22,r=32` 本身就是 16 GiB。A header kdf mismatch sends unvalidated scrypt parameters before authentication.

### 中 / Medium

- **M1 重現** `-c` 第一個 stat 失敗就整個中止（`4844–4846`；Windows `4555`）：`-cf x.tar d missing b` 未收 `b`；
  bsdtar 略過 `missing`、收 `b`、rc=1。`-r`/`-u` 下會留下沒有結尾的既有封存。讀取中檔案縮小（`4059`）同樣中止。
- **M2 重現** 截斷的 `.tar.bz2` 列出 0 個成員、rc=0（`1313/1344/1355`，`atBoundary` 無 sawInput 檢查；gzip 已於
  48a44ec 修過同形）。`head -c 500 a.tar.bz2`：bsdtar `truncated bzip2 input` rc=1。
- **M3 重現** uu 內容含控制字元當掉（`1904`、`1908`，UInt8 下溢）：`begin 644 x\n\tAB\nend\n` → rc=133。
- **M4 重現** POSIX 上 `archiveName` 把 `\` 換成 `/`、去掉 `X:`（`4312–4315`）：`foo\bar.txt` 存成 `foo/bar.txt`。
- **M5 重現** `cfv out.tar d` 把封存寫進名為 `-v` 的檔案（群組展開 `7337–7338`）。
- **M6 讀碼** uid/gid > 2097151 被截斷（`4130`、`octalField` `2390`），無 pax／base-256。
- **M7 讀碼** `-t` 與 `-x` 對資料區的略過不一致（`5685` 對 `6037–6046`），可藏 `-t` 看不見、`-x` 會寫出的成員。
- **M8 讀碼** `--no-same-permissions` 不作用於目錄、>4 MiB 檔、FIFO（`5824`、`6157`、`5970`）。
- **M9 讀碼** `ByteReader` 在 `removeFirst` 後 `peek`/`readSome` 用相對位置取絕對索引（`1162`、`1170`、`1194`），
  RPM `--cat` 輸出錯位資料、rc=0。
- **M10 讀碼** `--zstd-parallel` 對大小未知的 frame 無上限地倍增輸出緩衝（`1527–1548`）。
- **M11 讀碼，Windows** `winSetPathMtime` 未經 `winUcrtPath`（`2771`），長路徑 mtime 無聲遺失；3926fca 帶入的回歸。
- **M12 讀碼，Windows** 不加 `-h` 時指回上層的 junction 讓 `-c` 無限遞迴（`4643–4653`）。
- **M13 讀碼** hardlink 目標不存在（或被 `--exclude`）時整個解壓中止（`6032`），與 `5980` 註解不符。
- **M14 讀碼** `--delete` 用新檔替換，權限變寬（0600→0644）且非原子（`8329`、`8474`）。
- **M15 讀碼** 只有第一個 `-C` 生效（`7758`）。
- **M16 讀碼** POSIX 上以裸名稱執行 `-test` 找不到自己（`6862–6869`）。
- **M17 讀碼** pax `path=`／GNU `L` 名稱內嵌 NUL 可繞過 `..` 檢查（`5181`、`5644`）。
- **S1 讀碼** `test/test_lzfse_cross_group.zsh:57`：編碼器任何失敗都變 SKIP、rc=0。
- **S2 讀碼** `verify_release.zsh:53`（與 `compile_tar-linux.zsh:479`）：`! readelf | grep -q` 在 readelf 失敗時通過。
- **S3 讀碼** `release.zsh:322–343` Windows 驗證借用 PATH 上的 DLL；`win_dlls.zsh:28` 不檢查 objdump 退出碼。

### 審查後新發現 / Found after the review

- **N1 重現，已修**：見上方進度。
- **N2 重現，高** `-x`、`-t`、`-xO` 完全忽略命令列上的成員名稱：`-xf t.tar b.log` 解出整個封存並以 0 結束，
  不存在的名稱也是 rc=0。GNU tar 只解出 `b.log`，找不到時 rc=2；bsdtar rc=1。使用者只想取一個檔，
  結果會覆寫其他每一個檔。來源：`tar_comparison/tar_comparison.md` §5 Bug 1，2026-10-31 以 0.1.4 重現。
  Member operands are ignored by -x/-t/-xO; the whole archive is extracted, rc=0.
- **N3 重現** `--no-same-permissions` 套用 umask 但保留 setuid／setgid／sticky：4755 在 umask 027 下解出
  為 `-rwsr-x---`。GNU tar 與 bsdtar 給 `-rwxr-x---`。來源同上，Bug 2。
  --no-same-permissions keeps setuid/setgid/sticky; GNU tar and bsdtar drop them.
- **N4 讀報告** `--delete sub` 只刪 `sub/` 項目，`sub/c.txt` 留在封存裡；GNU tar 連子項一起刪。
  --delete of a directory leaves its members; GNU removes them.
- **N5 讀報告** `-c ../x` 照存 `../x` 且無警告，產生一個本工具自己拒絕解出的封存；GNU tar 去掉 `../` 並警告。
  `--help` 寫 `-x` 會「拒絕絕對路徑」，實際是去掉 `/` 後解出（README 寫對了）。
  -c stores ../x silently; --help misdescribes absolute-path handling.

### 低 / Low

ZIP 建立時檔案縮小無聲存短（bridge `231`、`552`）；Windows 錯誤訊息非 ANSI 名稱顯示 `(null)`（bridge `337` 等）；
`-u` 只比整秒（`4076`）；1970 前 mtime 夾成 0（`4881`）；成員名不跳脫控制字元（`5684`）；`-c --zip` 運算元過多
堆疊溢位（`withCStrings` `182`）；`-test` 暫存目錄名可預測（`6901`）；`package_win.zsh:66` 挑到較舊 runtime；
symlink 目標讀不到時略過但 rc=0（`4932`）；`--zstd-level` 配非 zstd 編碼無聲忽略（`7655`）；
`--identify --zip` 不開檔即回答（`7648`）。

## 2026-10-23 `test_release.zsh` 在 glibc Linux（WSL）上 9 項失敗 ▸ ✅ 已修 2026-10-23（測試端）/ `test_release.zsh` fails 9 checks on glibc Linux (WSL) ▸ fixed the same day, in the test

**現象**：Swift_tar-Win 在 WSL 跑 4a9c06c 的整套測試，只有 `test_release.zsh` 不過（30/9）。9 項
（打包一份乾淨公開版、dist/ 裡有封存與 .sha256、7 個「refuses …」）全都死在同一句：`release.zsh`
拒絕在 glibc Linux 上原生打包，要求改用 Mac 上的 musl 交叉建置。

**成因**：`f19c63a`（2026-10-20）讓 `release.zsh` 拒絕 `linux` 平台，但 `test_release.zsh` 只在
Windows 上略過原生打包案例，沒有同時略過 Linux。macOS 上看不到，WSL 上一直都是紅的。

**修法**：Linux 上略過原生打包案例（跨平台的 musl 案例本來就在下方涵蓋），改為只測「拒絕本身」：
`release.zsh` 以 1 結束並指向 musl 建置。程式碼沒有改動。

**Symptom**: on WSL the whole suite passed except `test_release.zsh` (30/9), every failure being
`release.zsh` refusing a native glibc Linux release. **Cause**: `f19c63a` (2026-10-20) made it
refuse, and the test skipped its native cases only on Windows. **Fix**: skip them on Linux too and
test the refusal itself instead. No program change.

## 2026-10-23 `-x` 會建立指向目的地之外的 symlink，且沒有不建連結的選項 ▸ ✅ 已實作 2026-10-23，以 `--no-links` 提供 / `-x` creates a symlink pointing outside the destination, with no way to extract without links ▸ added as `--no-links`

**來源**：LiveFiles session（Windows）2026-10-23 對 0.1.2 用手工構造的惡意封存實測後提出，
使用者要求。LiveFiles 要解開不可信的上傳（`.tar.zst`，最大 1 GiB）。

**現象**：只含 `portal -> ../..`（typeflag `2`）的封存，`-x` 以 0 結束並建立 `out/portal`，指向
目的地之外。之後「穿過」它寫入的成員會被拒絕，但連結本身留在呼叫端的目錄樹裡。成員之間的硬連結
（`b.txt -> a.txt`）也會建立。`--exclude` 是名稱 glob，而 `-t` 不顯示成員型別，呼叫端無法安全地
找出連結名稱去排除。

**修法**：`-x --no-links` 不建立 typeflag `1`／`2` 的成員，tar 與 ZIP 兩個後端皆然，每個成員在
stderr 印一行固定格式：`swift_tar: skipping link '<名稱>' (symlink -> <目標>)` 或
`(hardlink -> <目標>)`，` / ` 後接中文。與 `--exclude` 相同，不算 `--strict` 的略過；名稱不安全
的連結仍先以不安全路徑拒絕並計數。`-t` 與 `-O` 不受影響。預設行為不變。

**測試**：`test/test_no_links.zsh`，25 項；對 0.1.2 執行檔失敗（不認得此選項），對新建置全數通過。
Windows 上的 ZIP 案例需要真正的 symlink 作測資，取不到時以 SKIP 標示。

**Source**: requested by the LiveFiles session (Windows) on 2026-10-23 after testing 0.1.2 against
hand-built hostile archives; the user asked for it. **Symptom**: an archive holding only
`portal -> ../..` extracts with exit 0 and leaves an outward link in the caller's tree. **Fix**:
`-x --no-links` creates no symlink or hard link member on either backend and names each one on
stderr in a fixed form; not a skip for `--strict`; unsafe names still count. **Test**:
`test/test_no_links.zsh`, 25 checks; fails against 0.1.2, passes against the new build.

## 2026-10-19 晚：codec 升級、建置腳本無聲改回子模組、vcvars 打亂 PATH、zsh port 的 127 與變慢 ▸ ✅ 已修 2026-10-19 / Evening: codec bump, build scripts silently reverting submodules, vcvars reordering PATH, the zsh port's 127s and slowdown

**起因**：multissh 的 sync_all 把 swift_tar 底下四個子模組移到各自分支最新，使用者決定 swift_tar
採用、驗證後才提交：libarchive b8189c9→7f149b1（+61，三個 patch 仍套得上）、lz4 664c914→779b355
（dev 分支，+128）、lzfse2 151b814→5515fe6（+7，lzfse-cli.swift 沒變）、xz b355a31→299eb5c（+2）。

**一、一整套「驗證」是假的**：只 checkout 新 commit、尚未暫存就建置，WSL 得 692/0——但
build_codecs.zsh 與 build_libarchive.zsh 無條件執行 `git submodule update --init`，把子模組無聲地
放回索引記錄的舊 commit，建置與測試全跑在舊 codec 上。露出破綻的只有 version-linux.txt 仍寫著
舊 commit（版本戳加原始碼雜湊的效益之一：紀錄與實際不符時看得見）。sync_all.zsh --update 之後
接著建置也是同一個陷阱，它印出的步驟甚至要人「確認 version 檔的 codec 版本變了」。
修法（使用者決定「停下並說明」）：新增 submodule_pins.zsh 的 ensure_submodule_pins，五支建置
腳本改用它——未 checkout 照舊 init；在記錄的 commit 不動；在別處就停下，列出兩個 commit 與
「git add 以建置新的／git submodule update 以回到舊的」。「記錄」指索引中的 gitlink，所以暫存
即可建置、不必先提交。sync_all.zsh 的步驟加上「先暫存」。test/test_submodule_pins.zsh 6 項，
其中一項是「子模組沒有被移回去」。實測：把 zlib 移到前一個 commit 執行 build_zlib-win.zsh →
rc 1、zlib 仍在原處；還原後正常建置。

**二、vcvars 把整條 Windows PATH 放到前面**：compile_tar-win.zsh 原本把 vcvars 的 PATH 全部前置，
而那是 MSVC 目錄加上依 Windows 順序的整條 PATH，於是 C:\Windows\System32 可能排到 /usr/bin 前面：
`sort` 成了 Windows 的 sort.exe（不認 -V，早上加的 Swift 偵測 `sort -V | tail -1` 得到空字串、建置
以 127 結束），`find` 成了 find.exe（build_libarchive-win.zsh 失敗分支的 .lib 清單因此什麼都不印，
錯誤又被 2>/dev/null 吞掉）。改為只前置 vcvars 新增的目錄（與 __VSCMD_PREINIT_PATH 比對；本機為
8 個），Swift 偵測與 build_tool_install-win.zsh 改用 zsh 的數字 glob 排序 (n)，generate_version.zsh
的 patch 清單改由 zsh 在 local LC_ALL=C 下排序，.lib 清單改用 zsh glob。在 zsh v3 上舊寫法在本機
碰巧可用（Windows PATH 恰好把 zsh 的 usr/bin 排在 System32 前），但那取決於每台機器的 PATH 順序；
新寫法不依賴它。

**三、zsh port**：20261019v1 經 scoop 的 current junction 啟動時，經 PATH 找到的外部指令全部無聲回
127——`uname -s` 為空，測試會挑錯執行檔、關掉 Windows 守門。v2 修了 junction，卻讓命令替換每次
約 2.7 秒（app 根目錄成了 '/'，組出 //head 被當 UNC 路徑逾時），並且在「前置整條 vcvars PATH 後
的巢狀 zsh」裡自帶工具回 127。v3（d7a6183e2）兩者皆修：命令替換 0.028 秒。為此新增
test/test_00_tools.zsh：37 個外部工具以已知答案比對，失敗時印出 whence -p；平台取自 $OSTYPE，
不依賴 uname。實測：v1 經 current 35 FAIL（每項指向 current）、版本目錄 37/0、v3 37/0 且 2 秒、
WSL 37/0。

**驗證（新 codec）**：WSL 729/0（含 test_00 的 37；子模組前後都在新 commit，version-linux.txt 記到
新 commit）。Windows：建置通過、version-win.txt 記到 libarchive 7f149b1；全套見下一行。

Windows 全套（新 codec，zsh v3，Swift 6.4.1）：**682 通過、0 失敗**（= 早上的 639 + test_00 的 37 +
test_submodule_pins 的 6）；子模組跑完後仍全在新 commit。WSL 的 729 跑在 test_submodule_pins 寫成之前，
該支在 WSL 另跑為 6/0。multissh（Multissh-Win）以同一組 codec 跑 codec matrix（含繁中、café-naïve、
emoji 檔名）與 1.4 GB 傳輸矩陣，Windows↔WSL 皆通過。

## 2026-10-19 Windows 全套測試第一次整套跑：4 支失敗（1 個真 bug、3 個測試環境問題），以及中途的 Swift 6.4.0→6.4.1 ▸ ✅ 已修 2026-10-19 / The first whole-suite run on Windows: 4 files failed (one real bug, three test-environment problems), and Swift 6.4.0 -> 6.4.1 mid-run

**怎麼發現的**：先前 Windows 只驗過個別測試（test_blind_findings、readahead、strict）；「⏸ 暫緩
（2026-10-09）：本 session 的改動尚未在 Windows 建置驗證」條目裡「Windows is still unverified」說的
正是這塊。2026-10-19 第一次把 `test/test_*.zsh` 全部在 Windows
跑完，得 **627 通過、14 失敗**，分布在 4 支。WSL 同一份原始碼為 692/0，所以都是 Windows 特有。
逐支隔離重跑後確定都是確定性的，不是負載造成的 flake（第一輪曾與 WSL 全測同時跑）。

| 測試 | 修前 | 成因 | 修法 | 修後 |
| --- | --- | --- | --- | --- |
| test_zip_sorted | 13/4 | **真 bug**：bridge 讀 ZIP 時 `archive_entry_pathname()` 走 ANSI 字碼頁，非 ASCII 名稱回 NULL，`-t` 對 `t/中文/檔.txt` 印空行。封存檔裡的 UTF-8 位元組是對的，解出走寬字元路徑也是對的——壞的是清單與訊息 | libarchive_zip_bridge.c 讀取迴圈改為先 `archive_entry_pathname_utf8()`（同檔另兩處本來就這樣寫） | 17/0 |
| test_patch_drop | 12/7 | 6 條：本 zsh 與 Git for Windows 的 `patch.exe` 是兩個 MSYS runtime，`/tmp` 對應到不同的實體目錄，mktemp 底下的 patch 路徑——連 C:/ 形式——`patch` 都找不到。1 條：唯讀前提（chmod 444/555）在 NTFS 不成立 | apply_patches.zsh 改由 zsh 開檔、以 stdin 餵 `patch`；唯讀案例在 Windows 跳過（與 root 同） | 18/0 |
| test_zip_parallel | 63/2 | Git 的 `unzip` 同樣看不到 zsh `/tmp` 下的檔，以 9（找不到 zip）結束——不是對封存檔的判定 | 在 `$TMP` 內以相對路徑呼叫 | 65/0 |
| test_concurrent_extract | 16/1 | `-p` 斷言 mode 為 0640；NTFS 不對 owner 強制 group 位，解出為 0644 | 只跳過該斷言，`-p` 的併發輪次照跑 | 16/0 |

**為何 `/c/...` 路徑沒事、`/tmp` 有事**：兩個 runtime 對 `/c/` 的對應相同（都是 `C:\`），對根目錄相對的
`/tmp` 不同——本 zsh 的根在 scoop 的 Git portable 目錄底下，Program Files 的 Git 則把 `/tmp` 掛到
`%TEMP%`。`cygpath` 也是 Program Files Git 的，所以照它的 mount 翻譯同樣是錯的。實際建置的 patch 在
repo 路徑底下，因此一直沒事；只有測試用 mktemp 時才分岔。工作目錄以真實 Windows 路徑傳給子行程，
所以相對路徑與 stdin 都不受影響（實測：絕對路徑與 C:/ 形式皆 No such file，相對與 stdin 皆成功）。
與 memory 裡「別在兩個 shell 之間傳 temp 路徑」同一件事，這次是在測試本身裡發生。

**中途的 Swift 升級**：10:09 Swift 由 6.4.0 自動升到 6.4.1（6.4.0、6.3.3 目錄被刪），09:58 建好的
`swift_tar.exe` 從此載不動 runtime DLL，每個測試以 127 結束並印
`api-ms-win-crt-locale-l1-1-0.dll: cannot open shared object file`——一度被誤讀成測試失敗。安裝器其實
**有**把 HKCU 的 PATH 與 SDKROOT 改寫為 6.4.1；過期的是已開著的 session 所繼承的環境快照。
處理：compile_tar-win.zsh 改為自行解析最新安裝的 toolchain／runtime／SDK（不信任繼承的環境）；
build_tool_install-win.zsh 改以安裝目錄判斷是否已裝、`winget upgrade`、修 HKCU PATH（`reg add`，因
`setx` 在 1024 字元截斷而這條 PATH 有 1269 字元；寫前備份、寫後讀回比對）並以 `setx SDKROOT` 廣播；
新增 build_tool_install-wsl.zsh，WSL 由 6.4 升到 6.4.1（gpg 驗章）。**第一版裝錯了平台**：它照
swift.org 安裝頁寫死一份 Ubuntu 清單，把 26.04 送去用 ubuntu24.04 build；本機 Multissh-Win session
發現已安裝檔案的 sha256 與官方 ubuntu26.04 tarball 不同，而 `ubuntu2604` 的 URL 實際回 HTTP 200。
改為以 HEAD 探測本機 VERSION_ID 的 tarball（只回退到不比本機新的版本），並把來源 tarball 名稱寫入
`/usr/local/swift/.installed-from`（版本相同但平台不同時也重裝），12:42 重裝為原生 26.04 build。
原本的 6.4 在 `/usr/local/swift.bak.20261019115434`，誤裝的 24.04 build 在
`/usr/local/swift.bak.20261019124239`；兩者確認不再需要後可刪。另一個當下沒記下原因的失敗：一次背景
重裝以 exit 1 結束卻沒有任何輸出，前景重跑正常——此後安裝輸出一律存到 `/root/swift_install.log`。系統 PATH（HKLM）仍有兩條已失效的 6.3.3 項目，需提權才能
刪；已不存在的目錄每次查找都會被略過，無害，故只回報。

**全套（修後，2026-10-19，Swift 6.4.1）**：Windows **639 通過、0 失敗**（23 支；test_exclude、
test_same_permissions、test_touch_alias 以 `exit $((failures != 0))` 回報、沒有數字，rc 皆 0；
test_linux_libarchive_source 在 Windows 自行跳過）。WSL **692 通過、0 失敗**（Swift 6.4.1
ubuntu26.04 build；與修前同數，表示修正沒有改到 POSIX 這一側）。重跑：逐一 `zsh test/test_*.zsh`，加總每支最後
一行的 `PASS: n  FAIL: m`（樹中沒有 runner；本輪用的是 scratchpad 裡的一次性加總腳本）。在本
session 這種升級前就開著的環境裡，要先把 `.../Swift/Runtimes/<最新>/usr/bin` 放到 PATH 前面。

How it was found: Windows had only been verified test by test; the first whole-suite run on
2026-10-19 read 627 pass / 14 fail across four files, against 692/0 on WSL from the same source.
Each was rerun in isolation and is deterministic. One is a real bug -- the bridge listed a ZIP's
non-ASCII member names as empty on Windows because the narrow `archive_entry_pathname()` goes
through the ANSI code page (the archive's bytes and extraction were both correct). Two are this
zsh and Git for Windows' `patch`/`unzip` being different MSYS runtimes whose `/tmp` maps to
different directories, so an absolute mktemp path -- even its C:/ form, translated by the other
runtime's cygpath -- did not exist for them; `/c/...` agrees in both, which is why real builds
were never affected. Fixed by stdin for `patch` and a relative name for `unzip`. The rest assume
POSIX mode bits NTFS does not enforce for the owner, and now skip that one assertion on Windows.
Midway Swift auto-upgraded 6.4.0 -> 6.4.1, the binary built minutes earlier stopped loading its
runtime, and every test exited 127; the installer had updated HKCU, and what was stale was the
open session's inherited environment. The build now resolves the newest Swift itself, the
Windows installer upgrades and repairs HKCU PATH/SDKROOT, and a new WSL installer took WSL to
6.4.1. Two dead 6.3.3 entries remain in the system PATH (harmless; need elevation).

## 2026-10-14 版本戳追蹤的是函式庫集合而非原始碼，`--version` 分不出新舊執行檔 ▸ ✅ 已修 2026-10-19（使用者決定：戳記納入 first-party 原始碼的雜湊）/ The version stamp keys on the library set, not the sources, so `--version` cannot tell two binaries apart ▸ fixed 2026-10-19 (user chose to key the stamp on the sources)

`generate_version.zsh:128-130`：當 `version-*.txt` 中**非** `swift_tar_version=` 的那些行
（即 zlib／zstd／libarchive／lzfse2 的版本與 commit）以集合比較與 git 中已提交的相同時，
直接沿用已提交的戳記，不鑄新的。`current_rest` 的來源是那些函式庫鍵值（`:43`、`:66-67`），
`swift_tar.swift` 本身不是輸入。

**這是刻意的**，理由就寫在它上面：避免 `version-*.txt` 每次重建都變動。本條目不是說該機制
錯了，而是記錄它的一個後果，並把要不要處理留給決定。

**後果（2026-10-14 兩個平台各自實測）**：

| 平台 | 修正前執行檔 | 修正後執行檔（原始碼已不同） |
| --- | --- | --- |
| Windows | `20261014-170048` | `20261014-170048` |
| macOS | `20261014-065250` | `20261014-065250`（自 `3926fca` 重建，由 M4 session 量） |

兩邊都無法以 `--version` 分辨「這個執行檔是不是由這份原始碼建出來的」。

**為什麼值得記**：本輪的正確性整個依賴這個判斷。同一個 session 早先差一點就對一個比原始碼
舊 14 分鐘的執行檔跑測試——那會讓第 1～4 項得到**假通過**，因為要驗的修法都在那 14 分鐘裡。
當時是靠比對 mtime 才擋下來的，不是靠版本字串。一個答不出「此執行檔是否出自此原始碼」的版本
字串，正是這棵樹反覆記錄過的「看起來合理的錯資料」形狀，與 `grep -c $'\r'` 回傳行數同類：
它不會報錯，只會給出一個可信的錯答案。

**尚未處理**：兩個 session（Windows 與 M4）都各自判斷不該自行更動，因為那會改變一個刻意的
設計。需要使用者決定：戳記是否也該以原始碼為 key（例如納入 `swift_tar.swift` 的 git blob
或工作區雜湊），或維持現狀而把「如何確認執行檔是最新的」明確寫進文件。

重現：建置、記下 `release/swift_tar(.exe) --version`、改一行 `swift_tar.swift`、再建置、
再記一次——兩次相同，而 `version-*.txt` 不出現在 `git status`。

`generate_version.zsh:128-130` reuses the committed stamp whenever the non-`swift_tar_version=`
lines of `version-*.txt` (the zlib/zstd/libarchive/lzfse2 keys) match what is committed, as a
set. `swift_tar.swift` is not an input, so the stamp tracks the library set, not the sources.
That reuse is deliberate -- it keeps `version-*.txt` from churning on every rebuild -- so this
entry records a consequence, not an agreed defect. Measured the same day on two platforms: the
pre-fix and post-fix Windows binaries both report `20261014-170048`, and on macOS a rebuild
from `3926fca` still reports `20261014-065250`, the same as earlier builds. So `--version`
cannot answer "was this binary built from this source?" on either platform. It matters because
this round's correctness depended on that question: earlier the same session came close to
running a suite against a binary 14 minutes older than the source, which would have produced a
false pass for findings 1-4, and it was mtimes that caught it, not the version string. Neither
session changed it, since it would alter a deliberate design; the decision is the user's --
either key the stamp on the sources too, or document how to confirm a binary is current.

### 修法（2026-10-19，使用者選「戳記納入原始碼雜湊」）/ The fix, 2026-10-19

`generate_version.zsh` 在 `current_rest`（即 version-*.txt 中除 `swift_tar_version=` 外、用來
決定是否沿用戳記的那組鍵）多加一行 `swift_tar_source=<hash>`。`hash` 是 `cat swift_tar.swift
rgb1.swift crypto.swift | git hash-object --stdin` 的工作區內容雜湊。於是原始碼一改、`hash`
一變、集合比較不再與已提交相同，就鑄新戳記；原始碼未改則照舊沿用——churn 只在原始碼真的
改變時發生，不是每次建置，d868dc3 的代價沒有整個回來。

**為何是三個檔而非 finding 文字寫的只有 `swift_tar.swift`**：compile_tar-win.zsh:233 與
compile_tar-linux.zsh:436 實際編入的 first-party 原始碼是 `swift_tar.swift rgb1.swift
crypto.swift` 三個；只雜湊其一會把 rgb1／crypto 的改動留成同一個盲點，正是本 finding 的毛病。
lzfse-cli.swift 已由 `lzfse2_commit` 涵蓋，不重複。

**取工作區而非已提交**：finding 的重現是「改一行、尚未提交、再建」要看到戳記改變，故雜湊
working-tree 內容；`--stdin` 不套 autocrlf 濾鏡，Windows 與 WSL 對同一內容給相同雜湊（實測
`92c06a759c94773959cb38e3c8788d7f8c321f04`）。非 git checkout（QEMU guest）時 hash-object 失敗，
退回 `swift_tar_source=unknown`，與 `lzfse2_commit` 的退路同形。

**重現已消失**：建置、`--version`、改一行 `swift_tar.swift`、再建置、再 `--version`——兩次不同。
重新產生此雜湊：`cat swift_tar.swift rgb1.swift crypto.swift | git hash-object --stdin`。

`generate_version.zsh` adds one line, `swift_tar_source=<hash>`, to `current_rest` (the
non-`swift_tar_version=` keys that decide whether the stamp is reused). The hash is the
working-tree content of the three first-party sources, `cat swift_tar.swift rgb1.swift
crypto.swift | git hash-object --stdin`. A source change moves the hash, so the set no longer
matches what is committed and a new stamp is minted; an unchanged source still reuses -- churn
happens only when the sources actually change, not on every build, so d868dc3's cost does not
fully return. Three files, not just `swift_tar.swift` as the finding wrote: compile_tar-win.zsh:233
and compile_tar-linux.zsh:436 compile all three, and hashing one would leave rgb1/crypto as the
same blind spot this finding is about; lzfse-cli.swift is already covered by `lzfse2_commit`.
Working tree, not committed, because the repro edits a line without committing; `--stdin` applies
no autocrlf filter, so Windows and WSL agree. Outside a git checkout it falls back to
`swift_tar_source=unknown`, the shape of `lzfse2_commit`'s fallback. Regenerate the hash with
`cat swift_tar.swift rgb1.swift crypto.swift | git hash-object --stdin`.

### 同日更正：「三個檔」不完整 / Correction the same day: "three files" was incomplete

上面「為何是三個檔」那段是錯的，保留以記錄一個看似完整的盤點長什麼樣。`libarchive_zip_bridge.c`／`.h`
也是編進執行檔的 first-party 原始碼（compile_tar-win.zsh 以 `cl` 編、compile_tar-linux.zsh 與
compile_tar.zsh 各自編譯並連結），`patch/libarchive/*.patch` 也會在 build_libarchive.zsh 裡套進
vendored libarchive——而 `libarchive_commit` 只記 submodule 的 commit，記不到修補。我只看了
`swiftc` 那一行就下了結論。**發現經過**：修好 bridge 讀 ZIP 名稱的 bug（見下方 2026-10-19 條目）後
重建，`--version` 仍是舊戳記 `20261019-095650`——正是本 finding 原本的形狀，出現在剛修好它的
同一天。

現在雜湊 8 個輸入：三個 `.swift`、bridge 的 `.c` 與 `.h`、每個 `patch/*/*.patch`（以 `LC_ALL=C`
排序，只串接內容不含路徑）。Windows 與 WSL 實測同為 `82c439a4f57a9d7eb0989c6ed4c6448c7e756e08`；
重建後戳記前進為 `20261019-120541`。寫這段時還踩到一次：`${(f)$(...)}` 內嵌時，巢狀命令替換
先被切字再以空格接回，三個 patch 成了一個引數、`cat` 失敗，而管線仍印出一個只涵蓋 5 個檔的
雜湊。改為先存變數再 `${(f)var}`。

重新產生（zsh）：
`cat swift_tar.swift rgb1.swift crypto.swift libarchive_zip_bridge.c libarchive_zip_bridge.h ${(f)"$(print -l patch/*/*.patch | LC_ALL=C sort)"} | git hash-object --stdin`

The "three files" paragraph above is wrong and kept to show what a complete-looking inventory
looks like. `libarchive_zip_bridge.c`/`.h` are first-party sources compiled into the binary too,
and `patch/libarchive/*.patch` are applied to the vendored libarchive in build_libarchive.zsh,
which `libarchive_commit` (the submodule's commit) cannot see. Only the `swiftc` line had been
read. Found when the bridge's ZIP name fix (entry below) rebuilt with the old stamp
`20261019-095650` -- this finding's own shape, on the day it was fixed. Eight inputs are hashed
now; Windows and WSL agree on `82c439a4f57a9d7eb0989c6ed4c6448c7e756e08`, and the rebuilt stamp is
`20261019-120541`. Writing it also hit `${(f)$(...)}` inline: the nested substitution was split
and re-joined with spaces, the three patches became one argument, `cat` failed, and the pipeline
still printed a hash -- of the other five files.

## 2026-10-14 子秒 mtime 在 Windows 上兩端皆未實作，5 條檢查失敗 ▸ ✅ 已修 2026-10-14（Windows 與 WSL 皆驗）/ Sub-second mtime was unimplemented on Windows on both sides: fixed and verified on Windows and WSL

`zsh test/test_blind_findings.zsh | tail -1` 在 Windows 上重新量得 **PASS: 192 FAIL: 5**（共 197 條）。
失敗的 5 條全屬子秒 mtime，而它們是**兩個互相獨立的缺陷**，不是一個：

1. **寫入端：`winStat` 只回整秒。** `swift_tar.swift:2450-2454` 取
   `attrs[.modificationDate]` 後 `UInt64(date.timeIntervalSince1970)`，小數就在這裡沒了；
   `add(path:)` 的 Windows 分支因此從不提供 `mtimeNanos`，`writeEntryHeader`
   （`:3945` 的 `mtime >= (1 << 33) || mtimeNanos != 0`）永遠不成立，pax `mtime=` 記錄
   一筆都不寫。奈秒只在 POSIX 分支取得（`:4405`／`:4408` 的 `st_mtim`／`st_mtimespec`）。
   寫入端的邏輯本身是好的：同一區的
   `whole-second mtime: no pax mtime record` **通過**，壞的只是餵給它的輸入。
2. **讀取端：Windows 上根本不存在。** `posixSetTimes`（`:3202`，用
   `utimensat`）與它的**每一個**呼叫點（`:5266`／`:5367`／`:5412`／`:5592`）都在
   `#if !os(Windows)` 之內。Windows 走 `SetFileTime`／`setAttributes`，只設整秒。
   **與第 1 項獨立的證明**（本機實測 2026-10-14）：以 GNU tar 1.35 `--format=pax`
   產生確實帶 `mtime=1767240000.1234567` 的封存，用本執行檔 `-x` 解出後
   `zstat -F '%s.%N' +mtime` 讀回 `1767240000.000000000`。封存裡有小數，還原端丟掉了它。

套件裡那 4 條 `sub-second mtime restored:` 之所以也紅，是**第 1 項的後果**而非 4 個獨立
缺陷——`test_blind_findings.zsh:2331` 的還原測資是 `"$ST" -c` 自己產的封存，在 Windows 上
它本來就沒有小數。第 2 項要用上面那個 GNU tar 封存才看得見。

**不是今天的回歸。** 寫入端 `46fc9b8` 與讀取端 `dc15bf2` 都是 2026-09-27 落地的，晚於
橫幅那句「Windows 157 項全過」的量測日 2026-09-20——這些檢查在 Windows 上從未通過過。
今天的 `26cc4fd`（reparse tag）沒有動 mtime 任何一條路徑。這一項就是 2026-09-27 記下的
「所有修正只在 macOS 量過，待 Windows 與 WSL 驗證」第一次真的在 Windows 上跑出來的結果。

**兩端都做得到，不是平台限制。** NTFS 以 100 ns 為刻度：測資要求 `.123456789`，讀回
`.123456700`（截到刻度，有效位數與 GNU tar 自己輸出的 7 位相同），所以值本身存得下。
`FILETIME` 同為 100 ns，而 Windows 還原路徑**已經**在用 `SetFileTime`，補上小數不需換 API。
寫入端則需改讀 `ftLastWriteTime`（`GetFileAttributesExW`／`FindFirstFileW`）而不是經過
`Date`——`Date` 是 double，在今日的時間值上只剩約 238 ns 精度，`posixSetTimes` 的註解
（`:3192`）當初就是為這個理由繞開它。

**macOS 對照：200 通過、0 失敗、1 SKIP**（檔案系統容不下 2286-11-20），由 M4 session 於
2026-10-14 量得。這正是本項缺的另一半：同一批檢查在 POSIX 上全過，所以那 5 條確實是
Windows 專屬，不是普遍性缺陷——與 `#if !os(Windows)` 這個成因一致。該執行檔建於
`f5b5499`，早於今天的 `26cc4fd`；對本項無影響，因為 `26cc4fd` 只改 `winStat` 與 reparse
tag（在 macOS 上根本不編進去），而子秒 mtime 的兩個 commit（`46fc9b8`、`dc15bf2`）都早於
`f5b5499`，確實在那個執行檔裡。總數 200 與 Windows 的 197（192+5）相差 3，差在平台分支，
本輪未逐條核對，故此處不替它編理由。

**WSL 對照：192 通過、0 失敗**（2026-10-14，`6.18.33.2-microsoft-standard-WSL2`，
`release/swift_tar` 20261014-164928）。那 5 條不是被 SKIP 掉而是**確實跑過並通過**，已逐條
確認：`sub-second mtime: stored as a pax record with nine digits of nanoseconds (123456789)`、
`whole-second mtime: no pax mtime record`、`the reference tar's -u does not re-add the file`，
以及 4 條 `restored:`（small file／pool limit／directory／symlink）外加 WSL 上有 mkfifo 故
多跑的 `restored: FIFO`。

**這一條排除了「檔案系統存不下」這個解釋。** WSL 跑的是 `/mnt/c/Users/lowei/proj/lzfse2/
swift_tar`——與 Windows 那一輪**同一個工作區、同一塊 NTFS 磁碟**。同一批位元組，Linux
build 全過，Windows build 5 條紅。差別只在程式碼路徑，與儲存媒介無關。

順帶一個觀察，記錄但未解釋：同一個夾具在 WSL 側讀回完整的 `.123456789`，在 Windows 側
讀回 `.123456700`（截到 100 ns）。DrvFs 與 Win32 API 兩條路看到的粒度不同。它不影響上述
結論——Windows 的寫入端不是存了一個被截短的值，而是一筆記錄都沒存。

三個平台的檢查總數彼此不同（Windows 197、WSL 192、macOS 200），本輪未逐條核對差異來源。

重新取得：`zsh test/test_blind_findings.zsh | tail -1`，三個平台各一次。

WSL counterpart, 2026-10-14: **192 pass, 0 fail**, and the five checks were verified to run
rather than skip -- the store check passes with the full `123456789`, as do all four
`restored:` checks plus a FIFO one that Windows does not reach. This **eliminates the
filesystem as an explanation**: WSL ran against `/mnt/c/.../swift_tar`, the same working tree
on the same NTFS volume as the Windows run. Same bytes, same disk, Linux build passes, Windows
build fails 5. Recorded but not explained: the same fixture reads back `.123456789` through
DrvFs and `.123456700` through the Win32 path. It does not affect the conclusion, because the
Windows writer stores no pax record at all rather than a truncated one. The three platforms'
totals all differ (197 / 192 / 200) and were not reconciled this round.

### 修法（2026-10-14 同日）/ The fix, the same day

`swift_tar.swift` +149／−36，全部在 `#if os(Windows)` 之內——唯一的例外是一段註解
（那句「Windows 分支用不到 nanos」已不成立）。`posixSetTimes(d.path, d.mtime, d.nanos)`
一字未動。

**寫入端**
- `WinStat` 新增 `mtimeNanos`，對應 POSIX 分支的 `st_mtim.tv_nsec`。
- `winStat` 把原本的 `GetFileAttributesW` 換成 **`GetFileAttributesExW`**，同一次呼叫連帶
  取回 `ftLastWriteTime`。這點是刻意的：同一輪審查的第 4 項就是「不要為每個成員多加一次
  Win32 查詢」，若為取時間另外呼叫 `FindFirstFileW`，等於一邊修這個缺陷一邊重新引入那一
  項。因此精確 mtime 是**零額外呼叫**取得的。早於 1970 的時間仍退回原本的 Date 路徑並夾到
  0——那是讀 FILETIME 之前的行為，與精度修正分開，不順手更動。
- `add(path:)` 的 4 個 `writeEntryHeader`（symlink／目錄／hardlink／一般檔案）都帶上
  `mtimeNanos`。

**讀取端（5 條路徑全部）**
- `winFileTime` 收 `nanos`，貢獻 `nanos / 100` 個 tick（FILETIME 的單位就是 100ns）。
- 新增 `winSetPathMtime`（回報失敗原因），`winSetLinkMtime` 改為它的薄包裝——一份實作而不
  是第二份 `CreateFileW`+`SetFileTime`。
- 寫入池／`.ucrt` 後端：`winFileTime(mtime, mtimeNanos)`，仍在同一個 fd 的 handle 上設定，
  不多開檔。
- `.foundation` 後端與 inline 大檔：原本 `setAttributes([.modificationDate:])`，Date 是
  double、在今日的時間值上僅約 238ns 精度，改走 `SetFileTime`。
- symlink 與目錄：`winSetLinkMtime` 帶 nanos。

**驗證：三個平台各自跑過，Windows 197/0、WSL 192/0、macOS 200/0**（最後一項為修正前由 M4
量得，而本修正在 POSIX 上零可執行碼變更，故不受影響）。`test_create_readahead` 與
`test_strict` 一併跑過：Windows 16/0 與 23/0、WSL 17/0 與 23/0，皆與修正前相同——這點本來
有風險，因為寫入端現在會為帶小數 mtime 的成員多寫一筆 pax 記錄，改變了 Windows 上封存的
位元組輸出。

**兩個缺陷各自獨立驗過，而不是只看套件轉綠**（修正前 → 修正後）：

| 受測 | 修正前 | 修正後 |
| --- | --- | --- |
| 寫入端：封存裡的 pax 記錄 | 完全沒有 | `mtime=1767240000.123456700` |
| 讀取端：自家封存往返 | `.000000000` | `.123456700` |
| 讀取端：**GNU tar** `--format=pax` 封存 | `.000000000` | `.123456700` |

第三列是關鍵：該封存由 GNU tar 1.35 產生、不經 swift_tar 寫入端，所以它單獨證明讀取端確實
被修好，而不是寫入端的修正把讀取端的缺陷遮住了。它的小數只有 7 位
（`mtime=1767240000.1234567`），讀取端也正確補到 100ns 刻度。

重現：`touch -d '2026-01-01T12:00:00.123456789' a.txt`，再
`tar --format=pax -cf gnu.tar a.txt`，以 `swift_tar -x` 解出後
`zstat -L -F '%s.%N' +mtime`。

The fix, same day: +149/-36 in `swift_tar.swift`, every executable line inside
`#if os(Windows)` (the one exception is a comment that no longer held). Writer: `WinStat`
gains `mtimeNanos`, and `winStat` swaps `GetFileAttributesW` for `GetFileAttributesExW`,
which returns `ftLastWriteTime` in the same call -- deliberately, because finding 4 of this
same review was about not adding a per-member Win32 query, so the precise mtime costs no
extra call. All four `writeEntryHeader` calls carry it. Reader: `winFileTime` takes nanos
(100ns is its own unit), a single `winSetPathMtime` replaces the two Date-based
`setAttributes` sites, and the pool, symlink and directory paths pass nanos through.
Verified per platform: Windows 197/0, WSL 192/0, plus 16/0 and 23/0 on Windows and 17/0 and
23/0 on WSL, all unchanged from before the fix despite the writer now adding a pax record
per fractional-mtime member. Both defects were also confirmed individually rather than by
the suite alone -- in particular a GNU tar `--format=pax` archive, which does not go through
swift_tar's writer, now restores `.123456700` where it restored `.000000000`, so the reader
fix is proven independently of the writer fix.

macOS counterpart, measured by the M4 session 2026-10-14: **200 pass, 0 fail**, 1 skip. The
same checks pass on POSIX, which is the other half of the diagnosis -- the 5 failures are
Windows-specific, consistent with `#if !os(Windows)` being the cause. That binary predates
`26cc4fd`, which does not matter here: `26cc4fd` touches only `winStat` and the reparse tag,
neither of which compiles on macOS, and both sub-second mtime commits predate it. The 200 vs
197 total differs by 3 platform-branch checks, not reconciled in this round.

Re-measured on macOS after the fix, by the M4 session, on a binary rebuilt from `3926fca`
itself rather than an earlier one: build rc=0 with no warning or error lines, and
**200 pass, 0 fail** with the same single skip. That retires the caveat above -- the macOS
figure no longer rests on reasoning about which hunks compile there.

Re-measured on Windows 2026-10-14: **192 pass, 5 fail**, all sub-second mtime, and they are
**two independent defects**. (1) The writer: `winStat` (`:2450`) truncates to whole seconds via
`Date`, so the Windows branch never supplies `mtimeNanos` and `writeEntryHeader`'s
`mtimeNanos != 0` never holds -- no pax `mtime=` record is written at all. Nanoseconds are
read only on the POSIX branch (`:4405`/`:4408`). The writer's own logic is fine: the
`whole-second mtime: no pax mtime record` check in the same block passes. (2) The reader does
not exist on Windows: `posixSetTimes` and every call site sit inside `#if !os(Windows)`.
Shown independently of (1): a GNU tar 1.35 `--format=pax` archive genuinely carrying
`mtime=1767240000.1234567` extracts to `1767240000.000000000` with this binary. The four
`sub-second mtime restored:` failures in the suite are a consequence of (1), not four defects --
that fixture's archive is built by `"$ST" -c` itself (`test_blind_findings.zsh:2331`).
Not a regression from today: the writer (`46fc9b8`) and reader (`dc15bf2`) both landed
2026-09-27, after the 2026-09-20 Windows measurement the banner quotes, so these checks never
passed here; today's `26cc4fd` touched no mtime path. Both sides are implementable: NTFS holds
100 ns ticks (the fixture read back `.123456700`, the same 7 significant digits GNU tar emits),
`FILETIME` is also 100 ns, and the Windows restore path already calls `SetFileTime`.

## 2026-10-14 `4d24b8d` 的 code review：reparse-point 誤判等 6 項 ▸ ✅ 已修 2026-10-14（Windows 與 WSL 皆驗）/ Code review of `4d24b8d`: 6 findings, fixed and verified on Windows and WSL

對 `4d24b8d`（Windows dangling symlink 在 `-c` 失敗的修正 + 兩測試平台分支）做 code review，發現 6 項，全部對照原始碼確認。第 1 項是本 commit 自己引入的回歸，且與另一 session 在 `f5b5499` 的 finding #1 重疊——但那個修法在 Windows 上實測是壞的（見下）。驗證：Windows readahead 16/0、strict 23/0；WSL readahead 17/0、strict 23/0。

修正過程揭露一個比審查者所見更深的成因：**MSYS `ln -s` 指向不存在目標時，建的是 `IO_REPARSE_TAG_LX_SYMLINK`（`0xA000001D`，WSL 式），不是原生的 `IO_REPARSE_TAG_SYMLINK`（`0xA000000C`）**；指向存在目標時才建原生式。Foundation 對 LX 連結既回報 `.typeRegular` 又令 `destinationOfSymbolicLink` 回 nil，兩者都無法分類或讀取它。（實測 tag：valid `0xa000000c`、dangling `0xa000001d`、junction `0xa0000003`。）

1. 🔴→✅ **`winStat` 以裸 `FILE_ATTRIBUTE_REPARSE_POINT` 位元判 symlink。** junction／雲端 placeholder／AppExecLink／dedup 都設此位元，被誤判成 symlink，`destinationOfSymbolicLink` 回 nil → 存成空 linkname 的 type `2`、內容靜默丟棄。**修法**：改判 reparse **tag** 是否為 `IO_REPARSE_TAG_SYMLINK` **或** `IO_REPARSE_TAG_LX_SYMLINK`（`winReparseTag` 讀 `FindFirstFileW` 的 `dwReserved0`）。另一 session 在 `f5b5499` 用 `destinationOfSymbolicLink != nil` 當條件，但它對 dangling 與對 junction 一樣回 nil，在修好 junction 的同時把 dangling 弄壞（Windows 實測 `-c` exit 1「cannot open f20_dangling」）——已回報該 session 更正。
   Fixed by the reparse TAG (symlink or LX-symlink), read from FindFirstFileW's dwReserved0. The f5b5499 `destinationOfSymbolicLink != nil` approach was measured broken on Windows: nil for a dangling link just as for a junction, so it reintroduced the dangling failure.

2. 🟠→✅ **dangling symlink 的 `destinationOfSymbolicLink` 在 Windows 回 nil（已實測確認）。** 故直接讀 reparse buffer：新增 `winReadSymlinkTarget`，以 `FSCTL_GET_REPARSE_POINT` 解析原生（`SYMBOLIC_LINK_REPARSE_BUFFER`）與 LX（version + UTF-8）兩種格式取得目標；`add(path:)` 以它作為 `destinationOfSymbolicLink` 的後備。
   Confirmed nil for dangling; read the target straight from the reparse buffer (both native and LX layouts) via FSCTL_GET_REPARSE_POINT.

3. 🟠→✅ **測試從未驗 `f20_dangling` 往返。** 已在 `test_create_readahead.zsh` 加斷言：解出後須為 symlink（`-L`）且 `readlink` 含 `nonexistent`。正是這條斷言在實測中抓出 (a)——dangling 被當成非連結——且抓出了 LX tag 的真相。
   Added the f20_dangling round-trip assertion; it is what caught the failure and surfaced the LX tag.

4. 🟡→✅ **reparse 查詢對每個成員都跑。** 現以 `GetFileAttributesW`（便宜）先判是否 reparse，只有 reparse point 才呼叫 `FindFirstFileW` 取 tag；有效 symlink 已是 `.typeSymbolicLink`、直接短路不查。junction 回報 `.typeDirectory` 且 tag 非 symlink，故以目錄遞迴（已端到端驗：內容保留、非空 symlink）。
   The tag lookup now runs only for an actual reparse point whose .type did not already answer.

5. 🟡→✅ **winStat 註解誤指 `winCreateSymlink`。** 已改指 `clearNonRegular` 並註明語意差異（它刪任何 reparse point，此處須判是否 symlink）。
   Comment now points at clearNonRegular and notes the differing predicate.

6. ⚪→❌ **審查建議（append 保留既有 MSYS 選項）被否決。** 實測：本機 zsh 啟動時就 export `MSYS=winsymlinks:nativestrict`，而較後的 `winsymlinks:` token 不會覆蓋較前的，故 append 會讓 nativestrict 續效、dangling `ln -s` 失敗；append 在 MSYS 未設時還留下尾隨空白，MSYS ln runtime 根本解析不出。原式 `export MSYS=winsymlinks:native`（**覆蓋**）才對——要覆蓋的正是 shell 預設的 nativestrict。保留原式並在兩個測試檔記下成因。
   Rejected: the append suggestion keeps the shell's default `winsymlinks:nativestrict` in force (a later winsymlinks token does not override an earlier one) and leaves a trailing space that the MSYS ln runtime cannot parse. Overwriting is required and correct; kept the original with the cause recorded.

## 2026-09-27 全樹程式碼審查 / Whole-tree code review

範圍：21 個檔案、約 11,400 行（Swift、C bridge、三平台建置腳本、驗證工具）。審查由
子代理完成，**每一項都已由主 session 另行查證**：第 1–6 項在 macOS 上以構造的封存重現，
第 7–10 項逐行對照原始碼。沒有一項是誤報，審查當時也沒有一項已記在本檔。第 1 項的
「變體 B」是查證過程中另外找到的，審查沒有列出。

**第 7–10 項出自同一個 session 在 2026-09-06〜09-20 寫的程式碼**，第 9、10 項直接違反
CLAUDE.md 的「`2>/dev/null` 不要用來藏建置訊息」與「`|| true` 不要用來蓋掉非零退出」。

以下只在 macOS 上驗證過。

## 硬連結的目標可穿過 symlink，在 `-C` 之外建立連結並覆寫內容 ▸ ✅ 已修正 2026-09-27 / A hardlink target can go through a symlink and write outside `-C`

**修正**：硬連結的目標路徑套用與成員自身路徑相同的 `passesThroughSymlink`；建立連結改用
`linkat(AT_FDCWD, target, AT_FDCWD, dest, 0)`（不跟隨 symlink），行為與 GNU tar、bsdtar 相同：
目標是 symlink 時，`out/H` 成為 symlink 而非外部檔案的第二個名字。`test_blind_findings.zsh`
新增兩條，對修正前的執行檔皆失敗、修正後皆通過。正常的硬連結（swift_tar 或 bsdtar 建立）
解出後仍共用 inode。Windows 的 `winCreateHardlink` 未改動，也未在該平台驗證。

`swift_tar.swift` 解出端 typeflag `1` 分支。linkname 只經過 `safeRelativePath`，從未經過
`passesThroughSymlink`。

**變體 A**（審查列出）：`L -> ../escape`、硬連結 `H` 指向 `L/victim`、一般檔 `H`。
`link("out/L/victim","out/H")` 穿過 symlink，接著一般檔以 O_TRUNC 開啟 `out/H`，
**`escape/victim` 被覆寫，rc=0**。GNU tar 1.35 與 bsdtar 3.5.3 都擋下。

**變體 B**（查證時另外找到）：`L -> ../escape/victim`、硬連結 `H -> L`。macOS 的 `link()`
**會跟隨 symlink**，於是 `out/H` 與 `escape/victim` 成為同一個 inode（連結數 2）。
**不需要後續的寫入成員**：使用者日後編輯 `out/H` 就會改到目的地之外的檔案。只檢查目標的
祖先目錄擋不住它——symlink 是目標本身，不是祖先。

## 在不分大小寫的卷宗上，大小寫不同的 symlink 可繞過已驗證目錄快取 ▸ ✅ 已修正 2026-09-27 / A differently-cased symlink bypasses the verified-directory cache

**修正**：快取改為 `VerifiedDirectories`，以確切拼法查詢，但以「僅大小寫不同」的所有拼法
失效。摺疊只用於失效、不用於查詢，因為摺疊後查詢在區分大小寫的卷宗上反而不安全。建立
symlink 與硬連結時都會呼叫 `forget`。`test_blind_findings.zsh` 新增一條，對修正前失敗、
修正後通過；該條只在不分大小寫的卷宗上有作用。

`clearedDirs` 以確切拼法為鍵，建立 symlink 時只移除 symlink 自己那個拼法。封存依序含
`a/x`（快取 `out/a`）、`A -> ../escape`、`a/pwned`（命中快取、略過檢查）：**`escape/pwned`
被建立、`out/a/x` 被刪除，rc=0**。

影響 macOS 預設 APFS 與 Windows NTFS；區分大小寫的 ext4 不受影響。

## pax 記錄長度欄位過小時崩潰 ▸ ✅ 已修正 2026-09-27 / A too-small pax record length traps

**修正**：三處 pax 解析（解出／列表、`scanTarEntries`、`runDelete`）的守門統一為
`len > 0, len <= endIndex - pos, pos + len >= sp + 2`。後者保證記錄至少越過空白到結尾換行；
前者取代 `pos + len <= endIndex`，因為那個加法在長度極大時本身就會溢位——查證時一併發現。

**測試**：`test_blind_findings.zsh` 以參照 tar 寫出的 pax 封存，把第一筆記錄的長度欄位改成
「1」加空白，斷言 `-t`、`-x`、`-u`、`--delete` 都沒有被訊號終止，且 `-t` 仍列出成員。修正前
四條路徑都以 rc=133 結束（`-u`、`--delete` 以 HEAD 原始碼另建執行檔驗證），修正後 184/0。

`swift_tar.swift` 的 pax 解析只檢查 `pos+len <= endIndex`，沒檢查 `len` 至少要涵蓋長度欄位
本身與空白。把合法 pax 封存的 `30 mtime=` 改成 `1  mtime=`：**`-t` 與 `-x` 都 rc=133
（SIGTRAP）**，沒有錯誤訊息。系統 bsdtar 對同一檔回報「Ignoring malformed pax extended
attribute」並以 rc=1 結束。同一段解析在 `scanTarEntries`（`-r`/`-u`）與 `runDelete` 各有
一份，三處都要修，最好合成一個函式。

## RGB1 寬高相乘溢位崩潰 ▸ ✅ 已修正 2026-09-27 / RGB1 dimension multiply traps

**修正**：第二個乘法改用 `multipliedReportingOverflow`，溢位時丟出 `badDimensions`。第一個乘積
（寬 × 高）在 UInt64 內不會溢位，已在註解中寫明理由。`test/test_rgb1.zsh` 新增一條，斷言
**rc == 1** 而不只是「非零」——同檔既有的兩條拒絕測試用 `if ! cmd`，崩潰也會滿足它，那樣寫
的檢查對它要抓的執行檔也會通過。新測試對修正前得到 133 而失敗，修正後通過。

`rgb1.swift` 的 `payloadByteCount`：`pixels * UInt64(bytesPerPixel)` 未檢查溢位，下一行的
`guard bytes <= Int.max` 根本跑不到。寬高 `0xFFFFFFFF`：**`--rgb1-info` rc=133**；對照組
（2×2）正確回報 payload 大小不符並以 rc=1 結束。改用 `multipliedReportingOverflow`。

## `--exclude` 與 `-h` 在 `--zip` 下靜默失效 ▸ ✅ 已修正 2026-09-27（建立端；`-x`／`-t` 另立一項）/ `--exclude` and `-h` are silently ignored under `--zip`

**修正**：C bridge 新增兩個參數——是否跟隨 symlink，以及「是否排除」的回呼。回呼呼叫的是
tar 路徑**同一個**比對器（`TarWriter.isExcluded` 改為 static，搭配同一個 `archiveName` 正規化，
目錄也同樣多試一次 `name + "/"`），所以同一個樣式在兩個後端意義相同，沒有第二份會分歧的
實作。走訪在 descend 之前詢問，被排除的目錄不會被走進去。`-h` 在 ZIP 改用
`archive_read_disk_set_symlink_logical`；`-r`／`-u` 建構 `TarWriter` 時補傳 `dereference`。

**測試**：`test_exclude.zsh` 對 24 個樣式逐一斷言 `--zip` 與 tar 路徑排除相同的成員，外加一條
「被排除的目錄不會被走進去」。`test_blind_findings.zsh` 新增 4 條 `-h`——在此之前，整棵樹
**沒有任何測試**驗證 `-h` 真的會跟隨連結。反向對照：以修正前原始碼建出的執行檔，
`test_exclude` 有 17 條 ZIP 對照失敗，`-h` 的 `--zip` 與 `-r` 兩條失敗；修正後全部通過。
Windows 的 bridge 同步改了介面，但未在該平台建置或驗證。

兩者只由 `TarWriter` 讀取；ZIP 後端完全不看，且固定使用 `set_symlink_physical`。
`-c --zip --exclude '*.log' src`：rc=0，**封存內仍有 `src/a.log`**；同一指令走 tar 路徑
正確排除。另外 `--exclude` 在 `-x`/`-t` 被忽略，`-r`/`-u` 建構 `TarWriter` 時沒傳 dereference。
修法二擇一：在 ZIP 路徑實作，或以錯誤拒絕這些組合——後者至少不再給錯誤的結果。

## `-x` 與 `-t` 靜默忽略 `--exclude` ▸ ✅ 已修正 2026-09-27 / `-x` and `-t` silently ignore `--exclude`

**修正**：新增 `TarReader.memberIsExcluded`，tar 讀取迴圈與 ZIP 讀取 bridge（以回呼）共用。
比對發生在 `--strip-components` 之前，與 bsdtar 相同；因為讀取時每個成員各自出現，名稱的
每一層上層目錄也會被檢查，使「排除目錄就排除其內容」與建立端（根本不走進去）一致。

**測試**：`test_exclude.zsh` 對同一個完整封存，24 個樣式逐一比較 swift_tar 與 bsdtar 的 `-t`、
`-x` 結果，另比較 ZIP 與 tar 兩個讀取後端，共 72 條。修正前 32 條失敗，修正後全過。手動另驗
`--strip-components 1` 搭配三個樣式，結果與 bsdtar 一致。

原屬上一項，2026-09-27 修建立端時查證並另立。以系統 bsdtar 建立含 `src/keep.txt` 與
`src/a.log` 的封存：`swift_tar -x --exclude '*.log'` 解出了 `a.log`，`-t --exclude '*.log'` 也
列出它，兩者都以 0 結束；bsdtar 兩者都排除 `a.log`。修法應在解出與列表的成員迴圈裡呼叫
同一個 `TarWriter.isExcluded`，並補上與 bsdtar 對照的測試。

## `--` 之後的運算元仍被當成旗標偵測 ▸ ✅ 已修正 2026-09-27 / Operands after `--` are still scanned for flags

**修正**：展開後的完整清單改名為 `allArgs`，`args` 只取裸 `--` 之前的部分，約 45 處
`args.contains(...)` 因此一次修好，不必逐一改寫；只有兩個收集運算元的地方（運算元迴圈、
RGB1 打包的輸入檔）讀 `allArgs`。檔頭直接查原始參數的 `--version`、`-test`、
`--crypto-selftest` 也改為只看 `--` 之前。查證時多發現一個症狀：`-- --version` 會直接印出
版本號就結束，連封存都沒建立。

**測試**：`test_blind_findings.zsh` 新增 5 條，運算元分別恰好等於 `-u`、`-v`、`--version`、
`-z`——既有的 `-report.csv` 測試抓不到這個缺陷，因為沒有旗標叫那個名字。5 條對修正前全部
失敗，修正後全部通過；其餘套件不受影響。

模式與旗標以 `args.contains(...)` 掃描整個 `args`。`-cf y.tar -- -u` 回報「specify exactly one
of…」且 rc=1；**`-cf v.tar -- -v n.txt` 靜默開啟 verbose**（印出 `a -v`、`a n.txt`）。bsdtar
兩者皆正常。旗標偵測應只看 `--` 之前。

## `compile_tar-linux.zsh` 仍在 libarchive 建置之前發戳記 ▸ ✅ 已修正 2026-09-27 / The Linux build still stamps before building libarchive

**修正**：`generate_version.zsh` 移到 libarchive 區塊之後、`swiftc` 之前。只在 macOS 上做了
語法檢查，**沒有在 Linux 上實際執行**。

`f4386b7` 只修了 `compile_tar.zsh`。Linux 腳本第 174 行呼叫 `generate_version.zsh`，第 183
行才（在 `LIBARCHIVE_STATIC=1` 時）執行 `build_libarchive.zsh`。libarchive 升版後兩個執行檔
的 `--version` 相同——與 2026-09-20 那次事故同形，只是換了平台。

## `extract_shapes.zsh` 把執行失敗記成「很快」▸ ✅ 已修正 2026-09-27 / `extract_shapes.zsh` records a failed run as a fast one

**修正**：`ms()` 檢查被量測指令的退出碼，失敗時印出 stderr 並回傳 1；因為每次呼叫都是
`set -e` 下的 `x=$(ms ...)`，整輪會中止，不寫入任何資料。`BIN` 改為依 `$PLAT` 選擇，不退而
求其次。對照組：以取出的函式本文測試，`ms true` 正常計時、`ms false` 以 rc=1 中止並印出原因；
穩定狀態下的額外成本為 0 ms。

`ms()` 以 `>/dev/null 2>&1` 丟掉被量測指令的退出碼。swift_tar 若崩潰或 rc=1 立即結束，
那一輪只有幾毫秒，比值顯示「swift_tar 較快」，`--record` 還會寫進 csv2。**2026-09-25 那三列
正是經由這個 `ms()` 記錄的**；同一執行檔的測試全過，所以那三列可信度高，但那是推論，工具
本身證明不了。另外 `BIN` 以「先找到哪個」挑選，`record_release.zsh` 早已因同一問題改為依
`$PLAT` 選擇。

## `sync_all.zsh` 吞掉 fetch 失敗，並依過期的 ref 回報「已是 tip」▸ ✅ 已修正 2026-09-27 / `sync_all.zsh` swallows fetch failures

**修正**：fetch 失敗時印出 git 的錯誤、在該列標上 ⚠、`--update` 拒絕移動那個 pin，整次執行
以 1 結束；報告本身仍照常產生。對照組：以一次性的 `GIT_CONFIG_*` 把 https 網址改寫到無法
解析的主機（不動任何設定檔），五個 https 的 submodule 全部標 ⚠ 且 rc=1；正常情況 rc=0。

第 107 行 `git -C $m fetch --quiet origin 2>/dev/null || true`。斷線或認證失敗時，每個
submodule 都依本地舊的 remote ref 顯示「✓ 已是 tip」，畫面上沒有任何失敗跡象。

## `build_libarchive.zsh` 靜默 patch 還原失敗 ▸ ✅ 已修正 2026-09-27 / `build_libarchive.zsh` hides a failed patch revert

**修正**：trap 改呼叫 `revert_patches`，還原失敗時把輸出印到 stderr 並讓建置失敗；建置本身已
失敗時保留原本的退出碼。對照組：以取出的函式本文搭配假的 `apply_patches.zsh` 測四種組合——
還原成功／建置成功 rc=0 且安靜，還原失敗 rc=1 並印出原因，建置失敗時兩種情況都保留 rc=3。

第 50 行 EXIT trap 以 `>/dev/null 2>&1 || true` 包住 `apply_patches.zsh --revert`。還原失敗時
建置仍回報成功，submodule 留在髒狀態，之後 `sync_all.zsh --update libarchive` 永遠印「跳過」
——正是第 39–43 行註解說要防的那件事，而且沒有任何輸出指出原因。

## Poly1305 的最終約簡從不發生 ▸ ✅ 已修正 2026-09-27 / Poly1305's final reduction never happens

**修正**：前四個 limb 照常遮罩並傳遞進位，`g[4] = h[4] + c - 2^26` 在減法前不遮罩，寫法與
poly1305-donna 相同。

**測試**：自我測試加入 RFC 8439 附錄 A.3 第 5–11 組邊界向量，每個期望值寫入前都已與 OpenSSL
3.6.4 的 Poly1305 交叉比對（該工具的用法先以 §2.5.2 的已知向量驗證過）。**修正前第 5 組失敗**
——那是 RFC 為「部分約簡後未完全約簡」設計的向量，所以這個缺陷不只是理論上的 2⁻¹²⁸，而是
有具體輸入能重現。修正後 51 項全過。`test_encrypt.zsh` 會執行 `--crypto-selftest`，因此由
78 項增為 85 項，新向量已自動納入套件。

對既有加密封存的影響：只有在 h ≥ p 時 tag 才會不同，隨機資料的機率約 2⁻¹²⁸，實務上不影響
既有封存的解密。

`crypto.swift` `finish()`：`g[4]` 先被遮成 26 bits 才減去 `1 << 26`，結果永遠為負，`mask`
永遠選 `h`，故 h ≥ p 時從不約簡。已讀碼確認。觸發機率約 2⁻¹²⁸，實務上碰不到，但這是加密
原語偏離 RFC 8439。修法是一行；測試應補 RFC 8439 附錄 A.3 的邊界向量。

## macOS 27.2 之後 `./` 前綴區塊有 2 條 `-u` 測試失敗 ▸ ✅ 已修正 2026-09-27（測試端）/ Two `-u` checks fail after macOS 27.2

**修正（只改測試）**：測資先以 `touch -t` 設成整秒 mtime，讓兩種封存存的 mtime 精度一致，
`-u` 就只看得到名稱拼法；第一條的兩邊都改用參照 tar 列表，因為它會把 `._` 成員收起來。
「移除該延伸屬性」走不通：`xattr -c` 以 0 結束而屬性仍在，它受系統保護。

另外在 `-u` 檢查前重新設定一次整秒 mtime，因為同一區上方的 `-c --zip` 會把來源目錄的
mtime 改成「現在」——那是查證時發現的另一個既有缺陷，見下一項。

**反向對照**：取出這一區的實際文字，以 `ad285c3~1` 重建的執行檔執行，兩條跨工具的 `-u`
檢查都失敗；目前版本 6 條全過。整套 `test_blind_findings` 在 macOS 27.2 上回到 172/0。


**不是 swift_tar 的改動造成的**：以 HEAD 版本的測試檔對同一執行檔執行，結果為
`PASS: 158  FAIL: 2`，失敗的正是這兩條。

成因是系統更新。macOS 27.2 會替行程新建立的每個檔案加上 `com.apple.provenance` 延伸屬性，
於是系統 bsdtar 3.5.3 替每個檔案寫出 pax 記錄（其中含子秒精度的 `mtime=`）以及 `._`
AppleDouble 成員：

- `-u over the reference tar's archive adds nothing`：期望值用 bsdtar `-t` 列出，實際值用
  swift_tar `-t` 列出。bsdtar 會把 `._` 成員藏起來，swift_tar 會列出來，兩份清單因而不同。
- `the reference tar's -u cannot tell this archive from its own`：bsdtar 自己的封存現在帶有子秒
  mtime，`-u` 不再重複加入檔案；swift_tar 只存整秒，仍會被重複加入。2026-09-21 改成對照組
  比對時量到的「兩邊以相同方式重複」，在這個系統上已不成立。

第二條量到的是真實差異（bsdtar 能分辨兩者），但它已不是該區塊要抓的 `./` 前綴缺陷。修法
要在測試端決定：讓測資在建立後移除該延伸屬性，或讓比較不受 `._` 成員與 mtime 精度影響。

## `-c --zip` 會改動它所讀取的來源目錄的 mtime ▸ ✅ 已修正 2026-09-27 / `-c --zip` changes the mtime of the source directories it reads

**成因（已查證）**：寫了一個只走訪、不寫任何封存的探針，連結同一份內附 libarchive 二分讀取
旗標：`archive_read_disk_new()` 預設開啟的 `ARCHIVE_READDISK_MAC_COPYFILE` 是唯一成因——凡含
它的組合都會改動目錄 mtime，不含的都不會。同樣帶這個旗標的 bsdtar 預設組合，在探針裡也會
改動；系統 bsdtar 實際上不會，但它用的是 Apple 自建的 libarchive 3.7.4，所以這個差異只記錄、
不推論。

**修正**：bridge 明確呼叫 `archive_read_disk_set_behavior(disk, 0)`。該旗標是為 AppleDouble
成員收集 macOS 中繼資料，而本 ZIP 寫出端從不產生這類成員，修正前後的 ZIP 成員清單完全相同。

**測試**：`test_blind_findings.zsh` 新增一條，以 `-nt` 與同時間的參考檔比較（不需要各平台不同
的 stat 格式），修正前失敗（`src`、`src/sub` 都被改動）、修正後通過。`./` 區塊原本為此重設
mtime 的繞道已拿掉，該區照樣通過，成為第二個證人。整套 179/0。

2026-09-27 修上一項時發現。來源目錄先設成 2026-01-01，執行 `swift_tar -c --zip -f z.zip -C src .`
之後，`src/` 與 `src/sub/` 的 mtime 都變成「現在」；檔案本身的 mtime 不變。**建立封存不應
修改來源樹。**

- **既有缺陷**：以本日修正 `--exclude` 之前的原始碼建出的執行檔，結果相同。
- tar 路徑不會，同一套 libarchive 的 `bsdtar --format zip` 也不會，所以問題在 swift_tar 的
  ZIP 後端。
- bridge 裡沒有任何碰時間戳或 read_disk 行為旗標的呼叫。成因推測在 libarchive read_disk 的
  預設行為與 bsdtar 所設定的旗標之間的差異，**尚未查證**。
- 後果之一：`./` 區塊的 `-u` 檢查原本會因它而重新加入目錄。那裡現在以重設 mtime 隔開，
  但缺陷本身仍在。

## zstd 解碼改為多核心，依序寫出 ▸ ✅ 已實作 2026-10-07，以 `--zstd-parallel` 選項提供 / Decode zstd frames on several cores, write them in order

2026-10-07 由 multissh session 提出，本 session 查證後使用者決定實作。**依使用者指示做成選項**：
`--zstd` 維持原本的單執行緒串流解碼；`--zstd-parallel` 在建立時等同 `--zstd`（寫出逐位元組
相同的封存），讀取時改用多核心解碼，同時處理的 frame 數依 `-n`。

**實作**：`zstdDecodeStreamParallel` 在一條執行緒上讀取輸入、以 `ZSTD_findFrameCompressedSize`
切出完整 frame 交給工作執行緒、依序號寫出；處理中的 frame 最多 `inflight` 個。frame 有 content
size 時以 `ZSTD_decompress` 一次解完（上限 256 MiB，超過或沒有大小時改為只對該 frame 串流解碼）。
緩衝 64 MiB 仍切不出完整 frame、或輸入在不成 frame 的位元組上結束時，其餘交給原本的
`zstdDecodeStream`，所以截斷與損毀的判定與以往相同。某個 frame 失敗後，之後的 frame 只等待、
不寫出。結果直接寫出，沒有原本每塊多一次的複製。

**測試**：新增 `test/test_zstd_parallel.zsh`，25 條，全部拿新解碼器與 `--zstd` 或原始位元組比較。
以兩個突變版本證明測試抓得到錯：退回路徑不解碼（4 條失敗）、相鄰 frame 對調（16 條失敗）。

**效能**（同一個執行檔，交錯 10 輪、取最小值、RAM disk，claw-code 1351 MiB，負載約 2）：

| 情境 | `--zstd` | `--zstd-parallel` |
|---|---|---|
| `--cat` | 1.12 s，1265 MB/s，1.02 核心 | 0.42 s，3373 MB/s，3.52 核心 |
| `-x` | 1.49 s，951 MB/s，1.32 核心 | 0.79 s，1793 MB/s，2.92 核心 |
| 管線輸入 `-x -f -` | 1.56 s，908 MB/s | 0.87 s，1628 MB/s |

user 時間略增（`--cat` 0.79 → 1.00 s），是每個 frame 各自建立解碼 context 的成本。僅在 macOS
量測；Windows 與 Linux 已列入驗證清單。

**實地使用（multissh 回報，2026-10-07，本 session 未重現）**：swift_tar `42897ed` 建於 M4 與 M6。
multiscp 與 multisshd 解壓時改帶 `--zstd-parallel`，**只在 macOS、只對他們自己建置的 swift_tar**；
Windows 與 Linux 在本樹驗證前維持 `--zstd`。傳輸中取樣命令列，確認兩個方向的解壓端都帶著該旗標。

- 走 Thunderbolt 的 zstd 傳輸：740–860 MB/s → **1.07–1.23 GB/s**。
- 單機逐輪交錯：只解碼 M4 1.07 → 2.44 GB/s、M6 1.37 → 3.30 GB/s；`-x` 寫到磁碟 M4 0.80 →
  0.9–1.27 GB/s（對方判斷瓶頸已轉到磁碟）、M6 1.08 → 1.96 GB/s。
- multiscp DOE：預設 codec，N = 2／4／8／16，32/32 經 manifest 驗證；每一格都比單執行緒 zstd 快
  28–57%，16 格全部比 `--none`（不壓縮）快。
- 他們的提交 `35a08e3`（含把 gitlink 移到 `42897ed`）與 `1ae9a45`，在其使用者確認前只在 M4 本地。

**原始描述**——**現象**：`zstdDecodeStream` 只用一個 `ZSTD_DStream` 依序解碼。在本機 RAM disk 上，claw-code
（1351 MiB）只解碼（`--cat`）時平均用 0.97–1.04 個核心、約 1.2 GB/s；完整 `-x --zstd` 約
860–900 MB/s、1.3 個核心。multissh 在 M4 上量到解壓不論寫到磁碟或 RAM 都約 800 MB/s，在
Thunderbolt 上 `--zstd` 停在 740–860 MB/s，而不帶 codec 的可到約 1 GB/s。每塊輸出還會先以
`Data(bytes:count:)` 複製一次再寫入，輸入端也把每塊轉成 `[UInt8]` 複製一次。

**做法**：swift_tar 寫出時每 4 MiB 一個獨立的 frame。以 `ZSTD_findFrameCompressedSize` 從輸入
切出完整的 frame，同時解碼數個、依原順序寫出，並限制同時在處理中的數量以控制記憶體。
**並非每個 .zst 都是 swift_tar 寫的**：zstd CLI 產生的通常是單一大 frame，緩衝區內切不出
完整 frame 時要退回目前的串流解碼。

**完成條件**：swift_tar 寫的多 frame 封存、zstd CLI 的單一 frame、多個串接的 frame、沒有
content size 的 frame、截斷或損毀的輸入，都要有測試；效能依本樹規則以交錯執行、10 輪、
RAM disk 量測，並記下 user／sys 時間。

## swift_tar 寫出的 zstd frame 不帶 checksum ▸ ✅ 已實作 2026-10-07（`afa1f32`），預設開啟、`--no-checksum` 關閉 / zstd frames were written without a checksum: now on by default, `--no-checksum` turns it off

實作 `--zstd-parallel` 時發現。`ZSTD_compress` 預設不寫 content checksum，所以 frame 內部被改壞
時，zstd 偵測不到：在 frame 中段覆寫 64 位元組，`--zstd` 與 `--zstd-parallel` 都以 0 結束並解出
不同的內容（隨機資料以原始區塊儲存，任何位元組都「合法」）。這是既有行為，不是本次造成的。
開啟 checksum 每個 frame 多 4 位元組，解碼時多一次 XXH64 驗證；是否開啟待使用者決定。

**決定與實作（2026-10-07）**：使用者指示「對所有演算法做成旗標，預設開啟，`--no-checksum` 關閉」。
zstd 改用 `ZSTD_compress2` 加 `ZSTD_c_checksumFlag`；lz4 傳入 `contentChecksumFlag=1`；xz 原本就是
CRC64，關閉時改為 `LZMA_CHECK_NONE`；Windows 的 lz4／xz CLI 於關閉時加 `--no-frame-crc`／
`--check=none`（**未在 Windows 驗證**，已交給 Windows session）。gzip、bzip2、lzip、ZIP 一律帶 CRC，
旗標對它們無作用。`test/test_checksum.zsh` 33 項，對舊 binary 失敗 24 項。

**成本**（macOS M4，claw-code 1351 MiB，RAM disk，交錯 10 輪取最小 real；結束時負載升到 12–18，
有其他工作並行）：

| 情境 | 開 | 關 | 差 |
|---|---|---|---|
| `-c --zstd` | 2.66 s | 2.65 s | 無 |
| `--cat` zstd | 1.21 s | 1.16 s | +4% |
| `-c --lz4` | 0.46 s | 0.45 s | 無 |
| `--cat` lz4 | 0.98 s（user 0.55） | 0.75 s（user 0.32） | +31% |
| `-c --xz` | 28.34 s | 28.25 s | 無 |
| `--cat` xz | 11.59 s | 10.48 s | +11% |

壓縮端看不出差別。解碼端以 lz4 最明顯：lz4 解碼本身極快，單執行緒的 XXH32 就佔了可見的比例。
封存大小每個 frame／串流多 4 bytes（zstd、lz4 各 +1344 bytes，336 個分塊），xz 多 8 bytes（CRC64）。
需要 lz4 解碼最高速度時，可用 `--no-checksum` 寫出封存。

Implemented as the user directed: a flag for every algorithm, on by default. Compression
cost is not measurable; decoding costs +4% (zstd), +31% (lz4) and +11% (xz) on the table
above. Use `--no-checksum` where lz4 decode speed matters more than detection.

## 在 Windows 與 WSL 上驗證 2026-09-27 的所有修正 ▸ ✅ 已完成 2026-10-07（由 Windows 端 session 執行）/ Verify every 2026-09-27 fix on Windows and WSL

2026-09-27 的修正**全部只在 macOS 驗證過**。以下每一項都要在 Windows（原生，bsdtar 3.8.8）
與 WSL（Linux）上重建並重跑，結果記進 `release_matrix.csv2`：

- **重建**：Windows 以 `build_libarchive-win.zsh` 用新 pin `abaa707d` 重建——`version-win.txt`
  仍記著舊的 `ddf8247`。WSL 以 `compile_tar-linux.zsh`（含 `LIBARCHIVE_STATIC=1` 一次）重建。
- **`compile_tar-linux.zsh` 的呼叫順序**（`dd9b63a`）：只做過語法檢查，**從未在 Linux 上執行**。
  確認 libarchive pin 移動後 `--version` 會換新戳記。
- **ZIP bridge 介面改變**（`15db429`）：Windows 必須重建 bridge，並驗 `--zip --exclude`、
  `--zip -h`（`test_exclude.zsh` 的 ZIP 對照走的是 Windows 自己的樣式比對實作）。
- **硬連結與 symlink**（`e15bd40`）：Linux 改用 `linkat(..., 0)`；Windows 的
  `winCreateHardlink` 未改動，要確認「硬連結指向 symlink」不會共用外部檔案的 inode。
- **大小寫不同的 symlink**（`e15bd40`）：NTFS 不分大小寫，那條測試在 Windows 上才真正有作用。
- **`test_blind_findings.zsh` 的 `./` 區塊**（`939d34d`、`c86a921`）：改成對照組比對、整秒
  mtime、單一列表工具，都只在 bsdtar 3.5.3 上量過；要在 bsdtar 3.8.8 與 GNU tar 上確認仍通過。
- **`extract_shapes.zsh` 依 `$PLAT` 選擇執行檔**（`dd9b63a`）：在 Windows 上確認選到 `.exe`。
- **子秒 mtime**：POSIX 已寫 pax `mtime=` 小數；Windows 分支的 `winStat` 只有整秒，所以
  Windows 建立的封存仍只存整秒；解壓端的 `winWriteFile`／`winSetLinkMtime` 也只還原整秒。確認
  該平台上 bsdtar `-u` 的行為，再決定是否讓 Windows 分支帶出並還原 100 ns 精度。WSL 上確認
  `touch -d`、`touch -h -d` 與兩組子秒測試通過（建立端 3 條、解壓端 5 條）。
- **`--zstd-parallel`**（2026-10-07）：在兩個平台跑 `test/test_zstd_parallel.zsh`，並以同樣的方法
  （交錯 10 輪、RAM disk）量測；multissh 在 Windows 上的實際用途是 `-x --zstd -f -`。
- **其餘平台無關的修正**（`--` 參數、Poly1305、RGB1 溢位、`sync_all.zsh`）：跑完整套件確認。
- **三支 Windows 建置腳本**（`b5a92bd`）：改寫 `version-win.txt` 的區塊只以取出的文字測過，
  要實際建置一次，確認 `version-win.txt` 的鍵都保留。
- **ZIP 讀取 bridge 介面再次改變**（`d0f06ab`，新增排除回呼）與 **ZIP 解壓的錯誤處理**
  （`0cecf8d`）：Windows 必須重建；`test_exclude.zsh` 的讀取端 72 條、`test_blind_findings.zsh`
  的 ZIP 略過測試（需要 bsdtar，Windows 有）都要在該平台跑過。
- **pax 長度守門**（`3edc60d`）：測資以 `dd` 改寫位元組，確認 WSL 與 Windows 的 `dd`、`grep -abo`
  行為相同。
- **`MAC_COPYFILE`**（`3c6ff6c`）：只影響 macOS 建置，但 `archive_read_disk_set_behavior(disk, 0)`
  在所有平台都會執行，確認 Windows 與 Linux 的 ZIP 建立不受影響。

### 驗證結果 2026-10-07（master `15d1543`）/ Results, 2026-10-07

Windows 11（MINGW64_NT-10.0-26200，Swift 6.3.3，參照 tar：GNU tar 1.35 與 System32 bsdtar 3.8.8）
與 WSL2（Ubuntu，Linux 6.18.33.2，Swift 6.3.3，GNU tar 1.35，**無 bsdtar**）。由 lzfse2 的
Windows session 執行，swift-tar-9d 請求。

**重建 / Rebuild — 通過**

- Windows：`build_zlib-win` → `build_zstd-win` → `build_libarchive-win` → `compile_tar-win`，四步 rc=0。
  `version-win.txt` 前後 diff 只有 `swift_tar_version` 與 libarchive 兩鍵（`ddf8247` → `abaa707d`），
  其餘 7 鍵原樣保留——三支 build 腳本的新寫法首次在 Windows 實跑即正確。建後 libarchive 工作樹
  0 變更（patch 已還原）；ZIP bridge 有重新編譯。log 中的「failed」皆為 CMake 功能探測。
- WSL：`LIBARCHIVE_STATIC=1 compile_tar-linux.zsh` rc=0，`--version` 換成新戳記，
  `version-linux.txt` 記下 `abaa707d`。`generate_version.zsh` 移到 `build_libarchive.zsh` 之後的
  順序首次在 Linux 實跑，正確。小落差：Windows 記有 `libarchive_linkage=static`，Linux 靜態建置
  只刪掉三個 dynamic 鍵，**沒有寫入 `libarchive_linkage=static`**。

**測試 / Suites**（macOS 基準見請求；`rc` 為套件離開碼）

| 套件 | Windows | WSL |
|---|---|---|
| test_blind_findings | **176/7**（5 條已知子秒 + 2 條 `-h`，見下）| 183/0 |
| test_exclude | 通過 | 通過 |
| test_zstd_parallel | 25/0 | 25/0 |
| test_encrypt | 84/0（layered xz 略過：Windows 已知慢）| 85/0 |
| test_rgb1 | 36/0 | 36/0 |
| test_swift_tar_rgb1 | 20/0（codec 表略過：無取樣語料）| 20/0（同）|
| test_no_lzfse | 14/0 | 14/0 |
| test_append_update | 11/0 | 11/0 |
| test_strip_components | 7/0 | 7/0 |
| test_same_permissions | 略過（無 POSIX mode）| 通過 |
| test_touch_alias | 通過 | 通過 |
| verifications/rgb1/test_sampler_args | 9/0 | 9/0 |

test_blind_findings 與 macOS 的 189 差在略過項：Windows 略過 FIFO 與 ZIP 略過測試；WSL 略過
`.Z` 讀取（無 LZW 產生器）與 ZIP 略過測試（無 bsdtar）。

**點名項目 / Named checks**

- 大小寫不同的 symlink、硬連結指向 symlink 不共用外部 inode、pax 長度守門 5 條：**兩平台皆通過**。
- `./` 區塊的 `-u`：GNU tar 1.35 在兩平台的全套中通過；bsdtar 3.8.8 以該區塊單獨重跑（Windows）
  **6/0**。無法以整套跑的原因見下方「外部缺陷」。
- 子秒 mtime：WSL 建立端 3 條、解壓端 5 條（含 FIFO）**全過**。Windows 建立端 1 條、解壓端 4 條
  失敗，皆為已知的整秒限制，**非回歸**：
  ```
  FAIL: sub-second mtime: stored as a pax record with nine digits of nanoseconds (want '1', got '0')
  FAIL: sub-second mtime restored: small file (write pool) (want '1767240000.123456700', got '1767240000.000000000')
  （inline、directory、symlink 三條同形）
  ```
- pax 測試的工具：Windows `dd` 為 GNU coreutils 8.32、`grep` 3.0；**WSL 的 `dd` 是 uutils coreutils
  0.8.0**（Rust 版，非 GNU）、`grep` 3.12。兩邊 pax 測試皆通過，故這些用法行為一致，但記下此差異。
- `extract_shapes.zsh`：`PLAT=win`，選到 `release/swift_tar.exe`。

**`--zstd-parallel` 量測**（同一執行檔、交錯 10 輪、取最小值、claw-code 1351 MiB；腳本與逐輪
原始數字未入版，方法同上方 macOS 那張表）

| 情境 | WSL（`/dev/shm` RAM disk）| Windows（**實體磁碟，無 RAM disk 工具**）|
|---|---|---|
| `--cat` | 2.548 → 1.350 s（1.89×）| 3.038 → 1.558 s（1.95×）|
| `-x` | 4.075 → 2.457 s（1.66×）| 10.662 → 8.363 s（1.27×）|
| 管線 `-x -f -` | 4.062 → 2.515 s（1.62×）| 10.717 → 8.424 s（1.27×）|

逐輪散布：WSL 15–34%，Windows 6–13%；各情境兩模式的差距皆大於散布。Windows 的 `-x` 只有 1.27×，
因為成本大半在 NTFS 建檔，解碼加速只縮短剩下那段。multissh 在 Windows 的實際用途（管線那列）
正確且較快，可以換用。

**紀錄 / Records**：`record_release.zsh --record` 兩平台皆已追加。兩列標 `dirty`，因為記錄當下
`version-*.txt` 是重建後尚未提交的狀態。Windows 執行檔戳記為 `20261007-031658` 而非建置時的
`030641`：`test_no_lzfse.zsh` 結尾的 `restore_full_build` 重建了它（同來源、同為完整版）。

### 本次驗證發現的缺陷 / Defects found by this verification

1. 🔴 **Windows：tar 路徑忽略 `-h`。** `-c -h` 產生的封存與不加 `-h` 完全相同，symlink 仍存為
   symlink；同一份 fixture 的 `--zip -h` 則正確跟隨。成因在 `swift_tar.swift` 約 3573–3593 行的
   Windows 分支：`winStat` 是 lstat 等價物，遇到 `isSymlink` 就寫 symlink 標頭，**從未查看
   `dereference`**；POSIX 分支（約 3677 行）是 `dereference ? stat : lstat`。
   ```
   FAIL: -h: tar stores what a symlink points to (want 'file:TARGET', got 'link')
   FAIL: -h: -r stores what a symlink points to (want 'file:TARGET', got 'link')
   $ bsdtar -tvf h.tar → lrw-r--r-- … t/link.txt -> ..\\target.txt   （與不加 -h 相同）
   ```
2. 🔴 **Windows：symlink 目標以反斜線存入封存。** 同上第 3593 行附近，`destinationOfSymbolicLink`
   回傳 `..\target.txt`，未轉成 `/` 就寫入。在 Linux／macOS 解出會是斷掉的連結。不在原清單上。
3. 🔴 **Windows：ZIP 解壓時，檔案成員被無聲地換成目錄，資料遺失。** ZIP 略過測試的 fixture
   （`a` 檔案、`a/b`、`c`）以 System32 bsdtar 製作後手動執行：
   ```
   預期（macOS）: a = 檔案「A」；a/b 略過並報於 stderr；rc=0
   Windows 實際 : a = 目錄，a/b = 「B」，檔案 a 的內容「A」消失；rc=0；stderr 空白
   ```
   測試的前兩條（`c` 有解出、rc=0）會通過，只有「被略過的成員有報在 stderr」那條失敗——而它從未在
   Windows 跑過，原因是下一項。
4. 🟡 **測試缺口：ZIP 略過測試在 Windows 上找不到 bsdtar。** 它只嘗試 `$SYS_TAR`（MSYS 下為 GNU tar）
   與 PATH 上的 `bsdtar`，從不嘗試 `/c/Windows/System32/tar.exe`。上一項因此一直被略過。
5. ⚪ **外部缺陷：Windows 內建 bsdtar 3.8.8 處理結尾斜線的參數會讀到亂碼。** 從 cmd.exe 直接
   呼叫（排除 MSYS 參數改寫）`tar.exe -cf o.tar tree/` 仍失敗，錯誤訊息中的目錄名是一團夾雜 PATH
   片段的亂碼；`tree`、`./tree` 正常。因此 `SYS_TAR=System32\tar.exe` 無法跑整套
   test_blind_findings（第 139 行刻意用 `tree/` 測結尾斜線），bsdtar 3.8.8 的 `./` 對照只能單獨跑。
6. ⚪ Linux 靜態建置的 `version-linux.txt` 未寫 `libarchive_linkage=static`（見「重建」）。

1–3 是程式缺陷，依請求**未在本次修改**，留待與驗證分開提交。

**2026-10-07 整理**：上述 1、2、3、4、6 各自另立為下方的未處理項，以便 `grep -n '^## .*🔴'`
找得到；本節保留為驗證紀錄。5 是 Windows 內建 bsdtar 的缺陷，不在本樹，只記錄、不另立。
1、2、6 已由 macOS 端 session 從程式碼確認成因。

## Windows：tar 路徑忽略 `-h` ▸ ✅ 已於 Windows 驗證 2026-10-07 / Windows: the tar path ignores `-h`

Windows 驗證（2026-10-07）的第 1 項。`TarWriter.add` 的 Windows 分支以 `winStat`（lstat 的等價物）
取得資訊，遇到 `isSymlink` 就寫 symlink 標頭，**整個分支從未查看 `dereference`**——macOS 端已讀碼
確認。POSIX 分支是 `dereference ? stat : lstat`。`--zip -h` 在 Windows 上正確，因為它走 bridge。

**修正已寫（`66679fd`），未在 Windows 建置**，故仍標 🔴：新增 `winStatFollowing`（最多 40 層、斷鏈則
回報並略過）與同 POSIX 的祖先迴圈偵測。待 Windows 端建置並跑 `test_blind_findings.zsh` 後結案。
The fix is written (`66679fd`) but unbuilt on Windows, so this stays open until the
Windows session builds it and runs `test_blind_findings.zsh`.

**Windows 驗證（2026-10-07，lzfse2 的 Windows session）**：`66679fd` 在 Windows 建置成功，
`test_blind_findings` 的 `-h: tar stores what a symlink points to` 與 `-h: -r stores …` 兩條通過
（修正前的執行檔兩條皆失敗）。該套件只測指向**檔案**的連結，所以另以手動測試補上目錄與迴圈：
`src/dirlink -> real` 與 `src/real/up -> ..`，`-c -h` 的結果是 `dirlink/` 被展開、`real/` 與
`dirlink/` 皆未被誤判為迴圈、兩條 `up` 各回報一次「would loop here」並略過、rc=0。迴圈偵測沒有排除
`fileIndex` 為 0 的情形，但實測 Windows 上目錄的 `fileIndex` 取得到，所以不會把所有目錄當成同一個。
Built and tested on Windows: both `-h` checks pass (both failed before). The suite covers
file links only, so a manual check added a directory link and a cycle: the directory
link is expanded, neither directory is mistaken for a loop, both `up` links are reported
and skipped, rc=0.

## Windows：symlink 目標以反斜線存入封存 ▸ ✅ 已於 Windows 驗證 2026-10-07 / Windows: symlink targets are stored with backslashes

Windows 驗證的第 2 項。同一處的 `destinationOfSymbolicLink` 回傳 `..\target.txt`，未轉成 `/` 就寫入
標頭（macOS 端已讀碼確認）。在 Linux／macOS 解出會是斷掉的連結。

**修正已寫（`66679fd`），未在 Windows 建置**，故仍標 🔴：只在 Windows 分支把 `\` 轉為 `/`（POSIX 上
`\` 是合法檔名字元）。
The fix is written (`66679fd`), Windows branch only; open until built and tested there.

**Windows 驗證（2026-10-07）**：新增兩條斷言直接檢查封存位元組（`-t` 不顯示連結目標）——
`a stored symlink target uses '/', not '\'` 與 `the stored symlink target is the POSIX spelling`。
修正前的執行檔兩條皆失敗（存的是 `..\target.txt`），`66679fd` 後皆通過；WSL 上亦通過。另確認只改
寫入端是安全的：System32 bsdtar 對同一連結存的也是 `../target.txt`，而 swift_tar 在 Windows 解出
正斜線的連結後，MSYS 與 cmd 的 `type` 都讀得到。
Two new checks read the archive bytes; both failed before and pass after, on Windows and
WSL. Changing only the writer is safe: System32 bsdtar stores `../target.txt` for the same
link, and a forward-slash link extracted on Windows resolves under MSYS and cmd alike.

## Windows：ZIP 解壓時，檔案成員被無聲換成目錄 ▸ ✅ 已修正 2026-10-07 / Windows: ZIP extraction silently replaces a file with a directory

Windows 驗證的第 3 項。fixture 依序含 `a`（檔案）、`a/b`、`c`：macOS 保留檔案 `a`、略過 `a/b` 並報在
stderr；Windows 上 `a` 變成目錄、`a/b` 寫入、檔案 `a` 的內容消失，rc=0、stderr 空白。成因推測在
libarchive 的 Windows 寫入端（`archive_write_disk_windows.c`）處理「上層路徑是檔案」的方式與 POSIX
不同，**尚未查證**，需要 Windows 機器。

**成因（已查證）**：兩個平台的 `create_dir()` 都會 unlink 擋路的檔案，差別在更早的 symlink 檢查。
POSIX 的 `check_symlinks_fsobj` 逐層 lstat，在 `a/b` 得到 ENOTDIR，回報「Could not stat a/b」而拒絕；
Windows 版同一次走訪得到 ERROR_PATH_NOT_FOUND，被 `archive_windows.c` 對應成 ENOENT，當成「上層還不
存在」放行，於是進到 `create_dir()` 把 `a` 刪掉（macOS 端讀碼補充）。兩邊的 extract_flags 相同，都沒有
`ARCHIVE_EXTRACT_UNLINK`。
Both platforms' `create_dir()` unlinks the blocker; the difference is the earlier symlink
check. POSIX lstat()s down to `a/b`, gets ENOTDIR and refuses. Windows gets
ERROR_PATH_NOT_FOUND, mapped to ENOENT ("parent does not exist yet"), and proceeds.

**修正**：`libarchive_zip_bridge.c` 在 `_WIN32` 下，寫入每個成員前檢查其**真正的上層**（先去掉結尾
分隔符）在磁碟上是否為非目錄；是則回報
`swift_tar: a/b: Can't create directory 'a': a file is in the way` 並略過。用寬字元路徑
（`archive_entry_pathname_w` 與 `GetFileAttributesW`），窄字元會經 ANSI 字碼頁弄壞非 ASCII 名稱。
POSIX 不受影響。

**2026-10-07 使用者決定：ZIP 路徑在各平台一致。** 第一版只擋「本次稍早寫出的」檔案，理由是 swift_tar
自己的 tar 解出器會取代既有的擋路檔案（`a file where a directory is wanted does not fail the run`、
`the blocking file becomes a directory` 兩條，**只測 tar 路徑**）。但其他平台的 ZIP 路徑連解出前就存在
的檔案也會拒絕，所以改為看磁碟本身——拒絕不會遺失資料，取代會。

**查證這個決定時修正了一個錯誤前提**：「POSIX 的 ZIP 會拒絕既有擋路檔案」只在封存**沒有目錄項目 `a/`**
時成立。WSL 實測：只含 `a/b` 的 ZIP 回報「Could not stat a/b」並保留 `a`；含 `a/` 與 `a/b` 的則把 `a`
換成目錄——`a/` 就是 `a` 本身，libarchive 的預設覆寫照常取代它，與 bsdtar 及 tar 解出器相同。第二版
修正因此只看真正的上層；第一版連 `a/` 項目也拒絕，反而與其他平台不一致。
Decided: the ZIP path matches the ZIP path elsewhere. Checking that decision corrected a
premise: POSIX refuses a pre-existing blocker only when the archive has no `a/` entry; an
explicit `a/` entry is `a` itself and replaces it, as bsdtar and the tar extractor do.
Hence only true ancestors are checked.

**測試**（`test_blind_findings.zsh`）：新增一區，測資由 swift_tar 自己做出、不需 bsdtar，每個平台都跑：
解出前放一個檔案 `a`，以只含 `a/b` 的 ZIP 解出——`a` 保留、rc=0、`a/b` 報在 stderr；另以含 `a/` 的 ZIP
確認 `a` 被取代（防止 Windows 擋過頭）。負控制：只擋「本次寫出」的第一版在「既有檔案」兩條失敗；修正前
的執行檔在稍早寫出那組失敗。結果：Windows 188/5（5 條為已知子秒）、WSL 189/0，兩平台這 4 條皆通過。
`/W4` 編譯 bridge 修改前後警告相同（8 條既有）；建置本身用 `cl` 預設的 `/W1`，看不到那一級。
`test_exclude.zsh`（ZIP 讀取端 72 條）亦通過。

## 測試缺口：ZIP 略過測試在 Windows 上找不到 bsdtar ▸ ✅ 已修正 2026-10-07 / Test gap: the ZIP skip test finds no bsdtar on Windows

Windows 驗證的第 4 項。測試只嘗試 `$SYS_TAR`（MSYS 下為 GNU tar）與 PATH 上的 `bsdtar`，從不嘗試
`/c/Windows/System32/tar.exe`，所以上一項一直被略過、從未在 Windows 上被測過。

**修正**：候選加入 `/c/Windows/System32/tar.exe`；該區現在於 Windows 執行而非略過。並新增一條直接檢查
資料的斷言 `the earlier file in the way is not replaced`——原有三條只看 `c`、離開碼與 stderr，沒有一條
直接指出資料不見了。WSL 上沒有 bsdtar，此區仍略過；不依賴 bsdtar 的「既有擋路檔案」那一區見上一項。
System32 tar is now a candidate, so the block runs on Windows; a new check looks at the
blocking file's content directly. WSL has no bsdtar and still skips it.

## stderr 寫入失敗時 `eprint` 以 SIGABRT 終止，真正的錯誤訊息遺失 ▸ ✅ 已修正 2026-10-07（pin 移至 lzfse2 `6e01a03`）/ `eprint` aborts when stderr cannot be written, losing the real error

2026-10-07 量測校驗碼成本時發現。RAM disk 被寫滿，而 stderr 正好重導到同一個卷宗上的檔案：
`-c --xz` 以 **rc=134** 結束。當機報告的堆疊為 `eprint(_:)` → `-[NSConcreteFileHandle writeData:]`
→ `objc_exception_throw` → `abort`。`eprint` 用的是舊的 `FileHandle.write(_:)`，寫入失敗時拋出
Objective-C 例外，Swift 無法攔截。結果是原本要回報的錯誤（推測為封存寫入的 ENOSPC）一個字也沒
印出來，只剩一個看似當機的退出碼。資料路徑全部用可拋錯的 `write(contentsOf:)`，不受影響；同樣
使用舊 API 的還有 2 處 `FileHandle.standardError.write(Data(...))`（先前寫「14 處」是誤計，
把 `sink.write` 等可拋錯的呼叫也算進去了）。

**觸發條件並不窄**（原文寫「窄」，已更正）：只要 `2>&-` 關掉 stderr，任何錯誤都會觸發。舊 binary
實測 `swift_tar -x -f /nonexistent.tar 2>&-` 得 rc=134。

**部分修正（2026-10-07）**：swift_tar.swift 自己的 3 處（`--no-lzfse` 版的 `eprint`、`--zstd-level`
的兩則訊息）已改用 `write(contentsOf:)`。`test/test_stderr_closed.zsh` 釘住 `--zstd-level` 這條路徑
（舊 binary rc=134、新版 rc=1），`test_no_lzfse.zsh` 第 2b 項釘住公開版的 `eprint`。

**仍標 🔴 的原因**：完整版的 `eprint` 定義在 lzfse2 submodule 的 `lzfse-cli.swift:3861`。使用者決定
（2026-10-07）**在 lzfse2 上游修正**，swift_tar 不移動 pin，所以要等使用者決定移動 pin 時才會生效。
在那之前 `test_stderr_closed.zsh` 以 KNOWN 回報該項（rc=134），不計入失敗；上游修正進來後，它會
印出 NOTE，屆時把它改成正式檢查並結案本項。

Partially fixed: swift_tar's own three writes now use `write(contentsOf:)`, pinned by
`test_stderr_closed.zsh` and `test_no_lzfse.zsh` 2b. The full build's `eprint` lives in
the lzfse2 submodule; the user decided it is fixed upstream and the pin is not moved, so
this stays open until the pin carries that fix. Correction: the trigger is not narrow --
`2>&-` plus any error is enough.

Found on 2026-10-07 while measuring the checksum cost. The RAM disk filled while
stderr was redirected onto it, and `-c --xz` ended with rc=134. The crash report
shows `eprint` -> `writeData:` -> `objc_exception_throw` -> `abort`: the legacy
`FileHandle.write(_:)` raises an Objective-C exception on failure, which Swift
cannot catch, so the error being reported was never printed. Data paths use the
throwing `write(contentsOf:)` and are unaffected; two other stderr writes used the
legacy call ("14" was a miscount). See the partial fix above.

**上游已修（2026-10-07）**：lzfse2 `3a7e782`（origin/main）。`eprint` 與輸出端 6 處舊 write 都改為
寫入失敗時回 rc=1；`decodeStreamToHandle`／`decodeStreamFromFile` 的簽章未變，swift_tar.swift 第
1925、1981 行不必改，但 `decodeStreamFromFile` 在寫入失敗時一律回 `.error`，所以 swift_tar 可能在
那之後多印一行失敗訊息。lzfse2-f8 回報其 `helper/test_write_failure.zsh` 16/16，舊 binary 失敗 9 項。
**swift_tar 的 pin 仍未移動**；移動時請重建，並把 `test_stderr_closed.zsh` 的 KNOWN 改為正式檢查。

Fixed upstream in lzfse2 `3a7e782`; signatures unchanged. The pin has not moved: when it
does, rebuild and turn the KNOWN check in `test_stderr_closed.zsh` into a counted one.

**結案（2026-10-07）**：使用者指示「Fix and move pin」，lzfse2 pin 由 `06efe6c` 移至 `6e01a03`
（含 `3a7e782`）。`test_stderr_closed.zsh` 的 KNOWN 已改為正式檢查：新版 2/0，舊 binary 兩項皆以
rc=134 失敗。**三個平台都受影響，死法不同**（Windows session 實測 2026-10-07）：macOS rc=134
（Objective-C 例外 → abort），Windows 與 WSL rc=132（swift-corelibs-foundation 的 runtime trap →
SIGILL／STATUS_ILLEGAL_INSTRUCTION），後兩者連 `swift-backtrace` 都無法產出報告。測試的判定
（非零且小於 128）對三者都正確。MSYS 下的 `2>&-` 交給原生 exe 的是真正關閉的 handle
（`ERROR_INVALID_HANDLE`），所以這個測試在 Windows 上確實有測到；`cmd.exe` 不支援 `2>&-`。
新 pin 在 Windows／WSL 的驗證已交給 Windows session。

Closed: the pin moved to lzfse2 `6e01a03`, and the KNOWN check is now counted (2/0; the
old binary fails both with rc=134). All three platforms were affected: macOS 134, Windows
and WSL 132 (SIGILL). `2>&-` under MSYS really closes the handle for a native exe.

## LZFSE 平行解碼中途失敗時重複輸出（lzfse2 的缺陷，經 pin 影響 swift_tar）▸ ✅ 已修正 2026-10-07（pin 移至 lzfse2 `6e01a03`）/ LZFSE parallel decode writes duplicate output after a mid-stream failure

2026-10-07 由 lzfse2-f8 發現，本 session 讀 pin 版本確認，**尚未重現**。`LZFSEv1.decodeStreamToHandle`
（pin 版 `lzfse2/lzfse-cli.swift` 3113 行起）逐批平行解碼、每批解完即寫出；若後面某一批失敗，失敗
分支改以循序方式**從頭**重解整份，並把全部結果再寫一次。前面已寫出的批次因此重複出現在輸出中。
swift_tar 在 LZFSE 的 stdin 與 fallback 路徑呼叫它（`swift_tar.swift:1981`），所以 `--cat` 會產出重複
的 tar 資料，`-x` 讀到的 tar 串流也會錯位。只有「平行失敗而循序成功」時才會觸發，實際觸發條件尚未
找出。修正屬於 lzfse2；swift_tar 端待 pin 移動後加測試。

Found by lzfse2-f8, confirmed by reading the pinned source, not yet reproduced: after
some batches are written, a failed parallel batch makes the function decode the whole
input sequentially and write all of it again, duplicating the earlier batches. swift_tar
reaches it on the LZFSE stdin/fallback path. The fix belongs in lzfse2.

**結案（2026-10-07）**：lzfse2 `6e01a03` 記錄已寫出的位元組數，失敗時循序解整份、只寫出尚未寫出
的尾段；檔案路徑（`decodeStreamFromFile`）原本在已寫出後失敗時回 `.error`，把有效串流判為損毀，
也一併修正。現用的編碼器都不會自然產生觸發輸入，所以 `test/test_lzfse_cross_group.zsh` 以拼接造出：
未壓縮區塊（4 MiB − s）加上 swift_tar 自己的 other3 串流（首區塊 s），配合 `-n 1`。**在 swift_tar
這層重現**：舊 pin（`3a7e782` 建置）`--cat -n 1 -f -` 以 **rc=0** 輸出 11,246,636 bytes（正確為
7,052,332，多出 4 MiB，靜默損毀）；檔案路徑 rc=1。新 pin 8/0，舊版在這兩項失敗。公開版沒有
other3，測試會略過；這次在 macOS 上沒有走到略過的那條路徑。

Closed by lzfse2 `6e01a03`. Reproduced at the swift_tar level with a spliced stream:
before, `--cat -n 1 -f -` exited 0 with 4 MiB of duplicated output and the file path
rejected the valid stream; `test_lzfse_cross_group.zsh` is 8/0 now and fails those two
checks against the previous pin.

## M6-Multissh 的請求（2026-10-07）：另開分支實作 / Requests from M6-Multissh, to be done on a separate branch

multissh（M6 session）為了提高傳輸速率，對 swift_tar 提出四項請求。使用者決定（2026-10-07）：**列為
todo，在獨立分支上嘗試**，不直接進 master。各項另立下方的 🔴 條目，以便 `grep -n '^## .*🔴'` 看得到。

同一批還有第五項「不可壓縮資料上 `--zstd-parallel` 比 `--zstd` 慢」：那一項是使用者直接指示處理的，
正在 master 上進行（重用緩衝區、`--cat` 不再把整個輸出留在記憶體），不在分支項之列。

multissh 這邊的背景數字（M6，swift_tar 20260920-170352，multissh 樹 653 MB／8679 個檔案，暖快取，
交錯 5 輪取最小，**M6 回報、本 session 未重現**）：OS 管線本身 8.9 GB/s；`swift_tar -c`（無 codec）
寫到 /dev/null 1454 MB/s，user 0.14 + sys 0.30 ≈ real 0.449，即單一核心；`-c --zstd --zstd-level 3`
1342 MB/s；`swift_tar -c tree | cat` 1125–1186 MB/s，即 multissh 端到端約 1.2 GB/s 的上限。設計文件
在 multissh 樹的 `plan_sharded_transfer.md`。完成後回報 commit hash 給 M6-Multissh 即可。

Four requests from multissh, to be tried on a separate branch as the user decided.
The fifth, slow `--zstd-parallel` on incompressible data, is being fixed on master at
the user's direct instruction.

**第五項的進度（分支 `multissh-perf`，`41c282e`）**：使用者後來決定一律在 `multissh-perf` 分支上工作，
所以這項改動也在分支上；同日依使用者決定以 fast-forward merge 進 master（M6 的 PATH 上已是這一版，
其使用者希望它成為主線）。基準重測（M4，RAM disk，master 對分支交錯 10 輪取最小 real；
負載 2.6–3.5；開始前已比對四種組合的輸出雜湊相同）：

| 情境 | master | multissh-perf |
|---|---|---|
| 隨機 512 MiB `--cat --zstd` | 2334 MB/s（sys 0.16） | 4474 MB/s（sys 0.08） |
| 隨機 512 MiB `--cat --zstd-parallel` | 1988 MB/s（sys 0.29） | 4130 MB/s（sys 0.11） |
| claw-code `--cat --zstd` | 1161 MB/s | 1389 MB/s |
| claw-code `--cat --zstd-parallel` | 3373 MB/s | 4427 MB/s |
| 隨機 `cat \| -x --zstd` | 1377 MB/s | 2334 MB/s |
| 隨機 `cat \| -x --zstd-parallel` | 1220 MB/s | 1627 MB/s |

**仍未解決**：`-x` 管線上 `--zstd-parallel` 仍比 `--zstd` 慢（1627 對 2334 MB/s，sys 0.37 s）。`-x` 不經過
`--cat` 的輸出迴圈，`TarReader.readExactly` 每讀一個檔案仍配置新的 `Data`。這是 multiscp 接收端剩下的
主要瓶頸，下一步處理。claw-code 的 `-x` 因 RAM disk 容量不足，本輪沒有量。

Progress on the fifth item, on branch `multissh-perf` (`41c282e`): `--cat` is 1.2-2.1x
faster across the board, and the parallel decoder no longer loses to the single-threaded
one under `--cat`. Still open: under `-x` from a pipe it does (1627 vs 2334 MB/s), because
`TarReader.readExactly` still allocates per member. That is next.

**`-x` 的後續（2026-10-07）**：查證時先更正了一個前提：**這台 M4 上管線本身只有約 1.5–2 GB/s**，不論
寫入端是 `cat` 或 `dd bs=4m`（512 MiB 需 0.26–0.44 s），所以先前「`cat | -x`」的數字大半是管線的上限。
`readExactly` 的逐塊配置確實存在（512 MiB 的成員 34k–40k 次 page reclaim，`--cat` 只有 763 次）。
修法：`TarReader.copyExactly` 以一個重用的緩衝區讀進並直接寫出，用於 inline（大檔）路徑、`-O`，以及
`skipData`（`-t` 與略過成員）；小檔寫入池的路徑不變。截斷封存在 `-x`、`-t`、`-O` 的錯誤與退出碼不變。

三方量測（M4，RAM disk，交錯 10 輪取最小 real；開始前比對三個 binary × 兩種解碼器解出的樹雜湊相同；
負載 3.8 → 6.4）。base＝改動前的 master，perf1＝`2c0ac9d`，new＝本次：

| 情境 | base | perf1 | new |
|---|---|---|---|
| 隨機 512 MiB，檔案 `-x --zstd` | 1732 | 1988 | 3579 MB/s |
| 隨機 512 MiB，檔案 `-x --zstd-parallel` | 1491 | 1917 | 3579 |
| 隨機 512 MiB，管線 `-x --zstd` | 1032 | 1579 | 2147 |
| 隨機 512 MiB，管線 `-x --zstd-parallel` | 926 | 1249 | 1732 |
| claw-code，檔案 `-x --zstd` | 874 | 920 | 1049 |
| claw-code，檔案 `-x --zstd-parallel` | 1647 | 1667 | 2146 |
| claw-code，管線 `-x --zstd` | 770 | 957 | 1073 |
| claw-code，管線 `-x --zstd-parallel` | 1288 | 1362 | 1647 |

**仍存在**：不可壓縮資料從管線讀入時，`--zstd-parallel` 仍不如 `--zstd`（1732 對 2147 MB/s）。管線
本身已接近上限，平行解碼器又多一次暫存複製，沒有平行可賺。可壓縮資料上平行版明顯領先（1647 對
1073）。

`-x` follow-up: the pipe on this M4 itself tops out near 1.5-2 GB/s. `copyExactly` removes
the per-chunk allocations from the inline path, `-O` and `skipData`; every `-x` case is
1.2-2.4x base. From a pipe on incompressible data, `--zstd-parallel` still trails `--zstd`.

**不可壓縮資料的處理方式（2026-10-07，使用者決定）**：不再設法讓解碼器變快，而是**根本不壓縮**。
新增 `-c --skip-compressed`（預設關閉）：搭配串流壓縮引擎、且只有一個一般檔案、檔名後綴屬於已壓縮
格式時，改寫成純 tar。後綴清單以 `~/.zshrc` 的 `extract()` 所辨識的壓縮格式為基礎，再加上 MPEG-4
等高壓縮率影片、音訊、影像與內部為 ZIP 的套件，README 另有〈已壓縮的後綴〉一節。讀取端自動偵測，
接收端不必改。`test/test_skip_compressed.zsh` 12 項，上一版不認得此旗標而失敗 11 項。效益（M4，
RAM disk，384 MiB 隨機資料命名為 `.mp4`，管線 `-x`，交錯 10 輪取最小）：純 tar 2369 MB/s，zstd 封存
`-x --zstd` 1342、`-x --zstd-parallel` 1491。由 multiscp 在傳輸時加上此旗標。

Resolved by not compressing: `-c --skip-compressed` writes one already-compressed file
(by suffix) as a plain tar. 2369 MB/s through a pipe against 1342-1491 for zstd.

## `compile_tar.zsh` 每次建置都悄悄覆蓋 `/opt/homebrew/bin/swift_tar` ▸ ✅ 已修正 2026-10-08（`8d5c0fb`）/ `compile_tar.zsh` silently overwrites `/opt/homebrew/bin/swift_tar` on every build

2026-10-07 M6-Multissh 在暫存 clone 用 `compile_tar.zsh` 建置分支 `multissh-perf` 來量測，腳本最後一步
（`compile_tar.zsh:184–186`）把結果複製到 M6 的 `/opt/homebrew/bin/swift_tar`，原本的那一份沒有備份。
它不知道建置腳本會安裝——訊息只有建置輸出最後一行 `Installed to ...`。本 session 當天的每一次建置也都
替換了 M4 PATH 上的 swift_tar，包括 `test_no_lzfse.zsh` 執行期間短暫存在的公開版。建置與安裝是兩件事：
一個「建來量測」的建置不應改變系統上其他工具呼叫到的執行檔。使用者決定（2026-10-07）：先記錄，修法
另行決定（例如改為需要 `--install` 才安裝；要先查有沒有其他腳本依賴自動安裝）。

Every `compile_tar.zsh` build copies the result over `/opt/homebrew/bin/swift_tar`; on
2026-10-07 that replaced the M6's PATH binary during a measurement build, with no backup.
Recorded at the user's decision; the fix is to be decided.

**修正（2026-10-08，使用者決定）**：`compile_tar.zsh` 預設只建置到 `release/`，結束時印出帶原參數的
安裝指令；加 `--install`（或 `-install`）才複製到 PATH。依使用者指示，其他呼叫端維持原本行為、自行
帶上 `--install`：`build.zsh`（macOS）、`compile_no_lzfse.zsh`、`test_no_lzfse.zsh` 的完整版建置，以及
lzfse2 的 `run_round.command`（lzfse2 `d566228`）；`tgz_inflight_rss.zsh` 的建置說明也改為 `--install`。
實測：不加旗標建置公開版時 PATH 雜湊不變；`compile_no_lzfse.zsh` 與 `build.zsh` 照舊安裝；
`test_no_lzfse` 結束後 PATH 為完整版。

同一次提交另修正 `44c0e4b` 的回歸：`--skip-compressed` 的後綴清單把 `.lzfse.bvx3`、`.lzfse.other3`
等字串編進公開版，`test_no_lzfse` 因此失敗 2 項；這些後綴改為只在完整版加入。

Fixed: building no longer installs unless `--install` is given; every existing caller
passes it, so their behaviour is unchanged.

## Linux：ZIP／ZIP64 存不了 FIFO ▸ ✅ 已修正 2026-10-13 / On Linux a FIFO could not go into a ZIP

**怎麼發現的**：2026-10-12 在 Linux VM（aarch64、HVF）驗證 `5455bec`..`ab05de0` 時，
`test/test_zip_fidelity.zsh` 為 PASS 16／FAIL 4，四項都是 FIFO
（`zip format cannot archive named pipes`）。

**成因**：`ab05de0` 的修正是 `patch/libarchive/0002-zip-store-fifo.patch`，而 patch 只進得了
`build_libarchive.zsh` 建出的靜態庫。`compile_tar-linux.zsh` 當時預設連結 sysroot 的共享庫
（`libarchive.so.13.8.8`）；建置成功、沒有任何訊息，功能就是不在。

**修法**：
- `compile_tar-linux.zsh`：未設定 `LIBARCHIVE_STATIC` 時，只要 cmake 與 `libarchive/` 都在就走
  靜態（與 macOS、Windows 一致）；退回共享時印出 NOTICE，明說 patch 不在、ZIP 存不了 FIFO。
  bridge 改在選定之後編譯，對著實際連結的那份 header，並帶 `-fPIC`。
- `build_libarchive.zsh`：Linux 加 `CMAKE_POSITION_INDEPENDENT_CODE`；cmake 設定完檢查
  `HAVE_ZLIB_H`（找不到 zlib 時 cmake 照樣成功，產出只能 store 的 ZIP 後端）；不是 git checkout
  時依送來的原始碼建置並明說 patch 未套用也未檢查。
- VM 映像加入 cmake 3.31.6 與 ninja 1.12.1；`run.sh` 的 preamble 把它們放進 PATH。

**驗證**：VM 上 `test_zip_fidelity` 20／0，`version-linux.txt` 記為 `libarchive_linkage=static`。
沒有 cmake 的那一輪（同一棵樹）印出 NOTICE 且同樣 4 項失敗，所以退路看得見。

**原本的限制，已於同日解除**：guest 沒有 git，第一輪的 patch 是在 host 套好再打包送進去的，
guest 內無從確認。現在 `patch/apply_patches.zsh` 在沒有 git 時自己比對 patch 的文字來判斷狀態、
以 `patch` 指令套用、套完再比對一次；送未 patch 的原始碼進 guest，建置過程印出兩份「已套用」，
`test_zip_fidelity` 20／0。

Fixed 2026-10-13. The Linux build defaulted to the sysroot's shared libarchive, which
this tree's patches cannot reach, so a fix made on macOS never arrived and nothing said
so. The build is now static wherever cmake and `libarchive/` are present, and the shared
fallback prints what it lacks. On the VM: `test_zip_fidelity` 20/0. A git-less source
drop is now patched where it is built: apply_patches.zsh reads the state from the text
and re-reads it after `patch` has run.

**2026-10-14：退路移除。** 共享庫的退路等於第二種 Linux 執行檔（ZIP 存不了 FIFO、`-c --zip` 只用
一個執行緒），而沒有任何東西建過或測過它。現在 `compile_tar-linux.zsh` 一律由 `libarchive/`
建出 libarchive，與 macOS 相同；缺 cmake 或原始碼時以錯誤停止，`LIBARCHIVE_STATIC=0` 會被拒絕
而不是被忽略。codec 的 `CODECS_STATIC` 退路沒有動。測試：`test/test_linux_libarchive_source.zsh`。
2026-10-14: the shared fallback is gone. It amounted to a second kind of Linux binary that
nothing built or tested. `compile_tar-linux.zsh` now always builds libarchive from
`libarchive/`, as on macOS, stops when cmake or the sources are missing, and refuses
`LIBARCHIVE_STATIC=0`. The codecs' `CODECS_STATIC` fallback is unchanged.

## ⏸ 暫緩（2026-10-09，使用者決定）：本 session 的改動尚未在 Windows 建置驗證 / Not yet built or tested on Windows

*（Linux 一半已於 2026-10-13 完成，見下。）*

2026-10-07〜09 的提交（`5455bec` 到 `ab05de0`）在 Windows 上仍未建置過。尚未驗證的部分：
- `ReadAhead`、`--strict` 的 `winCreateSymlink`／`winCreateHardlink` 回傳值，各有只在 Windows
  編譯的分支，從未編譯過；
- `--strict` 改了 C bridge 的函式簽章（`swift_tar_zip_read` 多了 `strict` 參數）；
- `patch/libarchive/0002-zip-store-fifo.patch`：Windows 沒有 FIFO，但寫出端與讀取端的改動仍會
  編進去；
- 2026-10-12 的 submodule 升級（libarchive `abaa707d`→`7197234b`、lz4 `0774d055`→`8aba903e`、
  lzfse2 `6e01a03`→`01a87cc`）；
- 2026-10-13 的 `findStandardTar` 改動：`-test` 會對 PATH 上的候選 tar 執行 `--version`。
  Windows 走 System32 的分支不經過它，但退回 PATH 搜尋時會。

**Linux，2026-10-13（VM、aarch64、HVF、Swift 6.3.3、cmake 3.31.6）**：`compile_tar-linux.zsh` 以
`-swift-version 6` 建置成功，Swift 與連結器的診斷皆為 0 則。libarchive（pin `7197234b` 加兩份
patch，patch 在 guest 內套用）與 zlib、liblzma、liblz4、libzstd 都由 submodule 靜態建出，只有
bzip2 仍是 sysroot 的共享庫——所以 2026-10-12 的 lz4 與 libarchive 升級現在在 Linux 上也驗證到了。
`test/` 19 支全數以 0 結束，`--crypto-selftest` 51／0，`swift_tar -test` 16 項全過
（標準 tar 選到 `/usr/bin/bsdtar`）。原始碼包沒有 git，`version-linux.txt` 因此把各 pin 記為
`unknown-source-drop`：建進去的是哪個 commit，要看打包時 host 的 `git submodule status`。

2026-10-12 第一輪有 4 支失敗，除上方 FIFO 一項外都出在測試如何挑工具，已一併修正：

| 當時的失敗 | 成因 | 修法 |
|---|---|---|
| `test_blind_findings` 4 項、`test_concurrent_extract` 1 項 | guest 的 `/usr/bin/tar` 是舊版 swift_tar，被當成參考 tar | 四支測試挑參考 tar 時排除自稱 swift_tar 的候選，改用 bsdtar |
| `test_blind_findings` 2 項 | BusyBox `touch -d` 不接受小數秒，測資建不出來 | 斷言改用檔案實際的小數；`-d` 失敗時以 `touch -r` 複製參考檔的時間 |
| `test_no_lzfse` 1 項（`-test` 的 ZIP 互通） | `findStandardTar` 選到舊版 swift_tar，之後又選到沒有 gzip 的 BusyBox tar | 排除自稱 swift_tar 或 BusyBox 的候選，PATH 上的 `tar` 都不合用時才找 bsdtar |
| `test_concurrent_extract`、`test_create_readahead` 以 127 結束 | guest 沒有 `shasum` | 沒有時改用 `sha256sum` |
| `swift_tar -test` 永久睡著（18 分鐘、CPU 0.4%） | guest 的 `lo` 沒啟用，Foundation 印 `Could not create wakeup socket pair for CFSocket!!!` 後不再醒來 | 程式在啟動子行程前先對 127.0.0.1 試一次 TCP 連線，連不上就說明原因並失敗（`-test` 以 1 結束，實測不到 1 秒）；`run.sh` 的 preamble 另外加了 `ip link set lo up` |
| 連結器警告 `LOAD segment with RWX permissions` | 見下方 🔴 條目 | 連結時加 `-z separate-code`，區段成為 R／E／RW，警告消失 |

Windows is still unverified, including the submodule bumps and the 2026-10-13 changes to
how `-test` picks its standard tar and checks that a subprocess can run. *(2026-10-19: true when
written; the whole suite has since been run on Windows -- see the 2026-10-19 whole-suite entry
near the top. 寫下時為真；2026-10-19 已在 Windows 跑完整套，見頂部附近的 2026-10-19 條目。)* Linux: the
Swift 6 build succeeds with no diagnostics from the compiler or the linker; libarchive
and the four submodule codecs are static, patched in the guest; all 19 suites, the crypto
self-test and `-test` pass. Every first-round failure other than the FIFO came from how
the tests chose their tools on a guest whose `tar` is an old swift_tar. A source drop
records its pins as `unknown-source-drop`, because there is no git to ask.

## Linux：`.rodata` 可寫、沒有 GNU_RELRO ▸ ✅ 已修正 2026-10-13 / On Linux `.rodata` was writable and there was no GNU_RELRO

**原本**：GNU ld 警告 `LOAD segment with RWX permissions`——整個映像（含程式碼）是單一個可寫又可
執行的區段。加上 `-z separate-code` 後不再 RWX，但所有唯讀資料仍落在 RW 區段，也沒有
`GNU_RELRO`。改用 lld 後有了 `GNU_RELRO`，`.rodata` 卻仍是 `WA`。

**成因**：aarch64 上的 Swift 6.3.3 把無 payload enum 的 protocol conformance descriptor 放進一個
名為 `.rodata`、卻帶可寫旗標的 section。實測六種寫法——隱含合成、明寫 `Equatable`、明寫
`Hashable`，各自搭配 `==`、`switch`、`Set`——在 `-O` 與 `-Onone` 下全部如此，所以不是原始碼改得
掉的。本樹中觸發它的是 `TarCodec` 與 `WriteBackend`。GNU ld 依名稱安置、lld 依旗標安置，兩者都
只是照著編譯器給的旗標做。

**修法**（與使用者討論後決定）：`compile_tar-linux.zsh` 把編譯與連結分成兩步，中間以
`llvm-objcopy --set-section-flags .rodata=alloc,readonly,data` 拿掉每個 Swift 目的檔上的可寫旗標。
連結後檢查：`.rodata` 若仍可寫，建置失敗。

**VM 實測**：

| 連結器 | 區段 | `GNU_RELRO` | `.rodata` |
|---|---|---|---|
| lld | R／R E／RW／RW | 有 | 唯讀（`AMSo`） |
| GNU ld（退回路徑） | R／R E／R／RW | 有 | 唯讀（`A`） |

lld 路徑與 GNU ld 路徑各自跑過整輪：20 支測試、`--crypto-selftest`、`-test` 全數以 0 結束，核心 log 沒有
任何 fault（GNU ld 路徑的整輪是在 `309d695` 上補跑的）。

**沒有被證明的事**：載入時沒有東西需要 `.rodata` 可寫（1657 筆動態重定位中 0 筆落在其中）。
Swift runtime 在某條沒被測試走到的路徑上會不會寫它，測試全過不能排除；若會，現在會以 SIGSEGV
現身，而不是靜默成功。未向 Swift 回報這個旗標；重現方式、量到的事實與回報時要附的東西記在
[`bugs/swift-aarch64-rodata-writable.md`](../bugs/swift-aarch64-rodata-writable.md)。

The cause was the compiler's: Swift 6.3.3 on aarch64 emits the conformance descriptors of
payload-free enums into a section named `.rodata` with the writable flag, however the
enum is declared or used. The build now compiles and links in two steps and removes the
flag from the Swift objects with llvm-objcopy in between, then refuses a binary whose
`.rodata` is writable. Measured: under lld and under GNU ld alike `.rodata` is in a
read-only segment and GNU_RELRO covers `.data.rel.ro` and `.got`; every suite passes on
the lld build and nothing faulted. Not proven: that no untested path in the Swift runtime
writes there -- if one does it now faults. The flag was not reported to Swift; the
reproduction and the evidence are kept in `bugs/swift-aarch64-rodata-writable.md`.

## libxml2 釘在 2.13 線，不是最新版 ▸ ✅ 已升級 2026-10-13 / libxml2 was pinned to the 2.13 line ▸ upgraded

`libxml2/` submodule 現在追蹤 `2.15` 分支，pin 是 `v2.15.4`（`96498992`）。它只在 Linux 上、為了讓
工具鏈的 `ld.lld` 起得來而建置；swift_tar 不連結它。

Swift 6.3.3 工具鏈的 `lld` 要的是檔名 `libxml2.so.2`，以及版本節點 `LIBXML2_2.4.30` 與
`LIBXML2_2.6.0`。libxml2 自 2.14 起 soname 是 `libxml2.so.16`，也不再附 version script，所以
`compile_tar-linux.zsh` 補上兩者：以 `readelf --dyn-syms` 讀出 `lld` 匯入的 `@LIBXML2_*` 符號，
產生只含那些節點的 version script；並在建置目錄放一個指向新函式庫的 `libxml2.so.2` 連結。

VM 實測：`ld.lld --version` 以 0 結束、沒有版本警告；`lld` 匯入的符號在 2.15.4 中缺 0 個；
`libxml2.so.16.1.4` 為 1.5 MB；以它連結出的 swift_tar 通過整輪測試。

**之後升級要留意**：`.gitmodules` 的分支是 `2.15`，`sync_all.zsh --update --all` 不會跨到下一條
發行線。換線時先確認 `lld` 匯入的符號都還在——腳本只在 `ld.lld` 起不來時才會失敗，而延遲繫結
的函式缺了並不會讓它起不來。

The submodule now tracks branch `2.15` at `v2.15.4`. The toolchain's lld wants a file
named `libxml2.so.2` carrying `LIBXML2_2.4.30` and `LIBXML2_2.6.0`; since 2.14 libxml2
has soname `libxml2.so.16` and no version script, so the build generates one from the
symbols lld imports and adds a `libxml2.so.2` link. Measured: lld starts with no version
warning, none of its imports is missing, and the swift_tar it links passes every suite.

## ⏸ 暫緩（2026-10-09，使用者決定）：重量 M4 的管線上限 / Re-measure the M4's pipe ceiling

M4 上量到管線本身約 1.5–2 GB/s（`cat`／`dd` 經具名管線灌入），M6 在它那台以 `dd bs=4m | cat`
量到約 11 GB/s。兩邊方法不同；要在機器空閒時以 M6 的方法重量。這決定 M4 上所有「經管線解壓」
數字該怎麼解讀。

## ⏸ 暫緩（2026-10-09，使用者決定）：`-c` 讀大檔的路徑 / The `-c` large-file read path

`ReadAhead` 只預讀 ≤1 MiB 的檔案，而實際的樹中位元組多半在大檔（multissh 86%、claw-code 71%）。
大檔路徑仍每 4 MiB 配置一次新的 `Data`（`-x` 端已改為重用緩衝區）。**但尚未證明值得做**：
無 codec 時 claw-code 已達 6.4 GB/s，遠超過一般管線或網路；帶 zstd 時瓶頸在壓縮（claw-code 只
快 5%）。恢復時先對大檔為主的樹取樣主執行緒，確認大檔讀取確實是主要成本，再考慮最便宜的修法
（重用緩衝區，不加平行）；若不是，刪除這一項。

Large files are read in place, 4 MiB at a time, with a fresh Data per chunk. Not shown to
matter yet; sample first, and drop this item if it is not the main cost.

## ZIP／ZIP64 往返遺失目錄時間與 FIFO，且輸出不可重現 ▸ ✅ 已修正 2026-10-09 / ZIP round trips lost directory times and FIFOs, and the output was not reproducible

**怎麼發現的**：為確認 `-c` 預讀不改變結果，對 22,979 個檔案的語料做 13 種 codec × 新舊兩版的
往返驗證。11 種 tar codec 全部通過（`--cat` 等於未壓縮 tar、解出的樹等於來源、新舊版封存相同）；
ZIP 與 ZIP64 在新舊兩版都不通過，與預讀無關。檔案內容、權限、mtime 與 symlink 都正確，問題有三：

1. **目錄時間沒有還原**（3,442 個目錄全部變成解壓當下的時間）。建立端沒有問題（`unzip -Zv` 看得到
   目錄的原始時間，bsdtar 解同一個檔案也正確還原）。成因在 bridge 的解出端：libarchive 把目錄時間
   延到 `archive_write_close` 時才依「寫出時的相對路徑」套用，而 cleanup 先 `chdir` 回原目錄才
   `archive_write_free`，於是每個延後的時間都落在錯誤的路徑上、靜默失敗。修法：在仍位於 `-C` 時
   先 `archive_write_close`，放在 `--strict` 檢查之前。
2. **FIFO 沒有被收進 ZIP**：寫出端拒收（`zip format cannot archive named pipes`，仍以 0 結束），
   讀取端又會把 FIFO 項目轉成一般檔案。使用者決定修改內附 libarchive：
   `patch/libarchive/0002-zip-store-fifo.patch`（寫出端接受 FIFO；讀取端只在項目不帶資料時保留為
   FIFO）。Info-ZIP `unzip` 與系統 bsdtar 會解成空的一般檔案，已記入 README。
3. **輸出不可重現**：同一版本跑兩次就不同，從第 59 個位元組起——ZIP 的 UT 擴充欄位記錄了 atime
   與 ctime，讀取這棵樹本身就會改變它們。使用者決定只記 mtime：bridge 在寫出標頭前
   `archive_entry_unset_atime／ctime／birthtime`。README〈可重現的輸出〉的 ZIP 一列改為「是」。

修正後同一語料：ZIP、ZIP64 解出的樹與來源完全相同（含目錄時間與 FIFO），兩次建立逐位元組相同。
`test/test_zip_fidelity.zsh` 20 項；修正前的版本失敗 14 項（可重現的兩項起初沒抓到：測試在 APFS
上只靠再讀一次改變 atime，而 APFS 不會每次讀取都更新 atime，改為明確設定 atime 後才抓到）。

Fixed: directory times (close the disk writer while still in -C), FIFOs (patch 0002), and
reproducibility (mtime only). The same tree now round-trips exactly through --zip and
--zip64, and archiving it twice gives identical bytes.

## 分支項：`-c` 平行讀檔，封存位元組不變 ▸ ✅ 已實作 2026-10-09 / Branch item: read files in parallel in `-c`, byte-identical output

M6 量到無 codec 的 `-c` 是單核心：逐一走訪、開檔、讀檔（user + sys ≈ real）。請求：同時預讀接下來
的 N 個檔案，依封存順序寫出，**封存必須逐位元組不變**。驗收：與現行 `-c` 輸出 `cmp` 相同（含 `-u`／
`-r`、`--exclude`、`-h`、硬連結去重）；記憶體上限可控；在 RAM disk 上交錯 10 輪量測。

M6 measured `-c` without a codec at one core. Prefetch the next N files concurrently and
emit them in archive order; the archive must stay byte-identical.

**實作（2026-10-09）**：`ReadAhead`。堆疊與走訪同步（進入目錄時推入子項目，`add` 一開始就從頂端
取走），背景執行緒預讀不超過 1 MiB 的一般檔案；標頭與順序仍由 TarWriter 決定，預讀內容的大小與
寫入端 stat 不符、或尚未開始讀時，照舊就地讀取。限制：只在堆疊頂端 32 個位置內開始、同時最多 16 個
讀取、持有加預留共 64 MiB。POSIX 以 `O_NONBLOCK` 開檔並在 fd 上確認是一般檔案，絕不卡在 FIFO。

**第一版幾乎無效，記下原因**：只有「已開始項目數 ≤ 32」一個限制。在 24,131 個小檔的語料上只快 5%
（451 → 473 MB/s）；取樣顯示主執行緒 358 個樣本中仍有 192 個在同步開檔讀檔——進入子目錄時，父目錄
後面的檔案與目錄占滿名額，整個子樹期間都放不掉。第二版改為上述的分開限制。

**大小**：不變。claw-code、multissh、小檔語料，無 codec 與 zstd 3，新舊版輸出雜湊全部相同。

**速度**（M4，熱快取，輸出到 /dev/null，舊版 `3f014c1` 對新版交錯 10 輪取最小）：

| 語料 | 模式 | 舊 | 新 | 倍數 |
|---|---|---|---|---|
| 小檔語料（multissh 中 ≤1 MiB 的 24,131 個檔案，RAM disk） | 無 codec | 451 MB/s | 797 MB/s | 1.77 |
| 同上 | zstd 3 | 464 | 797 | 1.72 |
| multissh（2958 MiB，86% 位元組在 >1 MiB 的大檔） | 無 codec | 2154 | 3231 | 1.50 |
| 同上 | zstd 3 | 1903 | 2542 | 1.34 |
| claw-code（1351 MiB） | 無 codec | 4167 | 6439 | 1.55 |
| 同上 | zstd 3 | 2249 | 2361 | 1.05（壓縮本身是瓶頸） |

峰值 RSS 增加 0–40 MB；sys 時間上升（多個執行緒同時開檔），但實際耗時下降。

**測試**：`test/test_create_readahead.zsh` 16 項——內容逐檔比對（樹中大量檔案同為 4096 位元組，錯配
不會被大小檢查放過）、FIFO 不卡住（60 秒上限）、兩次輸出相同、zstd、`--exclude`、大量運算元、
`--update`。負控制：「每個檔案拿到前一個檔案內容」的突變版失敗 4 項；「以阻塞模式開 FIFO」的突變版
逾時失敗。全套 18 個套件通過。

Done: ReadAhead. Byte-identical output; 1.5-1.8x without a codec, up to 1.34x with zstd 3.
The first version barely helped because one slot limit let the parent's later files hold
every slot for a whole subtree; separate in-flight and byte limits fixed it.

## ⏸ 暫緩（2026-10-09，使用者決定）：`-c --files-from <file>`（NUL 分隔）/ Branch item: `-c --files-from <file>`, NUL-separated

分片傳輸的前置條件（M6：「分片要等這項，計畫中沒有退路」）。十萬個檔案的分片塞不進 argv，所以從
檔案讀入成員名稱，以 NUL 分隔；`-` 代表 stdin 為加分項、非必要。要決定與 `--exclude`、`-C`、`--`
的互動，並比照 GNU tar／bsdtar 的 `-T`／`--null` 行為。

A prerequisite for sharded transfer; member names come from a NUL-separated file.

## ⏸ 暫緩（2026-10-09，使用者決定）：`-c --no-recursion` / Branch item: `-c --no-recursion`

分片傳輸的前置條件。列出的目錄只封存目錄項目本身、不含內容。multissh 會把目錄放在獨立分片並最後
解開，讓 `-p` 的權限與 mtime 在所有檔案之後才套用。比照 GNU tar 的 `--no-recursion`。

A prerequisite for sharded transfer: a listed directory is stored as its own entry only.

## `-x --strict`：略過成員時以非 0 結束 ▸ ✅ 已實作 2026-10-08 / `-x --strict`: a skipped member makes -x exit non-zero

M6-Multissh 的請求：multissh 只看退出碼判斷傳輸成敗，而略過成員時退出碼一直是 0，所以解出時略過
了檔案的傳輸也會回報完成。使用者決定：**預設開啟**，`--no-strict` 回到舊行為；**因不安全路徑而被拒絕
的成員也算**；`--exclude` 排除的不算。

- tar 讀取端：9 處略過改為 `skipMember`（計數並印出），Windows 的 symlink／硬連結建立失敗亦計入；
  在其餘成員與目錄時間都完成後才擲出錯誤，所以只改變退出碼，不改變寫出的內容。
- ZIP 讀取端（`libarchive_zip_bridge.c`）：新增 `strict` 參數，三處略過計數，結尾同樣回報。
- `test/test_strict.zsh` 28 項：不安全路徑、穿過 symlink、無法建立上層目錄、ZIP 被檔案擋住，各自
  搭配預設與 `--no-strict`；`--exclude` 與無略過的封存須以 0 結束。實作前的 binary 失敗 16 項。
- `test_blind_findings` 中依賴舊政策的 2 項改為檢查新行為，另 4 處預期會略過的 `-x` 呼叫補上註明理由
  的 `|| true`。
- `--help` 新增「預設開啟的行為與關閉方式」一段（M6 轉達的使用者要求）；README 中英文的〈離開碼〉
  與選項表已更新。

全套 17 個測試套件通過（含 `test_no_lzfse`），建置零診斷。

Done: strict by default, `--no-strict` to opt out; unsafe paths count, `--exclude` does
not. The exit status changes only after every other member has landed.

## 分支項：確認多個 `-x -C <同一根目錄>` 同時執行是安全的 ▸ ✅ 已確認 2026-10-08，現行程式碼不需修改 / Branch item: confirm concurrent `-x` into one root is safe

多個 `swift_tar -x -C <同一根目錄>` 同時執行，同時建立共同的上層目錄：EEXIST 不可報錯，`--touch` 與
保留屬性兩種情況都要測。注意 `VerifiedDirectories` 快取與 symlink 防護（e15bd40）在別的行程同時改動
樹時的行為。先寫並行測試確認現況，有問題再修。

Several `-x -C <same root>` at once must not fail on shared parents (EEXIST), with
`--touch` and with preserve. Test first, fix if needed.

**結果（2026-10-08，使用者指示先做測試）**：新增 `test/test_concurrent_extract.zsh`。一棵 3 層、84 個目錄、
208 個檔案的樹，依檔案分成 K 片（不含目錄項目，即 multissh 的形狀），K 個 `-x -C <同一根目錄>` 同時
執行；目錄另成一片（以系統 tar 的 `--no-recursion` 建立，swift_tar 還沒有此旗標）、最後才解。四種情境：
`--touch`、保留屬性、`-p`、zstd 封存搭配 `--zstd-parallel`。檢查每個程序 rc、stderr、整棵樹的雜湊，
以及保留模式下檔案與目錄的 mtime、`-p` 下的權限。

- 現行程式碼：預設 8 程序 × 10 輪、加壓 16 程序 × 30 輪，皆 17/0。**不需要修改。**
- 負控制：突變版把建立目錄改成「檢查不存在 → 等 2 ms → 不帶中間層逐層 mkdir，EEXIST 即失敗」。單一
  程序時 17/0（證明它只在並行時出錯），8 程序並行時失敗 8 項。第一版突變把絕對路徑的開頭 `/` 弄丟，
  連單一程序都失敗，那次負控制無效，已修正後重做。
- **給 multissh 的注意事項**：突變版略過檔案時，每個程序的退出碼**仍然是 0**——那是既定政策（略過成員
  不改變退出碼）。所以 multissh 不能只看 rc 判斷一片是否完整解出，要看 stderr 或比對清單。

Confirmed safe with the current code (8 processes x 10 rounds and 16 x 30, 17/0). The
test catches a race-only mutant (17/0 serially, 8 failures concurrently). Note for
multissh: a skipped member still exits 0, so rc alone does not prove a shard landed.

## Linux 靜態建置不記錄 `libarchive_linkage=static` ▸ ✅ 已修正 2026-10-07（未在 Linux 整支執行）/ The Linux static build drops `libarchive_linkage=static`

**修正**：`record_provenance` 在 `LIBARCHIVE_STATIC=1` 時不清掉、也不重讀 libarchive 的鍵，保留
`build_libarchive.zsh` 寫入的 `version`／`commit`／`linkage=static`；共享庫建置則一併清掉
`libarchive_version`／`commit`，因為它們描述的 submodule 此時不是實際連結的東西。該行的
`2>/dev/null || true` 改為只容忍 grep 的狀態 1。

**測試**：取出 `record_linked` 與 `record_provenance` 的實際文字，以替身函式在 macOS 上執行：新版靜態
保留三個鍵；新版動態清掉它們；**HEAD 舊版靜態丟掉了 `linkage`**，重現缺陷。尚未在 Linux 上整支
執行，下次 WSL 重建時確認。

**WSL 確認（2026-10-07）**：`LIBARCHIVE_STATIC=1 compile_tar-linux.zsh` 整支執行，rc=0，
`version-linux.txt` 含 `libarchive_linkage=static`。
Confirmed on WSL: a full static build now writes `libarchive_linkage=static`.

Windows 驗證的第 6 項。`compile_tar-linux.zsh` 的記錄步驟先以 `grep -vE` 清掉
`libarchive_(so_version|path|linkage)`，再以 `record_linked libarchive 'libarchive\.so'` 寫回——靜態
建置找不到 `.so`，什麼都沒寫回，於是 `build_libarchive.zsh` 寫入的 `libarchive_linkage=static` 消失。
macOS 端已讀碼確認。與 2026-09-17 在 `compile_tar.zsh` 修掉的是同一種形狀（過濾器刪掉了自己無法
重寫的鍵），Linux 腳本當時沒有跟著改。

## `build_zlib-win.zsh` 改為與其他建置腳本相同的寫法 ▸ ✅ 已修正 2026-09-27（未在 Windows 執行）/ Make `build_zlib-win.zsh` rewrite version-win.txt like the other builders

**修正**：三支 Windows 建置腳本統一為同一種寫法——只清掉自己的鍵、其餘保留，先確認檔案
存在，並以 `|| [ $? -eq 1 ]` 取代 `2>/dev/null || true`（只容忍「沒有輸出」，真正的錯誤仍會
失敗）。zstd 與 libarchive 兩支原本就是「只清自己的鍵」，這次只換掉那個吞錯誤的寫法。

**測試**：三支腳本都無法在 macOS 上整支執行，所以取出各自改寫版本檔的**實際文字**，以一份
含有 `future_key=keep-me` 的樣本檔執行。三支新版都保留該鍵與 `swift_tar_version`、只更新
自己的鍵；**HEAD 的舊版 zlib 區塊丟掉了 `future_key`**；檔案不存在時以 rc=1 失敗。要在
Windows 上實際建置一次，已列入驗證清單。

**2026-09-27 決定：與其他建置腳本一致。** 它以白名單保留 `version-win.txt` 的鍵
（`grep -E '^(zstd|libarchive)_...'`），其他建置腳本日後新增的鍵會被靜默丟棄。
`build_zstd-win.zsh` 與 `build_libarchive-win.zsh` 的寫法是「只清掉自己的鍵、其餘保留」
（`grep -vE`），改成相同。同時拿掉 `2>/dev/null || true`。僅影響 Windows。

## ZIP 解壓端改為與建立端相同的錯誤處理 ▸ ✅ 已修正 2026-09-27 / Make ZIP extraction handle errors the way ZIP creation does

**修正**：`swift_tar_zip_read` 的三處（`read_next_header`、`write_header`、`finish_entry`）改為
與建立端相同的規則：FATAL 中止；FAILED 或 RETRY 以 `swift_tar: <路徑>: <原因>` 報告並略過
該項；WARN 報告後照常處理。略過之後整次執行仍以 0 結束，與建立端、tar 解出路徑既有作法
相同。

**測試**：`test_blind_findings.zsh` 以 bsdtar 做出依序含 `a`（檔案）、`a/b`、`c` 的 ZIP。修正前
只解出 `a`、rc=1，`c` 缺席；修正後解出 `a` 與 `c`、rc=0，stderr 為 `swift_tar: a/b: Could not
stat a/b`。整套 178/0。

**退出碼（2026-09-27 決定：維持 0）**：三條路徑（tar 解出、ZIP 建立、ZIP 解壓）略過成員後都
以 0 結束；bsdtar 在同樣情況以 1 結束，GNU tar 以 2 結束。使用者決定本工具維持 0，略過的成員
一律印在 stderr。

**2026-09-27 決定：兩端一致。** 解壓端（`swift_tar_zip_read`）遇到 WARN 或 FAILED 就中止整次
解壓；建立端自 `5af2a12` 起是 FATAL 才中止、FAILED 報告並略過該項、WARN 報告後繼續。解壓端
改為相同規則，並補一條測試：一個寫不進去的成員之後的成員仍要解出。`5af2a12` 當時刻意沒動
解壓端，原因未記錄。

## tar 路徑的 mtime 精度跟隨 bsdtar ▸ ✅ 已修正 2026-09-27（POSIX；Windows 見驗證清單）/ Store mtime precision the way bsdtar does

**使用者選擇第 2 種讀法**：只要 mtime 有小數就寫 pax 標頭。`writeEntryHeader` 新增
`mtimeNanos`，不為零時寫 `mtime=秒.九位奈秒`（與 bsdtar 的格式相同），標頭欄位仍存整秒；
為零時不多寫任何東西。POSIX 分支從 `st_mtimespec`／`st_mtim` 取奈秒。

**測試**：`test_blind_findings.zsh` 新增 3 條——以 `touch -d` 設定已知小數後封存裡有對應記錄；
整秒的檔案不多寫標頭；參照 tar 的 `-u` 不再重新加入該檔案。修正前第 1、3 條失敗（沒有記錄；
`-u` 後出現 2 筆），修正後 175/0。

**實測代價**：`verifications/` 目錄約 161 個成員，封存多出 164,864 B，**每成員正好 1024 B**。

**解壓端（2026-09-27 使用者決定要修，已修正）**：讀取端原本只保留 pax `mtime=` 的整秒。現在把
小數讀成奈秒（至多九位，右側補零，所以 GNU 的七位 `.9740288` 是 974028800 ns），並在五條設定
時間的路徑上還原：寫入池的 `futimens`、inline 大檔、目錄、symlink 與 FIFO。後三者與 inline 原本
用 `FileManager.setAttributes`，它的 `Date` 是 double，在今天的時間值上只有約 238 ns 精度，無法
精確還原奈秒，所以改走新的 `posixSetTimes`（`utimensat`，不跟隨最後一層 symlink）。
`test_blind_findings.zsh` 新增 5 條，逐一檢查上述五種項目，對修正前的執行檔 5 條皆失敗，修正後
189/0。

查證時發現測試本身的一個陷阱：symlink 那條起初在修正前也通過。原因是本檔稍早載入了
`zsh/stat`，之後 `stat` 變成 zsh 的內建指令，兩種外部 `stat` 的寫法它都不認得、什麼也不印，
於是兩邊都是空字串而「相等」。先改用 `command stat` 修好，之後依使用者要求改為**只用 zsh 的
`zstat`**：`zstat -L -F '%s.%N' +mtime` 在每個平台都是同一套語法，`-L` 讀項目本身（symlink
回報自己的時間），五條檢查都直接比較參考檔與解出項目的時間字串，失敗時印出兩邊的值。參考值
不是「數字.數字」時直接判為失敗，空值不可能再讓檢查通過。對修正前的執行檔 5 條皆失敗
（`.000000000` 對 `.123456789`），修正後 189/0。

**仍未涵蓋**：Windows 分支的 `winStat` 與 `winWriteFile`／`winSetLinkMtime` 只處理整秒，建立與
解壓在 Windows 上都仍只有整秒，已列入驗證清單。

**2026-09-27 決定：跟隨 bsdtar。** swift_tar 的 tar 路徑只存整秒 mtime；macOS 27.2 上系統
bsdtar 會寫子秒精度的 pax `mtime=`，所以對 swift_tar 的封存執行 bsdtar `-u`，同一秒內改過的
檔案會被重新加入。

**實作前要先確認範圍**：bsdtar 只在「本來就要寫 pax 標頭」時才順帶寫子秒 mtime——macOS 27.0
沒有延伸屬性時量到 0 筆 `mtime=` 記錄，27.2 上因為每個檔案都有延伸屬性才每個都有。所以
「跟隨 bsdtar」有兩種讀法：只在已有 pax 標頭時加上子秒；或每個有子秒的檔案都寫 pax 標頭。
後者才能解決上述 `-u` 現象，但每個成員約多 1 KB。

## 已決定、不改程式的行為 / Decided: keep the current behaviour

- **swift_tar 的 `-t` 會列出 `._` AppleDouble 成員**，bsdtar 的 `-t` 會把它們收起來。
  **2026-09-27 決定：跟隨 GNU tar**，而 GNU tar 同樣會列出，所以維持現狀。
- **`./` 前綴對舊封存的 `-u`**：舊版建立、存為 `a.txt` 的成員，會以 `./a.txt` 再加入一次。
  這是 `ad285c3` 的設計後果。**2026-09-27 決定：跟隨 bsdtar**，bsdtar 亦同，所以維持現狀。

## `the reference tar's -u over this archive adds nothing` 在 macOS 上必然失敗，且與 swift_tar 無關 ▸ ✅ 已修正 2026-09-21，改為與對照組比對 / Fixed by comparing against a control

**症狀**：`test/test_blind_findings.zsh` 在 macOS 上 `PASS: 158  FAIL: 1`。失敗的是
`ad285c3` 隨 `./` 前綴修正一併加入的那條：

```
FAIL: the reference tar's -u over this archive adds nothing
  want './ ./a.txt ./sub/ ./sub/b.txt '
  got  './ ./ ./a.txt ./a.txt ./sub/ ./sub/ ./sub/b.txt ./sub/b.txt '
```

**它量不到 swift_tar。** 把參照 tar 指向**它自己產生的封存**，結果逐字相同：

```
$ /usr/bin/tar -c -f ref.tar -C src .
$ /usr/bin/tar -u -f ref.tar -C src .
before: ./ ./a.txt ./sub/ ./sub/b.txt
after : ./ ./ ./a.txt ./a.txt ./sub/ ./sub/ ./sub/b.txt ./sub/b.txt
```

macOS 的 `/usr/bin/tar` 是 **bsdtar 3.5.3（libarchive 3.7.4）**，而該條目的參照是
**bsdtar 3.8.8**。3.5.3 的 `-u` 對自己的封存並非冪等，因此無論 swift_tar 寫出什麼，
這條斷言在這台機器上都不會通過。

**兩層各自成立**，分開量過：

- **目錄**永遠重複，即使 mtime 是整秒：`touch -t 202601011200.00` 之後，`./a.txt` 與
  `./sub/b.txt` 不再重複，而 `./` 與 `./sub/` 仍然重複。
- **一般檔案**在自然（子秒）mtime 下重複。兩邊都只寫 ustar、沒有 pax mtime 記錄
  （`strings ref.tar | grep -c 'mtime='` 為 0），故磁碟上的 1789895159.325339628 被截成整秒，
  bsdtar 3.5.3 於是判定磁碟較新。

**不是 libarchive 升級造成的。** 把同一份原始碼以舊 pin `ddf82473` 重建後出現 want/got
逐字相同的失敗；`abaa707d` 那筆升級對此零影響。

**2026-09-21 已修正,但不是用 SKIP。** 原本提議的是「跑對照，若參照 tar 也重複就 SKIP」，
而本檔自己在 traversal 區塊已經記下**SKIP 永遠不會變成 FAIL，因此無人回報**——那會把一條
還能抓缺陷的檢查換成一條永遠不說話的。

改成**與對照組比對而非與常數比對**：先讓參照 tar 對自己封存的副本跑一次 `-u`，再對
swift_tar 的封存跑一次，然後比對兩份清單。斷言改寫為
`the reference tar's -u cannot tell this archive from its own`。

  - bsdtar 3.8.8（Windows／WSL）：兩邊都不變 → 相同 → 通過
  - bsdtar 3.5.3（macOS）：兩邊以相同方式重複 → 相同 → 通過
  - `./` 前綴一旦退化：參照 tar 會往 sw.tar 加入它自己的封存不會收到的 `./` 拼法成員，
    兩份清單在**兩種版本上都會不同** → 失敗

**反向對照實測過**，不是推理：以 `ad285c3~1` 的 `swift_tar.swift` 重建一個帶該缺陷的
執行檔，再以 `ST=… zsh test/test_blind_findings.zsh` 跑，這條新斷言確實失敗——

```
FAIL: the reference tar's -u cannot tell this archive from its own
  want './ ./ ./a.txt ./a.txt ./sub/ ./sub/ ./sub/b.txt ./sub/b.txt a.txt sub/ sub/b.txt '
  got  './ ./ ./a.txt ./sub/ ./sub/b.txt a.txt sub/ sub/b.txt '
```

同時補上該區塊註解已經承諾、但程式碼沒做的第四項：`-u over this tool's own archive adds
nothing`。要講清楚的是**它抓不到 `./` 缺陷**——對那個缺陷 binary 它是通過的，因為單一工具
內部本來就自洽（該區塊上方的註解正是這麼寫的）。它釘的是另一件事：swift_tar 的 `-u` 對
自己的封存冪等。

macOS 上該套件現為 `PASS: 160  FAIL: 0`。

Fixed 2026-09-21, and not with a SKIP: this file already records that a SKIP never becomes a
FAIL and so nobody reports it. The assertion now compares against a control -- the reference
tar's `-u` over a copy of its own archive -- instead of against a constant, so it passes on
both bsdtar versions and still fails if the `./` prefix regresses. Proved by rebuilding a
binary from `ad285c3~1` and running the suite against it, where the new assertion fails. The
fourth leg the block's comment already promised was added too; note it does NOT catch the `./`
defect, since a single tool is self-consistent.

**Symptom**: `test_blind_findings.zsh` reports `PASS: 158 FAIL: 1` on macOS, on the check
`ad285c3` added alongside the `./` prefix fix. The check does not measure swift_tar: pointing
the reference tar at its own archive produces the identical duplication. macOS ships
**bsdtar 3.5.3 (libarchive 3.7.4)** as `/usr/bin/tar`, while that entry's reference is
**bsdtar 3.8.8**, and 3.5.3's `-u` is not idempotent over its own output — so no output from
swift_tar can make this pass here.

Two separable layers, each measured: directories duplicate even at whole-second mtimes, and
regular files duplicate at natural sub-second mtimes because neither tool writes a pax mtime
record here, so the stored value is truncated and 3.5.3 reads the on-disk file as newer.

Not caused by the libarchive bump: the same source rebuilt against the old pin `ddf82473`
fails with a byte-identical want/got.

The repair is the owning entry's call. One shape: run the same control before asserting —
the reference tar over its own archive — and SKIP with the reason when it also duplicates.
That is this tree's own "put a value on each side of a new guard" rule, and it separates
"this machine's reference tool is too old" from "swift_tar wrote the wrong thing".

## `.` 作為 operand 時，成員名少了 `./` 前綴，而兩個參照實作都保留 ▸ ✅ 已修正 2026-09-20

修正：`TarWriter.archiveName()` 不再剝除開頭的 `./`（其餘正規化——反斜線、磁碟機代號、
開頭的 `/`、重複與尾隨的 `/`——全部保留）。比對端同步調整：`isExcluded()` 在比對前把
**樣式與名稱兩邊**開頭的 `./` 去掉，使運算元的拼法無法改變一條排除規則涵蓋哪些檔案。

與修正前的 binary 逐一對照六種 `--exclude` 樣式，只有一種改變：`./sub/*` 先前**完全不
匹配**（靜默地什麼都沒排除），現在會匹配——而那是 GNU tar 的行為。其餘五種結果相同。

修正後三者一致，且跨工具 `-u` 雙向皆為 no-op：

```
swift_tar tar  ./ ./a.txt ./sub/ ./sub/b.txt
swift_tar ZIP  ./ ./a.txt ./sub/ ./sub/b.txt     （本來就如此，它不經過 archiveName）
bsdtar 3.8.8   ./ ./a.txt ./sub/ ./sub/b.txt
明確運算元     a.txt                              （三者皆同，未受影響）
```

回歸測試：`test_blind_findings.zsh` 新增 5 項（與參考 tar 的清單相同、tar 與 ZIP 拼法
相同、明確運算元不帶前綴、雙向跨工具 `-u` 不新增任何東西）。對修正前的 binary 失敗 4 項，
而「明確運算元不帶前綴」在兩顆 binary 上都通過——它擋的是「無腦全部加前綴」的錯誤修法。
全套：Windows 157/0、WSL 156/0，互通矩陣 12 PASS／0 FAIL／0 SKIP。

`archiveName()` no longer strips a leading `./`, and `isExcluded()` drops one from both the
pattern and the name before matching, so the operand's spelling cannot change what an
exclusion covers. Six exclude patterns were compared against the pre-fix binary and only
`./sub/*` changed: it matched nothing before and now matches, as GNU tar does. Five new
checks, failing four ways against the pre-fix binary.

### 原始記錄（2026-09-20 修正前）/ Original record, before the fix

`swift_tar -cf a.tar -C src .` 把成員存成 `a.txt`；GNU tar 1.35 與 bsdtar 3.8.8 對同一
棵樹、同一個 operand 都存成 `./a.txt`。目錄項目 `./` 三者皆有，所以差異只在其下的成員。
改用明確 operand（`-C src a.txt`）時三者一致，故這是 `.` 這條路徑獨有的。

實測 2026-09-20（Windows，`f3b644b`），雙向皆會重複追加——因為 `-u` 的鍵就是成員名：

```
# GNU tar 建立，swift_tar -u（來源未改動）
./ ./a.txt ./b.txt            -> ./ ./a.txt ./b.txt a.txt b.txt
# swift_tar 建立，GNU tar -u（來源未改動）
./ a.txt b.txt                -> ./ a.txt b.txt ./a.txt ./b.txt
```

第二次 `-u` 才穩定下來，因為此時兩種拼法都已在封存中。單一工具內部不受影響：同一支
工具建立與更新時拼法一致，`test_append_update` 的既有斷言因此全部通過——**這正是它能
存活至今的原因，而不是它無害的證據**。

為何未在發現當下一併修：改的是成員名，影響所有既有封存的比對與 `--exclude`／
`--strip-components` 等依名稱運作的功能，值得單獨一輪並自帶互通矩陣，而不是搭在
mtime 那一系列的末尾。

`swift_tar -cf a.tar -C src .` stores `a.txt` where GNU tar 1.35 and bsdtar 3.8.8 both
store `./a.txt` from the same tree and operand; all three write the `./` directory entry
itself. An explicit operand agrees across all three, so this is specific to `.`. Because
`-u` keys on the member name, an update across two tools re-adds every member once, in
both directions, and only settles on the second run when both spellings are present.
Within one tool nothing shows, which is why `test_append_update` passed throughout --
that is how it survived, not evidence that it is harmless. Not fixed alongside the mtime
work because changing a member name reaches every name-matching feature and deserves its
own round with an interop matrix.

## mtime 的四個缺陷，全部以 rc=0 或崩潰收場 ▸ ✅ 已修正 2026-09-17〜09-20

一族，起於查證「P3 是否在 Windows 上也修好了」。每一項都先量到修正前的行為，再以對
修正前 binary 會失敗的斷言收尾。

| 缺陷 | 修正前實測 | commit |
|---|---|---|
| Windows 解壓丟棄 mtime 還原失敗 | `_ = _futime64`：3237 年的檔案留著解壓當下的時間，rc=0、無訊息 | `5110583` |
| 讀取端丟棄 pax 的 `mtime=` | 帶 `mtime=1700000000` 的 fixture 解出為 1970 年；GNU tar 正確 | `8edeff9` |
| 寫入端截斷 mtime 欄位 | 3237 年（八進位 452013710000）被寫成 2148 年，GNU tar 也讀成 2148——**錯的是封存本身** | `8edeff9` |
| `time_t(mtime)` 超過 Int64.max 時 trap | base-256 欄位 0x80＋十一個 0xff：WSL 上 rc=132、Illegal instruction，整次解壓中斷 | `8edeff9` |
| Windows 還原不了 3000 年之後的時間 | 同一份封存 bsdtar 解得開，swift_tar 回報 errno 22；`_futime64` 的上限，NTFS 存得下 | `f3b644b` |
| `-u` 基準只讀 512-byte 標頭 | 未改動的樹跑兩次，2286 年的檔案留下三份、`./` 出現四次，封存 4608→7168→9728 bytes | `f3b644b` |

三件值得記著的事：

**一、截斷掩蓋了上限。** Windows 還原不了 3237 年這件事，在寫入端截斷修好之前**產生不
出來**，所以它以「沒有症狀」的形式存在了很久。修好一個缺陷會讓下一個現身，這一族連續
四次都是如此。

**二、測試的斷言對象決定它抓不抓得到。** `-u` 那一項在檔案大小上看不出來：GNU tar
10240 位元組的區塊化會蓋掉每次 512 bytes 的成長，而以位元組數比較會把目錄那一例判為
相等。斷言改看項目清單才顯現。

**三、fixture 本身也會錯。** 撰寫 pax 測試時把 1600000000 的八進位算錯（`13727024000`
實為 1599875072），兩個平台都因此多失敗一項。是「修正前的 binary 也讀到同一個錯值」
才看出問題在 fixture 而非 swift_tar——**單看修正後的失敗無從分辨這兩者**。

A single family, found while checking whether [P3] had reached Windows. Each was measured
before the fix and closed with assertions that fail against the pre-fix binary. Three
things worth keeping: the writer's truncation hid the CRT's year-3000 ceiling, so fixing
one defect exposed the next, four times running; the `-u` defect was invisible to a byte
count because GNU tar's 10240-byte blocking hides growth that small, and only an entry
listing shows it; and a miscomputed octal constant in the new fixture failed on both
platforms until the pre-fix binary read the same wrong value, which is what distinguished
a broken fixture from a broken program.

## Resolved expected failure / 已解決的預期失敗

### Unicode path: swift_tar create -> bsdtar extract (Windows only)  ▸ ✅ 已修正 2026-08-18

Carried as an XFAIL on Windows with the note "not yet diagnosed — which side
normalises the name has not been established." **Neither side normalised
anything.** Diagnosed 2026-08-18:

原先在 Windows 上列為 XFAIL，並註明「尚未診斷——究竟是哪一端對檔名做了正規化仍未
確認」。**兩端都沒有做任何正規化。** 2026-08-18 診斷結果：

```
swift_tar -t : src/unicode-資料夾/檔案.txt        correct UTF-8 bytes
GNU tar  -tf : same                                reads them correctly
bsdtar   -tf : src/unicode-<mojibake>/...          decodes via the active code page
bsdtar   -xf : unicode-Φ│çµûÖσñ╛/µ¬öµíê.txt      name corrupted on disk
```

The decisive comparison was writing the identical tree with GNU tar twice:
`--format=pax` extracts correctly under bsdtar, `--format=ustar` does not. So the
difference is the pax record, not the bytes.

決定性的比較是以 GNU tar 對同一棵樹寫兩次：`--format=pax` 在 bsdtar 下解得正確，
`--format=ustar` 則否。可見差別在於 pax 記錄，而非位元組本身。

**Root cause.** `writeEntryHeader` emitted a pax `path` record only when the name
did not fit the ustar name/prefix fields — a length test. But pax records are
defined to be UTF-8, so that record is also the only thing declaring the name's
encoding. A **short** non-ASCII name fit the ustar fields, got no record, and
travelled as bare bytes for each reader to guess at. GNU tar passes them through
and is right by accident; bsdtar consults the code page and is wrong.

**根因。** `writeEntryHeader` 僅在名稱塞不進 ustar 的 name/prefix 欄位時才寫出 pax
`path` 記錄——那是一個長度判斷。但 pax 記錄依規範即為 UTF-8，故該記錄同時也是唯一
宣告名稱編碼的東西。**短的**非 ASCII 名稱塞得進 ustar 欄位，因而沒有記錄，只能以裸
位元組傳遞供各家讀取器猜測。GNU tar 原樣通過而恰好正確；bsdtar 參考碼頁因而出錯。

**Fix.** Emit the `path` record whenever the name contains a byte ≥ 0x80, in
addition to the existing length case; same for `linkpath`. `bsdtar_compat.zsh`
now reports 4/4 passed, 0 expected-failed, and its Windows XFAIL branch is
removed — leaving it would only downgrade a future regression into an expected
failure, silently, on the one platform where it used to break.

**修法。** 除既有的長度條件外，只要名稱含有 ≥ 0x80 的位元組即寫出 `path` 記錄；
`linkpath` 比照。`bsdtar_compat.zsh` 現回報 4/4 通過、0 預期失敗，其 Windows XFAIL
分支已移除——留著它只會把未來的退化無聲降級為預期失敗，而且正是在它曾經壞掉的那個
平台上。

## PowerShell scripts / PowerShell 腳本  ▸ ✅ 已結案 2026-08-18

`package_win.ps1` and `update_scoop_manifest.ps1` are converted and removed.
**One remains, deliberately: `verifications/measure_peak_ws_win.ps1`.**

`package_win.ps1` 與 `update_scoop_manifest.ps1` 已轉換並移除。
**刻意保留一支：`verifications/measure_peak_ws_win.ps1`。**

It is not a UAC shim, so the policy would normally send it to zsh. It stays
because nothing reachable from zsh can sample a short-lived process often enough
to see its peak working set. Measured against a 0.6 s swift_tar encode whose true
peak is ~58–59 MB:

它並非 UAC shim，依政策本應改寫為 zsh。保留的原因是：從 zsh 可觸及的任何工具，都無法
對短命行程取樣到足以看見其峰值 working set 的密度。以一次 0.6 秒、真實峰值約 58–59 MB
的 swift_tar 編碼實測：

| approach | result |
|---|---|
| `tasklist` polled from zsh | 49–255 ms per poll → **1–2 samples** per run; three runs gave 51.9 / 58.1 / **48.1** MB, the last 18% low |
| `typeperf "\Process(swift_tar)\Working Set Peak"` | the OS tracks the peak, so one read would suffice — but typeperf needs **1504 ms** to emit its first sample and captured **zero** readings |
| `wmic process get PeakWorkingSetSize` | **removed from Windows 11**; neither `wmic` nor `System32\wbem\WMIC.exe` exists |
| PowerShell, `WorkingSet64` every 5 ms in-process | ~120 samples, spread under 1.5 MB across repeats |

The fidelity is the whole point of the measurement, so converting it would mean
keeping the script and losing the number. The reasoning and the figures are
repeated in the script's own header, so anyone opening the file meets them before
deciding it was an oversight.

精度正是這項量測的全部意義，改寫等於「腳本留下、數字失真」。相關推理與數據亦重複記於
該腳本自身的檔頭，讓任何打開該檔的人在判定「這是漏改」之前先讀到它。

Revisit if a zsh-reachable peak counter appears. Whoever revisits should re-run
the comparison rather than assume — a version that merely runs is not a version
that measures.

若日後出現 zsh 可觸及的峰值計數器，可重新檢視。屆時請重跑上述比較而非逕行假設——
「能跑」的版本不等於「量得準」的版本。

## Windows verification run, 2026-08-16 / Windows 驗證執行

Twelve verification scripts run on Windows against the build from `a753ab7`.
Result: 8 clean, 2 with real findings, 3 not applicable on this platform.
`swift_tar.exe -test` passed with no failures, and `compile_tar-win.bat`
succeeded twice in a row.

以 `a753ab7` 的建置在 Windows 上執行 12 支驗證腳本。結果：8 支乾淨、2 支有實質發現、
3 支在本平台不適用。`swift_tar.exe -test` 全數通過，`compile_tar-win.bat` 連續兩次成功。

Status as of 2026-08-19: **all four items are fixed.** Items 1, 2 and 3 were
fixed in `74dd2b4`; they are kept below with the fix recorded, because the
reasoning is what makes the fix checkable.

Item 4 is now fixed too, and this note was simply stale — the per-file `sha()`
no longer exists. `fingerprint()` hashes every regular file in **one** hasher
invocation, keeping the results in an associative array keyed by path, and the
hasher is held as a command array (`sha256sum` or `shasum -a 256`) rather than
wrapped in a per-file function. Re-measured on Windows 2026-08-19: the whole
script runs in **270 s**, against the 892 s recorded when it spawned two
processes per file across 405 files and four `-n` arms. All checks PASS.

One thing worth knowing before running it here: on Windows the script looks for
`release/swift_tar`, not `release/swift_tar.exe`, and stops with
`no swift_tar at … (set SWIFT_TAR=)`. It says exactly what to do, so this is a
rough edge rather than a defect, but it differs from `test/test_blind_findings.zsh`,
which picks the right name from `uname -s`.

2026-08-19 狀態：**四個項目皆已修正。** 項目 1、2、3 於 `74dd2b4` 修正，仍保留於下
並記錄修法，因為可供查核的是其推理而非結論。

項目 4 亦已修正，此註記只是過期了——每檔呼叫的 `sha()` 已不存在。`fingerprint()`
以**單次**呼叫雜湊工具處理所有一般檔案，結果存入以路徑為鍵的關聯陣列，而雜湊工具本身
以指令陣列保存（`sha256sum` 或 `shasum -a 256`），不再包成每檔呼叫的函式。
2026-08-19 於 Windows 重新量測：整支腳本 **270 秒**，對比每檔 spawn 兩個行程時所記錄的
892 秒（405 個檔案乘以四個 `-n` 組別）。所有檢查皆 PASS。

在此執行前值得先知道一件事：Windows 上該腳本找的是 `release/swift_tar` 而非
`release/swift_tar.exe`，會以 `no swift_tar at …（set SWIFT_TAR=）` 停下。它明確說出
該怎麼做，故屬粗糙處而非缺陷，但與依 `uname -s` 選對檔名的 `test/test_blind_findings.zsh`
不一致。

### 1. encrypt_windows_correctness.zsh reports success but exits 1 / 報成功卻回傳 1  ▸ ✅ 已修正 74dd2b4

```
SUMMARY: PASS=6 FAIL=0
cleanup: tmp: parameter not set
```

`verifications/encrypt_windows_correctness.zsh:21-24` declares `local tmp` and
defines `cleanup() { rm -rf "$tmp"; }` **inside** a function, then arms
`trap cleanup EXIT`. The trap fires after that function has returned, when the
`local` is out of scope, so `set -u` aborts the cleanup and the script exits 1.

This is the dangerous shape: the summary says success and the exit code says
failure, so any gate keying on the exit code sees a failure that the output
denies. Fix by hoisting `tmp` to a global.

`:21-24` 在函式**內部**宣告 `local tmp` 並定義 `cleanup()`，再掛上
`trap cleanup EXIT`。該 trap 在函式返回之後才觸發，此時 `local` 已離開作用域，
`set -u` 於是中止 cleanup，腳本回傳 1。這是最危險的形態：摘要說成功、離開碼說失敗，
任何以離開碼判定的閘門都會得到與輸出相反的結論。修法是把 `tmp` 提為全域。

### 2. parallel_extract_correctness.zsh: mode checks lack a Windows guard / mode 檢查缺 Windows 守門  ▸ ✅ 已修正 74dd2b4

```
./a.txt          -> 644 (want 755)   FAIL
./sub/b.txt      -> 644 (want 600)   FAIL
./sub/deep/c.txt -> 644 (want 644)   PASS
```

NTFS has no POSIX mode bits and MSYS reports 644 for every regular file — which
is why the case that *wants* 644 is the one that passes. This is a platform
limitation, **not a swift_tar regression**: the same script passes its other ten
checks, including the parallel-extract ordering cases it exists to protect.

The script already skips its unwritable-destination case on platforms where the
precondition cannot be met; the mode checks need the same treatment rather than
failing.

NTFS 沒有 POSIX mode bits，MSYS 對所有一般檔案皆回報 644——這正是「想要 644」的那個
案例反而通過的原因。此為平台限制，**並非 swift_tar 退化**：同一支腳本其餘十項檢查
（含它真正要保護的平行解壓順序案例）全部通過。該腳本對「不可寫目的地」已有前提不成立
即跳過的機制，mode 檢查應比照處理，而非直接失敗。

### 3. test/test_no_lzfse.zsh fails silently on Windows / 在 Windows 上無聲失敗  ▸ ✅ 已修正 74dd2b4

It calls `./compile_tar.zsh`, which is macOS-only (`/opt/homebrew`, `otool`), and
both streams are discarded with `>/dev/null 2>&1`. The run prints
`building full + public binaries...` and then dies with no message at all. Not
applicable here, but the failure mode should name the platform rather than
vanish.

它呼叫僅適用 macOS 的 `./compile_tar.zsh`（`/opt/homebrew`、`otool`），且以
`>/dev/null 2>&1` 丟棄兩個輸出串流。執行後只印出 `building full + public binaries...`
便毫無訊息地結束。本平台雖不適用，但失敗時應指明平台，而不是靜默消失。

### 4. parallel_extract_correctness.zsh takes 892 s on Windows / 在 Windows 上耗時 892 秒  ▸ ✅ 已修正 2026-08-18（892 s → 220 s）

`verifications/parallel_extract_correctness.zsh:123` hashes with
`sha() { shasum -a 256 "$1" | cut -d' ' -f1 }` — two process spawns per file.
Over 405 files across several `-n` arms that is tens of thousands of spawns, and
process creation on Windows costs far more than on POSIX. Hashing the whole file
list in one `sha256sum` invocation would remove nearly all of it.

`:123` 的 `sha()` 每個檔案要 spawn 兩個行程；405 個檔案乘以多個 `-n` 組別即上萬次
spawn，而 Windows 的行程建立成本遠高於 POSIX。改以單次 `sha256sum` 處理整份清單即可
去掉絕大部分成本。

### 5. encrypt_mbps_win_output.txt still holds zstd-3 numbers / 仍是 zstd-3 的數字  ▸ ✅ 已重測 2026-08-18

`c24c139` pinned `--zstd-level 9` in the measurement scripts and re-measured
every affected record. The macOS record `encrypt_mbps_rss_output.txt` was
re-run then (dated 2026-08-15); its Windows counterpart was not, and still
carries the 2026-08-06 run from `c788aeb`, taken when the default was 3.

So `encrypt_mbps_win.sh:231` now asks for level 9 while the committed table next
to it reports level 3, and nothing in the file says which. Only the Windows
machine can close this — re-run the script there and commit the result.

`c24c139` 在量測腳本中釘住 `--zstd-level 9` 並重測所有受影響的紀錄。macOS 的
`encrypt_mbps_rss_output.txt` 當時已重跑（日期 2026-08-15）；Windows 對應檔未重跑，
仍是 `c788aeb` 於 2026-08-06、預設等級為 3 時的執行結果。

於是 `encrypt_mbps_win.sh:231` 要求等級 9，而緊鄰的入版表格回報的是等級 3 的結果，
且檔內未載明何者。此項只有 Windows 機器能結——在該機重跑腳本並提交結果即可。

**Confirmed closed 2026-09-04, from dates rather than a re-run.** The two
paragraphs above describe the state *before* the re-measurement the heading
records, and read as an open task because they were never revised — the same
shape as this file's stale banner. The evidence: `--zstd-level 9` was pinned on
2026-08-15 (`c24c139`), the output file was regenerated on 2026-08-18
(`230ce98`), and its first line reads `2026-08-18 09:18:48 TST`. Regenerated
after the pin, so the committed numbers are level 9. `rgb1/todo.md` asserted the
opposite until the same date and has been corrected there too.

This note first cited `1cac313` (2026-08-16), the `.sh`→`.zsh` rename — which is
also why the text above still says `encrypt_mbps_win.sh`. `git log -S` on the
`.zsh` path stops at the rename rather than following it, so the flag looks a day
younger than it is. Either date precedes the regeneration and the conclusion is
unchanged, but a note whose argument is "read the dates" has to name the right
commit.

**2026-09-04 以日期確認結案，未重跑。** 上方兩段描述的是標題所載重測**之前**的狀態，
因未隨之修訂而讀來仍像待辦——與本檔過期橫幅同一形狀。證據：`--zstd-level 9` 於
2026-08-15 釘上（`c24c139`），輸出檔於 2026-08-18 重新產生（`230ce98`），其首行為
`2026-08-18 09:18:48 TST`。產生於釘住之後，故入版數字為等級 9。`rgb1/todo.md` 在同一日
之前主張相反，已一併更正。

本註記原先引用 `1cac313`（2026-08-16），那是 `.sh`→`.zsh` 的更名——也正是上文仍寫
`encrypt_mbps_win.sh` 的原因。`git log -S` 在更名後的路徑上會停在更名那一筆而不追溯，
於是該旗標看起來比實際晚了一天。兩個日期都早於重測，結論不變，但一則以「讀日期」為論據
的註記，必須指對 commit。

### Not applicable on Windows, failing cleanly / 本平台不適用，且失敗訊息清楚

- `verifications/rgb1/mixed_size_delta.zsh` — needs `swift_tar_DOE` built first.
  需先建置 `swift_tar_DOE`。
- `verifications/rgb1/test_interframe.zsh` — needs the source clip under
  `/Volumes/Windows/...`. 需要 `/Volumes/Windows/...` 下的來源影片。

## Inline `--opt=value` is accepted by validation but ignored by parsing / 內聯 `=value` 通過驗證卻被忽略  ▸ ✅ 已修正 2026-08-18

Raised in `review.md` for `--zstd-level`, then measured on 2026-08-16 with the
build from `9a4df08`. The finding holds and is wider than reported.

由 `review.md` 就 `--zstd-level` 提出，2026-08-16 以 `9a4df08` 的建置實測。該發現
成立，且範圍比原報告更廣。

**Root cause / 根因.** Option validation deliberately accepts the inline form by
checking only the name before `=`:

```swift
let name = a.hasPrefix("--") ? String(a.prefix(while: { $0 != "=" })) : a
```

but the value readers do not agree with it. `optValue()` matches the flag as a
whole argument and so never sees `--flag=value`; `optValueLong()` handles both.
**Only `--strip-components` uses `optValueLong`.** Everything else uses
`optValue`, and `--zstd-level` uses a bare `args.firstIndex(of:)`.

驗證層刻意只比對 `=` 之前的名稱，因而接受內聯形式；但讀值端並未跟上。`optValue()`
以整個引數比對旗標，故永遠看不到 `--flag=value`；`optValueLong()` 兩種都能處理。
**目前只有 `--strip-components` 使用 `optValueLong`**，其餘皆用 `optValue`，而
`--zstd-level` 更是直接用 `args.firstIndex(of:)`。

**Measured / 實測.** Corpus 14,157,900 B, `-c --zstd`:

| form / 形式 | result / 結果 | severity |
|---|---|---|
| `--strip-components=1` | works / 正常 | — |
| `--zstd-level 19` | 240,780 B | baseline |
| `--zstd-level=19` | **264,671 B — byte-identical to the default**, `rc=0` | Medium |
| `--keyfile PATH` | archive written, 14,160,537 B | baseline |
| **`--keyfile=PATH`** | **falls through to the interactive passphrase prompt and blocks; `rc=124` under a 20 s timeout, no archive produced** | **High** |
| RGB1 `--width=10` and the other 10 fields | rejected with an explicit error, `rc=1` | Low |

`--keyfile=` is the one that matters: an unattended script hangs forever rather
than failing, and produces nothing. The RGB1 fields are the acceptable shape --
they fail loudly. `--zstd-level=` is the silent one: a benchmark that sets a
level inline records numbers for a different level and exits 0.

`--keyfile=` 是關鍵：無人值守的腳本會永久卡住而非失敗，且毫無產出。RGB1 欄位屬於
可接受的形態——它們大聲失敗。`--zstd-level=` 則是靜默的那個：以內聯形式設定等級的
benchmark 會記下另一個等級的數字，並以 0 結束。

**Fixed 2026-08-18 by the friendlier of the two routes / 已於 2026-08-18 採較友善
的一條修正.** `optValue` now reads both spellings itself, which made
`optValueLong` an exact duplicate — it is gone, and its one caller
(`--strip-components`) uses `optValue`. `--zstd-level` no longer indexes `args`
directly; it goes through the same helper, so it gained inline support and lost
its odd `exit(2)` in the same edit. Declaring `optValue` above the codec block
rather than below it is what let that last part happen.

`optValue` 現已自行處理兩種寫法，`optValueLong` 因而成為完全重複的實作——已移除，其
唯一呼叫端（`--strip-components`）改用 `optValue`。`--zstd-level` 不再直接索引
`args`，改走同一個 helper，故在同一次修改中同時取得內聯支援並去掉了它特立獨行的
`exit(2)`。能一併處理的關鍵，在於把 `optValue` 宣告於 codec 區塊之上而非其下。

Regression coverage for both spellings of `--keyfile` and `--zstd-level` is in
`test/test_blind_findings.zsh`, which fails 11 checks against the previous binary.
`--keyfile` 與 `--zstd-level` 兩種寫法的回歸測試位於 `test/test_blind_findings.zsh`，該
套件對舊 binary 有 11 項失敗。

## Fallout from the .zsh rename / 改名後的連帶問題

### Parent repo still invokes the old name / 父 repo 仍呼叫舊檔名  ▸ ✅ 已修正（上游）

`lzfse2/run_round.command:50` runs `./swift_tar/compile_tar.sh`, which no longer
exists after `1cac313`. That line is an actual invocation in the macOS
auto-runner, not a doc reference, so the runner is broken until the parent repo
gets a matching commit. `helper_windows/run_round.bat:55` only mentions
`generate_version.sh` in a comment and is harmless.

`lzfse2/run_round.command:50` 實際執行 `./swift_tar/compile_tar.sh`，該檔在
`1cac313` 之後已不存在。那一行是 macOS 自動化執行器的真實呼叫而非文件引用，故在父
repo 補上對應提交之前，該執行器是壞的。`helper_windows/run_round.bat:55` 僅在註解
中提及舊名，無妨。

### `package_win.ps1` is still PowerShell / 仍是 PowerShell  ▸ ✅ 已修正 2026-08-18

The user-level scripting policy reserves PowerShell for UAC elevation shims.
`compile_tar-win.bat`'s PowerShell step was replaced by `strip_runcli.zsh` in
`a753ab7`; this one is the same class and was missed. It was touched by the
rename only to update the script names it references.

使用者層級的腳本政策僅保留 PowerShell 作為 UAC 提權 shim。`compile_tar-win.bat`
的 PowerShell 步驟已於 `a753ab7` 換成 `strip_runcli.zsh`；本檔屬同一類而被遺漏。
改名只是更新了它所引用的腳本名稱。

## read_easy blind test / read_easy 盲測

A `general-purpose` agent restricted to `README.md` and `README.zh-TW.md` — no
source, no scripts, no git history, and specifically **no `--help`** — running one
task per round against `release/swift_tar.exe` (build 20260816-150106). Findings
below are the ones I re-measured myself; the agent's own classification is
recorded where it differed from mine, because that difference is the useful part.

一個受限於 `README.md` 與 `README.zh-TW.md` 的 `general-purpose` agent——不得讀原始碼、
腳本、git 歷史，尤其不得用 `--help`——對 `release/swift_tar.exe`（建置
20260816-150106）每回合做一項測試。以下是我親自重測過的發現；agent 的分類若與我不同
則一併記錄，因為有價值的正是那個落差。

## REGRESSION: `--zip` and `--zip64` are dead on macOS / macOS 上 `--zip` 與 `--zip64` 完全失效  ▸ ✅ 已修正 2026-08-19 / fixed

Found on 2026-08-18 building current `master` (`20260818-125339`) on macOS 27.0
arm64. **Every ZIP write fails**, with no working path left:

```
swift_tar -c --zip   -f o.zip -C w src
swift_tar -c --zip64 -f o.zip -C w src
# -> swift_tar: I/O error: set ZIP header charset:
#    A character-set conversion not fully supported on this platform
# -> exit 1, no archive produced
```

Two committed tests fail because of it: `test/test_blind_findings.zsh`
(`FAIL: --zip alone still works (want '0', got '1')`) and
`test/test_swift_tar_rgb1.zsh`.

**Cause.** `ca4bf0d` added this to `libarchive_zip_bridge.c:200` to fix a real
Windows defect — a Traditional Chinese filename failed the whole write with
"Can't translate pathname to current locale":

```c
archive_write_set_options(writer, "hdrcharset=UTF-8")
```

But `build_libarchive.zsh:22` and `build_libarchive-win.zsh:30` both configure
libarchive with `-DENABLE_ICONV=OFF`. Without iconv, libarchive cannot honour an
explicitly named `hdrcharset`, the call returns non-`ARCHIVE_OK`, and the bridge
aborts the write. Windows does not hit it because libarchive there converts
charsets through the Win32 API rather than iconv — which is exactly why a fix
verified only on Windows could take macOS out without anyone noticing.

This contradicts the Highlights claim that the bundled libarchive "creates and
reads standard ZIP containers on macOS and Windows".

**Directions worth trying**, in the order I would try them: build macOS
libarchive with `-DENABLE_ICONV=ON` and confirm the Windows path still passes;
or treat a failed `hdrcharset` as non-fatal and fall back, which keeps the
Windows fix where it works and restores macOS, at the cost of the original
locale-dependence on platforms without iconv; or set the UTF-8 flag on the entry
rather than through a writer option. The first is the smallest change but adds a
dependency to the macOS build.

2026-08-18 於 macOS 27.0 arm64 建置當前 `master`（`20260818-125339`）時發現，
**所有 ZIP 寫入皆失敗**，無任何可用路徑，並導致兩支入版測試失敗。

成因：`ca4bf0d` 為修正 Windows 上的真實缺陷（繁體中文檔名使整個寫入失敗，錯誤為
"Can't translate pathname to current locale"），在 `libarchive_zip_bridge.c:200`
加入 `hdrcharset=UTF-8` 選項；但 `build_libarchive.zsh:22` 與
`build_libarchive-win.zsh:30` 都以 `-DENABLE_ICONV=OFF` 設定 libarchive。沒有
iconv，libarchive 無法履行明確指定的 hdrcharset，該呼叫回傳非 `ARCHIVE_OK`，
bridge 遂中止寫入。Windows 不受影響，是因為該平台的 libarchive 透過 Win32 API 而非
iconv 進行字元集轉換——這正是「僅在 Windows 驗證過的修正」得以在無人察覺下讓 macOS
停擺的原因。此事亦與 Highlights 中「內附 libarchive 於 macOS 與 Windows 建立並讀取
標準 ZIP 容器」的宣稱相牴觸。

**Resolved by `101584d`, verified 2026-08-19.** The chosen answer was neither of
the first two directions above: `hdrcharset` is now best-effort -- a non-`OK`
return is reported only under `--verbose`, cleared, and the write continues --
and a `setlocale(LC_CTYPE, "")` on non-Windows lets libarchive take its other
branch, setting general purpose bit 11 from `nl_langinfo(CODESET)` instead.
`-DENABLE_ICONV=ON` was measured and rejected: it does not repair this platform,
it activates a destructive `C`-locale conversion that turns every byte of
`中文檔名.txt` into U+FFFD, so the option was previously failing to initialise
rather than doing harm. Windows keeps the option, which is the mechanism that
works there. `test/test_blind_findings.zsh` passes on Linux (85/0) and Windows (84/0);
macOS was verified by the author of the fix.

**由 `101584d` 修正，2026-08-19 複核。** 採用的並非上列前兩個方向：`hdrcharset`
改為盡力而為——回傳非 `OK` 時僅在 `--verbose` 下回報、清除錯誤後繼續——並在非
Windows 平台加上 `setlocale(LC_CTYPE, "")`，讓 libarchive 改走另一條分支，依
`nl_langinfo(CODESET)` 設定 general purpose bit 11。`-DENABLE_ICONV=ON` 經實測後
否決：它並未修好本平台，而是啟動了一個破壞性的 `C` locale 轉換，使
`中文檔名.txt` 的每個位元組都變成 U+FFFD；換言之該選項先前是連初始化都失敗，而非
造成損害。Windows 維持使用該選項，因為那正是在該平台有效的機制。

### macOS run, rounds 1-6 / macOS 端 round 1-6

A second agent under the same rules ran on macOS against build `20260816-014638`,
independently of the Windows rounds above. It found six documentation gaps, all
fixed in the READMEs, and four behavioural defects. Re-measured on 2026-08-18
against the merged build `20260818-125339`, **three of the four were already
fixed by the Windows-side work** and are noted here only so the overlap is
visible rather than looking like two unrelated investigations:

| Defect | Status against 20260818-125339 |
|---|---|
| `--zstd-level` was the only path exiting 2 | ✅ fixed — `--zstd-level abc` and `-n abc` both exit 1. Same finding as Round 6 above, found independently |
| `--cat` / `--decrypt-only` exited 1 on a broken pipe | ✅ fixed — `--cat -f p.tar \| head -c 10` now exits 0 with no message |
| `.tar.gz` truncated to 30 B read as an empty archive | ✅ fixed — now exits 1 |

第二個 agent 在相同規則下於 macOS 對建置 `20260816-014638` 執行，與上方 Windows 回合
彼此獨立。它找到六項文件缺口（皆已於 README 修正）與四項行為缺陷。2026-08-18 對合併後
的建置 `20260818-125339` 重測，**四項中已有三項被 Windows 端的工作修好**，此處記錄僅為
使重疊可見，以免看起來像兩件無關的調查。

The two that remain are below.
仍存在的兩項如下。

### macOS 2026-08-25: a truncated .tar.gz still read as an empty archive / 截斷的 .tar.gz 仍被讀成空封存  ▸ ✅ 已修正 2026-08-25

The under-512 fix closed the raw-bytes half. A `.tar.gz` cut inside its gzip
header never reaches the tar layer to be measured by it: it decodes to zero
bytes, and zero bytes is what a legal empty archive also looks like.

`gzipDecodeStream` ended with `return atBoundary`. That flag starts true and is
only set false once output is produced, so a stream that yielded nothing kept
its initial value and reported success. Measured on a 132-byte archive against
`/usr/bin/tar`:

| cut to | swift_tar (before) | bsdtar |
|---|---|---|
| 10, 20, 30 B | `0`, no output | `1` |
| 50 B and up | `1` | `1` |

The boundary was where the deflate data grew long enough for inflate itself to
object. Fixed by tracking whether any input arrived and whether `Z_STREAM_END`
was ever reached: an empty source stays a legal empty archive at exit 0, while a
non-empty source that never reaches stream end is truncated. Pinned by six cases
in `test/test_blind_findings.zsh`, including the two that must NOT be caught —
an empty file, and an intact archive.

<512 的修正處理了「純位元組」那一半。在 gzip 標頭內就被切斷的 `.tar.gz` 根本到不了
tar 層：它解出零位元組，而零位元組正是合法空封存的樣子。`gzipDecodeStream` 結尾為
`return atBoundary`，該旗標初值為 true 且僅在產出時翻轉，故毫無產出的串流保有初值並
回報成功。修法為追蹤「是否有輸入抵達」與「是否曾抵達 `Z_STREAM_END`」；空來源仍是合法
空封存並維持離開碼 0，非空來源若從未抵達串流結尾即為截斷。已以六個案例釘住，含兩個
絕不能誤傷的形狀：空檔案與完好的封存。

### macOS 2026-08-25: self-exclusion silently off when the -f path has a `..` through a missing directory / `-f` 路徑經過不存在的目錄時自我排除被靜默停用  ▸ ✅ 已修正 2026-08-25

`fileIdentity` compares device+inode, which is the right question to ask — a
name can reach the same file through a symlink or a different spelling. But it
gave up when `lstat` failed, and `lstat` fails with ENOENT when an intermediate
component does not exist: the kernel walks `a/../b` by entering `a`.

So `-f ./out/../backup.tar` in a directory with no `out/` created the archive
(the writer opens a normalised path), then failed to identify it, returned nil,
and disabled self-exclusion entirely — the archive collected itself, silently.
The open path was normalised and the identity path was not.

Fixed by standardising the path before `lstat`, with the raw path as a fallback.
Verified across all three spellings: `./out/../x.tar` with and without `out/`
existing, and the plain path — all three now skip the archive.

Found because `test_blind_findings.zsh` failed here but not on Windows. The test
used `cmd1 || cmd2`; on macOS `cmd1` **succeeded** (exit 0) so the fallback never
ran and the broken path was the one measured, while on Windows `cmd1` failed and
the fallback made it pass. The fallback hid the thing the case existed to test.

`fileIdentity` 比對 device+inode——這個提問方式是對的，因為同一個檔案可透過 symlink 或
不同寫法被走到。但它在 `lstat` 失敗時放棄，而核心走訪 `a/../b` 時會實際進入 `a`，中間
組件不存在即以 ENOENT 失敗。於是在沒有 `out/` 的目錄中寫 `-f ./out/../backup.tar`：
封存被建立、身分辨識失敗、回傳 nil，自我排除整個停用，封存靜默地把自己收了進去。
開檔路徑做了正規化，身分路徑沒有。修法為先正規化再 `lstat`，並以原始路徑為備援。

此項之所以被發現，是因為該測試在 macOS 失敗而在 Windows 通過：測試使用
`cmd1 || cmd2`，macOS 上 `cmd1` **成功**（離開碼 0），備援永不執行，量到的正是壞掉的
那條；Windows 上 `cmd1` 失敗、落到備援因而通過。**備援掩蓋了該案例存在的目的。**

### macOS 2026-08-25: 17 cases stopped running when the tests moved into `test/` / 測試移入 `test/` 後有 17 個案例停止執行  ▸ ✅ 已修正 2026-08-25

`test/test_blind_findings.zsh` locates its raw-header fixture with
`RAW="${0:A:h}/verifications/make_raw_tar.zsh"`. That was correct while the
script sat in the repo root. Commit `f454ec9` moved the tests into `test/`, so
`${0:A:h}` became `<root>/test` and the path resolved to
`test/verifications/make_raw_tar.zsh`, which does not exist. The guard is
`if [ -f "$RAW" ]`, so both dependent blocks printed `SKIP` and the suite still
reported `FAIL: 0`.

The suite went from 138 assertions to 121 without a single failure. The two
blocks are path traversal (`..\..\x`, `C:\...\x`, `/tmp/x` in a member name)
and the raw typeflag `6` FIFO fixture -- the cases that need headers no tar CLI
will write, i.e. exactly the adversarial ones. Fixed with `${0:A:h:h}`; all 17
pass, so nothing had regressed underneath. **The defect was the silence, not a
wrong answer.**

Audited the other seven test scripts for the same assumption: they use their
script directory only for logs and temp dirs, or already take `:h` twice. This
was the only one.

`test/test_blind_findings.zsh` 以 `RAW="${0:A:h}/verifications/make_raw_tar.zsh"`
定位 raw header 產生器。腳本還在 repo 根目錄時這是對的；`f454ec9` 把測試移入 `test/`
之後，`${0:A:h}` 變成 `<root>/test`，該路徑解析為不存在的
`test/verifications/make_raw_tar.zsh`。守門是 `if [ -f "$RAW" ]`，於是兩個相依區塊
印出 `SKIP`，而整體仍回報 `FAIL: 0`。

斷言數自 138 掉到 121，過程中沒有任何一項失敗。這兩個區塊是路徑穿越（成員名稱含
`..\..\x`、`C:\...\x`、`/tmp/x`）與 raw typeflag `6` 的 FIFO fixture——正是那些
需要「任何 tar CLI 都不會寫出的 header」的案例，也就是最具敵意的那一批。以
`${0:A:h:h}` 修正後 17 項全數通過，底下並未退化。**缺陷在於沉默，而非答錯。**

已核對其餘七支測試腳本是否有同樣假設：它們僅以自身目錄放 log 與暫存目錄，或已取兩次
`:h`。只有這一支中招。

### macOS round 5: raw bytes under 512 still read as an empty archive / 小於 512 bytes 的隨機資料仍被讀成空封存  ▸ ✅ 已修正 2026-08-19

The truncated-`.tar.gz` half of this is fixed. What remains is input that is not
a recognised codec at all and is shorter than one tar header block:

| Input | bsdtar | swift_tar 20260818-125339 |
|---|---|---|
| empty file | `0` | `0` — agreed, this is the convention |
| 100 B random | `1` `Unrecognized archive format` | **`0`, no output, no error** |
| 200 B random | `1` | **`0`** |
| 511 B random | `1` | **`0`** |
| 512 B random | `1` | `1` `header checksum mismatch` |

The boundary is exact at 512. Below one full header block nothing is examined,
so the file reads as an empty archive and `-t` prints nothing at exit 0. An empty
file behaving that way is correct and matches bsdtar; a short file of arbitrary
bytes is not.

截斷 `.tar.gz` 的那一半已修。仍存在的是「根本不屬任何已知格式、且短於一個 tar 標頭
區塊」的輸入。分界點精確落在 512：不足一個完整標頭區塊時不作任何檢查，該檔遂被讀成
空封存，`-t` 不印任何東西並以 0 結束。空檔案如此是正確的、與 bsdtar 一致；任意位元組
的短檔則不然。

### macOS round 3: `--title` and `--country` lose one byte to nothing / 白白少一個位元組  ▸ ✅ 已修正 2026-08-19

Measured on 20260818-125339: `--title` accepts 63 and rejects 64; `--country`
accepts 511 and rejects 512; `--creator-email` accepts its full 254.

`validateASCII` tests `count < maxBytesExclusive`. `--title` and `--country` pass
their raw field sizes (64, 512) so they cap one short; `--creator-email` passes
`fieldSize + 1` and gets all 254. The reader is `firstIndex(of: 0) ?? endIndex`,
so it does **not** need a NUL terminator and a completely full field reads back
correctly. The lost byte buys nothing, and the explicit `+1` on the email path
suggests full width was the intent.

The READMEs document 63 / 511 / 254 because that is what the program does, and
say explicitly that those are not typos, so that whichever way this is resolved
the document does not silently become wrong.

於 20260818-125339 實測：`--title` 接受 63、拒絕 64；`--country` 接受 511、拒絕 512；
`--creator-email` 用滿自己的 254。`validateASCII` 以 `count < maxBytesExclusive`
判斷，前兩者傳入原始欄位寬故各少一位元組，email 傳入 `fieldSize + 1` 故完整。讀取端
為 `firstIndex(of: 0) ?? endIndex`，不需 NUL 終止符，欄位塞滿亦可正確讀回——那一個
位元組什麼也沒換到，而 email 路徑上明確的 `+1` 顯示原意應為完整寬度。README 依實際
行為記為 63 / 511 / 254 並註明非筆誤，如此無論此項如何處置，文件都不會靜默變錯。

### Round 1: a trailing slash on the input path doubles every separator / 輸入路徑的尾隨斜線使所有分隔符加倍  ▸ ✅ 已修正 2026-08-18

The agent reported this round CLEAN. It was not — the defect was sitting in the
output it pasted, and it read only its own exit code. Measured on 2026-08-16:

agent 將本回合報為 CLEAN。並非如此——缺陷就在它自己貼出的輸出裡，而它只看了離開碼。
2026-08-16 實測：

```
swift_tar -c -f a.tar tree/   ->  -t prints  tree//a.txt     diverges
swift_tar -c -f b.tar tree    ->  -t prints  tree/a.txt      matches the reference
GNU tar   -cf c.tar tree/     ->  -t prints  tree/a.txt      (both spellings)
bsdtar    -cf c.tar tree/     ->  refuses: "Couldn't visit directory"
bsdtar    -cf c.tar tree      ->  -t prints  tree/a.txt
```

The reference here is **GNU tar 1.35**, which is what `/usr/bin/tar` is under Git
Bash — not bsdtar, as this entry originally said. Re-measured against the real
bsdtar (`/c/Windows/System32/tar.exe`, 3.8.4): it rejects the trailing-slash form
outright and agrees with GNU tar on the other. The conclusion is unchanged —
`tree//a.txt` matched neither reference — but the attribution was wrong.

此處的參照是 **GNU tar 1.35**，即 Git Bash 下 `/usr/bin/tar` 的實體，而非本條目原先所寫
的 bsdtar。以真正的 bsdtar（`/c/Windows/System32/tar.exe`，3.8.4）重測：它直接拒絕尾隨
斜線的寫法，另一種寫法則與 GNU tar 一致。結論不變——`tree//a.txt` 與兩個參照皆不符——
但工具歸屬原先寫錯了。

`archiveName()` at `swift_tar.swift:2093` normalises backslashes, the drive
letter, and leading `/` and `./`, but not a **trailing** `/`. The walker at
`swift_tar.swift:2132` then recurses with `path + "/" + child` on the argument as
given, so the doubled separator propagates to every entry underneath, where it is
no longer trailing but interior — which is why stripping the trailing slash alone
is not sufficient; the repeated `/` has to be collapsed.

`swift_tar.swift:2093` 的 `archiveName()` 會正規化反斜線、磁碟機代號、開頭的 `/` 與
`./`，卻不處理**尾隨**的 `/`。`swift_tar.swift:2132` 的走訪器接著以原引數做
`path + "/" + child` 遞迴，於是加倍的分隔符擴散到底下每一個項目，且此時它已不在結尾
而在中間——這正是「只去尾隨斜線」不夠的原因，重複的 `/` 必須摺疊。

**Severity: initially assessed Low. Raised to Medium-High by round 8 — see
below.** Extraction really is unaffected: swift_tar and bsdtar both restore the
doubled-slash archive correctly, and `--strip-components=1` still works. The
first assessment stopped there, and that was the mistake: it checked the paths
that *read data* and never checked the paths that *match names*.

**嚴重度：初判 Low，經 round 8 上修為 Medium-High——見下。** 解壓確實不受影響：
swift_tar 與 bsdtar 都能正確還原，`--strip-components=1` 亦正常。初判止步於此，而這
正是失誤所在：它檢查了**讀取資料**的路徑，卻沒檢查**比對名稱**的路徑。

Not a README defect — the README's description of `-c` is accurate. Deliberately
not fixed in the same pass as the doc work, because it needs a rebuild to verify.
非 README 缺陷——README 對 `-c` 的描述正確。刻意不與文件工作同批修正，因為驗證需要重建。

### Round 8: the doubled separator breaks every name-matching operation / 加倍的分隔符使所有依名稱比對的操作失效  ▸ ✅ 已修正 2026-08-18

Round 1 called the doubled separator cosmetic because extraction survives it.
Round 8 shows that conclusion was drawn from too narrow a sample. Measured
2026-08-18 on an archive created from `tree/`:

round 1 因解壓不受影響而判定加倍分隔符僅屬外觀問題。round 8 顯示該結論取樣過窄。
2026-08-18 以 `tree/` 建立的封存實測：

```
--delete -f slash.tar tree/a.txt     ->  'tree/a.txt': not found in archive, rc=1
--delete -f slash.tar 'tree//a.txt'  ->  rc=0, deleted
```

The file is unambiguously in the archive. The name the user would type — the name
it actually has on disk — does not match, and the only spelling that works is the
doubled one copied out of `-t` output. `--delete` is documented as "matching
entry by name", and it does; the stored name is simply not the name anyone would
write.

該檔確實在封存中。使用者會鍵入的名稱——也就是它在磁碟上的真實名稱——比對不到，唯一
有效的寫法是從 `-t` 輸出複製出來的加倍版本。README 說 `--delete` 依名稱比對，它確實
如此；問題在於存進去的名稱不是任何人會寫的那個。

**`-u` is worse, because it fails silently.** Create with `tree/`, then update
with `tree` without modifying a single file:

**`-u` 更糟，因為它無聲失敗。** 以 `tree/` 建立，再以 `tree` 更新，且未修改任何檔案：

```
created with "tree/"          ->   8 entries
-u with "tree", nothing edited -> 16 entries, 16 distinct names, rc=0
-u with "tree/" (consistent)   ->  11 entries (the 3 dirs, which -u always re-adds)
```

`-u` means "append only members that are newer or absent". Every member was
present, under a spelling that did not match, so all were judged absent and the
archive doubled — exit 0, no warning. Repeated updates grow it without bound.
Extraction still yields the right tree because the later copy wins, which is
exactly why nobody would notice.

`-u` 的語意是「只追加較新或不存在的成員」。所有成員都在，只是拼法不符，於是全被判為
不存在而使封存翻倍——離開碼 0，毫無警告。反覆更新會讓它無限膨脹。解出的樹仍然正確，
因為後寫入的那份勝出——這正是沒有人會察覺的原因。

**Fix the root cause, not the call sites.** Collapsing repeated `/` and stripping
a trailing `/` in `archiveName()` closes `--delete`, `-u`, the `-t` divergence and
anything added later that matches on names. Patching the matchers individually
would leave the next name-based feature to rediscover this.

**應修根因而非各呼叫點。** 在 `archiveName()` 中摺疊重複的 `/` 並去除尾隨 `/`，即可
一併解決 `--delete`、`-u`、`-t` 輸出差異，以及日後任何依名稱比對的新功能。逐一修補
比對端，只會讓下一個依名稱比對的功能重新踩到同一個坑。

### Round 4: `--encrypt` hangs forever on `< /dev/null` (Windows) / `--encrypt` 在 `< /dev/null` 下永久卡死（Windows）  ▸ ✅ 已修正 2026-08-18

The README promises that swift_tar "refuses to write an archive it cannot key
rather than silently leaving it unencrypted" when stdin is not a terminal. The
guard exists and works — but only for pipes. Measured 2026-08-18:

README 承諾 stdin 非終端機時 swift_tar「寧可拒絕，也不默默寫出未加密的封存」。該守門
確實存在且有效——但只對管線有效。2026-08-18 實測：

```
printf '' | swift_tar -c --encrypt -f b.enc tree   ->  documented error, rc=1, no file
printf 'pw\npw\n' | swift_tar -c --encrypt ...     ->  documented error, rc=1, no file
swift_tar -c --encrypt -f a.enc tree < /dev/null   ->  prompt printed, HANGS FOREVER
                                                       (rc=124 only because timeout killed it)
```

**Two independent causes, both at the Windows branch / 兩個各自獨立的成因，都在 Windows 分支：**

1. `crypto.swift:847` tests `_isatty(_fileno(stdin))`. On Windows `_isatty` is true
   for **any character device**, and `< /dev/null` under MSYS becomes the Windows
   `NUL` device, which is one. A pipe is not, which is exactly why the pipe cases
   are caught and this one is not. The correct test is `GetConsoleMode()` on the
   stdin handle, which fails for `NUL`.
2. `crypto.swift:879` then reads with `_getch()` (conio), which reads the
   **physical console and ignores stdin redirection entirely**. So nothing can
   ever satisfy it: it is not waiting on the redirected stdin, it is waiting on a
   keyboard. That is the infinite part.

1. `crypto.swift:847` 以 `_isatty(_fileno(stdin))` 判斷。Windows 的 `_isatty` 對
   **任何字元裝置**皆為真，而 `< /dev/null` 在 MSYS 下即 Windows 的 `NUL` 裝置，正
   屬字元裝置；管線則否——這正是管線擋得住、本例擋不住的原因。正確判法是對 stdin
   handle 呼叫 `GetConsoleMode()`，其對 `NUL` 會失敗。
2. `crypto.swift:879` 接著以 `_getch()`（conio）讀取，該函式讀的是**實體主控台，完全
   無視 stdin 重導向**。故沒有任何輸入能滿足它：它等的不是那個被重導的 stdin，而是鍵盤。
   這才是「永久」的來源。

**Severity: High for unattended use.** `< /dev/null` is the canonical way to run
a command non-interactively — it is what cron and many service managers hand a
job as stdin. The failure shape is the worst kind: no error, no archive, no exit,
just a job that never finishes.

**嚴重度：無人值守情境下為 High。** `< /dev/null` 正是把命令跑成非互動的標準寫法——
cron 與許多 service manager 給任務的 stdin 就是它。其失敗形態屬最惡劣的一類：沒有錯誤、
沒有產出、也不結束，只是一個永遠跑不完的工作。

Related but distinct from the `--keyfile=PATH` inline-option hang recorded above:
that one never reaches the guard because the value is never parsed; this one
reaches the guard and the guard wrongly says "terminal".

與上文 `--keyfile=PATH` 的內聯選項卡死相關但不同：那一個是值根本沒被解析，故從未走到
守門；本項則走到了守門，而守門誤判為「終端機」。

### Round 6: `--zstd-level` is the only path that exits 2 / 只有 `--zstd-level` 會回傳 2  ▸ ✅ 已修正 2026-08-18

Found while establishing the exit-status contract for the README. Measured
2026-08-18 across twelve failure modes: every one exits 1 — missing archive,
corrupt archive, unknown option, missing input path, no mode given, no files
given, negative `--strip-components` — **except** `--zstd-level`, which exits 2.

為 README 建立離開碼契約時發現。2026-08-18 對十二種失敗情形實測：封存檔不存在、封存
損毀、未知選項、輸入路徑不存在、未指定模式、未指定檔案、`--strip-components` 為負，
全部回傳 1——**唯獨** `--zstd-level` 回傳 2。

`swift_tar.swift:3729` and `:3734` are the only two `exit(2)` calls in the file;
the other sixteen error paths all use `exit(1)`. So the 2 is a one-off in that
block rather than a category, and nothing documents it as meaning anything.

`swift_tar.swift:3729` 與 `:3734` 是全檔僅有的兩處 `exit(2)`，其餘十六處錯誤路徑皆為
`exit(1)`。故此 2 是該區塊的孤例而非一種分類，且無任何文件賦予它意義。

Either make it 1 like everything else, or give 2 a documented meaning and apply
it consistently. The README now sidesteps the question by telling readers to test
zero versus non-zero and not to branch on a specific value — which is honest and
stays true either way, but it is a workaround for an inconsistency, not a fix.

要嘛改為與其他路徑一致的 1，要嘛賦予 2 明確意義並一致套用。README 目前以「請判斷零或
非零、不要針對特定值分支」迴避此問題——這是誠實的寫法且無論如何都不會過期，但那是對
不一致的迴避，不是修正。

### Round 17 follow-up: `-t` and `--identify` emitted CRLF on Windows / 在 Windows 上輸出 CRLF  ▸ ✅ 已修正 2026-08-18

Found by the regression test written for round 1, not by the blind agent. The
test compared swift_tar's listing against system tar's and reported a mismatch
whose `want` and `got` were visually identical. `od -c` showed why:

由為 round 1 所寫的回歸測試發現，而非盲測 agent。該測試比對 swift_tar 與系統 tar 的
列表，回報不符，但 `want` 與 `got` 肉眼完全相同。`od -c` 揭示了原因：

```
swift_tar -t : t r e e / \r \n t r e e / a . t x t \r \n
system tar   : t r e e / \n    t r e e / a . t x t \n
```

Windows opens the CRT's stdout in text mode, so every `\n` from `print()` left as
`\r\n`. This mattered more than it looks: **it defeated the point of the round-1
fix.** The stored names were finally identical to bsdtar's, yet
`diff <(swift_tar -t) <(bsdtar -tf)` still differed on every line — and CR is the
one byte `grep` and `sed` cannot show you, so the cause is invisible to the usual
tools.

Windows 的 CRT stdout 預設為文字模式，故 `print()` 送出的每個 `\n` 都變成 `\r\n`。
其影響大於表面：**它使 round 1 的修正失去意義。** 檔內名稱終於與 bsdtar 一致，
`diff <(swift_tar -t) <(bsdtar -tf)` 卻仍每行都不符——而 CR 正是 `grep` 與 `sed`
無法顯示給你看的那個位元組，故成因對常用工具而言是隱形的。

Archive bytes were never affected: those go through `FileHandle`, which bypasses
the CRT entirely. Verified — an archive written to stdout contained zero CR
bytes, identical to the `-f` path. So the fix is one line at the top of `main()`,
`_setmode(_fileno(stdout), _O_BINARY)`, which corrects every `print()` at once
instead of rewriting them one at a time.

封存位元組從未受影響：它們走 `FileHandle`，完全不經 CRT。已驗證——寫至 stdout 的封存
含 0 個 CR，與 `-f` 路徑相同。故修法是 `main()` 開頭的一行
`_setmode(_fileno(stdout), _O_BINARY)`，一次修正所有 `print()`，而非逐一改寫。

**The lesson is about the test, not the tool.** A regression test written for one
defect found a second, unrelated one, because it asserted against an external
reference (system tar) rather than against the tool's own previous output. A test
that compares a tool to itself can only catch changes, never wrongness.

**這條教訓關於測試而非工具。** 為某一缺陷所寫的回歸測試，找出了另一個毫不相干的缺陷，
原因是它以外部參照（系統 tar）為斷言基準，而非以工具自身先前的輸出為基準。拿工具與
自己比對的測試，只能抓到「變化」，永遠抓不到「本來就錯」。

### Round 19: swift_tar could not extract archives it had written (Windows, long paths) / 解不開自己寫出的封存（Windows 長路徑）  ▸ ✅ 已修正 2026-08-18

The Highlights section promises "long paths ... interoperable with `bsdtar` /
GNU `tar`". The write side kept that promise — GNU tar read swift_tar's
360-character pax entries perfectly. The read side did not: extracting the same
archive failed with `cannot create '...' (errno 2)` while **GNU tar extracted it
successfully in the same directory, from the same file, in the same session**.

Highlights 承諾「long paths……與 bsdtar／GNU tar 互通」。建立端守住了承諾——GNU tar
能完美讀取 swift_tar 寫出的 360 字元 pax 項目。讀取端沒有：解出同一封存時失敗於
`cannot create '...' (errno 2)`，而**同一目錄、同一檔案、同一階段中的 GNU tar 卻能
成功解出**。

**The measurement that mattered was the one I nearly did not take.** My first
reproduction succeeded, and I recorded "not reproducible". That was wrong: the
defect is deterministic but **not monotonic in path length**. Sweeping the target
directory name from 4 to 100 characters:

**真正關鍵的那次量測，我差點沒做。** 我第一次重現是成功的，並記下「無法重現」。那是
錯的：此缺陷雖屬決定性，卻**不隨路徑長度單調變化**。將目標目錄名自 4 掃到 100 字元：

```
failing lengths: 12-23, 43-54, 74-85     (36 of 97)
```

Bands 12 wide, repeating every 31 characters — exactly one path segment
(`segment_of_thirty_chars_long_N/`). A single sample lands inside or outside a
band by luck, which is why one trial "disproved" a real bug.

帶寬 12、每 31 字元重複一次——恰為一個路徑分段。單次取樣落在帶內或帶外純屬運氣，
這正是「一次試驗」得以「推翻」一個真實缺陷的原因。

**Root cause.** Extraction created directories with
`fm.createDirectory(atPath:withIntermediateDirectories: true)` on the raw path,
while file writes went through `winUcrtPath()`, which adds the `\\?\` prefix past
260 characters. So files were long-path aware and directories were not. Measured
directly: Foundation's `createDirectory` fails on a 503-character target **with
or without** the prefix ("The file name is invalid"), so adding the prefix alone
would not have fixed it. Worse, all three call sites used `try?`, so the failure
was discarded and only surfaced later as ENOENT on a file whose parent had never
been made.

**根因。** 解壓端以 `fm.createDirectory(atPath:withIntermediateDirectories: true)`
用原始路徑建目錄，檔案寫入卻走 `winUcrtPath()`——後者在超過 260 字元時加上 `\\?\`
前綴。於是檔案支援長路徑而目錄不支援。直接實測：Foundation 的 `createDirectory` 對
503 字元的目標**無論加不加前綴**都失敗（「檔案名稱無效」），故單靠加前綴並不能解決。
更糟的是三處呼叫皆使用 `try?`，失敗被丟棄，直到某個檔案因父層從未建立而回報 ENOENT
才浮現。

**Fix.** `winMakeDirectories()` walks the components and calls `_wmkdir` on a
`\\?\`-prefixed absolute path for each, so no single call is bound by MAX_PATH,
and the three extraction sites now throw instead of swallowing the result. After
the fix all 97 target lengths extract, and the directory count matches GNU tar's.
Covered by `test/test_blind_findings.zsh`, which sweeps ten lengths chosen from inside
and outside the old failure bands.

**修法。** `winMakeDirectories()` 逐一走訪各層，對每一層以 `\\?\` 前綴的絕對路徑呼叫
`_wmkdir`，故沒有任何一次呼叫受 MAX_PATH 限制；三處解壓呼叫改為擲出錯誤而非吞掉結果。
修正後 97 個目標長度全部可解出，目錄數與 GNU tar 一致。由 `test/test_blind_findings.zsh`
涵蓋，該測試自舊失敗帶的帶內與帶外各取共十個長度掃描。

### Round 22: two defects in the ZIP backend / ZIP 後端的兩個缺陷  ▸ ✅ 已修正 2026-08-18

**A non-ASCII filename failed the whole `--zip` write.** `繁體.txt` round-trips
through plain tar and every stream codec, but `--zip` died with
`archive_write_header: Can't translate pathname to current locale`, exit 1, and
left a 162-byte partial `.zip` behind. The bridge now sets `hdrcharset=UTF-8` on
the writer, which stores the name as UTF-8 instead of translating it into
whatever code page happens to be active.

> **Correction, 2026-08-18.** The original entry justified this by claiming
> "bsdtar writes the same name to ZIP without complaint, so it was never a
> libarchive limitation." **Both halves were wrong**, and the error was caught by
> a single question — *which* tar was the comparison actually run against?
>
> `/usr/bin/tar` in Git Bash is **GNU tar 1.35**, not bsdtar. GNU tar has no ZIP
> writer at all: `tar -a -cf out.zip` does not recognise the suffix, falls back to
> uncompressed, and writes a **tar** file named `.zip` — exit 0, which is what
> made the check look like it passed. `od -c` on that artifact shows a ustar
> filename field at offset 0, not `PK`.
>
> Re-run against the real bsdtar (`/c/Windows/System32/tar.exe`, bsdtar 3.8.4 /
> libarchive 3.8.4), the result is the opposite of what was claimed:
>
> ```
> bsdtar --format zip, 繁體.txt  ->  "Can't translate Pathname to CP437"
>                                    rc=0, archive written, name stored as "??.txt"
> ```
>
> So it **is** libarchive's default behaviour and bsdtar hits it too — bsdtar just
> degrades worse: it warns, mangles the filename, and still exits 0. swift_tar's
> original hard failure was the safer of the two. The fix remains correct and is
> now known to be better than both: swift_tar stores `繁體.txt` intact and system
> `unzip` reads it, where bsdtar yields `??.txt`.

> **2026-08-18 更正。** 原始條目的理由是「bsdtar 寫同一個名稱到 ZIP 毫無問題，故此事
> 從來不是 libarchive 的限制」。**兩個半句都是錯的**，而揪出錯誤的只是一個問題——那個
> 對照究竟是拿哪一個 tar 跑的？
>
> Git Bash 的 `/usr/bin/tar` 是 **GNU tar 1.35**，不是 bsdtar。GNU tar 根本沒有 ZIP
> writer：`tar -a -cf out.zip` 不認得該副檔名，退回不壓縮，寫出的是一個**叫做 .zip 的
> tar 檔**——離開碼 0，這正是該檢查看起來通過的原因。對該產物執行 `od -c` 可見位移 0
> 處是 ustar 檔名欄位，而非 `PK`。
>
> 改以真正的 bsdtar（`/c/Windows/System32/tar.exe`，bsdtar 3.8.4／libarchive 3.8.4）
> 重跑，結果與原先宣稱相反：它同樣失敗於 `Can't translate Pathname to CP437`，回傳 0，
> 寫出封存，並把名稱存成 `??.txt`。
>
> 故這**確實**是 libarchive 的預設行為，bsdtar 也會中招——只是它降級得更糟：發出警告、
> 毀掉檔名，然後仍以 0 結束。swift_tar 原本的硬性失敗反而是兩者中較安全的。修正本身仍
> 然正確，且現已知比兩者都好：swift_tar 完整存下 `繁體.txt`，系統 `unzip` 讀得正確，而
> bsdtar 給出的是 `??.txt`。

**非 ASCII 檔名會讓整個 `--zip` 寫入失敗。** `繁體.txt` 在純 tar 與各串流 codec 中都
能正常往返，`--zip` 卻以
`archive_write_header: Can't translate pathname to current locale` 失敗、離開碼 1，
並留下 162 bytes 的半成品 `.zip`。**bsdtar 寫同一個名稱到 ZIP 毫無問題，而 bsdtar 用
的是同一套 libarchive**——故此事從來不是 libarchive 的限制。bsdtar 在啟動時呼叫
`setlocale()`；函式庫後端不應如此，故 bridge 改為在 writer 上設定
`hdrcharset=UTF-8`。這也是較可攜的答案：封存不再取決於寫入當下恰好生效的 locale。

Verified: the write now succeeds, system `unzip` lists `uni/繁體.txt` correctly,
and the round-trip is `diff -r` identical. **One caveat recorded honestly:** the
ZIP general-purpose flag word is still `00 00`, so the EFS bit (11) that
advertises UTF-8 names is not set. Readers that consult it may fall back to the
local code page. The hard failure is gone and the common readers agree; strict
EFS conformance is not claimed.

已驗證：寫入成功，系統 `unzip` 正確列出 `uni/繁體.txt`，往返 `diff -r` 完全一致。
**如實記錄一項但書**：ZIP 的 general purpose flag 仍為 `00 00`，亦即標示 UTF-8 名稱的
EFS bit（11）並未設定。會參考該位元的讀取器可能退回本地碼頁。硬性失敗已消除、常見讀取
器結果一致，但不宣稱完全符合 EFS 規範。

**`-C` did not auto-create for ZIP, only for tar.** Same flag, same command
shape, opposite outcome: `-x -f x.zip -C nodir/a/b` failed with
`cannot chdir to 'nodir/a/b'`, while `-x -f x.tar -C nodir/a/b` created the whole
chain and exited 0. The two backends reach the destination differently — tar
joins `-C` into each entry's path, so the directory-creation step builds it on
the way, while ZIP hands `-C` to libarchive to `chdir()` into. `runZipRead` now
creates it first.

**`-C` 對 ZIP 不會自動建立，只有 tar 會。** 同一旗標、同樣的指令形狀，結果相反：
`-x -f x.zip -C nodir/a/b` 失敗於 `cannot chdir to 'nodir/a/b'`，而
`-x -f x.tar -C nodir/a/b` 會建出整條路徑並回傳 0。兩個後端抵達目的地的方式不同——
tar 是把 `-C` 併入每個項目的路徑，故建立目錄那一步會沿途建好；ZIP 則是把 `-C` 交給
libarchive 去 `chdir()`。`runZipRead` 現在會先建立它。

**No README change for the second one, deliberately.** The `-C` table already
said the directory is created when missing, without scoping that to tar. The
statement was true of one backend and false of the other, so the honest repair is
to make the behaviour match the documentation rather than narrow the
documentation to match one backend.

**第二項刻意不改 README。** `-C` 表格原本就寫著目錄不存在時會被建立，且未限定僅適用
tar。該敘述對一個後端為真、對另一個為假，故誠實的修法是讓行為符合文件，而非把文件縮限
成只描述其中一個後端。

### Round 23: `--zip --encrypt` produced a plaintext archive and exited 0 / 產出明文封存卻回傳 0  ▸ ✅ 已修正 2026-08-18

The most serious finding of the run, because it is the exact outcome the design
states it exists to prevent: "refuses to write an archive it cannot key rather
than silently leaving it unencrypted."

本輪最嚴重的發現，因為它正是設計本身宣稱要防止的結果：「寧可拒絕，也不默默寫出未加密
的封存」。

```
swift_tar -c --zip --encrypt --keyfile k.bin -f z.zip.enc s   ->  rc=0
magic                                                          ->  50 4b 03 04   (plain PK)
swift_tar --identify -f z.zip.enc                              ->  "zip"  (no encryption layer)
unzip -p z.zip.enc s/secret.txt   [no key at all]              ->  TOP SECRET PAYLOAD
swift_tar -x -f z.zip.enc         [no key, no prompt]          ->  TOP SECRET PAYLOAD
```

Control, same key, tar instead of ZIP: magic `SWTARC01`, and extraction without
the key is correctly refused. So the encryption layer works — the ZIP path simply
never reaches it. `runZipCreate` writes through libarchive straight to the file
and never passes through the sink that the encrypting thread wraps, so
`--encrypt` and `--keyfile` were parsed, accepted, and had no effect at all.

對照組（同一把金鑰、改用 tar 而非 ZIP）：magic 為 `SWTARC01`，且無金鑰解壓被正確拒絕。
可見加密層本身正常——ZIP 路徑根本沒走到它。`runZipCreate` 經由 libarchive 直接寫入檔案，
完全不通過加密執行緒所包覆的 sink，故 `--encrypt` 與 `--keyfile` 被解析、被接受，卻毫無
作用。

**Fixed by refusing the combination**, exit 1, no file written. Routing the ZIP
writer through the encrypting sink is the better long-term answer, but it is not
a change to make quickly: refusing is safe today, and an accepted-but-ignored
`--encrypt` is not. The READMEs now scope the "any codec can be encrypted"
sentence to tar codecs and document the refusal.

**修法為拒絕該組合**，離開碼 1，不寫出任何檔案。把 ZIP writer 改走加密 sink 是較好的長期
答案，但那不是能倉促進行的變更：今天拒絕是安全的，而「被接受卻遭忽略的 `--encrypt`」不是。
兩份 README 已將「任何 codec 都能加密」一句限定為 tar codec，並記載此拒絕行為。

**A test-design note worth keeping.** The first version of the regression case
used `--zip --encrypt` *without* a key. It passed against the vulnerable binary —
not because the ZIP guard existed, but because the passphrase prompt rejects
non-terminal stdin first. A test can pass for a reason that has nothing to do
with what it claims to check. Every case now supplies a key, so it reaches the
ZIP path; all six fail against the vulnerable build.

**一則值得保留的測試設計筆記。** 回歸案例的第一版使用不帶金鑰的 `--zip --encrypt`。它在
有漏洞的 binary 上通過了——不是因為 ZIP 守門存在，而是因為密語提示會先擋下非終端機的
stdin。測試可能因為與其宣稱檢查之事毫無關係的理由而通過。現在每個案例都提供金鑰，確保走
到 ZIP 路徑；六項在有漏洞的建置上全數失敗。

> **Third-party tool defects live in
> [`bugs/third-party-tools.md`](../bugs/third-party-tools.md), not here.** This
> file tracks swift_tar's own defects. The bsdtar-on-Windows behaviours referenced
> below — the mangled listing, the pax requirement, the silent ZIP name loss — are
> recorded there with their reproductions.
> **第三方工具的缺陷記於
> [`bugs/third-party-tools.md`](../bugs/third-party-tools.md)，不在本檔。** 本檔追蹤的是
> swift_tar 自身的缺陷。下文提及的 Windows 版 bsdtar 行為——列表亂碼、pax 記錄的必要性、
> ZIP 名稱的無聲遺失——連同重現步驟皆記於該處。

## Which `tar` is the reference? / 參照的 `tar` 是哪一個？

Both implementations are installed on this Windows machine, and which one a bare
`tar` resolves to depends on the shell:

本 Windows 機器上兩種實作皆已安裝，而 `tar` 這個名字解析到哪一個取決於 shell：

| path | implementation |
|---|---|
| `/usr/bin/tar` (shipped with Git for Windows) | **GNU tar 1.35** |
| `C:\Windows\System32\tar.exe` (shipped with Windows) | **bsdtar 3.8.4 / libarchive 3.8.4** |

In Git Bash, `tar` is GNU tar — `/usr/bin` precedes `System32` on `PATH`, so the
Windows-native bsdtar is shadowed. **The common shorthand "GNU on Linux, bsdtar
on Windows and macOS" does not hold here**, and every ad-hoc comparison in this
file that said "bsdtar" while invoking a bare `tar` was in fact measuring GNU tar.
Those attributions have been corrected in place.

在 Git Bash 中，`tar` 是 GNU tar——`PATH` 上 `/usr/bin` 排在 `System32` 之前，Windows
內建的 bsdtar 因而被遮蔽。**常見的簡化說法「Linux 用 GNU、Windows 與 macOS 用 bsdtar」
在此並不成立**，而本檔中所有以裸 `tar` 執行卻寫成 bsdtar 的臨時比較，實際量到的都是
GNU tar。相關歸屬已就地更正。

`verifications/bsdtar_compat.zsh` was already correct: it defaults `BSDTAR_BIN`
to `C:\Windows\System32\tar.exe` on Windows and refuses to run if the binary does
not report itself as bsdtar. The ad-hoc measurements were the ones at fault, not
the committed harness.

`verifications/bsdtar_compat.zsh` 原本就是對的：它在 Windows 上將 `BSDTAR_BIN` 預設為
`C:\Windows\System32\tar.exe`，且若該執行檔的版本字串不是 bsdtar 便拒絕執行。出錯的是
臨時量測，不是入版的測試框架。

### Three-way interoperability matrix / 三方互通矩陣  ▸ ✅ 無不相容 / no incompatibility

Run 2026-08-18 on a corpus holding a Unicode filename, a hardlinked pair, a
50 KB binary and a 360-character path. Every writer's output was read by every
reader:

2026-08-18 執行，語料包含 Unicode 檔名、一組硬連結、50 KB 二進位檔與 360 字元路徑。
每個寫入端的產物都由每個讀取端讀過：

```
writer  ->  reader        rc   files
swift_tar -> swift_tar     0     6
swift_tar -> GNU tar       0     6
swift_tar -> bsdtar        0     6
GNU tar   -> swift_tar     0     6
GNU tar   -> GNU tar       0     6
GNU tar   -> bsdtar        0     6
bsdtar    -> swift_tar     0     6
bsdtar    -> GNU tar       0     6
bsdtar    -> bsdtar        0     6
```

Nine of nine, exit 0, full file count in every cell. No incompatibility to fix.
Worth re-running after any change to `archiveName()` or the header writer, since
those are what a divergence would come from.

九分之九，離開碼皆為 0，每一格的檔案數皆完整。無不相容需要修正。日後若改動
`archiveName()` 或標頭寫入端，值得重跑此矩陣——不相容會從那裡來。

### The zsh port's bundled `stat` cannot open `/c/...` paths / 移植版自帶的 `stat` 開不了 `/c/...` 路徑  ▸ ✅ 已於腳本端規避 2026-08-18

Found while re-running `encrypt_mbps_win.zsh`, which died on its first size
lookup with a single line of output:

重跑 `encrypt_mbps_win.zsh` 時發現，它在第一次取檔案大小就死掉，只留下一行輸出：

```
stat: cannot read file system information for '%z': No such file or directory
```

Under zsh, `stat` resolves to the port's own copy at
`.../scoop/apps/zsh/current/stat` (PE32+), not to `/usr/bin/stat`. That binary
**reports itself as GNU coreutils 8.32 and returns 0 for `--version`**, yet
cannot open a `/c/...` path at all:

在 zsh 下，`stat` 解析到移植版自帶的 `.../scoop/apps/zsh/current/stat`（PE32+），而非
`/usr/bin/stat`。該執行檔**自稱 GNU coreutils 8.32，且 `--version` 回傳 0**，卻完全
開不了 `/c/...` 路徑：

```
stat -c '%s' /c/Windows/System32/tar.exe
  -> cannot stat '/c/Windows/System32/tar.exe': No such file or directory
/usr/bin/stat -c '%s' /c/Windows/System32/tar.exe   -> 92176   (works)
zstat +size    /c/Windows/System32/tar.exe          -> 92176   (works)
```

**Why the script's own guard did not help.** It probed `stat --version` to pick
between the GNU and BSD spellings. That probe passed — and the script still
failed, because it asked *"is this GNU stat?"* when the question that mattered was
*"can it open this file?"*. A capability probe that tests identity instead of the
capability will pass on exactly the build that breaks you.

**該腳本自己的守門為何沒有用。** 它以 `stat --version` 在 GNU 與 BSD 兩種寫法間做選擇，
該探測通過了，腳本仍然失敗——因為它問的是**「這是不是 GNU stat」**，而真正該問的是
**「它開不開得了這個檔」**。一個檢測「身分」而非「能力」的探測，恰好會在會弄壞你的那個
建置上通過。

Worked around by using zsh's `zstat` builtin, which needs no PATH lookup and
handles both path styles; `parallel_extract_correctness.zsh` already did this.
The port itself is unchanged — other scripts calling a bare `stat` under zsh on
Windows will meet the same thing.

已改用 zsh 的 `zstat` builtin 規避，它不做 PATH 查找且兩種路徑寫法皆可處理；
`parallel_extract_correctness.zsh` 原本就是這個做法。移植版本身未變動——其他在 Windows
的 zsh 下呼叫裸 `stat` 的腳本仍會遇到同一件事。

## Recorded behaviour, not a defect / 記錄行為，非缺陷

### A zero-byte archive is an empty archive, not a malformed one / 0 bytes 的封存視為空封存而非損毀

Found while probing `-f` targets in round 33. The three implementations do not
agree, and swift_tar sides with the majority:

於 round 33 探測 `-f` 目標時發現。三種實作並不一致，而 swift_tar 站在多數一方：

```
-t on a 0-byte file    swift_tar  rc=0, empty listing
                       bsdtar     rc=0, empty listing
                       GNU tar    rc=2, "This does not look like a tar archive"
```

Two of three treat zero bytes as an archive with no members, which is the reading
swift_tar takes. **Recorded rather than changed**: it is defensible, it matches
bsdtar, and nothing in the project depends on the GNU answer.

三家有兩家把 0 bytes 視為「沒有成員的封存」，swift_tar 採取的正是此解讀。**記錄而不更動**：
該解讀站得住、與 bsdtar 一致，且本專案並無任何部分依賴 GNU 的答案。

It is here so that neither of two mistakes gets made later: "fixing" it into
GNU-compatibility without noticing bsdtar disagrees, and writing a test that
asserts an empty input must fail. A script that pipes a possibly-empty stream
into `-t` gets exit 0 and no output, so emptiness has to be checked separately.

記於此處，是為了避免日後兩種錯誤：在未察覺 bsdtar 立場不同的情況下把它「修」成與 GNU
相容；以及寫出「空輸入必須失敗」的測試。將可能為空的串流灌入 `-t` 的腳本會得到離開碼 0
與空輸出，故「是否為空」必須另行判斷。

### Case-only-differing names collapse on Windows, silently / 僅大小寫不同的名稱在 Windows 上無聲併合  ▸ ✅ 已修正 2026-08-19

An archive built on a case-sensitive filesystem can hold `file.txt`, `File.txt`
and `FILE.TXT` as three distinct members. Extracted on NTFS they are one name.
Measured 2026-08-19 with a three-member archive built on WSL's ext4:

在區分大小寫的檔案系統上建立的封存，可以同時持有 `file.txt`、`File.txt` 與
`FILE.TXT` 三個相異成員。在 NTFS 上解出時，它們是同一個名稱。2026-08-19 以 WSL ext4
建立的三成員封存實測：

| tool | files on disk | surviving name | content |
|---|---|---|---|
| swift_tar | 1 of 3 | `file.txt` — the **first** entry's case | the last entry's |
| GNU tar 1.35 | 1 of 3 | `FILE.TXT` — the **last** entry's case | the last entry's |
| bsdtar 3.8.4 | 1 of 3 | `FILE.TXT` — the last entry's case | the last entry's |

**All three exit 0 with no message**, so two members' data is discarded silently
by every one of them. **Recorded, not actioned** *(as written 2026-08-18; actioned
the next day — see "Actioned 2026-08-19" further down this section)*, and the
reasoning matters
because it is the opposite of round 42's:

**三者皆以 0 結束且無任何訊息**，故兩個成員的資料在每一個工具中都被無聲丟棄。
**記錄而不處理**，其推理值得說明，因為它與 round 42 的情況正好相反：

- There, swift_tar matched bsdtar while **GNU tar refused** — so "matching a
  reference" was not a defence, and it was fixed.
- Here **no implementation defends**, because nothing can: the collision is a
  property of the destination filesystem, and any tool writing those three names
  onto NTFS ends with one file.

- 在該處，swift_tar 與 bsdtar 一致，而 **GNU tar 拒絕**——故「與某個參照一致」不構成
  辯護，因而修正。
- 在此則是**沒有任何實作能防守**，因為防不了：碰撞是目的地檔案系統的性質，任何工具把
  這三個名稱寫上 NTFS，結果都只會剩一個檔案。

What swift_tar *could* add is a warning — it knows the names it has written this
run, so a case-insensitive collision is detectable. That would turn silent data
loss into visible data loss, which is worth something. ~~It is not done here
because it is a new feature with a per-entry memory cost, not the repair of a
defect, and nobody has asked for it.~~ **Superseded the same day — see
"Actioned 2026-08-19" immediately below, which went further and refuses rather
than warns.** The "not done" reasoning is struck rather than removed because the
next paragraph is a reversal of it, and a reversal is only legible next to what
it reversed.

~~此處未做~~ **當日即被下方「Actioned 2026-08-19」取代，且比警告更進一步：改為拒絕而非
警告。** 保留刪除線是因為下一段正是對它的翻轉，而翻轉唯有與被翻轉者並陳才讀得懂。

**Actioned 2026-08-19, going further than the note above proposed.** Extraction
now **refuses** the second member rather than warning, and `--force` allows it.
Refusing was chosen over warning because the loss is silent and total: a warning
on stderr is easy to miss in a script, while a non-zero exit is not.

**2026-08-19 已處理，且比上文所提更進一步。** 解出端現在對第二個成員採**拒絕**而非警告，
並以 `--force` 允許。選擇拒絕而非警告，是因為該遺失既無聲又徹底：stderr 上的一則警告在
腳本中很容易被忽略，非零離開碼則不會。

Two things the guard deliberately does not do. It does not fire on a **genuine
duplicate name** — the same spelling twice is legal tar and the last copy wins by
design, which round 16 documented. And it does not **guess** whether the
filesystem folds case: a folded match with a different spelling is only a
collision if the path already exists, which asks the filesystem instead of
assuming. Verified on WSL's ext4, where all three names extract as three files
with no warning and exit 0.

此守門刻意不做兩件事。其一，不對**真正的同名成員**觸發——相同拼法出現兩次是合法的 tar，
依設計由最後一份勝出，round 16 已載明。其二，不**猜測**檔案系統是否摺疊大小寫：摺疊後
相同但拼法不同者，唯有該路徑已經存在時才算碰撞——此舉是詢問檔案系統，而非逕行假設。已於
WSL 的 ext4 上驗證：三個名稱全部解出為三個檔案，無警告，離開碼 0。

The divergence in *which* case survives is real but inconsequential: swift_tar
opens and truncates the existing directory entry, keeping the case first seen,
while the other two unlink and recreate, adopting the last. Neither is more
correct, and the surviving content is the same in all three.

至於**哪一個**大小寫存活的差異雖屬真實，但無實質影響：swift_tar 開啟並截斷既有的目錄
項目，保留最先出現的大小寫；另外兩者則是刪除後重建，因而採用最後出現的。兩種做法並無
對錯之分，且三者存活的內容相同。

## FIFO members are skipped on every platform / FIFO 成員在所有平台皆被跳過  ▸ ✅ 已實作 2026-08-19 / done

The `default:` branch that skips unsupported entry types is not platform-scoped,
so `typeflag='6'` is skipped on Linux and macOS too, where `mkfifo` needs no
privilege and GNU tar creates the pipe. Device nodes (`3`, `4`) genuinely need
privilege and are a separate case; a FIFO is not.

Cost is not the objection. Measured on WSL with GNU tar, 2000 entries each:

```
fifos  extract: 22 ms average of 3   (2000 created)
files  extract: 25 ms average of 3   (2000 created)
```

A FIFO is marginally *cheaper* than an empty regular file -- one `mknod`, with
no open/write/close. Supporting it is free.

What the investigation did produce was two real defects, now fixed in `335d20e`:
extracting a regular member onto an existing FIFO hung forever, and a read-only
destination aborted the whole extract. Both were about writing *over* something,
not about creating pipes, and both are closed.

~~Awaiting a decision on whether to create FIFOs on POSIX (Windows would keep
skipping). Not implemented unprompted: it adds a member type the tool has never
written, which is a feature, not a fix.~~ **Superseded — the decision was made
and implemented the same day; see "Implemented 2026-08-19" below.** Kept struck
through rather than deleted because it records why the work waited for a
decision instead of being done unprompted.

~~等待決定是否在 POSIX 上建立 FIFO。~~ **已被下方「Implemented 2026-08-19」取代**——
保留刪除線而非刪去，是因為它記錄了「為何當時等待決定而非逕行實作」。

跳過不支援項目型別的 `default:` 分支未區分平台，因此 `typeflag='6'` 在 Linux 與
macOS 上同樣被跳過——而該處 `mkfifo` 不需任何權限，GNU tar 會確實建出管線。裝置節點
（`3`、`4`）確實需要權限，屬另一回事；FIFO 不是。

成本不是反對理由。於 WSL 以 GNU tar 實測（各 2000 個項目）：FIFO 22 ms、一般空檔
25 ms——FIFO 反而略便宜，只有一次 `mknod`，沒有 open/write/close。支援它是免費的。

此次調查真正產出的是兩個已修正的缺陷（`335d20e`）：把一般成員解到既存 FIFO 上會
永久卡住，以及唯讀目的地會中止整個解壓。兩者都關於「覆蓋既有東西」而非建立管線，
均已結案。

**Implemented 2026-08-19.** Both directions: `-c` stores `typeflag='6'` for a
FIFO it walks over, `-x` recreates it with `mkfifo`. Scope stayed at FIFOs
only; device nodes and sockets remain in the `default:` skip. On Windows the
entry is named on stderr and skipped with the exit code unchanged, since the
platform has no FIFOs.

Two things that were not obvious going in. `mkfifo`'s mode argument is masked by
umask exactly as `open`'s is, so an explicit `chmod` after it is required or a
0666 pipe arrives as `0666 & ~umask` — there is a test that fails without it. And
a failed `mkfifo` warns and continues rather than throwing: DrvFs under `/mnt/c`,
FAT and exFAT have no FIFOs, and aborting there would rebuild the failure fixed
in `1eb21d4`, where one unwritable member left every later one stale.

The Windows branch is covered by a raw ustar fixture (`make_raw_tar.zsh` gained a
`fifo` kind), not by `mkfifo` — otherwise the one platform that cannot create a
pipe would be the one platform whose branch no test ever executes, which is
exactly how the round 49 defect shipped.

**2026-08-19 已實作。** 雙向皆備：`-c` 走訪到 FIFO 時存下 `typeflag='6'`，`-x` 以
`mkfifo` 重建。範圍維持僅 FIFO；裝置節點與 socket 仍留在 `default:` 的略過分支。
Windows 上該項目會在 stderr 被指名並略過，離開碼不變，因為該平台沒有 FIFO。

事前不明顯的兩件事：`mkfifo` 的 mode 參數與 `open` 一樣會被 umask 遮罩，因此其後必須
明確 `chmod`，否則 0666 的管線會變成 `0666 & ~umask`——有一項測試在缺少它時會失敗。
以及 `mkfifo` 失敗時警告後繼續而非丟出例外：`/mnt/c` 的 DrvFs、FAT 與 exFAT 都沒有
FIFO，在那裡中止等於重建 `1eb21d4` 修掉的失敗——一個寫不進去的成員讓其後每一個都停在
舊內容。

Windows 分支是以原始 ustar fixture 涵蓋（`make_raw_tar.zsh` 新增 `fifo` kind），而非
靠 `mkfifo`——否則唯一無法建立管線的平台，就會是唯一其分支從未被任何測試執行到的平台，
而那正是 round 49 缺陷得以出貨的方式。

## `release_matrix.csv` is cited as the answer but does not exist / 被指為答案的 `release_matrix.csv` 並不存在  ▸ ✅ 已結案 2026-09-04 / closed

> **Closed 2026-09-04.** `verifications/release_matrix.csv2` and
> `record_release.zsh` were added (`ef97509`), and the table now holds four rows:
> two mac and two win. The property `d868dc3` gave up has its replacement.
>
> Two things had to be fixed before the win rows could be written, and the second
> would have produced a false row rather than an error (`33753a5`). `zstat` needs
> an explicit `zmodload zsh/stat` — macOS autoloads it, the Windows zsh port does
> not — so it fell through to BSD `stat -f %z`, which GNU/MSYS stat rejects. And
> the binary was chosen first-one-found, `release/swift_tar` before
> `release/swift_tar.exe`; both exist on the Windows box because WSL builds the
> Linux ELF into the same directory, so it selected the ELF and would have
> recorded its sha256 as `platform=win`.
>
> The `git_commit` column then went stale twice more, exactly as this file's own
> note predicted: both win rows named commits a rebase had rewritten before they
> were pushed. Corrected in `f0ef58e`, with the mapping established by patch-id
> rather than by memory. `record_release.zsh --verify` (`0a8c006`) now fails when
> any cell names an unreachable commit, which is what stops this recurring —
> writing the limitation in a comment did not, three times.
>
> **2026-09-04 結案。** 已新增 `verifications/release_matrix.csv2` 與
> `record_release.zsh`（`ef97509`），表中現有四列：mac 兩列、win 兩列。`d868dc3` 讓出的
> 性質，其替代品已到位。
>
> 補上 win 兩列之前先修了兩個缺陷，其中第二個會產出一列假資料而非報錯（`33753a5`）：
> `zstat` 需要顯式 `zmodload zsh/stat`（macOS 會自動載入，Windows 的 zsh port 不會），
> 於是掉到 BSD 的 `stat -f %z`，而 GNU／MSYS 的 stat 不吃這個寫法；以及執行檔以「先找到
> 算哪個」挑選，順序把 `release/swift_tar` 排在 `.exe` 之前，而 Windows 這台兩個都有
> ——WSL 建的 Linux ELF 落在同一個目錄——因此挑中 ELF，會把它的 sha256 記成
> `platform=win`。
>
> 其後 `git_commit` 欄又失效了兩次，正如本檔自己的註記所預言：兩列 win 記下的 commit 都
> 在推送前被 rebase 改寫過。已於 `f0ef58e` 更正，對應關係以 patch-id 確立而非憑記憶。
> `record_release.zsh --verify`（`0a8c006`）現在會在任一格指向取不到的 commit 時失敗
> ——真正擋住重演的是它，而不是註解：註解已經寫過，同一件事仍發生了三次。

`d868dc3` deliberately changed what `swift_tar_version` means: no longer when a
binary was compiled, but when its recorded provenance last changed. The tradeoff
is sound and the reason is documented -- the old behaviour rewrote
`version-<plat>.txt` on every build, and `helper/build_swift_tar.zsh` refuses to
build while that file is dirty, so a test run (tests build) blocked the next
build four times in one day.

The rationale closes by saying identity was never a timestamp's job:
"release_matrix.csv records each shipped binary's sha256, and that is the
answer." No file by that name exists -- not in this repo, not in the parent
`lzfse2` tree, and not in any commit reachable from `--all`. The only two
occurrences of the string are the comment lines that cite it.

So the property that was given up has a documented replacement, and the
replacement is not there. Either it lives somewhere unshared (the Windows tree?)
and needs committing, or it needs writing, or the comment should stop pointing at
it.

Observed here, not reported by a test: `swift_tar.swift` changed in `ce48061` and
`1444fcd`; a rebuild on 2026-08-26 produced a binary reporting
`20260816-014809`, ten days older than the source it was built from. That is the
intended behaviour -- noting it as the concrete demonstration, not as a
complaint.

Both READMEs said `--version` "reports the local date and time captured when the
binary was compiled", which stopped being true at `d868dc3`. Corrected in the
same change as this entry.

`d868dc3` 刻意改變了 `swift_tar_version` 的語意：不再是「執行檔何時編譯」，而是「其記錄的
來源資訊何時改變」。這個取捨成立，理由也寫得清楚——舊行為每建置一次就改寫
`version-<平台>.txt`，而 `helper/build_swift_tar.zsh` 在該檔有未提交變更時會拒絕建置，
於是跑一次測試（測試會建置）就擋掉下一次建置，一天之內發生四次。

該段理由最後說，辨識執行檔本來就不是時間戳的工作：「release_matrix.csv 記的是各執行檔的
sha256，那才是答案。」但沒有這個檔案——本 repo 沒有，父層 `lzfse2` 樹沒有，`--all`
可達的任何 commit 也沒有。這個字串在整棵樹上只出現兩次，都在引用它的註解裡。

換言之，被讓出的性質有一個明載的替代品，而該替代品不存在。它要嘛在某處未共享（Windows
端？）而需要入版，要嘛需要被寫出來，要嘛該註解不應再指向它。

此項於此處觀察到，非測試回報：`swift_tar.swift` 在 `ce48061` 與 `1444fcd` 中改動過，而
2026-08-26 重新建置得到的執行檔回報 `20260816-014809`，比它的來源早了十天。**這正是預期
行為**——記下來是作為具體示範，不是抱怨。

兩份 README 原本寫著 `--version`「回報編譯 binary 時擷取的本機日期時間」，該敘述自
`d868dc3` 起不再為真，已於同一次變更中更正。

## ZIP 與 tar 兩條路徑對 macOS 檔名的正規化不一致 / The ZIP and tar paths disagree on macOS filename normalisation  ▸ ✅ 已修正 2026-09-06，以 patch + 重貼機制 / fixed via a patch and a re-apply mechanism

**2026-09-06 更新：已修正。** 走的是本條目下方三條路中的第一條——patch vendored 上游，
並同時建立重貼機制，因為沒有機制的 patch 會在下一次 `sync_all.zsh --update` 靜默消失。

```
磁碟   63 61 66 c3 a9      NFC
tar    63 61 66 c3 a9      NFC   ✅
zip    63 61 66 c3 a9      NFC   ✅  ← 修正前為 63 61 66 65 cc 81（NFD）
```

新增的東西，以及各自擋住什麼：

- `patch/libarchive/0001-no-apple-nfd-normalisation.patch` —— 停用 `archive_string.c`
  中兩處 Apple 專屬的 `SCONV_NORMALIZATION_D`。
- `patch/apply_patches.zsh` —— 重貼、`--check`、`--revert`。它分辨三種狀態，因為三種
  要人做的事完全不同：套得上／已套用／**兩者皆否**。第三種代表上游動了，可能是上游修
  好了（該刪 patch）或周邊變了（該重做 patch），腳本不猜也不 `--force`。
- `sync_all.zsh` 的後續步驟表新增第 0 步：升級後必須重貼。
- **`test_blind_findings.zsh` 新增三項斷言**（僅 macOS），逐位元組比對磁碟／tar／zip。

最後一項才是真正的安全網。`--check` 只在有人執行時擋得住；測試是例行跑的。而這個防護
必須存在的理由很具體：修正它的 patch 位於 vendored submodule 內，而
`sync_all.zsh --update` 會覆蓋工作區——那發生時**建置仍會成功、其他測試仍全數通過**，
只有這三項會察覺。

已實走驗證其鑑別力，不是只寫出來：拿掉 patch 重建後，
`normalisation: zip stores the same spelling as tar` **失敗**並指名兩串位元組
（`…636166c3a9…` 對 `…63616665cc81…`）；重貼後 148 項全過。

`apply_patches.zsh` 的五種狀態亦全部實走過，包含最重要的 stale 分支（以刻意改壞的
patch 觸發，確認它回報「需要人看」並以 1 結束）。

驗證：macOS 全套 148 + 78 + 35 + 14 + 7 + 8 全過，互通矩陣 PASS 13 / FAIL 0 / SKIP 0。

**這個 patch 是常設的，不當作暫時措施。** 若上游哪天自己移除了那段正規化，
`apply_patches.zsh` 會以「既套不上也反套不上」回報並以 1 結束，屆時再判斷刪除即可——
不需要有人記得去追蹤這件事。

The patch is treated as permanent rather than as a stopgap. If upstream ever removes that
normalisation, `apply_patches.zsh` reports the patch as neither applying nor reversing and
exits 1; nobody has to remember to watch for it.

Fixed by patching the vendored libarchive and building the re-apply mechanism at the same
time, because a patch without one disappears silently at the next submodule update. The
real safety net is the three byte-level assertions added to the test suite: `--check` only
helps when someone runs it, whereas the suite runs anyway, and when the patch goes missing
the build still succeeds and every other test still passes. Both were exercised against the
unpatched build to confirm they discriminate.

### 原始記錄（2026-09-06 修正前）/ Original record, before the fix

同一個檔案、同一支 swift_tar，換個格式就換一種檔名編碼：

```
磁碟上          63 61 66 c3 a9        caf + é(U+00E9)      NFC
tar  路徑       63 61 66 c3 a9        原樣保留             NFC ✅
zip  路徑       63 61 66 65 cc 81     e + 結合尖音符        NFD ❌
```

螢幕上兩者完全相同，`diff -r` 會判定為兩個不同的檔案——這正是它被發現的方式。

**成因已定位到行**：`libarchive/libarchive/archive_string.c:1271`，`#if defined(__APPLE__)`
之下的 `flag |= SCONV_NORMALIZATION_D`。該處註解寫著理由：「On Mac OS X, although its
filesystem layer automatically convert filenames to NFD...」

**那個前提已經過時。** HFS+ 確實會自動轉 NFD；APFS 不會。此處實測：先建
`caf\xc3\xa9.txt`（NFC）再建 `cafe\xcc\x81.txt`（NFD），磁碟上只剩**一個**檔案，名稱是
NFC 那一種——APFS 查找時對正規化不敏感、儲存時原樣保留。**libarchive 轉換了一個檔案
系統並未轉換的名稱。**

**這不是本次 libarchive 升級造成的。** 系統的 bsdtar 3.5.3（libarchive 3.7.4，升級前
就在機器上）從同一份來源產生的 ZIP **也是 NFD**。新舊版本行為相同。

### 為什麼這件事在 macOS 之外才會咬人

macOS 本機不會有感覺：APFS 兩種寫法都找得到同一個檔。但封存的用途是離開這台機器，而
**ext4 對正規化是敏感的**——這種 ZIP 解到 Linux 上，會得到一個與原始檔名不同的檔案。
逐位元組比對檔名的腳本也會判定不一致。

### 已排除的修法（都實測過，不是推論）

| 嘗試 | 結果 |
|---|---|
| bridge 內以 `archive_entry_set_pathname_utf8` 從 `pathname` 設回 | 仍 NFD |
| 停用 `archive_write_set_options(writer, "hdrcharset=UTF-8")` | 仍 NFD |
| 同上但改從 `archive_entry_sourcepath` 取值 | 仍 NFD |

第三項值得記下細節：`sourcepath` **是** NFC（實測 `caf\xc3\xa9`），`pathname` 在 entry
到達呼叫端時**已經**是 NFD。但即使從 sourcepath 重設，writer 在寫出時仍會再轉一次。

`SCONV_SET_OPT_NORMALIZATION_C` 這個能清掉 NFD 的選項是**內部 API**，只有 tar reader
用得到，公開介面搆不到。

**因此「在 bridge 端解決」這條路不存在。** 該方向是本 session 先前建議的，那個建議在提出
時沒有先確認可行性。

### 剩下的選項

1. **patch vendored libarchive**（`archive_string.c:1271` 一行）。問題不在改動本身，而在
   它會被下一次 `sync_all.zsh --update` 抹掉；要走這條，得先決定「vendored 上游是否開始
   帶 patch」以及重貼機制。那是政策決定，不該由一個檔名問題順手決定。
2. **上游修 libarchive**。前提確實過時，理據站得住，但時程不由我們控制。
3. **不修，記錄之**（目前狀態）。跨平台傳輸時，tar 路徑是忠實的那一條。

The two paths disagree: tar preserves the on-disk bytes (NFC), ZIP stores NFD, for the same
file. The cause is one line in the vendored libarchive under `#if defined(__APPLE__)`, whose
comment justifies it by HFS+ behaviour that APFS no longer has — measured here: APFS keeps
the NFC bytes it was given. It is not a regression from the libarchive bump; the system's
older bsdtar does the same. Three bridge-level fixes were tried and all three still produced
NFD, and the option that would clear the flag is internal to libarchive, so the
"fix it in the bridge" route proposed earlier does not exist. It bites off macOS: ext4 is
normalisation-sensitive, so such a ZIP extracted on Linux yields a differently named file.

## The ZIP backend stores its own output file / ZIP 後端會把自己的輸出檔收進封存  ▸ ✅ 已結案 2026-09-04 / closed

> **Closed 2026-09-04 (`f0ef58e`), after the fix for macOS turned out not to
> apply on Windows.** `a1b2f76` handled `ARCHIVE_FAILED` from
> `archive_write_header`, which is how libarchive reports "Can't add archive to
> itself". That report never arrives on Windows: measured at `a18e92e`,
> `-c --zip -f m.zip .` from inside the tree returned 0, wrote nothing to stderr,
> and listed `./m.zip` among the members. One shared source file, and macOS
> skipped-and-warned while Windows stored the archive inside itself in silence.
>
> The check no longer depends on libarchive noticing. `add_path` compares each
> entry against the archive being written **by identity, on every platform**:
> `st_dev`/`st_ino` on POSIX, `dwVolumeSerialNumber` with
> `nFileIndexHigh`/`Low` on Windows — the two pairs the tar path already uses in
> Swift. Running it everywhere rather than only where it was missing keeps one
> behaviour to reason about, and stops the platform that had no check becoming
> the platform whose check nothing exercises.
>
> Identity and not paths, verified rather than asserted: `-f m.zip` and
> `-f /abs/path/m2.zip` are both refused from inside the tree, which a string
> comparison against the operand would not have caught. Windows
> `test_blind_findings` went 135/2 → 137/0; Linux stayed 142/0, so intercepting
> before libarchive's own report changes nothing there.
>
> **2026-09-04 結案（`f0ef58e`）——而起因是「macOS 上的修正在 Windows 並不成立」。**
> `a1b2f76` 處理的是 `archive_write_header` 回傳的 `ARCHIVE_FAILED`，那是 libarchive
> 回報 "Can't add archive to itself" 的方式。但該回報在 Windows 上從不出現：於 `a18e92e`
> 實測，在樹內執行 `-c --zip -f m.zip .` 回傳 0、stderr 全空，而 `./m.zip` 就在成員清單
> 裡。同一份原始檔，macOS 是「跳過並警告」，Windows 是無聲收錄。
>
> 現在這個檢查不再指望 libarchive 察覺。`add_path` **在所有平台**都以**檔案身分**比對每個
> 成員與正在寫出的封存：POSIX 用 `st_dev`／`st_ino`，Windows 用 `dwVolumeSerialNumber`
> 加 `nFileIndexHigh`／`Low`——即 Swift 端 tar 路徑已在使用的那兩組值。在所有平台都執行
> 而非只補在缺的那一邊，好處是只需推理一種行為，也避免「原本沒有檢查的平台」變成「檢查
> 無人驗證的平台」。
>
> 比的是身分而非路徑，這一點是驗過的：`-f m.zip` 與 `-f /絕對路徑/m2.zip` 兩種寫法都會被
> 拒絕，而純比對運算元字串的作法接不住後者。Windows 的 `test_blind_findings` 由 135/2 變成
> 137/0；Linux 維持 142/0，可見在 libarchive 自己回報之前先攔下來，對該平台毫無影響。

**Update 2026-09-04 — no longer stored; now the whole archive is abandoned.**
Re-measured on macOS at `a18e92e`. libarchive detects the case itself and
`archive_write_header` returns `ARCHIVE_FAILED` with "Can't add archive to
itself". `libarchive_zip_bridge.c:129` tests `if (status < ARCHIVE_OK) goto
cleanup`, which treats that as fatal — so the walk stops at the archive file and
everything after it in walk order is silently absent from a file that was still
created.

```
swift_tar -c --zip -f o.zip .    # rc=1, o.zip is 158 bytes
swift_tar -t -f o.zip            # ./            <- src/ and src/a.txt are gone
bsdtar   -c -f o.zip --format zip .   # rc=0, warns, members: ./ ./src/ ./src/a.txt
swift_tar -c -f o.tar .               # rc=0, members: ./ src/ src/a.txt   (tar path is correct)
```

Same libarchive, opposite outcome: bsdtar treats `ARCHIVE_FAILED` on
`write_header` as "skip this entry, the archive is still usable" — which is what
libarchive documents it to mean — and carries on. The bridge conflates it with
`ARCHIVE_FATAL`.

Exit 1 means this is not silent, so it is not the old defect's shape. But the
loss is real and order-dependent: only members the walk reaches *before* the
archive file survive. `swift_tar -c --zip -f out.zip .` from inside the tree is
the ordinary invocation, and it now yields a truncated archive rather than a
self-including one.

Fix is in the bridge, not in Swift: separate `ARCHIVE_FAILED`/`ARCHIVE_WARN`
from `ARCHIVE_FATAL` at both `archive_write_header` sites, skip the entry, and
keep the warning visible. The identity comparison the original entry called for
is no longer needed — libarchive already does it.

**2026-09-04 更新 —— 不再收進封存，改為整個封存被放棄。** 於 `a18e92e` 在 macOS 重測。
libarchive 自己偵測得到這個情況，`archive_write_header` 回傳 `ARCHIVE_FAILED` 並附
"Can't add archive to itself"。`libarchive_zip_bridge.c:129` 的判斷是
`if (status < ARCHIVE_OK) goto cleanup`，把它當成致命錯誤，於是走訪停在該封存檔，
排在其後的成員全部不在一個「仍然被建立出來」的檔案裡。

同一套 libarchive、相反的結果：bsdtar 把 `write_header` 的 `ARCHIVE_FAILED` 解讀為
「略過這一項，封存仍然可用」——那正是 libarchive 文件所定義的語意——並繼續走完。bridge
把它與 `ARCHIVE_FATAL` 混為一談。

離開碼為 1，故此事並不沉默，形狀已與舊缺陷不同。但損失是真的，且與走訪順序相關：只有
在封存檔**之前**被走到的成員會留下。而在目錄內執行 `swift_tar -c --zip -f out.zip .`
正是最平常的用法，現在得到的是一個被截斷的封存，而非一個含有自身的封存。

修法在 bridge，不在 Swift：於兩處 `archive_write_header` 將
`ARCHIVE_FAILED`／`ARCHIVE_WARN` 與 `ARCHIVE_FATAL` 分開，略過該項並保留警告可見。
原條目所要求的身分比對已不需要——libarchive 本身已經做了。

---

以下為原始記錄（2026-08-18），其描述的行為已不復存在：
Original record (2026-08-18); the behaviour it describes no longer occurs:

Found while verifying the trailing-slash fix, not reported by any test agent.
`-c --zip -f out.zip .` from inside the directory being archived lists
`./out.zip` among the members. The tar path stopped doing this when the writer
learned to compare file identity against the archive being written; the ZIP path
never learned, because libarchive walks the tree itself and the comparison would
have to happen inside `libarchive_zip_bridge.c`.

```
swift_tar -c --zip -f o.zip .
swift_tar -t -f o.zip
# -> ./  ./o.zip  ./src/  ./src/a.txt      <- ./o.zip should not be there
```

Consequences are the same as they were on the tar side: a truncated snapshot of
the archive inside the archive, growing with it, and useless on extraction. GNU
tar refuses this outright ("archive cannot contain itself; not dumped"); bsdtar
stores it, as we do here.

Not fixed in the same change as the trailing slash, deliberately: that change was
a one-line normalisation in Swift with a documented reproduction, and this needs
an identity comparison inside the C bridge, where `archive_entry_pathname` is
relative to the walk root and the archive path is not. Two different problems
that happen to live near each other.

於驗證尾隨斜線修正時發現，並非任何測試 agent 回報。在被封存的目錄內執行
`-c --zip -f out.zip .`，`./out.zip` 會出現在成員清單中。tar 路徑在寫入端學會以檔案身分
與「正在寫出的封存」比對之後便不再如此；ZIP 路徑從未學會，因為走訪由 libarchive 自行
進行，該比對必須發生在 `libarchive_zip_bridge.c` 之內。

後果與當初 tar 端相同：封存內含一份截斷的自身快照，隨封存一起變大，解出時毫無用處。
GNU tar 直接拒絕（"archive cannot contain itself; not dumped"）；bsdtar 會存進去，與此處
現況相同。

刻意不與尾隨斜線一併修正：後者是 Swift 端一行正規化、且有明確的重現步驟，而此項需要在
C bridge 內做身分比對，該處的 `archive_entry_pathname` 相對於走訪根目錄，封存路徑則否。
兩個恰好相鄰的不同問題。

## macOS 上的 liblzma／liblz4／libzstd 改由 submodule 靜態建置 / macOS builds liblzma, liblz4 and libzstd statically from the submodules  ▸ ✅ 已處理 2026-09-17 / done

`b6d26c7` 以 submodule 內置 lz4 與 xz，與 zstd 並列，理由寫得很完整——但它只加了 pin。
沒有任何東西建置它們：`git submodule status` 顯示 xz 與 lz4 從未 init，而
`compile_tar.zsh` 仍以 `-L/opt/homebrew/lib -llz4 -llzma -lzstd` 連結。於是發行執行檔
裡的三個 codec 版本，等於這台機器上 `brew upgrade` 最後裝上的那一份。

這不是假設。2026-09-17 的 `5b47a84` 把 `xz_dylib_version` 由 14.3.0 改成 14.4.0，
而沒有任何 commit 要求更動 codec——homebrew 換掉了 liblzma，`version-mac.txt` 只是
忠實記錄了它。**一個發行產物的輸入不受版本控制**，唯一的痕跡是一次例行建置改寫了
provenance 檔。

`b6d26c7` vendored lz4 and xz as submodules alongside zstd and explained why at length,
but it added only the pins. Nothing built them and `compile_tar.zsh` went on linking
`/opt/homebrew`, so the codec versions inside a release binary were whatever `brew
upgrade` had last installed. Not hypothetical: `5b47a84` recorded xz moving 14.3.0 →
14.4.0 with no commit asking for a codec change.

現況（`build_codecs.zsh`）：三者以 cmake 從固定的 submodule 建成 `.a` 並靜態連結，
`version-mac.txt` 改記 gitlink 而非 dylib 版號與路徑。`otool -L release/swift_tar`
已無任何 `/opt/homebrew` 項目；`zlib` 與 `libbz2` 仍取自 SDK，動態連結。
README 的 `brew install lz4 xz zstd` 前置需求已移除。

### 兩件必須記著的事 / Two things this costs

**一、liblzma 的 CVE 修補不再由 `brew upgrade` 帶進來。** 靜態連結表示修補需要重跑
`build_codecs.zsh` 並重新發行執行檔。這是靜態化的代價，換到的是「版本是被 commit 過的
事實」。`sync_all.zsh` 會回報 xz 落後上游幾個 commit，那是目前唯一的提醒機制。

A liblzma CVE fix no longer arrives via `brew upgrade`; it needs this script re-run and
the binary re-released. `sync_all.zsh` reporting the pin as behind is the only prompt.

**二、macOS 版不再能解 v0.8 之前的舊 zstd frame。** `build_codecs.zsh` 採用
`ZSTD_LEGACY_SUPPORT=OFF`，與 `build_zstd-win.zsh` 一致；homebrew 的 libzstd 則是帶
legacy 支援的。因此這是 macOS 上的**行為縮減**：在此之前 macOS 版讀得到、Windows 版
讀不到的那些 frame，現在兩者都讀不到。

之所以選擇對齊而非保留：同一棵樹的一個平台讀得到、另一個拒收，比兩者都不支援一個
上游自 2016 年起就不再產生的格式更糟——而這個專案有一份 macOS↔Windows 互通矩陣，
不對稱會直接出現在那裡。若日後有人帶著真正的舊 frame 出現，把該旗標改回 `ON` 即可，
代價只是一次重建。

The macOS binary can no longer decode pre-v0.8 zstd frames: `ZSTD_LEGACY_SUPPORT=OFF`
now matches `build_zstd-win.zsh`, while homebrew's libzstd had it on. This is a
reduction on macOS, chosen because an archive one platform of this tree reads and
another rejects is worse than neither reading a format upstream stopped producing in
2016 — and this project ships a macOS↔Windows interop matrix where the asymmetry would
surface. Reversible by flipping the flag and rebuilding.

### 驗證 / Verified

- `otool -L release/swift_tar` 無 `/opt/homebrew` 項目
- xz／lz4／zstd 建立與解出往返皆通過（`test_swift_tar_rgb1.zsh`，各 codec 逐項）
- `.lzma`（alone decoder）與 `.lz`（lzip decoder）解出往返通過——這兩條路徑最容易在
  精簡 cmake 選項時被關掉，且因 `@_silgen_name` 在連結期解析，關掉不會有編譯錯誤
- 套件測試：`test_encrypt` 78、`test_blind_findings` 148、`test_rgb1` 35、
  `test_swift_tar_rgb1` 27、`test_no_lzfse` 14、`test_append_update` 9、
  `test_strip_components` 8、`test_sampler_args` 9，全數 0 失敗

## zsh port / zsh 移植版

### `:A` does not treat a drive-letter path as absolute / `:A` 不認磁碟機路徑為絕對路徑  ▸ ✅ 已修正(zsh port)

Re-tested 2026-08-16 after the port was patched: all three forms now resolve to
`/c/Windows`. The version string is still `5.9.999.3-test`, so do not use it to
tell the two builds apart — test the behaviour instead. Kept below because the
scripts that depend on `${0:A:h}` will meet the old build on any machine that
has not been updated.

2026-08-16 於 patch 後的移植版重測：三種形式現在都解析為 `/c/Windows`。版本字串
仍是 `5.9.999.3-test`，故不能用它區分新舊建置，要直接測行為。以下保留原始診斷，
因為依賴 `${0:A:h}` 的腳本在任何尚未更新的機器上仍會遇到舊行為。

Reproduced 2026-08-15 on the Windows zsh port (5.9.999.3-test):

```
cd /tmp
${:-C:/Windows}:A   ->  /tmp/C:/Windows     wrong
${:-C:\Windows}:A   ->  /tmp/C:\Windows     wrong
${:-/c/Windows}:A   ->  /c/Windows          correct
${:-/tmp}:A         ->  /tmp                correct
```

`cd` accepts all three forms, so the shell disagrees with itself about what
counts as absolute. This matters because `${0:A:h}` is the standard idiom for
"directory of this script" and at least six scripts here use it
(`verifications/bsdtar_compat.zsh:24`, `verifications/tgz_inflight_rss_win.zsh:29`,
`verifications/rgb1/mixed_size_delta.zsh:22`,
`verifications/rgb1/nv12_vs_rgb1_streaming.zsh:35`, and others). Invoked with a
relative path it is fine; invoked with a `C:/...` absolute path it silently
yields cwd + the drive path, and the script writes its output somewhere nobody
looks.

於 Windows zsh 移植版（5.9.999.3-test）重現如上。`cd` 三種形式全部接受，故該 shell
對「何謂絕對路徑」自相矛盾。其重要性在於 `${0:A:h}` 是取「本腳本所在目錄」的標準
寫法，本程式庫至少六支腳本在用。以相對路徑呼叫無事；以 `C:/...` 絕對路徑呼叫則會
靜默得到 cwd 加上磁碟路徑，腳本便把輸出寫到無人查看之處。

Fix belongs in the zsh port, not here. Reported to its maintainer.
修復屬於 zsh 移植版而非本程式庫，已回報給維護者。

## `swift_tar -test` 每跑一次就在暫存目錄留下一個 `swift_tar_selftest_<pid>` ▸ ✅ 已修正 2026-10-13 / `swift_tar -test` leaves a `swift_tar_selftest_<pid>` directory behind on every run

**現象**：`-test` 結束後，暫存目錄裡的 `swift_tar_selftest_<pid>` 還在（約 172 KB，含測試用的
封存檔與解開的目錄）。2026-10-13 清理磁碟時在 macOS 的暫存目錄數到 14 個；再跑一次 `-test`
（退出碼 0）之後變成 15 個。只佔空間，不影響測試結果：函式開頭會先刪一次同名目錄，所以 pid
重複時不會讀到舊資料。

**成因**：自我測試以 `defer { try? fm.removeItem(atPath: tmp) }` 登記清理，但函式以
`exit(allOK ? 0 : 1)` 結束。`exit()` 不會返回，`defer` 因此不執行。

**修正**：拿掉 `defer`，改在結尾的 `exit()` 之前明確刪除。另外讓 `-test` 多印一行
`[swift_tar -test] working directory: <路徑>`，測試才有確切的路徑可查。

**測試**：`test/test_blind_findings.zsh` 新增 2 項（`-test` 以 0 結束；它印出的工作目錄事後
不存在）。對「已印出路徑、但仍用 `defer`」的執行檔是 198／1，修正後 199／0。第一版測試是設定
`TMPDIR` 後列出內容，**它對未修正的執行檔也通過了**——macOS 上那個目錄不跟著 `TMPDIR` 走——
所以改成檢查印出的路徑。macOS 上 `test/` 20 支與 `--crypto-selftest` 全數以 0 結束，跑完後
暫存目錄裡沒有任何 `swift_tar_selftest_*`。

**沒有驗證的**：Linux 與 Windows。兩者走同一段程式碼，但修正後沒有在上面建置或執行。未偵測到
標準 tar 而提早以 0 結束的那條路徑不建立目錄，不受影響。

The self-test registered its clean-up with `defer` and then ended through `exit()`, which
never returns, so the directory stayed: fourteen had collected on macOS and one more run
made fifteen. Space only; results were unaffected. The directory is now removed just
before `exit()`, and `-test` prints the directory it works in so a test can check that
exact path. Two checks were added to `test_blind_findings.zsh`: 198/1 against a binary
that prints the path but still uses `defer`, 199/0 after the fix. A first version of the
check set `TMPDIR` and listed it, and passed against the defective binary, because on
macOS the directory does not follow `TMPDIR`. Verified on macOS only -- all 20 suites and
`--crypto-selftest` exit 0 and nothing is left behind; Linux and Windows share the code
and were not built or run after the fix.

## `--gzip` 的輸出在 macOS 與 Linux 之間不是逐位元組相同 ▸ ✅ 已修正 2026-10-13 / `--gzip` output was not byte-identical between macOS and Linux

**現象**：同一棵樹（claw-code，5,408 個檔案、1.4 GB）在 macOS 與 Linux VM 上各打包一次。擁有者
對齊之後，無 codec、zstd、LZFSE 三種輸出的 sha256 兩邊相同；`--gzip` 的大小相同
（491,971,910 bytes）、sha256 不同。

**成因**：gzip 成員檔頭在位移 9 有一個 OS 位元組，zlib 依**建置主機**填入：macOS 為 19（`0x13`）、
Linux 為 3、Windows 為 10。`gzipCompressMember` 每個分塊寫一個成員，所以每個成員都帶著這個差異。

**修正**：以 `deflateSetHeader` 把 OS 位元組在每個平台都設為 3（Unix）——這也是 libarchive 自己
的 gzip write filter 寫入的值。其餘檔頭欄位不變。**這會改變 macOS 與 Windows 上 `--gzip` 的輸出
位元組**（只有那一個位元組）；舊封存檔照常能讀。

**量測**（修正後，兩邊都從同一份語料解開，擁有者皆為 501:20，執行 `-c … -C src claw-code`）：

| 模式 | bytes | macOS 與 Linux 的 sha256 |
|---|---|---|
| 無 codec | 1,413,876,736 | 相同（`b069eb1d…`） |
| `--zstd --zstd-level 3` | 434,741,302 | 相同（`55435734…`） |
| `--gzip` | 491,971,910 | 相同（`02ef4c6a…`）；修正前 macOS 是 `99801311…` |
| `--other3-fast` | 482,735,230 | 相同（`3bcc2d98…`） |

macOS 上 `-n 4` 與預設執行緒數的輸出相同（修正前就量過，四種模式皆然）；VM 是 4 個 vCPU，macOS
是 10 核。修正後的 gzip 檔通過系統 `gzip -t`，解開後的 tar 與無 codec 的輸出 sha256 相同，解回的
目錄與來源逐檔相同。

**測試**：`test/test_blind_findings.zsh` 新增 1 項，檢查 `--gzip` 輸出位移 9 的位元組為 `03`。
macOS 上對修正前的執行檔是 199／1（得到 `13`），修正後 200／0。**在 Linux 上這項檢查修正前後都
通過**，因為那裡本來就是 3；它防的是 macOS 與 Windows。

**兩邊要相同，輸入也得相同——這不是缺陷，但量測時踩到了**：
- tar 檔頭記錄 uid 與 gid（不記使用者名稱）。VM 裡以 root 解開的樹是 0:0，macOS 上是 501:20，
  要 `chown` 對齊後才比得起來。
- 封存的若是一個剛建立的目錄（例如量測腳本的 `src/`），它的 mtime 是當下的時間，同一台機器跑
  兩次也會不同。

**沒有驗證的**：
- Windows。走同一段程式碼，OS 位元組應由 10 變為 3，但沒有建置或執行。
- ~~bzip2、xz、lz4、lzip 與 ZIP 的輸出沒有跨平台比對。~~ **同日補上**：bzip2、xz、lz4 兩邊
  相同；ZIP 不同，另立下一項；lzip 依使用者決定不比（它執行的是 PATH 上的 `lzip`）。
- ~~只比對了 `-c` 直接寫檔；`-u`、`--delete`、加密等路徑沒有比。~~ **同日補上**：`-r`、`-u`、
  `--delete` 每一步之後的封存檔兩邊相同；加密見下一項的表。
- 整套比對現在是 `verifications/cross_platform_bytes.zsh`，紀錄在
  `verifications/cross_platform_bytes.csv2` 與 `cross_platform_bytes_output.txt`。

The gzip member header has an OS byte at offset 9 that zlib fills in from the build host
(19 on macOS, 3 on Linux, 10 on Windows), so `--gzip` gave the same size and a different
file on each platform while tar, zstd and LZFSE output already matched. It is now set to
3 everywhere through `deflateSetHeader`, which is also what libarchive's gzip filter
writes; this changes one byte per member of `--gzip` output on macOS and Windows, and old
archives read as before. After the fix all four modes give the same sha256 on macOS and
in the Linux VM for a 1.4 GB tree, given the same ownership on both sides. One check was
added (199/1 before on macOS, 200/0 after); on Linux it passes either way. Not verified:
Windows, the other codecs and ZIP, and paths other than a plain `-c`.

## `--zip` 的成員順序跟著檔案系統走，同一棵樹在 macOS 與 Linux 得到不同的 ZIP ▸ ✅ 已修正 2026-10-14：預設排序，`--zip-unsorted` 取得檔案系統的順序 / `--zip` stored members in filesystem order, so one tree gave different ZIPs on macOS and Linux; it now sorts, and `--zip-unsorted` keeps the old order

**排序成為預設，`--zip-sorted` 改為 `--zip-unsorted`（2026-10-14，使用者的決定）**：記憶體已經
相同，所以不再需要讓使用者為固定順序另外加選項。`--zip`／`--zip64` 現在預設排序；
`--zip-unsorted` 取得檔案系統的順序（邊走邊寫）。`--zip-sorted` 這個選項只存在過一天、沒有
push 過，已移除而不是保留成別名——現在給它會得到「未知選項」。下面各段寫到 `--zip-sorted` 與
「預設」的地方，是當時的名稱：當時的 `--zip-sorted` 就是現在的預設，當時的預設就是現在的
`--zip-unsorted`。`cross_platform_bytes.zsh` 的 zip／zip64 兩項因此不再帶選項。

On 2026-10-14 sorting became the default and `--zip-sorted` was replaced by
`--zip-unsorted` (the user's decision; memory is the same either way). `--zip-sorted`
existed for one day and was never pushed, so it was removed, not kept as an alias. In the
paragraphs below, `--zip-sorted` is what the default now does and "the default" is what
`--zip-unsorted` now does.

**`--zip-sorted` 的記憶體已降到與預設相當（2026-10-13 深夜，下方三個想法中的 1 與 2 一起做，
3 依使用者決定不做）**：

- **做法**：`add_sorted_tree` 一次只對一個目錄開啟 libarchive 的走訪——寫出目錄自己的項目、
  讀出它的名稱、關閉 reader、排序、逐一處理，遇到目錄就遞迴。每個名稱只留路徑（想法 1）；
  一般檔案與目錄在輪到時才依路徑重新讀取，其他種類（symlink、裝置）保留列出時的項目。列目錄
  仍由 libarchive 做，所以沒有自己寫 readdir，Windows 也不必自己列目錄。
- **改成逐目錄之後要自己補的兩件事**：
  - **`-h` 的迴圈**：libarchive 靠自己的堆疊比對祖先目錄的身分，而逐目錄開啟使那個堆疊只有
    一層。第一版沒有補，`ln -s . loop` 加 `-h` 會一路繞到 `Can't stat` 並以 1 結束（舊版以 0
    結束）。現在走訪自己帶著祖先的 dev／ino。規則與 libarchive 相同：正在列出的目錄本身不算
    祖先，所以指向它的連結會被跟進去一次。我原先以為 libarchive 對樹的頂端記的是 0／0，
    比對輸出後發現不是，已改正。
  - **file descriptor**：往下走之前先關閉 reader，同時只開一個目錄。
- **輸出沒有變**：claw-code 的 `--zip --zip-sorted`、`--zip64 --zip-sorted`、加 `-h` 三種，
  以及一百萬個項目的樹，新舊執行檔的 sha256 都相同。另以 20 個邊界情況逐一比對新舊執行檔
  （symlink、迴圈、`-h`、結尾斜線、`.`、多個引數、`--exclude`、封存在樹內、不可讀的目錄）：
  17 個完全相同；3 個只有 stderr 或失敗時的殘餘輸出不同——`--exclude -v` 的「略過」訊息現在
  穿插在成員之間而不是全部印在最前面，以及遇到不可讀的目錄時兩者都以 1 結束，但新版在出錯前
  已經寫出一部分（與預設模式相同）。
- **實測**（M4，`-c --zip -f -`，最大常駐記憶體）：

  | 樹 | 項目數 | 預設 | 舊的 `--zip-sorted` | 新的 `--zip-sorted` |
  |---|---|---|---|---|
  | claw-code（真實內容） | 5,855 | 8.1 MB | 19.5 MB | 9.5 MB |
  | claw-code 的目錄結構 × 171，檔案清空 | 1,001,206 | 173.5 MB | 1,822.8 MB | 175.2 MB |

  一百萬個項目的時間：預設 19.7 秒、舊的 34.5 秒、新的 21.8 秒（再跑一次 22.1 秒）。真實內容
  的 claw-code 三者都在 29.7–30.7 秒，沒有量得到的差別。剩下那 175 MB 不是走訪用的，預設模式
  也有。
- **測試**：新增 `test/test_zip_sorted.zsh`（53 個斷言）：巢狀順序、兩個引數、`--exclude`、
  記憶體（30,151 個成員，`--zip-sorted` 的最大值必須低於預設的兩倍）、`-h` 與指回上層的連結、
  只給 40 個 file descriptor 走 120 層。**舊的 `--zip-sorted` 執行檔在記憶體兩項失敗**
  （55,088 對 9,664）；**把迴圈偵測拿掉後建出的執行檔在 `-h` 的 18 項失敗**。file descriptor
  那一項沒有做過對應的破壞測試。
- **整輪驗證**：macOS 21 個腳本加 `--crypto-selftest`、`-test` 全部以 0 結束，建置 0 警告；
  Linux VM（lld、0 警告）21 個腳本加兩個自測都是 `TEST_RC=0`、`FAULTS=0`，
  `test_zip_sorted` 53／0、`test_zip_fidelity` 37／0。`cross_platform_bytes.zsh compare mac
  linux` 以 0 結束，兩個平台上每一項的 sha256 都與改動前那一輪相同（兩個隨機的 encrypt 項目
  除外），zip 仍是 `7ba62a87…`、zip64 仍是 `dd3bee3f…`。
- **與舊版不同、已知的地方**：路徑超過 `PATH_MAX` 的目錄，libarchive 的單次走訪是用 fchdir
  走下去的，逐目錄開啟則是用完整路徑，所以會開不了。那種深度的一般檔案本來就讀不到（開檔用的
  是完整路徑），所以只影響目錄與連結本身。沒有為它寫測試。
- **Windows 沒有建置也沒有測試**：這次加了 Windows 專用的程式碼（寬字元路徑的保存、
  `archive_read_disk_open_w`、以寬字元路徑重建項目），全部沒有編譯過。

**前一個狀態（2026-10-13 晚，取代下方「修正」一節所說的預設行為）**：`d0aa97b` 讓排序成為
預設。量過記憶體之後，使用者決定兩種都留、以省記憶體的那個為預設：

- **預設**：與 `d0aa97b` 之前相同，走訪交出一個項目就寫一個，順序跟著檔案系統。不印警告
  （使用者的決定），只在 `--help` 與 README 說明。
- **`--zip-sorted`**：`d0aa97b` 的行為——先收集、排序、再寫出。只能搭配 `-c` 與 `--zip`／
  `--zip64`，用在其他地方會以 1 結束。

以新的執行檔確認：不加選項時，輸出與 `d0aa97b` 之前的執行檔逐位元組相同；加 `--zip-sorted`
時，與 `d0aa97b` 的執行檔逐位元組相同（claw-code，經 `-f -` 取 sha256）。

**記憶體實測**（M4，`-c --zip -f -`，`/usr/bin/time -l` 的最大常駐記憶體；「修正前」是
`d0aa97b` 之前的執行檔，「排序」是 `d0aa97b`）：

| 樹 | 項目數 | 修正前 | 排序 | 每個項目多出 |
|---|---|---|---|---|
| claw-code × 1 | 5,857 | 8.8 MB | 19.3 MB | 1.79 KB |
| claw-code × 4 | 23,425 | 12.3 MB | 54.6 MB | 1.80 KB |
| claw-code × 16 | 93,697 | 23.0 MB | 184.1 MB | 1.72 KB |
| claw-code 的目錄結構 × 171，檔案內容清空 | 1,001,377 | 184.7 MB | 1,789.3 MB | 1.60 KB |

- 前三列是真實內容（APFS clone 出來的複本，不佔額外空間）。最後一列只保留 claw-code 的目錄
  與檔名、檔案是空的，因為一百萬個真實檔案要讀 240 GB；每個項目佔的記憶體取決於路徑而非內容。
- 成長是線性的，先前「一百萬個檔案約 1.8 GB」的推算成立（實測 1.79 GB；同一個命令再跑一次
  是 1.50 GB，當時這台機器的 swap 已用掉約 7 GB，常駐記憶體會被壓低）。
- **記憶體只累積到單一個命令列引數為止**：每個引數各自走訪、排序、寫出、釋放。要量到上面的
  數字，那 16 份與 171 份必須放在同一個上層目錄下，以一個引數傳入。
- **時間**：真實內容時沒有量得到的差別（× 1：28.2 對 28.9 秒；× 4：116.4 對 115.9 秒）。
  空檔案時排序版較慢——一百萬個項目 18.4 秒對 32.5 秒，每個項目多約 14 微秒，來自第二次
  stat 與排序。× 16 那一列的時間（531.7 對 466.0 秒）不能引用：兩次之間機器上有其他工作。

**這次改動的驗證**：
- `test/test_zip_fidelity.zsh` 37／0（macOS 與 Linux VM）。順序與「變大的檔案」兩組改為加
  `--zip-sorted`；新增「不加選項時成員集合相同」與「`--zip-sorted` 用在非 ZIP 或 `-t` 時以 1
  結束、不寫出檔案」。
- 整輪測試：macOS 與 Linux VM（lld、0 警告）都是 20 個腳本加 `--crypto-selftest`、`-test`
  全部以 0 結束，`FAULTS=0`。
- `cross_platform_bytes.zsh` 的 zip／zip64 兩項改為加 `--zip-sorted`；`compare mac linux`
  以 0 結束，兩邊仍是 `7ba62a87…` 與 `dd3bee3f…`。不加選項的預設輸出**沒有**列入跨平台
  比對，因為它本來就會不同。
- 一個方法上的坑：這一輪 macOS 的語料放在 `/private/tmp` 底下而不是 RAM disk，解出的檔案
  群組是 0 而不是 20（BSD 會沿用上層目錄的群組），於是連純 tar 的 sha 都與上一輪不同。把群組
  改回 20 後 21 項與上一輪逐項相同。輸入不同，不是程式的問題。
- Windows 沒有建置也沒有測試。

**之後可以怎麼降低 `--zip-sorted` 的記憶體**（寫下時都還沒做；1 與 2 已於當晚深夜完成，見本項開頭，3 不做）：
1. **只留路徑，不留整個項目。** 走訪時只記下每個項目的路徑（claw-code 平均 95 bytes）與
   類型，排序後再逐一重新 stat 建出項目。估計每個項目約 0.1–0.15 KB，一百萬個約 150 MB。
   代價是 Windows 上要另外保存寬字元路徑，那一段沒辦法在這台機器上測。
2. **一次只排一個目錄。** 自己遞迴：讀一個目錄、排序它的名稱、逐一處理，遇到子目錄就往下。
   記憶體只與最大的單一目錄及深度有關，與預設模式相當，那時排序就可以當預設。代價是不再使用
   libarchive 的走訪，`-h` 的迴圈偵測要自己做（比對祖先目錄的檔案身分），Windows 的路徑轉換
   也要自己處理。這是改動最大、效果也最好的一個。
3. **把項目清單放到暫存檔。** 記憶體固定，但多了磁碟 I/O 與清理暫存檔的責任，不建議。

**修正**（發現當天）：`add_path` 先走訪、把項目收起來，排序之後才寫出。順序與 tar 路徑相同：
每個目錄內的名稱排序，目錄先於其內容。排序以路徑元件為單位——直接比較整條路徑會把
`d.x/f` 排到 `d/f` 之前，因為 `.` 小於 `/`。走訪本身沒有改，所以 `--exclude`、`-h`、
「不把封存收進自己」這幾條規則走的仍是原來的程式。

**修正帶來的一個新問題，以及它的處理**：排序意味著所有成員都先 stat 過、才開始寫第一個，
所以一個檔案的大小在輪到它之前很久就記下了。之後變大的檔案會超出自己標頭裡的大小，
libarchive 不收超過的部分，整次執行以 1 結束。修正前這段時間只有幾微秒。現在的做法是輪到
一般檔案時重新 stat 一次（`archive_read_disk_entry_from_file`，另開一個不讀 xattr／ACL 的
handle）。測試把 `-v` 導向一個還沒人讀的 FIFO，讓寫出端停在走訪與最後一個成員之間，再把那個
檔案加長。**把重新 stat 那一行拿掉後建出的執行檔，這項測試 4 個斷言全部失敗**（`-c` 以 1
結束）；放回去後通過。

**驗證**：
- `test/test_zip_fidelity.zsh` 新增 9 個斷言（順序 5、變大的檔案 4）。未修正的執行檔在順序那
  兩項失敗；修正後 macOS 與 Linux VM 都是 29／0。
- 整輪測試：macOS 20 個腳本加 `--crypto-selftest` 與 `-test` 都以 0 結束；Linux VM（lld、
  0 警告）亦然，`FAULTS=0`。`test_patch_drop.zsh` 在 macOS 上要以 `zsh` 執行——它在 git 裡
  的模式是 100644，直接執行得到 126，這與本項無關，也沒有動它。
- 重跑 `cross_platform_bytes.zsh`：`--zip` 兩邊都是 `7ba62a87…`，`--zip64` 都是
  `dd3bee3f…`，`compare mac linux` 以 **0** 結束。下面「是推論，還沒有驗證」那一句，現在
  量過了。
- `-h` 加上指向自己的 symlink（`ln -s . loop`）：修正前後成員數都是 123，`loop/loop` 都只
  出現一次。

**成本**（M4，RAM disk，claw-code，新舊執行檔交錯各跑 5 次；當時 load average 約 2.7）：

| | 修正前 | 修正後 |
|---|---|---|
| `-c --zip` 耗時，5 次的最小值 | 28.57 秒 | 28.60 秒 |
| 5 次的範圍 | 28.57–29.19 秒 | 28.60–28.75 秒 |
| 最大常駐記憶體 | 約 8.2 MB | 約 18.6 MB |

時間沒有量得到的差別。記憶體多出約 10.4 MB，除以 5,855 個項目是每個項目約 1.8 KB——整棵樹的
項目要留到寫完為止。**一百萬個檔案會是約 1.8 GB，這是推算，沒有量過。**（當晚已量，1.79 GB，見本項開頭的表格。） tar 路徑不是這樣，
它是邊走邊寫。

**沒有驗證的**：Windows 沒有建置也沒有測試。這次沒有加任何 Windows 專用的程式碼，但排序用的
名稱在 Windows 上來自 `archive_entry_pathname_utf8`，那條路徑沒有跑過。

**現象**（以下為修正前的紀錄）：`verifications/cross_platform_bytes.zsh` 以同一份語料（claw-code，5,408 個檔案）在
macOS 與 Linux VM 各打包一次。`--zip` 與 `--zip64` 兩邊**大小相同**（494,240,952 與
494,284,292 bytes）、sha256 不同。其餘 21 項都符合預期，所以 `compare` 目前以 1 結束。

**成因**：ZIP 後端（`libarchive_zip_bridge.c` 的 `add_path`）以 libarchive 的
`archive_read_disk` 走訪目錄，成員順序就是 readdir 給的順序。tar 這一邊則是自己走訪，並對每
一層的子項目 `sorted()`。同一個目錄的實測：

```
macOS（APFS）                            Linux（tmpfs）
claw-code/tests/                         claw-code/tests/
claw-code/tests/test_porting_workspace.py   claw-code/tests/test_security_scope.py
claw-code/tests/test_roadmap_helpers.py     claw-code/tests/test_roadmap_helpers.py
claw-code/tests/test_security_scope.py      claw-code/tests/test_pre_push_hook_contract.py
claw-code/tests/__init__.py                 claw-code/tests/test_porting_workspace.py
claw-code/tests/test_pre_push_hook_contract.py   claw-code/tests/__init__.py
```

成員集合相同，順序不同；兩邊都不是排序過的。

**影響**：兩邊的 ZIP 都正確，都通過 `unzip -t`，解出的內容相同。受影響的是「同一份輸入得到同
一個檔案」這個性質——換一個檔案系統就可能換一個順序，所以它不只是跨平台的問題。

**另一個會讓 ZIP 不同的輸入：時區。** ZIP 檔頭的時間是本地時間（格式如此）。macOS 這台是
UTC+8、guest 是 UTC，不設 `TZ` 時檔頭時間欄差 8 小時。比對腳本因此一律設 `TZ=UTC`。設了之後，
兩邊第一個成員（目錄項）的 96 bytes 完全相同；之後就因為順序不同而無從逐位元組對照。
**「順序修好之後兩邊就會相同」是推論，還沒有驗證。**

**當時列的「尚未做」**（三項都已完成，見上方；採用的是「在 bridge 內先收集再排序」）：
- 修正。讓 ZIP 後端依排序過的順序加入成員——由 Swift 端展開樹再逐一交給 bridge，或在 bridge
  內先收集再排序。兩種都會動到 `--exclude`、`-h`、硬連結與目錄 mtime 那幾條既有的路徑，修的
  時候要連同 `test_zip_fidelity.zsh` 一起看。**修正會改變 `--zip` 在每個平台上的成員順序。**
- 一項會對未修正執行檔失敗的測試。單一平台上要重現，需要一個 readdir 順序不是字典序的目錄；
  上面那個 `tests/` 在 APFS 與 tmpfs 上都是。
- 修好後重跑 `cross_platform_bytes.zsh`，`compare` 應以 0 結束。

**同一輪比對的其餘結果**（macOS 對 Linux VM，`verifications/cross_platform_bytes_output.txt`）：

| 項目 | 結果 |
|---|---|
| 無 codec、zstd、gzip、LZFSE、bzip2、xz、lz4（整份語料） | 7 項皆相同 |
| `--zip`、`--zip64` | 當時**不同**（本項）；修正後相同 |
| 純 tar 的 `-c`、`-r`、`-u`、`--delete`，每一步之後的封存檔 | 4 項皆相同 |
| `-u` 與 `--delete` 之後的 `-t` 清單 | 相同 |
| `--encrypt` 的密文 | 每次都不同，同一台機器跑兩次亦然——salt 與 nonce 是隨機的，設計如此 |
| 解密後的內容（純 tar 與 zstd 各一） | 與未加密的輸出相同，兩個平台皆然 |
| 另一個平台加密的檔案 | 兩個方向都解得開，解出的目錄與來源相同 |

**沒有比的**：`--lzip`（依使用者決定；它執行 PATH 上的 `lzip`，位元組屬於那支程式）、Windows、
`--other3-optimal` 與其餘 LZFSE 模式、非預設的壓縮等級、RGB1。

Later the same night, `--zip-sorted` stopped holding the tree (ideas 1 and 2 together; 3
was ruled out by the user). `add_sorted_tree` opens libarchive's walk on one directory at a
time, keeps only each name's path, sorts, and reads a regular file or directory again from
its path at its turn. Two things libarchive did from its own stack had to be carried by
the walk: the -h check for links that lead back to a directory above (compared by dev/ino,
the directory being listed not counted, as in libarchive), and closing the reader before
going down so one directory is open at a time. Output is byte-identical to the previous
sorted mode on claw-code and on a 1,001,206-entry tree; peak memory there is 175 MB against
173 MB for the default and 1,823 MB before, and 21.8 s against 19.7 s and 34.5 s.
`test/test_zip_sorted.zsh` (53 checks) fails on the previous binary (memory) and on a build
without the link check (18 checks). Known difference: a directory whose path exceeds
PATH_MAX can no longer be opened. The Windows-only code added here was never compiled.

Status as of the evening of 2026-10-13, which supersedes the default described in the
next paragraph: after memory was measured the user chose to keep both behaviours with the
low-memory one as the default. Without an option the backend streams as it did before
`d0aa97b` (byte-identical to that binary) and members follow the filesystem; no warning
is printed, by the user's decision. `--zip-sorted` gives `d0aa97b`'s behaviour and is
refused anywhere but `-c` with `--zip`/`--zip64`. Measured peak memory, before against
sorted: 8.8 against 19.3 MB at 5,857 entries, 23.0 against 184.1 MB at 93,697, and 184.7
against 1,789.3 MB at 1,001,377 (claw-code's directory structure 171 times with empty
files) -- linear, 1.6 to 1.8 KB per entry, and only up to one command-line argument at a
time. Ways to lower it, none done: keep paths instead of whole entries (roughly a tenth),
or sort one directory at a time with our own recursion (as low as the default, but it
replaces libarchive's walk).

Fixed the day it was found: `add_path` now collects the entries during the walk, sorts
them the way the tar path orders members (names sorted within a directory, a directory
before its contents, compared by path component) and writes afterwards. Because every
member is now listed before the first is written, a regular file is stat'ed again when its
turn comes; without that a file that grew in between does not fit its header and the run
exits 1, which a test demonstrates against a binary built with that line removed. Both
platforms now give `7ba62a87…` for `--zip` and `dd3bee3f…` for `--zip64`, and `compare`
exits 0. Time is unchanged (28.57 s before, 28.60 s after, minimum of five); peak memory
rose from about 8.2 MB to 18.6 MB, about 1.8 KB per entry held until it is written, so a
million files would be roughly 1.8 GB -- an extrapolation, not a measurement. Windows was
neither built nor tested. What follows is the record from before the fix.

The ZIP backend walks directories through libarchive's `archive_read_disk`, so members
come out in readdir order; the tar side walks the tree itself and sorts each level. One
corpus therefore gives ZIPs of the same size and different content on macOS (APFS) and
Linux (tmpfs): same member set, different order, sorted on neither. Both archives are
valid. ZIP headers also hold local time, so the comparison sets TZ=UTC; with that, the
first member's 96 bytes match, and that the whole file would match once the order is
fixed is an inference, not a measurement. Not yet done: the fix (which will change member
order on every platform), a test that fails against the unfixed binary, and a rerun in
which `compare` exits 0. Everything else in the same round behaved as expected: seven
codecs identical, `-r`/`-u`/`--delete` identical at every step, ciphertext different on
every run by design, and decryption giving back the unencrypted bytes in both directions.
Not compared: `--lzip` by the user's decision, Windows, the other LZFSE modes,
non-default levels, RGB1.

## `-c --zip` 只用一個執行緒壓縮 ▸ ✅ 已修正 2026-10-14：成員由 `-n` 個執行緒壓縮，位元組不變 / `-c --zip` compressed on one thread; members are now compressed on `-n` threads with the bytes unchanged

**原本**：ZIP 後端經由 libarchive 寫出，而 libarchive 的 ZIP 寫出端是在寫出每個成員時才
deflate，只用一個執行緒。claw-code（1.3 GB，5,408 個檔案）在 M4 上要 30 秒左右，其中走訪加
stat 只有 0.04 秒，其餘幾乎全是壓縮。使用者先問過能不能平行走訪，看到這個比例後決定只做平行
壓縮，不做平行走訪。

**做法**：ZIP 的每個成員各是一條獨立的 deflate 串流。走訪把每個項目交給一條管線
（`libarchive_zip_bridge.c` 的 `zip_pipeline`）：一般檔案由工作執行緒讀取並 deflate 到記憶體，
呼叫端的執行緒依交付的順序寫出，只在下一個還沒完成時等待。寫出時經由
`patch/libarchive/0003-zip-write-deflated.patch` 新增的 `archive_write_zip_data_deflated`
把壓好的串流原樣放進去。工作執行緒用同一份 zlib、同樣的參數，所以位元組與單一執行緒相同。

- **上限**：最多留住 256 個成員、256 MiB 尚未寫出的檔案資料。大於 64 MiB 的檔案不交給工作
  執行緒，輪到時由寫出的執行緒照原本的方式壓縮，這樣不必把它壓縮後的樣子留在記憶體。
- **`-n`**：同時壓縮的成員數，預設為核心數。`-n 1` 走的就是原本的路徑。
- **工作目錄**：工作執行緒以 `openat` 相對於 `-C` 之後的目錄開檔，不依賴行程的工作目錄——
  libarchive 的走訪可能同時在另一個執行緒上改變它。
- **檔案大小**：標頭記的是工作執行緒實際讀到的位元組數，所以列出之後大小變了的檔案仍然存得
  進去（單一執行緒的路徑上，變大的檔案會讓執行以 1 結束）。

**實測**（M4，10 核，claw-code，`-c --zip -f -`，各跑一次）：

| `-n` | 耗時 | CPU 時間（user） | 最大常駐記憶體 |
|---|---|---|---|
| 1 | 31.5 秒 | 29.3 秒 | 8 MB |
| 2 | 16.2 秒 | 30.0 秒 | 95 MB |
| 4 | 9.5 秒 | 29.7 秒 | 124 MB |
| 8 | 7.9 秒 | 36.1 秒 | 172 MB |
| 10（預設） | 7.5 秒 | 36.3 秒 | 184 MB |
| 16 | 7.7 秒 | 35.9 秒 | 211 MB |

六種的 sha256 全部相同，也與加入平行壓縮之前的執行檔相同。Linux VM（4 vCPU）：`-n 1` 29.3 秒、
`-n 2` 14.9 秒、`-n 4` 9.9 秒，三者 sha256 相同。8 個執行緒之後不再變快：這台機器是 4 個效能
核心加 6 個效率核心，而且最大的幾個檔案（40–57 MB）各自只能由一個執行緒壓。**同一個檔案之內
沒有平行**——那會改變位元組。

**過程中找到的兩個問題**：

1. **連續超過 256 個沒有資料的成員之後，下一個檔案被重複壓縮。** 空檔案與目錄一交付就算完成，
   不會喚醒工作執行緒；工作執行緒醒來時從很久以前的編號開始找，而那些編號在環裡的位置已經被
   重用，於是同一個檔案的位置每轉到一次就被壓一次。一個 27 bytes 的檔案被存成 135 bytes
   （五次），CRC 也是對那 135 bytes 算的，所以 **`unzip -t` 回報沒有錯誤**。我自己寫的位元組
   比對沒有抓到它（那棵樹沒有這種形狀），是 `test_zip_fidelity.zsh` 既有的「變大的檔案」那一項
   碰巧踩到。修正：工作執行緒不看編號小於「最舊的未寫出成員」的位置。`test_zip_parallel.zsh`
   加了 700 個空檔案排在最前面的目錄；有 bug 的建置在這棵樹上 15 項失敗（以 134 結束）。
2. **patch 0003 在 Linux guest 套不上。** guest 的 `patch` 是 busybox 版；`apply_patches.zsh`
   帶 `-N`，而 busybox 在 `-N` 之下，只要插入點之後的那一行與被插入的任何一行相同，就把該 hunk
   當成已套用過。0003 起初把一個「定義以單獨一行 `int` 開頭」的函式放在另一個同樣開頭的函式
   之前。macOS 上套得上（Apple 的 patch），所以 macOS 整輪全過，guest 回報 `Hunk 2 FAILED`、
   建置以 1 結束。修正：把函式移到 `static int` 之前。`test_patch_drop.zsh` 加了一項直接從 patch
   文字判斷這種形狀的檢查，在 macOS 上就抓得到（拿舊版的 0003 試過，會失敗）。同一支測試原本
   假設最後一份 patch 一定有移除的行，0003 只增不減，一併改成取「最後一份有移除行的 patch」。

**測試**：新增 `test/test_zip_parallel.zsh`（macOS 70 項；Linux guest 以 root 執行，讀不到的
檔案那一組略過，66 項）：

- `-n 1`、`2`、`4`、`16` 與加 `-C` 的 `-n 8`，在兩種成員順序、`--zip` 與 `--zip64` 下位元組相同；
- 以 swift_tar 解回後內容相同、成員數相同；系統的 `unzip -t` 接受；
- `-v` 的清單逐行相同；讀不到的檔案以 1 結束且訊息與 `-n 1` 相同；
- **執行緒真的有用到**：`-n 1` 的 CPU 時間約為經過時間的 100%，`-n 4` 在 macOS 是 376%、在
  guest 是 386%。把建置的 `-DSWIFT_TAR_ZIP_PARALLEL` 拿掉後，只有這一項失敗（100%），其餘
  全過——所以只有它分得出「悄悄退回單一執行緒」的建置。這一項第一次在 guest 被略過：guest 沒有
  `getconf`，測試把核心數當成 1；改為再試 `nproc` 之後才真的執行。

另外以一棵 2,262 個項目的混合樹（空檔案、小檔、大小不一的檔案、1,000 個空檔案的目錄）跑了
84 次（`-n` 2 到 40、兩種順序、各 6 輪），全部與 `-n 1` 相同。這個壓力測試沒有收進測試腳本。

**整輪驗證**：macOS 22 個腳本加 `--crypto-selftest`、`-test` 全部以 0 結束，建置 0 警告。
Linux VM（lld、0 警告）22 個腳本加兩個自測都是 `TEST_RC=0`、`FAULTS=0`。
`cross_platform_bytes.zsh compare mac linux` 以 0 結束；zip 仍是 `7ba62a87…`、zip64 仍是
`dd3bee3f…`，這次兩邊都是預設選項（排序、以核心數的執行緒壓縮）。

**沒有驗證、或已知的限制**：

- **Windows 沒有建置也沒有測試。** 多執行緒路徑在 Windows 不啟用（`#if` 排除），`-c --zip` 維持
  單一執行緒；但 patch 0003 仍會套用到 Windows 建置的 libarchive，那一段沒有在 Windows 編譯過。
- ~~**連結 sysroot 共享 libarchive 的 Linux 建置**不帶 `SWIFT_TAR_ZIP_PARALLEL`，維持單一執行緒；
  建置時的提示已加上這一句。這種建置沒有實際建過。~~ **2026-10-14 移除了這種建置**：
  `compile_tar-linux.zsh` 一律由 `libarchive/` 建出 libarchive，與 macOS 相同；缺 cmake 或原始碼
  時停止，`LIBARCHIVE_STATIC=0` 會被拒絕。`test/test_linux_libarchive_source.zsh` 釘住這一點。
- **工作執行緒開檔失敗、讀取失敗、記憶體不足**這三條錯誤路徑沒有測試涵蓋：讀不到的檔案在走訪
  階段就被 libarchive 擋下，到不了工作執行緒。
- **記憶體變多**：預設從 8 MB 變成 184 MB（claw-code）。上限由 256 MiB 的視窗決定，內容壓不動時
  會接近它。要回到原本的用量可以加 `-n 1`。
- **macOS 完整重建 libarchive 時有一個上游的警告**（`archive_write_disk_posix.c:1584`，
  `-Wpointer-sign`），不是這次的程式碼；平常的增量建置不會重編那個檔案，所以看不到。guest 的
  完整建置是 0 警告。
- `--help` 的 `-n` 寫「預設 2×核心數」，程式實際是核心數。這是既有的不一致，沒有動。

The ZIP backend compressed on one thread because libarchive's ZIP writer deflates each
member as it writes it. Members are now handed to a pipeline in `libarchive_zip_bridge.c`:
worker threads read and deflate regular files into memory, and the calling thread writes
them in order through `archive_write_zip_data_deflated`, added by
`patch/libarchive/0003`. Same zlib, same settings, so the bytes are those of one thread:
the sha256 is identical for `-n 1` through `16` and to the binary from before the change.
claw-code on an M4 goes from 31.5 s (`-n 1`) to 7.5 s (`-n 10`, the default), with peak
memory rising from 8 MB to 184 MB; in the 4-vCPU Linux guest, 29.3 s to 9.9 s. There is no
parallelism inside one file. The window holds at most 256 members and 256 MiB of pending
file data; files over 64 MiB are compressed by the writing thread.

Two defects turned up on the way. A file following more than 256 dataless members was
compressed once per turn of the ring (27 bytes stored as 135, with a CRC over the 135, so
`unzip -t` passed); an existing test caught it, not the new one, which now has that shape.
And patch 0003 did not apply in the Linux guest: busybox `patch -N` takes a hunk for
already applied when the line after an insertion equals an inserted line, and a function
starting with a lone `int` sat before another such line. The function was moved, and
`test_patch_drop.zsh` now reads that shape from the patch text.

Not verified: Windows (the threaded path is compiled out there, but patch 0003 still
applies to its libarchive and was never compiled on Windows); the workers' open, read and
out-of-memory error paths. A Linux build against a shared system libarchive (one thread,
never built) was on this list; that kind of build was removed on 2026-10-14, and
`compile_tar-linux.zsh` now always builds libarchive from `libarchive/`, as on macOS.

## 複製出來的樹留著 `.git` 檔案時，建置以 git 錯誤中止 ▸ 🟢 已修 2026-12-21（重現後修正，Linux 驗證）/ A copied tree that keeps its `.git` file aborts the build with a git error ▸ fixed 2026-12-21 (reproduced, then fixed; verified on Linux)

**修正（2026-12-21）**：在雲端 Linux 上以 `rsync --exclude='.git/'` 複製並放上指向不存在之處的頂層 `.git`
檔案，**重現**了兩支建置腳本以「fatal: not a git repository」中止；只留 submodule 的 `.git` 檔案時，
`apply_patches.zsh` 果然把四個 patch 全報成「既套不上也反套不上」（叫人去查上游，實際上都沒變）。三處改為共用
`patch/git_checkout.zsh` 的 `swift_tar_git_checkout`：問 `git rev-parse --git-dir`，`.git` 在而 git 讀不了時，
印出 git 的原因並走原始碼包那條路。修正後同一份複製樹上 `build_codecs.zsh`、`build_libarchive.zsh` 都以 0
建完（patch 依文字套用再還原），codec 版本記為 `unknown-source-drop`。`test_patch_drop.zsh` 新增 2 項（修正前
失敗、修正後通過，25/0）；`test_submodule_pins.zsh` 6/0。`release.zsh` 的 `[[ -e $HERE/.git ]]` 未改：發布只在
真正的 checkout 上進行。
Reproduced on cloud Linux with an rsync copy and a dangling top-level `.git` file: both build scripts
stopped on "fatal: not a git repository", and with only the submodules' `.git` files
`apply_patches.zsh` reported all four patches "neither applies nor reverses". The three checks now
share `swift_tar_git_checkout` in `patch/git_checkout.zsh`, which asks `git rev-parse --git-dir` and,
when a `.git` is there but unreadable, prints git's reason and goes the source-drop way. On the same
copy both scripts then build with exit 0. `test_patch_drop.zsh` gains two checks (failing before,
passing after). `release.zsh` keeps its test: releases are made from real checkouts.

**回報**：2026-10-14，LinuxCS-M4 session 在它的 guest 上建置 `f0c9144` 時遇到。~~這個 session 沒有
重現過，以下的成因是讀程式碼得到的。~~（2026-12-21 已重現，成因如下所述。）

**現象**：來源樹是複製出來的（rsync 只排除 `.git/` 目錄），`.git` 這個**檔案**還在。
`build_codecs.zsh:89` 與 `build_libarchive.zsh:29` 以 `[ -e .git ]` 判斷是否為 git checkout，
判為是，接著 `git submodule update` 以「gitfile does not point to a valid repository」結束
（rc=128），建置中止。

**成因**：swift_tar 本身是 `lzfse2` 的 submodule，所以它的 `.git` 是一個指向上層
`.git/modules/…` 的檔案，不是目錄；各 submodule 的 `.git` 也一樣。排除目錄的複製會把這些檔案
留下，而它們指向的位置在目的地不存在。`patch/apply_patches.zsh:100` 的 `with_git` 用的是同一種
判斷（`-e $ROOT/$1/.git`），預期會有同樣的問題，未實測。

**繞過**：複製時也排除 `.git` 檔案（LinuxCS-M4 已這樣做），或用 `git ls-files` 列出檔案打包
（本 session 的原始碼包一直是這樣做的，所以沒遇過）。

**可能的修法**：三處都改成問 git 本身，例如 `git rev-parse --git-dir` 成功才算 git checkout，
失敗時走原始碼包那條路並明說。要加的測試：複製一小份帶著壞掉 `.git` 檔案的樹，確認判為原始碼包。

Reported on 2026-10-14 by the LinuxCS-M4 session; not reproduced here, and the cause below is
from reading the code. A tree copied with only `.git/` directories excluded keeps its `.git`
*files* (swift_tar is itself a submodule, so its `.git` is a gitfile, as are its submodules').
`build_codecs.zsh:89` and `build_libarchive.zsh:29` test `[ -e .git ]`, take the copy for a
checkout, and `git submodule update` exits 128 with "gitfile does not point to a valid
repository". `patch/apply_patches.zsh:100` uses the same test and is expected to fail the same
way (untested). Workaround: exclude `.git` files too, or build the drop from `git ls-files`.
Possible fix: ask git (`git rev-parse --git-dir`) in all three places, with a test on a copy
that carries a broken `.git` file.

## 沙箱拒絕 AF_INET 的 socket 或 bind 時，`-test` 啟動子行程後以 SIGSEGV 結束 ▸ 🟢 已修 2026-12-21（使用者選 (b)）/ Where a sandbox denies AF_INET sockets or bind, `-test` dies of SIGSEGV once it starts a subprocess ▸ fixed 2026-12-21 (the user chose (b))

**修正（2026-12-21）**：使用者選 (b)。`loopbackConnects`（Bool）改為 `loopbackProbe`，分三種結果：可用、
loopback 未啟用、被沙箱拒絕。`socket`、`bind` 或 `connect` 回 EACCES／EPERM 時，`-test` 以 1 結束並印出
「這個沙箱不允許對 AF_INET socket 呼叫 <呼叫>()」，不再啟動子行程、不再崩潰；其他失敗（descriptor 用完等）
照舊放行。`test/test_loopback_probe.zsh` 的兩個 seccomp 案例改為要求這個拒絕：對 0.2.2 失敗（rc 139、子行程
已啟動），對本修正的建置（swift:6.4.2-noble 容器，glibc，0 警告）4/4 通過；裝上 zip 後 `-test` 本身也以 0 結束。
The user chose (b). loopbackConnects (a Bool) is now loopbackProbe with three outcomes: usable,
loopback down, denied by a sandbox. EACCES or EPERM from socket, bind or connect makes -test exit 1
with "this sandbox denies <call>() on AF_INET sockets", starting no subprocess and not crashing; any
other failure still lets the subprocess run. The test's two seccomp cases now require that refusal:
they fail against 0.2.2 (rc 139, subprocess started) and pass 4/4 against this build.

**發現**：2026-12-21 在雲端 Linux 上驗證 `loopbackConnects` 時（見下方審查第 2 項），以 seccomp 讓
`socket(AF_INET)` 或 `bind()` 回 EACCES。探測照 2026-10-14 的修正判為「無從判斷」並放行；接著
Foundation 的 `Process` 建立 CFSocket 的 wakeup socket pair，用的正是同樣的呼叫，印出「Could not create
wakeup socket pair for CFSocket!!!」後整個行程以 SIGSEGV 結束（rc 139）。修正前這種情況會以 1 結束，但訊息
是錯的（叫人啟用一個本來就啟用的 loopback）。

**要決定的**：在這種沙箱裡，子行程本來就跑不起來。可選：(a) 維持現狀；(b) `socket()` 或 `bind()` 以
EACCES／EPERM 失敗時也拒絕，但換一則正確的訊息（「沙箱不允許 AF_INET socket，Foundation 無法啟動子行程」），
以 1 結束而不是崩潰。只影響 `-test`（唯一啟動子行程的地方）。

Found while verifying loopbackConnects under seccomp: with socket(AF_INET) or bind() denied, the
probe lets the subprocess through (as fixed on 2026-10-14), and Foundation's Process then needs
the same calls for its CFSocket wakeup pair and the process dies of SIGSEGV (rc 139). Before the
fix this exited 1 with a wrong message. Options: keep it, or refuse on EACCES/EPERM too with a
correct message ("the sandbox denies AF_INET sockets"), exiting 1 instead of crashing. Only
`-test` starts subprocesses.

## 2026-10-14 對 `18606cd..923b17e` 的審查：十項發現 ▸ 🟢 已修，待驗的第 1、2、7 項都已在各自平台驗過（2026-12-21 起）；~~🟡 已修，macOS 已驗；~~第 1 項的修法在 Windows 實測是壞的、已另修，~~第 2、7 項仍待 Linux~~ ~~第 2 項仍待 Linux~~ ~~第 2 項 Linux 已驗一部分~~ 第 2 項 Linux 已驗（2026-12-21，含以 seccomp 觸發的修正分支）（第 7 項 2026-11-07 WSL 已驗）/ Review of `18606cd..923b17e`: ten findings; finding 1's fix was measured broken on Windows and re-fixed, 2 verified on Linux 2026-12-21 including the fixed branch under seccomp (7 verified on WSL 2026-11-07)

**範圍**：`18606cd..923b17e`（約 3,981 行新增）。修正前後各在 macOS 上重建並跑 `test/` 全部 23 支，
兩次皆 23 支以 0 結束；`test_patch_drop.zsh` 由 12 項變 16 項。

| # | 位置 | 問題 | 修法 | 驗證 |
| --- | --- | --- | --- | --- |
| 1 | `swift_tar.swift` `winStat` | 任何 reparse point 都被當成 symlink；去重檔、AppExecLink、WSL 檔、雲端佔位檔被存成目標為空的連結，內容遺失而結束碼為 0 | ~~只有在讀得出連結目的地時，reparse 位元才算數~~ → **此修法在 Windows 實測是壞的**：dangling symlink 的 `destinationOfSymbolicLink` 也回 nil（與 junction 無異），於是修好 junction 的同時把 dangling 連結又弄壞。已改以 reparse **tag**（`IO_REPARSE_TAG_SYMLINK` 或 `IO_REPARSE_TAG_LX_SYMLINK`）分類、並以 `FSCTL_GET_REPARSE_POINT` 讀目標——見「2026-10-14 `4d24b8d` 的 code review」條目 | **Windows 已驗（2026-10-14，Win 端 session）**：原修法令 `-c` exit 1「cannot open f20_dangling」；tag 修法後 readahead 16/0、junction 端到端內容保留 |
| 2 | `swift_tar.swift` `loopbackConnects` | 探測架不起來（拿不到 socket、bind 被拒）也回答「不行」，於是拒絕所有子行程 | 只有連線未完成、或 bind 得到 `EADDRNOTAVAIL` 才算「不行」 | ~~**未驗：Linux 專屬程式碼，本機不編譯它**~~ **Linux 已驗（2026-12-21，雲端 Linux x86_64，0.2.2 musl）**：`lo` 未啟用（`unshare -n`）時 `-test` 立刻以 1 結束並印 loopback 訊息；`lo` 正常時不出現。修法本身的分支以 seccomp 觸發（`socket(AF_INET)` 或 `bind()` 回 EACCES）：strace 顯示探測的第一個呼叫被拒後，`-test` 照常啟動 `tar --version`，沒有 loopback 訊息。之後 Foundation 的 CFSocket 需要同樣的呼叫，行程以 SIGSEGV（rc 139）結束——見下方「沙箱裡 Foundation 崩潰」條目。發布過的 Linux 版最早是 0.1.5（修正之後），所以未能對修正前的程式實測。`test/test_loopback_probe.zsh` 4 項 / Verified on Linux, the fixed branch included (seccomp): the probe's call is denied and the subprocess still starts, with no loopback message; Foundation then dies of SIGSEGV |
| 3 | `libarchive_zip_bridge.c` | 執行中變大的檔案：`-n 1` 以錯誤結束，多執行緒卻讀到 EOF 並存下，且記憶體不受視窗上限約束 | 兩條路徑都只讀到列出時的大小 | macOS 實測，見下 |
| 4 | `swift_tar.swift` `-test` | 找不到標準 tar 時印「略過」並以 0 結束 | 改為印出 FAIL 並以 1 結束 | macOS：PATH 清空時 rc=1 |
| 5 | `patch/apply_patches.zsh` | 無 git 時逐行在整個檔案找，新增行已存在於別處的 patch 被判為已套用；`patch` 的輸出被丟掉 | 以 hunk 為單位連同前後文比對；失敗時印出 git 或 `patch` 的輸出 | 新增 4 項測試，對舊腳本 3 項失敗 |
| 6 | `libarchive_zip_bridge.c` | 排序走訪列目錄時逐檔讀 fflags 與 sparse map，隨後丟棄 | 列目錄的 handle 帶上與 `stat_disk` 相同的旗標 | 位元組與修正前相同，見下；**沒有量速度** |
| 7 | `build_libarchive.zsh` | bridge 以裸 `clang` 編譯，不理會傳入的 `CC` | 改用 `${CC:-clang}` | macOS 建置通過；~~**Linux 上 clang 不在 PATH 的情況未驗**~~ **WSL 已驗 2026-11-07**（`1967d4d`，Swift 6.4.2）：PATH 只含一個目錄，內有 `/usr/local/bin`、`/usr/bin` 除 `clang*` 外每個指令的 symlink（這台 WSL 有 `/usr/bin/clang`，`/bin` 即 `/usr/bin`，只縮 PATH 仍找得到它）；該 PATH 下裸 `clang` 為 rc=127，`SWIFT_PREFIX=/usr/local/swift/usr zsh ./compile_tar-linux.zsh` 則 BUILD_RC=0、0 警告，cmake 用 `/usr/local/swift/usr/bin/clang` |
| 8 | `swift_tar.swift` `unfitAsStandardTar` | 探測檔寫到可預測的 `swift_tar_idprobe_<pid>`，會跟隨別人預先放好的 symlink | 寫進當場建立、權限 0700 的目錄 | macOS：`-test` 通過，暫存目錄無殘留 |
| 9 | `test/test_zip_parallel.zsh` | 單次計時的 CPU／經過時間比值，門檻只要求 2 核 | 要求 4 核，兩邊各取三次中較好的一次 | macOS：96% 與 381% |
| 10 | `compile_tar-linux.zsh` | `--help` 多印一行 `set -euo pipefail` | 範圍由 `3,54` 改為 `3,52` | macOS 執行 `--help` 確認 |

**第 3 項的實測**（macOS，一個 1 MiB 的檔案在封存期間由另一個行程持續附加）：

| 執行檔 | `-n` | 結束碼 | 存下的大小 |
| --- | --- | --- | --- |
| 修正前 | 1 | 1（`archive_write_data` 錯誤） | — |
| 修正前 | 8 | 0 | 201,048,576（讀到附加結束） |
| 修正後 | 1 | 0 | 列出時的大小 |
| 修正後 | 8 | 0 | 列出時的大小 |

這是一次性的檢查，沒有寫成測試：它依賴兩個行程之間的時序。

**第 6 項的實測**：一棵帶 xattr、symlink 與子目錄的樹，以修正前後的執行檔各建一次 ZIP，
排序與 `--zip-unsorted`、`-n 1` 與 `-n 4` 共四種組合，加上單一檔案一種，五種皆逐位元組相同。

**行為變更**：`swift_tar -test` 在沒有標準 tar 的主機上現在以 1 結束。拿它當守門條件、而主機上
只有 BusyBox tar 的流程，會從「通過」變成「失敗」，這是刻意的。

**還要做的**：在 Windows 上重建並跑 `test_create_readahead.zsh` 與 `test_strict.zsh`（第 1 項）；
在 Linux 上重建並跑整輪，`lo` 啟用與未啟用各一次（第 2、7 項）。

Review of `18606cd..923b17e` on 2026-10-14. All 23 scripts under `test/` exit 0 on macOS both
before and after the fixes; `test_patch_drop.zsh` went from 12 checks to 16. Fixed: (1) `winStat`
counted every reparse point as a symlink, so non-link reparse files lost their content with exit
0 -- the bit now counts only when the link's destination can be read; (2) `loopbackConnects`
answered "no" when the probe could not be set up, refusing every subprocess -- now only a
connection that does not complete, or `EADDRNOTAVAIL` on bind, is a "no"; (3) a file growing
during the run failed with `-n 1` and was read to EOF with threads -- both paths now stop at the
listed size; (4) `-test` exits 1, not 0, without a standard tar; (5) `apply_patches.zsh` compares
whole hunks with their context and shows what git or `patch` said on failure; (6) the sorted
walk's listing handle no longer reads fflags and sparse maps it throws away; (7) the bridge is
compiled with `${CC:-clang}`; (8) the tar probe writes inside a 0700 directory made on the spot;
(9) the thread-use test needs four cores and takes the better of three runs; (10) `--help` range
`3,52`. **Not verified: 1 (Windows-only code), 2 and the no-clang-on-PATH case of 7 (Linux-only
code) -- none of it is compiled on this machine.** No speed was measured for 6; its bytes are
identical to the build before it in five cases.

### 第 5 項帶來的回歸：新增檔案的 patch 被判為過期 ▸ 🟢 已修 / A regression from item 5: a patch creating a file read as stale ▸ fixed

以 hunk 比對之後，`--- /dev/null`、`@@ -0,0 +1,N @@` 的 patch 在檔案尚未存在時兩項都比不到，
於是 `--check` 回報「既套不上也反套不上」，沒有 git 的原始碼包會在建置前停下（舊腳本回報未套用）。
目前三份 patch 都沒有新增檔案，所以尚未實際觸發。修法：沒有舊行、而目標檔不存在的 hunk，「舊狀態
成立」。`test/test_patch_drop.zsh` 新增 3 項，對未修的腳本 3 項皆失敗，修後 19/0（macOS）。
**未在 Linux guest 的 busybox `patch` 下驗。**

With hunks compared as text, a `--- /dev/null` / `@@ -0,0 +1,N @@` patch matched neither state
while its file did not exist, so `--check` said "neither applies nor reverses" and a drop without
git stopped before building (the old script said "not applied"). None of the three patches creates
a file, so it had not fired. Fix: a hunk with no old lines on a file not yet there counts as the
old state. Three new checks in `test/test_patch_drop.zsh` fail on the unfixed script; 19/0 after
(macOS). **Not run under the Linux guest's busybox `patch`.**

## Windows 封存沒附上 VC++ runtime 說明，且 DLL 以 import 表的大寫拼法出貨 ▸ 🟢 已修 2026-10-20 / The Windows archive left out the VC++ runtime notice and shipped DLLs under the import table's upper-case names ▸ fixed

`d0ef990` 的 release.zsh 以 `(( ${#${(M)${(k)shipped}:#(vcruntime|msvcp|concrt|vccorlib)*}} ))` 判斷
要不要附 `licenses/msvc-redist-NOTICE.txt`。在 `(( ))` 裡，`${(k)shipped}` 被接成**一個**字串，`(M):#`
測的是整串，於是只有 MSVC DLL 恰好排在 hash 順序第一個時才為真。Swift_tar-Win 的預演（2026-10-20）
帶了 MSVCP140／VCRUNTIME140／VCRUNTIME140_1，說明卻沒附上；xtrace 顯示 `((  0  ))`。同一處的
`"$rt_bin"/(#i)${(b)dll}(N.)` 沒有萬用字元，zsh 回傳的是 pattern 本身而非磁碟上的檔名，所以 DLL
以 import 表的大寫拼法出貨。

修法：選 DLL 與判斷 MSVC 移到 `win_dlls.zsh`（release.zsh source 它）。runtime 目錄先列一次、以小寫名
對照磁碟路徑；`swift_tar_ships_msvc_runtime` 逐檔判斷。`test/test_release.zsh` 以替身 objdump（CRLF 的
「DLL Name:」行）在 macOS 上跑：import 閉包與拼法、MSVC DLL 排最後仍算、大寫名仍算、沒有就不附
（46/0）。Windows 預演（`287432d`，2026-10-20）已確認：說明在封存裡、DLL 18 個、VC++ DLL 為小寫
`msvcp140.dll`／`vcruntime140.dll`／`vcruntime140_1.dll`，最小 PATH 下 `--version`、gzip 往返、
`--crypto-selftest` 皆 rc 0。

`d0ef990`'s release.zsh decided whether to ship `licenses/msvc-redist-NOTICE.txt` with
`(( ${#${(M)${(k)shipped}:#(vcruntime|msvcp|concrt|vccorlib)*}} ))`. Inside `(( ))` the keys are
joined into one string, so the test was true only when an MSVC DLL came first in hash order.
Swift_tar-Win's rehearsal shipped MSVCP140/VCRUNTIME140/VCRUNTIME140_1 without the notice
(xtrace: `((  0  ))`). The same block's `"$rt_bin"/(#i)${(b)dll}(N.)` has no wildcard, so zsh
returned the pattern rather than the file's name, and DLLs shipped under the import table's
upper-case spelling. Fix: the selection and the MSVC test move to `win_dlls.zsh`; the runtime
directory is listed once and looked up by lower-case name, and `swift_tar_ships_msvc_runtime`
tests each file. Four new checks in `test/test_release.zsh` run on macOS with a stand-in objdump
(46/0). Confirmed by the Windows rehearsal of `287432d` (2026-10-20): the notice is in the
archive, 18 DLLs, the VC++ DLLs in lower case, and `--version`, a gzip round trip and
`--crypto-selftest` all rc 0 with a minimal PATH.

## test_release.zsh 在 Windows 上 3 FAIL 並中途結束 ▸ 🟢 已修 2026-10-20 / test_release.zsh failed 3 cases on Windows and stopped partway ▸ fixed

Swift_tar-Win 在 `287432d` 上跑 `test/test_release.zsh`：27 PASS、3 FAIL，然後 rc 2 中途結束。兩個成因
都在測試裡，release.zsh 本身沒問題（同一次預演四項檢查全過）。

1. 原生 release.zsh 夾具的替身是 `#!/bin/sh` 腳本 `release/swift_tar`。Windows 上 release.zsh 要的是
   import 能走到 swiftCore.dll 的 PE `swift_tar.exe` 與 Swift runtime 授權，於是「乾淨公開版會被打包」
   等三項都以 `licenses/swift-LICENSE.txt is missing` 失敗。shell 腳本當不了 PE，這段改為在 Windows
   上 SKIP；Windows 專屬的部分由 win_dlls 案例與 Windows 發行預演涵蓋。
2. `grep '^  url ' f >> f`：GNU grep 拒絕附加到自己的輸入（`input file is also the output`，exit 2），
   `set -e` 就在那裡結束腳本；macOS 的 BSD grep 允許，所以在 Mac 上看不出來。改為先寫暫存檔再 `cat >>`。

macOS 上仍 46/0。Windows 上重跑（`f240a6a`，2026-10-20）：rc 0，27 PASS／0 FAIL／2 SKIP（原生夾具、
交叉夾具），一路跑到 publish.zsh 三項。scoop 案例讀的是上層的 `bucket/swift_tar.json`，上層工作副本
過舊時那幾項會失敗——那是 checkout 的狀態，不是測試的錯；但第 318 行的 `grep | sed` 沒比對到時會讓
pipefail 中途結束腳本，已改為只用 `sed -n …p`，過舊的套件檔只讓該項失敗、其餘照跑（Mac 上以過舊的套件檔
實測：41／5，publish.zsh 三項仍執行）。

Swift_tar-Win ran `test/test_release.zsh` at `287432d`: 27 PASS, 3 FAIL, then it stopped with
rc 2. Both causes are in the test; release.zsh itself passed all four rehearsal checks. (1) The
native fixture's stand-in is a `#!/bin/sh` script, while release.zsh on Windows wants a PE
`swift_tar.exe` reaching swiftCore.dll plus the Swift runtime licences, so three cases failed with
`licenses/swift-LICENSE.txt is missing`. A shell script cannot be a PE, so that section is skipped
on Windows; the Windows-only part is covered by the win_dlls cases and the Windows rehearsal.
(2) `grep '^  url ' f >> f`: GNU grep refuses to append to its own input (exit 2) and `set -e`
ended the script; BSD grep allows it, which hid it on macOS. It now goes through a temp file.
Still 46/0 on macOS. Rerun on Windows at `f240a6a` (2026-10-20): rc 0, 27 PASS / 0 FAIL /
2 SKIP (the native and cross fixtures), through the three publish.zsh checks. The scoop cases read
the parent's `bucket/swift_tar.json`, and fail when that checkout is stale; that is the checkout's
state, not a test bug. But the `grep | sed` at line 318 matched nothing then, and pipefail ended
the script; it is now `sed -n …p` alone, so a stale manifest fails only those cases (measured on
the Mac with a stale manifest: 41/5, the three publish.zsh checks still ran).

## 建立封存時，無法讀取的目錄被靜默當成空目錄，結束碼 0 ▸ 🟢 已修 2026-10-22（Windows 2026-12-22 已驗）/ On create, an unreadable directory is silently taken as empty and the exit status is 0 ▸ fixed (verified on Windows 2026-12-22)

使用者發現：`chmod 000` 的目錄，swift_tar `-c` 只收進目錄本身的標頭，裡面的內容不見，沒有任何訊息，
結束碼 0。brew 的 0.1.1（`v0.1.1 / d3e2f887`）與 0.1.2 試建（`v0.1.1-7-g4452c3c2`）都一樣，直接把
該目錄當操作元（`-cf x.tar src/locked`）也一樣。macOS 上以一般使用者實測（root 讀得到 000 目錄，
重現不了）：

| | 成員 | 結束碼 | 訊息 |
|---|---|---|---|
| swift_tar 0.1.1 / 0.1.2 試建 | `src/ src/locked/ src/ok/ src/ok/a.txt` | 0 | 無 |
| bsdtar（/usr/bin/tar） | 同上 | 1 | `src/locked: Couldn't visit directory: Permission denied`、`Error exit delayed from previous errors.` |

成因：讀目錄內容的兩處都是 `(try? FileManager.default.contentsOfDirectory(atPath: readPath)) ?? []`
（POSIX 分支 `swift_tar.swift:4666`、Windows 分支 `:4553`），讀取失敗被吞掉、當成空目錄。自第一版
（`1594b58`）起即如此。

相關但不同的一項：無法讀取的**一般檔案**（`chmod 000`）不是靜默的——`I/O error: cannot open`、結束碼 1
——但它在標頭已寫出之後才中止，留下一份 `truncated archive`。bsdtar 對同樣情況是警告、略過該檔、繼續，
最後以 1 結束。

修法（使用者選「跟 bsdtar 一樣」）：讀不到的目錄回報 `cannot read directory, contents left out:
Permission denied` 並略過其內容（目錄自身的標頭保留，bsdtar 亦然）；一般檔案改為**先開啟、再寫標頭**，
開不了就回報 `cannot open, left out` 並整個略過，也不會登記成硬連結目標——不再留下不完整的封存。
TarWriter 記下略過數，`-c`／`-r`／`-u` 在封存完整收尾之後以 1 結束並印出略過數。Windows 與 POSIX
兩個分支都改。

測試：`test/test_unreadable.zsh`，16 項，涵蓋 -c、-cz、-r、-u、只鎖目錄（使用者回報的情況）、讀不到的
檔案當操作元、讀不到的檔案有硬連結、全部讀得到的對照組。修正後 16／0；brew 的 0.1.1 為 4／12，其中
「只鎖目錄」一項 0.1.1 以 rc 0 結束。需非 root 的 POSIX 使用者，root 與 Windows 上 SKIP。macOS 整套
其餘測試皆過（`test_no_lzfse` 未能執行，與此無關，見下一條）；musl aarch64 交叉編譯通過、無警告。
Windows 分支尚待 Windows 上編譯與測試。

Found by the user: for a `chmod 000` directory, `swift_tar -c` stores only the directory's own
header; its contents vanish with no message and exit status 0. Same in brew's 0.1.1 and the 0.1.2
rehearsal build, and when the directory is the operand itself. bsdtar reports `Couldn't visit
directory: Permission denied` and exits 1. Cause: both directory reads (`swift_tar.swift:4666`
POSIX, `:4553` Windows) are `(try? contentsOfDirectory(...)) ?? []`, so the failure is swallowed
and the directory reads as empty; present since `1594b58`. Related: an unreadable regular file is
not silent (exit 1), but it aborts after its header is written and leaves a truncated archive,
where bsdtar warns, skips it, carries on and exits 1.

The fix (the user chose "as bsdtar does"): an unreadable directory is reported and its contents
left out (its own header stays, as in bsdtar); a regular file is now opened *before* its header
is written, so one that cannot be opened is reported and left out whole, and never registered
as a hardlink target -- no more truncated archive. TarWriter counts what it left out, and
-c / -r / -u exit 1 with that count once the archive is complete. Both the Windows and POSIX
branches. Test: `test/test_unreadable.zsh`, 16 checks; 16/0 after the fix, 4/12 on brew's
0.1.1, whose directory-only case exits 0. Skipped as root and on Windows. The rest of the macOS
suite passes (`test_no_lzfse` could not run, unrelated, see the next entry); the musl aarch64
cross build compiles without warnings. The Windows branch still needs building and testing on
Windows.

**Windows 已驗 2026-12-22**：`test_unreadable.zsh` 改以 `icacls` 拒絕 (RD) 在 Windows 上執行（提升權限的 runner
先移除 SeBackupPrivilege），`297c797` 的 CI 為 29／0，tar 路徑的各項在 `962c558` 首次執行即通過。與 POSIX 的差異
（未改）：Windows 上兩者都回報為 `Cannot stat`，而讀不到的目錄連自身的標頭也不收入，因為 Foundation 的
`attributesOfItem` 以讀取方式開啟；仍有回報、仍以 1 結束。

**Verified on Windows 2026-12-22**: `test_unreadable.zsh` now runs there with `icacls` (RD) denies (an
elevated runner drops SeBackupPrivilege first); 29/0 on CI at `297c797`, and the tar checks passed on
their first run at `962c558`. One difference from POSIX, left as is: both are reported as `Cannot stat`,
and an unreadable directory's own header is left out too, because Foundation's `attributesOfItem`
opens for reading. It is still reported and still exits 1.

## `--zip` 遇到讀不到的目錄或檔案時中止，留下空的或不完整的 zip ▸ 🟢 已修 2026-10-22（Windows 2026-12-22 已驗，另修兩個錯誤）/ `--zip` stops at an unreadable directory or file, leaving an empty or partial zip ▸ fixed (verified on Windows 2026-12-22, two more bugs fixed)

tar 路徑修好之後，`--zip` 是唯一仍不同的建立路徑。對同一棵樹（`src/locked` 為 000）：
`swift_tar: I/O error: archive_read_next_header: src/locked: Couldn't visit directory`，rc 1，留下的 zip
是空的（`unzip -l`：zipfile is empty）。0.1.1 相同。不是靜默的，但與使用者為 tar 路徑選的行為（回報、略過、
繼續、最後以 1 結束）不一致。成因在 `libarchive_zip_bridge.c` 的兩個走訪迴圈（排序與 `--zip-unsorted`），
`archive_read_next_header2` 回傳 `< ARCHIVE_OK` 一律當成致命——同檔 `write_entry_header` 已對
ARCHIVE_FAILED 採「回報並略過」，讀取端還沒有。讀不到的檔案的資料是在平行壓縮的管線中讀取的，那裡也要看。
另需把略過數交回 Swift 以決定結束碼。

After the tar fix, `--zip` is the one create path still different: on the same tree it prints
`archive_read_next_header: src/locked: Couldn't visit directory`, exits 1 and leaves an empty zip
(0.1.1 the same). Not silent, but not what the user chose for tar either. Both walk loops in
`libarchive_zip_bridge.c` treat any `archive_read_next_header2` status below ARCHIVE_OK as fatal,
where `write_entry_header` in the same file already reports and skips ARCHIVE_FAILED. The data of
an unreadable file is read inside the parallel compression pipeline, which needs looking at too,
and the skip count has to reach Swift for the exit status.

修法（同 tar 路徑的「跟 bsdtar 一樣」）：`next_header_action` 統一處理三個走訪迴圈的
`archive_read_next_header2` 回傳——只有 ARCHIVE_FATAL 結束整次執行；ARCHIVE_FAILED／RETRY（例如
`Couldn't visit directory`）回報、計數、略過，libarchive 下一次呼叫會繼續走訪其餘部分；ARCHIVE_WARN
說出原因並照常使用該項目。一般檔案：單執行緒的 `write_entry` 改為先開檔、再寫標頭；平行路徑的工作執行緒
開檔失敗時標成 `unreadable`，寫出端回報並略過，不再結束整次執行。略過數記在 pipeline，ZIP 照常收尾
（中央目錄由 archive_write_free 寫出）後，回傳與 tar 路徑相同的訊息，Swift 端以 1 結束。
`test_unreadable.zsh` 新增排序、`--zip-unsorted`、`-n 1` 三條路徑各 3 項：修正後 25／0，0.1.1 為 7／18。
unsorted 走訪對讀不到的檔案用 libarchive 的措辭（`Can't open 'c.txt'`，只有檔名），仍有回報與計數。

Fix, the same "as bsdtar does": `next_header_action` handles what `archive_read_next_header2`
returns in all three walk loops -- only ARCHIVE_FATAL ends the run; ARCHIVE_FAILED/RETRY (e.g.
`Couldn't visit directory`) is reported, counted and skipped, and libarchive carries on with the
rest on the next call; ARCHIVE_WARN is said and the entry used. Regular files: the one-thread
`write_entry` opens the file before writing its header, and a worker that cannot open its file
marks the job `unreadable`, which the writer reports and skips instead of ending the run. The
count lives in the pipeline; once the ZIP is finished (its central directory is written by
archive_write_free), the same message as the tar path is returned and Swift exits 1.
`test_unreadable.zsh` gains three checks for each of sorted, `--zip-unsorted` and `-n 1`: 25/0
after, 7/18 on 0.1.1. The unsorted walk names an unreadable file in libarchive's words (`Can't
open 'c.txt'`, base name only), still reported and counted.

**Windows 已驗 2026-12-22，並修正兩個錯誤**：首次在 Windows CI 執行（`962c558`）為 26／3，`297c797` 修正後 29／0，
Linux musl 兩個架構的 CI 亦通過。
1. 排序走訪輪到檔案時重讀它，`read_child_entry` 把 ARCHIVE_FAILED 當成致命：Windows 上一個讀不到的空檔案就使 ZIP
   缺少其餘內容；任何平台上，列出之後才消失的檔案也一樣（Linux 以 0.2.2 重現）。現在回報、計數、略過。
2. Windows 的 `--zip-unsorted` 把讀不到的 `src/locked` 報成 `src/ok`：bridge 猜最近一次 descend 的目錄，而
   libarchive 後進先出。patch 0004 現在也在該處替項目填上名稱。
0.2.2 含這兩個錯誤，修正待下一版發行。

**Verified on Windows 2026-12-22, with two bugs fixed**: 26/3 on its first Windows CI run (`962c558`),
29/0 after the fixes in `297c797`; both Linux musl CI jobs pass too. (1) The sorted walk reads each
file again at its turn, and `read_child_entry` took ARCHIVE_FAILED as fatal: one unreadable empty file
on Windows, or on any platform a file that vanished after being listed (reproduced on Linux with
0.2.2), left the ZIP without the rest. It is now reported, counted and skipped. (2) `--zip-unsorted`
on Windows blamed `src/ok` for an unreadable `src/locked`: the bridge guessed the directory last
descended into, but libarchive works last in, first out. Patch 0004 now names the entry there too.
0.2.2 has both bugs; the fixes wait for the next release.

## `test_no_lzfse.zsh` 以 `--install` 覆寫 `/opt/homebrew/bin/swift_tar` ▸ 🟢 已修 2026-10-22 / `test_no_lzfse.zsh` installs over `/opt/homebrew/bin/swift_tar` ▸ fixed

2026-10-22 在 Mac 上跑整套測試時，`test_no_lzfse.zsh` 在建置階段就失敗：`cp: /opt/homebrew/bin/swift_tar:
Permission denied`、`FATAL: ./compile_tar.zsh --install failed`。那個路徑現在是 brew 安裝的正式版 0.1.1
（唯讀），所以 cp 被拒——這次沒有蓋掉它，但一支測試會去覆寫使用者裝的版本本身就是問題；在 brew 安裝之前，
它每跑一次就把 `/opt/homebrew/bin/swift_tar` 換成開發版。測試應該用 release/ 底下的執行檔或暫存的
安裝位置，不碰系統上安裝的那一份。

During the 2026-10-22 Mac suite run, `test_no_lzfse.zsh` failed while building: `cp:
/opt/homebrew/bin/swift_tar: Permission denied`, `FATAL: ./compile_tar.zsh --install failed`.
That path is now brew's read-only 0.1.1, so the copy was refused and nothing was overwritten --
but a test that installs over the user's installed copy is the problem; before brew, every run
replaced `/opt/homebrew/bin/swift_tar` with a dev build. It should use the binaries under
release/ or a scratch install location.

修法：macOS 的兩個建置改為 `./compile_tar.zsh` 與 `./compile_tar.zsh --no-lzfse`，只輸出到 release/，
測試本來就從那裡複製；不再帶 `--install`，也不再經由一定會安裝的 `compile_no_lzfse.zsh`（它是給使用者
安裝用的，不改）。實測：15／0，`/opt/homebrew/bin/swift_tar` 前後 sha256 相同，仍為 0.1.1。

Fix: the two macOS builds are now `./compile_tar.zsh` and `./compile_tar.zsh --no-lzfse`, which
write only release/, where the test already copies from; no `--install`, and no
`compile_no_lzfse.zsh`, which always installs (it is the user's install helper and stays).
Measured: 15/0, with `/opt/homebrew/bin/swift_tar` byte-identical before and after, still 0.1.1.
