// =====================================================================
//  swift_tar.swift — Multi-core tar archiver in Swift
//  swift_tar.swift — Swift 多核心 tar 打包工具
//
//  Compile: ./compile_tar.zsh   (pairs with lzfse-cli.swift, runCLI() stripped)
//  編譯：./compile_tar.zsh（與剝除 runCLI() 的 lzfse-cli.swift 一起編譯）
//
//  Design / 設計：
//   - Tar container: POSIX ustar + pax extended headers (long paths, big files)
//     Tar 容器：POSIX ustar + pax 擴充標頭（長路徑、大檔案）
//   - Write codecs: chunked multi-core, same pattern as lzfse2 runParallelEncode
//     寫入引擎：分塊多核心，沿用 lzfse2 runParallelEncode 的平行模式
//       --other3-fast    = LZFSEv1 other3 (standard bvx2; Apple-decodable)
//       --other3-optimal = other3 + -optimal3 (price-driven DP, still standard bvx2)
//       --bvx3-fast      = LZFSEv1 bvx3 private blocks (4-slot lazy parser)
//       --bvx3-optimal   = bvx3 + -optimal (segmented DP optimal parsing)
//       --gzip / -z      = zlib, one gzip member per chunk (pigz-style)
//       --bzip2 / -j     = libbz2, one bzip2 stream per chunk (pbzip2-style)
//       --xz / -J        = liblzma, one xz stream per chunk (xz multi-stream)
//       --zstd           = libzstd, one zstd frame per chunk
//       --lz4            = liblz4, one standard LZ4 frame per chunk
//     All five are standard multi-stream/multi-member concatenations that the
//     stock CLI tools (gunzip/bunzip2/xz/zstd/lz4) decode transparently.
//     以上皆為標準多串流串接，原生 CLI 工具可直接解開。
//   - Read filters (libarchive model: bidder chain, auto-detected by magic,
//     stackable, e.g. payload.tar.gz.uu):
//     讀取端 filter（仿 libarchive：magic 自動偵測、可疊層）：
//       uuencoded files (uu + base64 variants)      / uuencode（含 base64 變體）
//       files with RPM wrapper                      / RPM 外包裝剝除
//       gzip, bzip2, compress/LZW, lzma, lzip, xz,  / 各家壓縮格式
//       lz4, zstandard, LZFSE family (bvx*)
//       lzop: detected; needs liblzo2, reported as unavailable (same behavior
//       as libarchive built without lzo)            / lzop 偵測後回報缺 liblzo2
//   - C-library usage follows libarchive's model: the C lib provides the
//     compression primitive, the container framing is assembled here
//     (see archive_write_add_filter_gzip.c / _lz4.c; compress/LZW, uu and RPM
//     are pure-Swift ports of libarchive's built-in filters).
//     C 庫用法仿 libarchive：C 庫只提供壓縮原語，容器框架由本工具自組；
//     compress/LZW、uu、RPM 為 libarchive 內建 filter 的純 Swift 移植。
//   - LZFSE-family streams decode with the multi-core chunk-parallel decoder
//     from lzfse-cli.swift.
//     LZFSE 家族用 lzfse-cli.swift 的多核心分塊平行解碼器。
//   - True ZIP/ZIP64 containers are created and read through the bundled
//     libarchive backend on macOS and Windows.
//     真實 ZIP/ZIP64 容器在 macOS 與 Windows 上皆透過內附 libarchive 後端建立與讀取。
// =====================================================================

import Synchronization
import Foundation

/// Decode a NUL-terminated C buffer. `String(cString:)` is deprecated because it
/// reads past the array when there is no terminator; taking the prefix first
/// makes the bound explicit.
/// 解碼以 NUL 結尾的 C 緩衝區。`String(cString:)` 已棄用，因為缺少結尾符時它會讀過
/// 陣列尾端；先取前綴使邊界顯式。
func cMessage(_ buffer: [CChar]) -> String {
    String(decoding: buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) },
           as: UTF8.self)
}
#if canImport(PinnedZlib)
import PinnedZlib
#else
import zlib
#endif
#if os(Windows)
// CRT-level file I/O for the -write_ucrt extraction backend (one open per
// file, mtime set on the open fd via _futime64 — same syscall profile as
// bsdtar). This is the C runtime module, NOT WinSDK (removed in R44-Win).
// -write_ucrt 解壓後端所需的 CRT 層檔案 I/O（每檔僅開檔一次，mtime 以
// _futime64 直接設定在已開啟的 fd 上——syscall 輪廓同 bsdtar）。這是 C
// runtime module，並非 R44-Win 已移除的 WinSDK。
import ucrt
// WinSDK on top of it, for GetFileAttributesW/DeleteFileW/RemoveDirectoryW.
// It was dropped in R44-Win when the ucrt backend replaced the WinSDK file
// I/O, not because it is unwelcome -- crypto.swift imports it in this same
// binary. The CRT has no lstat, so detecting a reparse point at a destination
// (see clearNonRegular) cannot be done without it.
// 在其之上再加 WinSDK，供 GetFileAttributesW/DeleteFileW/RemoveDirectoryW 使用。
// R44-Win 移除它是因為 ucrt 後端取代了 WinSDK 的檔案 I/O，並非不歡迎它——
// crypto.swift 在同一個 binary 中就有 import。CRT 沒有 lstat，因此若不引入它，
// 就無法偵測目的地上的 reparse point（見 clearNonRegular）。
import WinSDK
#endif

#if !canImport(ObjectiveC) && EXCLUDE_LZFSE
// autoreleasepool is an Objective-C runtime facility and exists only on
// Darwin. The call sites below use it to bound peak memory while reading
// chunks and building Data buffers; where there is no autorelease pool to
// drain, this is a plain pass-through and the surrounding logic is
// unchanged. Inlined, so it costs nothing at runtime.
// autoreleasepool 屬於 Objective-C runtime，僅存在於 Darwin。下方各呼叫點以它
// 限制逐塊讀取與建立 Data 時的尖峰記憶體；在沒有 autorelease pool 可排空的平台上，
// 此處為單純直通，不改變周圍邏輯。標記 inline 故無執行期成本。
//
// EXCLUDE_LZFSE is part of the condition because lzfse-cli.swift carries the
// same shim under `#if !canImport(ObjectiveC)`, and that is compiled into this
// module whenever the engine is included. Excluding the engine is exactly when
// that copy is absent, so the two never collide.
//
// The first condition was `os(Linux)`, which named one platform where the
// second condition describes the actual requirement: every platform without the
// Objective-C runtime. Windows is the other one, and the gap showed up the
// first time anything asked for a Windows build with the engine excluded --
// `cannot find 'autoreleasepool' in scope`, from test_no_lzfse building the
// public half of its comparison. Until then no such build existed in this
// repository: multissh made one, and supplied its own copy of this shim from
// shared/SwiftTarWindowsShim.swift to do it, which is a second place to keep
// the same eight lines correct.
//
// EXCLUDE_LZFSE 也是條件之一，因為 lzfse-cli.swift 以 `#if !canImport(ObjectiveC)`
// 帶了同一份 shim，而含引擎時它會一併編入本 module。排除引擎時該副本恰好不存在，
// 因此兩者永遠不會相撞。
//
// 第一個條件原本是 `os(Linux)`——它指名了一個平台，而第二個條件描述的才是真正的需求：
// 所有沒有 Objective-C runtime 的平台。Windows 是另一個，而這個缺口在第一次有人要求
// 「Windows 且排除引擎」的建置時才浮現——`cannot find 'autoreleasepool' in scope`，
// 來自 test_no_lzfse 建置其比較的公開版那一半。在那之前本 repository 裡不存在這種建置：
// multissh 做了一個，並自 shared/SwiftTarWindowsShim.swift 提供它自己那份同樣的 shim，
// 於是同樣的八行有了第二個必須維持正確的地方。
@inline(__always)
func autoreleasepool<Result>(invoking body: () throws -> Result) rethrows -> Result {
    try body()
}
#endif

// A narrow C ABI keeps libarchive's C types out of the Swift implementation
// while sharing exactly the same ZIP/ZIP64 backend on macOS and Windows.
// 使用精簡 C ABI 隔離 libarchive C 型別，讓 macOS 與 Windows 共用完全相同的
// ZIP/ZIP64 後端。
@_silgen_name("swift_tar_zip_create")
private func cSwiftTarZipCreate(
    _ archivePath: UnsafePointer<CChar>,
    _ changeDir: UnsafePointer<CChar>,
    _ paths: UnsafePointer<UnsafePointer<CChar>?>,
    _ pathCount: Int,
    _ forceZip64: Int32,
    _ verbose: Int32,
    _ followSymlinks: Int32,
    _ isExcluded: (@convention(c) (UnsafePointer<CChar>?, Int32) -> Int32)?,
    _ sortMembers: Int32,
    _ threads: Int32,
    _ errorBuffer: UnsafeMutablePointer<CChar>,
    _ errorCapacity: Int
) -> Int32

/// The ZIP backend's `--exclude` test, called by the C walk before an entry is written
/// or descended into. It is the tar path's own matcher with the tar path's own name
/// normalisation, including the extra `name + "/"` try for a directory, so a pattern
/// means the same thing whichever backend is chosen.
///
/// Until 2026-09-27 the ZIP backend never looked at `--exclude` or `-h`: `-c --zip
/// --exclude '*.log' src` exited 0 with `src/a.log` inside, while the same command
/// through tar left it out -- an exclusion that silently covers nothing.
///
/// ZIP 後端的 `--exclude` 判斷，由 C 端的走訪在寫入或走進一個項目之前呼叫。它就是 tar
/// 路徑自己的比對器，搭配 tar 路徑自己的名稱正規化，包括對目錄多試一次 `name + "/"`，
/// 因此不論選哪個後端，同一個樣式的意義都相同。
///
/// 在 2026-09-27 之前 ZIP 後端完全不看 `--exclude` 與 `-h`：`-c --zip --exclude '*.log'
/// src` 以 0 結束而 `src/a.log` 仍在封存內，同一指令走 tar 路徑則正確排除——一條靜默地
/// 什麼都不涵蓋的排除規則。
private func zipEntryIsExcluded(_ path: String, isDirectory: Bool) -> Bool {
    let name = TarWriter.archiveName(path)
    return TarWriter.isExcluded(name) || (isDirectory && TarWriter.isExcluded(name + "/"))
}

@_silgen_name("swift_tar_zip_read")
private func cSwiftTarZipRead(
    _ archivePath: UnsafePointer<CChar>,
    _ destinationDir: UnsafePointer<CChar>,
    _ extract: Int32,
    _ toStdout: Int32,
    _ verbose: Int32,
    _ restoreMtime: Int32,
    _ strict: Int32,
    _ noLinks: Int32,
    _ isExcluded: (@convention(c) (UnsafePointer<CChar>?, Int32) -> Int32)?,
    _ errorBuffer: UnsafeMutablePointer<CChar>,
    _ errorCapacity: Int
) -> Int32

private func withCStrings<R>(_ strings: [String],
                             _ body: ([UnsafePointer<CChar>]) -> R) -> R {
    // 每個字串複製到 heap，而非每個字串遞迴一層 withCString：0.1.4 的遞迴深度等於運算元數，
    // `-c --zip` 給數萬個運算元時會讓堆疊溢位。（2026-10-31 審查低風險項）
    // Each string is copied to the heap rather than recursing one withCString per string:
    // 0.1.4's recursion was as deep as the operand count, so tens of thousands of
    // operands to `-c --zip` overflowed the stack. (2026-10-31 review, low)
    let copies: [UnsafeMutablePointer<CChar>] = strings.map { s in
        s.withCString { src in
            let n = strlen(src) + 1
            let dst = UnsafeMutablePointer<CChar>.allocate(capacity: n)
            dst.initialize(from: src, count: n)
            return dst
        }
    }
    defer { copies.forEach { $0.deallocate() } }
    return body(copies.map { UnsafePointer($0) })
}

private func isZipMagic(_ archivePath: String) -> Bool {
    guard archivePath != "-", let input = FileHandle(forReadingAtPath: archivePath) else {
        return false
    }
    defer { try? input.close() }
    guard let data = try? input.read(upToCount: 4), data.count == 4 else { return false }
    let bytes = [UInt8](data)
    guard bytes[0] == 0x50 && bytes[1] == 0x4b else { return false }
    return (bytes[2] == 0x03 && bytes[3] == 0x04) ||
           (bytes[2] == 0x05 && bytes[3] == 0x06) ||
           (bytes[2] == 0x06 && bytes[3] == 0x06) ||
           (bytes[2] == 0x07 && bytes[3] == 0x08)
}

private func runZipCreate(archivePath: String, files: [String], changeDir: String,
                          forceZip64: Bool, verbose: Bool, dereference: Bool,
                          sortMembers: Bool, threads: Int) throws {
    guard !files.isEmpty else {
        throw TarError.io("no files to archive / 未指定要打包的檔案")
    }
    // Normalise operands the way the tar path already does. `src/` with a
    // trailing slash reached libarchive's disk reader unchanged and failed with
    // "Couldn't visit directory", leaving a 22-byte empty ZIP behind -- while
    // `src` and `.` both worked. The tar codecs were unaffected because
    // TarWriter.archiveName strips the trailing slash before the walk, so only
    // the ZIP backend saw the raw operand.
    //
    // Found by a newcomer blind test on its first run, because the README's own
    // ZIP examples are written with the trailing slash: copying either line
    // verbatim failed. Sixteen expert rounds never hit it -- they were typing
    // their own commands rather than the documented ones.
    //
    // 以 tar 路徑既有的方式正規化運算元。帶尾隨斜線的 `src/` 原封抵達 libarchive 的
    // disk reader 並以 "Couldn't visit directory" 失敗，留下一個 22 位元組的空 ZIP，
    // 而 `src` 與 `.` 都正常。tar 各編碼器不受影響，是因為 TarWriter.archiveName 在
    // 走訪前就把尾隨斜線去掉了，故只有 ZIP 後端看得到原始運算元。
    //
    // 由新手盲測第一輪發現，因為 README 自己的 ZIP 範例就寫著尾隨斜線：照抄任一行都會
    // 失敗。十六個熟練回合從未碰到——它們打的是自己的指令，不是文件裡的那些。
    // Only the trailing separator, deliberately. TarWriter.archiveName cannot be
    // reused here: it also strips a leading "/" and a drive letter, which is
    // right for a name stored inside an archive and would break an absolute path
    // used as a filesystem operand. "/" and "C:/" keep their last separator,
    // since removing it leaves something that names a different thing or nothing.
    // 刻意只處理尾隨分隔符。此處不能沿用 TarWriter.archiveName：它同時會剝掉開頭的
    // "/" 與磁碟機代號，那對「存在封存內的名稱」是對的，卻會弄壞作為檔案系統運算元的
    // 絕對路徑。"/" 與 "C:/" 保留其最後一個分隔符，因為拿掉之後指的會是別的東西或什麼
    // 都不是。
    let files = files.map { (operand: String) -> String in
        var p = operand
        while p.count > 1, p.hasSuffix("/") || p.hasSuffix("\\") {
            let head = String(p.dropLast())
            if head.hasSuffix(":") { break }      // "C:/" -> keep
            p = head
        }
        return p
    }
    var error = [CChar](repeating: 0, count: 4096)
    let status = archivePath.withCString { archive in
        changeDir.withCString { directory in
            withCStrings(files) { filePointers in
                let nullable = filePointers.map(Optional.some)
                return nullable.withUnsafeBufferPointer { paths in
                    cSwiftTarZipCreate(archive, directory, paths.baseAddress!, paths.count,
                                       forceZip64 ? 1 : 0, verbose ? 1 : 0,
                                       dereference ? 1 : 0,
                                       { path, isDirectory in
                                           guard let path else { return 0 }
                                           return zipEntryIsExcluded(String(cString: path),
                                                                     isDirectory: isDirectory != 0) ? 1 : 0
                                       },
                                       sortMembers ? 1 : 0, Int32(threads),
                                       &error, error.count)
                }
            }
        }
    }
    guard status == 0 else {
        throw TarError.io(cMessage(error))
    }
}

// Member operands for ZIP reading (-t, -x, -O). The C reader asks through a plain function
// pointer, which cannot capture, so the operands and the ones matched so far live here, in a
// Mutex like the other settings it consults. Set once per runZipRead, before the reader starts.
// ZIP 讀取（-t、-x、-O）的成員名稱。C 讀取端透過不能捕獲的函式指標詢問，所以名稱與目前已命中者
// 放在這裡，與它詢問的其他設定一樣收在 Mutex 中。每次 runZipRead 在讀取開始前設定一次。
private let zipSelectionBox = Mutex<(keys: [String], hit: Set<String>)>(([], []))

/// Whether a ZIP member is selected by the operands, by the tar reader's rule: an exact match
/// or anything under that directory, no wildcards. Records which operand matched.
/// ZIP 成員是否被名稱選中，規則與 tar 讀取端相同：完全相符，或位在該目錄之下，不展開萬用字元。
/// 並記下是哪個名稱命中。
private func zipMemberSelected(_ name: String) -> Bool {
    zipSelectionBox.withLock { s in
        guard !s.keys.isEmpty else { return true }
        let key = TarReader.selectionKey(name)
        guard let hit = s.keys.first(where: { key == $0 || key.hasPrefix($0 + "/") }) else {
            return false
        }
        s.hit.insert(hit)
        return true
    }
}

private func runZipRead(archivePath: String, extract: Bool, destDir: String,
                        toStdout: Bool, verbose: Bool, restoreMtime: Bool,
                        members: [String]) throws {
    zipSelectionBox.withLock { $0 = (members.map(TarReader.selectionKey), []) }
    // Create -C's target first. The tar extract path reaches its destination by
    // joining -C into each entry's path, so the directory-creation step makes
    // the whole chain on the way; the ZIP path hands -C to libarchive, which
    // chdir()s into it and fails outright if it is not already there. Same flag,
    // same command shape, opposite outcome -- and the README documents the
    // auto-creating one without scoping it to tar. Creating it here makes the
    // behaviour match the documentation rather than narrowing the documentation
    // to match one backend.
    // 先建立 -C 的目標。tar 解出路徑是把 -C 併入每個項目的路徑，故建立目錄那一步
    // 會沿途把整條路徑建出來；ZIP 路徑則是把 -C 交給 libarchive，由它 chdir() 進去，
    // 目錄不存在便直接失敗。同一個旗標、同樣的指令形狀，結果卻相反——而 README 記載
    // 的是會自動建立的那一種，且未限定只適用 tar。在此建立目錄，是讓行為符合文件，
    // 而非把文件縮限成只描述其中一個後端。
    if extract && !toStdout && !destDir.isEmpty && destDir != "." {
#if os(Windows)
        guard winMakeDirectories(destDir) else {
            throw TarError.io("cannot create directory '\(destDir)' / 無法建立目錄 '\(destDir)'")
        }
#else
        try? FileManager.default.createDirectory(atPath: destDir,
                                                 withIntermediateDirectories: true)
#endif
    }
    var error = [CChar](repeating: 0, count: 4096)
    let status = archivePath.withCString { archive in
        destDir.withCString { directory in
            cSwiftTarZipRead(archive, directory, extract ? 1 : 0, toStdout ? 1 : 0,
                             verbose ? 1 : 0,
                             restoreMtime ? 1 : 0,
                             tarStrict ? 1 : 0,
                             tarNoLinks ? 1 : 0,
                             { path, isDirectory in
                                 guard let path else { return 0 }
                                 let name = String(cString: path)
                                 // Selection first, then --exclude, as in TarReader.run.
                                 // 先看選取，再看 --exclude，與 TarReader.run 相同。
                                 guard zipMemberSelected(name) else { return 1 }
                                 return TarReader.memberIsExcluded(name,
                                                                   isDirectory: isDirectory != 0) ? 1 : 0
                             },
                             &error, error.count)
        }
    }
    guard status == 0 else {
        throw TarError.io(cMessage(error))
    }
    // A member operand never found is an error, reported after everything else, as on the tar path.
    // 找不到的成員名稱是錯誤，在其他一切完成後才回報，與 tar 路徑相同。
    let (keys, hit) = zipSelectionBox.withLock { ($0.keys, $0.hit) }
    let missing = keys.filter { !hit.contains($0) }
    for m in missing { eprint("swift_tar: \(m): not found in archive / 封存中找不到 \(m)") }
    if !missing.isEmpty {
        throw TarError.io("\(missing.count) member name(s) not found in archive / 封存中找不到 \(missing.count) 個成員名稱")
    }
}

/// Streaming chunk size for the decompression/extraction paths (decoder
/// loops, pipe pumps, tar-layer reads and file writes). Raised from 1 MiB
/// to 4 MiB to cut per-chunk call overhead on large archives.
/// 解壓／解出路徑的串流分塊大小（解碼迴圈、pipe 泵送、tar 層讀取與寫檔）。
/// 由 1 MiB 調升為 4 MiB，降低大型封存檔的每塊呼叫成本。
let DECODE_CHUNK = 1 << 22

// 4 MiB parallel chunk size for the tar stream. In a normal build this mirrors
// LZFSEv1.parallelChunkSize; defined locally so the --no-lzfse build (which does
// not compile the LZFSE library) still has it.
// tar 串流的 4 MiB 平行分塊大小。一般建置與 LZFSEv1.parallelChunkSize 相同；此處
// 本地定義，讓不編譯 LZFSE library 的 --no-lzfse 建置仍可使用。
let TAR_CHUNK_SIZE = 1 << 22

#if EXCLUDE_LZFSE
// The LZFSE library also provides eprint(); supply a local one when it is not
// compiled in (--no-lzfse). / LZFSE library 也提供 eprint()，未編入（--no-lzfse）
// 時在此提供本地版本。
// write(contentsOf:) rather than write(_:): the latter raises an Objective-C exception
// when the write fails (stderr on a full volume, a closed pipe), which Swift cannot catch,
// so the process aborts and the message it was about to give is lost.
// 用 write(contentsOf:) 而非 write(_:)：後者寫入失敗時（stderr 在滿的卷宗上、管線已關閉）
// 會拋出 Swift 攔不住的 Objective-C 例外，行程因此 abort，原本要印的訊息也一併遺失。
func eprint(_ message: String) {
    try? FileHandle.standardError.write(contentsOf: Data((message + "\n").utf8))
}
#endif

// Windows statically links zlib and zstd for in-process gzip and zstd. bzip2,
// xz, lz4, and lzip still shell out to CLI tools. The remaining C-library
// silgen declarations below are macOS/Linux-only.
// Windows 靜態連結 zlib 與 zstd，在程序內處理 gzip 與 zstd；bzip2、xz、lz4
// 與 lzip 仍呼叫外部 CLI 工具。以下其餘 C 庫 silgen 宣告僅用於 macOS/Linux。
#if !os(Windows)

// =================================================================
// MARK: - liblz4 frame API (silgen; standard LZ4 frame format)
// MARK: - liblz4 frame API（silgen 直接宣告；標準 LZ4 frame 格式）
// =================================================================

@_silgen_name("LZ4F_compressFrameBound")
private func LZ4F_compressFrameBound(_ srcSize: Int, _ prefs: UnsafeRawPointer?) -> Int
@_silgen_name("LZ4F_compressFrame")
private func LZ4F_compressFrame(_ dst: UnsafeMutableRawPointer, _ dstCap: Int,
                                _ src: UnsafeRawPointer, _ srcSize: Int,
                                _ prefs: UnsafeRawPointer?) -> Int
@_silgen_name("LZ4F_isError")
private func LZ4F_isError(_ code: Int) -> UInt32
@_silgen_name("LZ4F_createDecompressionContext")
private func LZ4F_createDecompressionContext(_ ctx: UnsafeMutablePointer<OpaquePointer?>,
                                             _ version: UInt32) -> Int
@_silgen_name("LZ4F_freeDecompressionContext")
private func LZ4F_freeDecompressionContext(_ ctx: OpaquePointer?) -> Int
@_silgen_name("LZ4F_decompress")
private func LZ4F_decompress(_ ctx: OpaquePointer?,
                             _ dst: UnsafeMutableRawPointer, _ dstSize: UnsafeMutablePointer<Int>,
                             _ src: UnsafeRawPointer, _ srcSize: UnsafeMutablePointer<Int>,
                             _ opts: UnsafeRawPointer?) -> Int

private let LZ4F_VERSION: UInt32 = 100

/// LZ4F_preferences_t (lz4frame.h): frameInfo is 7 fields / 32 bytes, then
/// compressionLevel, autoFlush, favorDecSpeed, reserved[3] -- 56 bytes in all. C enums
/// are int. Only contentChecksumFlag is set; zero everywhere else is lz4's default.
/// LZ4F_preferences_t（lz4frame.h）：frameInfo 為 7 個欄位、32 bytes，其後為
/// compressionLevel、autoFlush、favorDecSpeed、reserved[3]——共 56 bytes。C 的 enum
/// 為 int。只設定 contentChecksumFlag；其餘為 0，即 lz4 的預設值。
private struct LZ4FPreferences {
    var blockSizeID: Int32 = 0
    var blockMode: Int32 = 0
    var contentChecksumFlag: Int32 = 0
    var frameType: Int32 = 0
    var contentSize: UInt64 = 0
    var dictID: UInt32 = 0
    var blockChecksumFlag: Int32 = 0
    var compressionLevel: Int32 = 0
    var autoFlush: UInt32 = 0
    var favorDecSpeed: UInt32 = 0
    var reserved: (UInt32, UInt32, UInt32) = (0, 0, 0)
}

// =================================================================
// MARK: - libbz2 API (silgen; SDK ships libbz2.tbd + bzlib.h)
// MARK: - libbz2 API（silgen；SDK 內建 libbz2）
// =================================================================
// bz_stream layout mirrors <bzlib.h>; field order and alignment match the
// C definition exactly. / bz_stream 佈局精確對應 <bzlib.h>。

private struct BZStream {
    var next_in: UnsafeMutablePointer<CChar>? = nil
    var avail_in: UInt32 = 0
    var total_in_lo32: UInt32 = 0
    var total_in_hi32: UInt32 = 0
    var next_out: UnsafeMutablePointer<CChar>? = nil
    var avail_out: UInt32 = 0
    var total_out_lo32: UInt32 = 0
    var total_out_hi32: UInt32 = 0
    var state: UnsafeMutableRawPointer? = nil
    var bzalloc: UnsafeMutableRawPointer? = nil
    var bzfree: UnsafeMutableRawPointer? = nil
    var opaque: UnsafeMutableRawPointer? = nil
}

@_silgen_name("BZ2_bzBuffToBuffCompress")
private func BZ2_bzBuffToBuffCompress(_ dest: UnsafeMutablePointer<CChar>,
                                      _ destLen: UnsafeMutablePointer<UInt32>,
                                      _ source: UnsafeMutablePointer<CChar>, _ sourceLen: UInt32,
                                      _ blockSize100k: Int32, _ verbosity: Int32,
                                      _ workFactor: Int32) -> Int32
@_silgen_name("BZ2_bzDecompressInit")
private func BZ2_bzDecompressInit(_ strm: UnsafeMutableRawPointer, _ verbosity: Int32,
                                  _ small: Int32) -> Int32
@_silgen_name("BZ2_bzDecompress")
private func BZ2_bzDecompress(_ strm: UnsafeMutableRawPointer) -> Int32
@_silgen_name("BZ2_bzDecompressEnd")
private func BZ2_bzDecompressEnd(_ strm: UnsafeMutableRawPointer) -> Int32

private let BZ_OK: Int32 = 0
private let BZ_STREAM_END: Int32 = 4

// =================================================================
// MARK: - liblzma API (silgen; homebrew xz — covers xz / lzma-alone / lzip)
// MARK: - liblzma API（silgen；homebrew xz —— 涵蓋 xz／lzma-alone／lzip）
// =================================================================
// lzma_stream layout mirrors <lzma/base.h> (ABI-stable public struct).
// lzma_stream 佈局精確對應 <lzma/base.h>（公開且 ABI 穩定）。

private struct LZMAStream {
    var next_in: UnsafePointer<UInt8>? = nil
    var avail_in: Int = 0
    var total_in: UInt64 = 0
    var next_out: UnsafeMutablePointer<UInt8>? = nil
    var avail_out: Int = 0
    var total_out: UInt64 = 0
    var allocator: UnsafeRawPointer? = nil
    var internalState: UnsafeMutableRawPointer? = nil
    var reserved_ptr1: UnsafeMutableRawPointer? = nil
    var reserved_ptr2: UnsafeMutableRawPointer? = nil
    var reserved_ptr3: UnsafeMutableRawPointer? = nil
    var reserved_ptr4: UnsafeMutableRawPointer? = nil
    var reserved_int1: UInt64 = 0
    var reserved_int2: UInt64 = 0
    var reserved_int3: Int = 0
    var reserved_int4: Int = 0
    var reserved_enum1: UInt32 = 0
    var reserved_enum2: UInt32 = 0
}

@_silgen_name("lzma_stream_decoder")
private func lzma_stream_decoder(_ strm: UnsafeMutableRawPointer, _ memlimit: UInt64,
                                 _ flags: UInt32) -> Int32
@_silgen_name("lzma_alone_decoder")
private func lzma_alone_decoder(_ strm: UnsafeMutableRawPointer, _ memlimit: UInt64) -> Int32
@_silgen_name("lzma_lzip_decoder")
private func lzma_lzip_decoder(_ strm: UnsafeMutableRawPointer, _ memlimit: UInt64,
                               _ flags: UInt32) -> Int32
@_silgen_name("lzma_code")
private func lzma_code(_ strm: UnsafeMutableRawPointer, _ action: Int32) -> Int32
@_silgen_name("lzma_end")
private func lzma_end(_ strm: UnsafeMutableRawPointer)
@_silgen_name("lzma_stream_buffer_bound")
private func lzma_stream_buffer_bound(_ size: Int) -> Int
@_silgen_name("lzma_easy_buffer_encode")
private func lzma_easy_buffer_encode(_ preset: UInt32, _ check: Int32,
                                     _ allocator: UnsafeRawPointer?,
                                     _ input: UnsafePointer<UInt8>, _ inSize: Int,
                                     _ out: UnsafeMutablePointer<UInt8>,
                                     _ outPos: UnsafeMutablePointer<Int>, _ outSize: Int) -> Int32

private let LZMA_OK: Int32 = 0
private let LZMA_STREAM_END: Int32 = 1
private let LZMA_RUN: Int32 = 0
private let LZMA_FINISH: Int32 = 3
private let LZMA_CONCATENATED: UInt32 = 0x08
private let LZMA_CHECK_CRC64: Int32 = 4
private let LZMA_CHECK_NONE: Int32 = 0

#endif // !os(Windows)

// =================================================================
// MARK: - libzstd API (silgen; static libzstd on Windows, homebrew on macOS)
// MARK: - libzstd API（silgen；Windows 靜態 libzstd、macOS homebrew）
// =================================================================
// zstd runs in-process on ALL platforms — Windows links the static libzstd
// submodule (see build_zstd-win.zsh) instead of spawning one zstd.exe per chunk.
// zstd 在所有平台皆 in-process——Windows 連結靜態 libzstd submodule
// （見 build_zstd-win.zsh），不再每個 chunk 生一個 zstd.exe。

private struct ZSTDInBuffer {                 // ZSTD_inBuffer
    var src: UnsafeRawPointer? = nil
    var size: Int = 0
    var pos: Int = 0
}
private struct ZSTDOutBuffer {                // ZSTD_outBuffer
    var dst: UnsafeMutableRawPointer? = nil
    var size: Int = 0
    var pos: Int = 0
}

@_silgen_name("ZSTD_maxCLevel")
private func ZSTD_maxCLevel() -> Int32
@_silgen_name("ZSTD_compressBound")
private func ZSTD_compressBound(_ srcSize: Int) -> Int
@_silgen_name("ZSTD_createCCtx")
private func ZSTD_createCCtx() -> OpaquePointer?
@_silgen_name("ZSTD_freeCCtx")
private func ZSTD_freeCCtx(_ cctx: OpaquePointer?) -> Int
@_silgen_name("ZSTD_CCtx_setParameter")
private func ZSTD_CCtx_setParameter(_ cctx: OpaquePointer?, _ param: Int32, _ value: Int32) -> Int
@_silgen_name("ZSTD_compress2")
private func ZSTD_compress2(_ cctx: OpaquePointer?, _ dst: UnsafeMutableRawPointer, _ dstCap: Int,
                            _ src: UnsafeRawPointer, _ srcSize: Int) -> Int
private let ZSTD_c_compressionLevel: Int32 = 100   // zstd.h ZSTD_cParameter
private let ZSTD_c_checksumFlag: Int32 = 201       // zstd.h ZSTD_cParameter
@_silgen_name("ZSTD_isError")
private func ZSTD_isError(_ code: Int) -> UInt32
@_silgen_name("ZSTD_createDStream")
private func ZSTD_createDStream() -> OpaquePointer?
@_silgen_name("ZSTD_freeDStream")
private func ZSTD_freeDStream(_ zds: OpaquePointer?) -> Int
@_silgen_name("ZSTD_decompressStream")
private func ZSTD_decompressStream(_ zds: OpaquePointer?,
                                   _ output: UnsafeMutableRawPointer,
                                   _ input: UnsafeMutableRawPointer) -> Int
// For --zstd-parallel: find where one complete frame ends, how large it decodes to, and
// decode it in one call. / 供 --zstd-parallel 使用：找出一個完整 frame 的結尾、它解開後的
// 大小，並一次解完。
@_silgen_name("ZSTD_findFrameCompressedSize")
private func ZSTD_findFrameCompressedSize(_ src: UnsafeRawPointer?, _ srcSize: Int) -> Int
@_silgen_name("ZSTD_getFrameContentSize")
private func ZSTD_getFrameContentSize(_ src: UnsafeRawPointer?, _ srcSize: Int) -> UInt64
@_silgen_name("ZSTD_createDCtx")
private func ZSTD_createDCtx() -> OpaquePointer?
@_silgen_name("ZSTD_freeDCtx")
private func ZSTD_freeDCtx(_ dctx: OpaquePointer?) -> Int
@_silgen_name("ZSTD_decompressDCtx")
private func ZSTD_decompressDCtx(_ dctx: OpaquePointer?, _ dst: UnsafeMutableRawPointer?, _ dstCap: Int,
                                 _ src: UnsafeRawPointer?, _ srcSize: Int) -> Int

#if !os(Windows)

/// Resolve a CLI helper on POSIX platforms. Homebrew paths are included so a
/// non-login shell still finds tools such as lzip.
/// 在 POSIX 平台尋找外部 CLI helper；包含 Homebrew 路徑，讓非 login shell 也
/// 能找到 lzip 這類工具。
private func posixResolveExecutable(_ name: String) -> String? {
    if name.contains("/") {
        return FileManager.default.isExecutableFile(atPath: name) ? name : nil
    }
    let envPath = ProcessInfo.processInfo.environment["PATH"] ?? ""
    let searchDirs = envPath.split(separator: ":").map(String.init)
        + ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
    for dir in searchDirs {
        let candidate = "\(dir)/\(name)"
        if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
    }
    return nil
}

/// Run an external POSIX compressor: write `input` to stdin, collect stdout.
/// 呼叫 POSIX 外部壓縮工具：把 input 寫入 stdin，收集 stdout。
private func posixRunCompress(exe: String, args: [String], input: Data) -> Data? {
    guard let path = posixResolveExecutable(exe) else {
        eprint("swift_tar: '\(exe)' not found in PATH / 在 PATH 中找不到 '\(exe)'")
        return nil
    }
    guard subprocessesUsable() else { return nil }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
    process.standardInput = inPipe
    process.standardOutput = outPipe
    process.standardError = errPipe
    guard (try? process.run()) != nil else { return nil }
    let writeHandle = inPipe.fileHandleForWriting
    let writer = Thread {
        try? writeHandle.write(contentsOf: input)
        try? writeHandle.close()
    }
    writer.start()
    let output = outPipe.fileHandleForReading.readDataToEndOfFile()
    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        let msg = String(decoding: errData, as: UTF8.self)
        eprint("swift_tar: '\(exe)' exited \(process.terminationStatus): \(msg)")
        return nil
    }
    return output
}

#endif // !os(Windows)

// =================================================================
// MARK: - Windows process-based codec backend
// MARK: - Windows 版：外部程序壓縮引擎
// =================================================================
// Windows process backend for codecs that are not linked in-process
// (bzip2/xz/lz4/lzip, available via scoop). gzip and zstd use the static
// libraries declared above.
// Windows 外部程序 backend 用於未在程序內連結的 codec
//（bzip2/xz/lz4/lzip，由 scoop 提供）；gzip 與 zstd 使用上方宣告的靜態庫。
#if os(Windows)

/// Resolve an executable's full path by searching PATH (Process on Windows
/// needs a resolved path, not a bare command name).
/// 在 PATH 中搜尋執行檔完整路徑（Windows 上 Process 需要完整路徑，不能只給命令名稱）。
private func resolveExecutable(_ name: String) -> String? {
    let env = ProcessInfo.processInfo.environment
    let pathVar = env["Path"] ?? env["PATH"] ?? env["path"] ?? ""
    for dir in pathVar.split(separator: ";") {
        let candidate = "\(dir)\\\(name).exe"
        if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
    }
    return nil
}

/// Run an external compressor: write all of `input` to stdin, collect stdout.
/// 呼叫外部壓縮工具：把 input 全部寫入 stdin，收集 stdout。
private func winRunCompress(exe: String, args: [String], input: Data) -> Data? {
    guard let path = resolveExecutable(exe) else {
        eprint("swift_tar: '\(exe)' not found in PATH / 在 PATH 中找不到 '\(exe)'")
        return nil
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
    process.standardInput = inPipe
    process.standardOutput = outPipe
    process.standardError = errPipe
    guard (try? process.run()) != nil else { return nil }
    let writeHandle = inPipe.fileHandleForWriting
    // A dedicated queue avoids starving behind the concurrent compression
    // workers that are synchronously waiting for this pipe to drain.
    // 使用專用 queue，避免排在同步等待 pipe 排空的壓縮 worker 後方而飢餓。
    DispatchQueue(label: "swifttar.win.codec.stdin").async {
        try? writeHandle.write(contentsOf: input)
        try? writeHandle.close()
    }
    let output = outPipe.fileHandleForReading.readDataToEndOfFile()
    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        let msg = String(decoding: errData, as: UTF8.self)
        eprint("swift_tar: '\(exe)' exited \(process.terminationStatus): \(msg)")
        return nil
    }
    return output
}

/// Run an external decompressor: stream `prefix` + the rest of `input` to
/// stdin, stream stdout straight into `output`. Handles concatenated
/// members/streams the same way the stock CLI tools already do.
/// 呼叫外部解壓工具：把 prefix + input 剩餘部分串流進 stdin，stdout 直接串流進
/// output；串接的多成員/多串流沿用各工具原生行為處理。
private func winRunDecompress(exe: String, args: [String], input: FileHandle,
                              prefix: Data, output: FileHandle) -> Bool {
    guard let path = resolveExecutable(exe) else {
        eprint("swift_tar: '\(exe)' not found in PATH / 在 PATH 中找不到 '\(exe)'")
        return false
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
    process.standardInput = inPipe
    process.standardOutput = outPipe
    process.standardError = errPipe
    guard (try? process.run()) != nil else { return false }
    let writeHandle = inPipe.fileHandleForWriting
    // Keep pipe pumping independent of the filter-chain worker pool.
    // 讓 pipe 泵送不受 filter-chain worker pool 飢餓影響。
    DispatchQueue(label: "swifttar.win.codec.stdin").async {
        if !prefix.isEmpty { try? writeHandle.write(contentsOf: prefix) }
        while true {
            let part = input.readData(ofLength: DECODE_CHUNK)
            if part.isEmpty { break }
            try? writeHandle.write(contentsOf: part)
        }
        try? writeHandle.close()
    }
    let readHandle = outPipe.fileHandleForReading
    while true {
        let part = readHandle.readData(ofLength: DECODE_CHUNK)
        if part.isEmpty { break }
        if (try? output.write(contentsOf: part)) == nil { return false }
    }
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let msg = String(decoding: errData, as: UTF8.self)
        eprint("swift_tar: '\(exe)' exited \(process.terminationStatus): \(msg)")
        return false
    }
    return true
}

#endif // os(Windows)

// =================================================================
// MARK: - Codec selection (write side) / 壓縮引擎選擇（寫入端）
// =================================================================

/// Name suffixes of files whose contents are already compressed, for --skip-compressed.
/// Compared lowercased, so `.MP4` matches `.mp4`. The README's "Already-compressed
/// suffixes" section lists them with the reasons; keep the two in step.
///
/// Why: compressing these again gains nothing -- zstd stores their blocks raw -- and
/// decoding them is pure cost on the receiving side. Measured 2026-10-07 on an M4: 512 MiB
/// of random data through a pipe extracted at 2147 MB/s with `--zstd` and 1732 MB/s with
/// `--zstd-parallel`, where an uncompressed tar is limited only by the pipe.
///
/// --skip-compressed 使用的「內容已壓縮」檔名後綴。以小寫比較，所以 `.MP4` 也算 `.mp4`。
/// README 的「已壓縮的後綴」一節列出這些後綴與理由，兩邊要一起維護。
///
/// 為什麼：再壓縮一次毫無收益——zstd 會把它們的區塊原樣存放——而在接收端解碼純屬成本。
/// 2026-10-07 於 M4 實測：512 MiB 隨機資料經管線解出，`--zstd` 為 2147 MB/s、
/// `--zstd-parallel` 為 1732 MB/s，而未壓縮的 tar 只受管線本身限制。
let alreadyCompressedSuffixes: [String] = {
    var list = commonCompressedSuffixes
#if !EXCLUDE_LZFSE
    // Only in the full build: the public one must not carry the private engine's names,
    // which test_no_lzfse.zsh checks with `strings`. They were in the shared list at
    // first, and that check failed on bvx3 and other3.
    // 僅在完整版：公開版不得帶有私有引擎的名稱，test_no_lzfse.zsh 以 `strings` 檢查。它們
    // 起初放在共用清單中，那項檢查因 bvx3 與 other3 而失敗。
    list += [".lzfse.bvx3", ".lzfse.bvx3.lazy2", ".lzfse.bvx3.optimal",
             ".lzfse.other3", ".lzfse.other3.optimal3"]
#endif
    return list
}()

private let commonCompressedSuffixes: [String] = [
    // Compressed streams and archives (the formats ~/.zshrc's extract() recognises).
    // 壓縮串流與封存（~/.zshrc 的 extract() 所辨識的格式）。
    ".zip", ".zipx", ".gz", ".tgz", ".bz2", ".tbz2", ".tbz", ".xz", ".txz", ".7z", ".rar",
    ".zst", ".tzst", ".lz4", ".lz4a", ".lz", ".tlz", ".lzma", ".z", ".br", ".cab",
    ".lzfse", ".lzfse.apple",
    // Packages and documents that are zip or compressed containers inside.
    // 內部為 zip 或壓縮容器的套件與文件。
    ".jar", ".war", ".apk", ".aab", ".ipa", ".xip", ".whl", ".nupkg", ".epub",
    ".docx", ".xlsx", ".pptx", ".odt", ".ods", ".odp", ".dmg", ".pkg",
    // Video: MPEG-4 and other high-ratio codecs. / 影片：MPEG-4 與其他高壓縮率格式。
    ".mp4", ".m4v", ".mov", ".mkv", ".webm", ".avi", ".wmv", ".flv", ".mpg", ".mpeg",
    ".m2v", ".m2ts", ".mts", ".3gp", ".hevc", ".h264", ".h265",
    // Audio. / 音訊。
    ".mp3", ".aac", ".m4a", ".ogg", ".oga", ".opus", ".flac", ".wma",
    // Images. / 影像。
    ".jpg", ".jpeg", ".png", ".gif", ".webp", ".heic", ".heif", ".avif", ".jxl",
]

func hasAlreadyCompressedSuffix(_ name: String) -> Bool {
    let lower = name.lowercased()
    return alreadyCompressedSuffixes.contains { lower.hasSuffix($0) }
}

enum TarCodec {
    case none                       // plain tar / 純 tar
#if !EXCLUDE_LZFSE
    case other3(optimal: Bool)      // standard bvx2 blocks / 標準 bvx2 區塊
    case bvx3(optimal: Bool)        // private big-alphabet blocks / 私有大字母表區塊
#endif
    case gzip                       // zlib, gzip members / gzip 成員
    case bzip2                      // libbz2 streams / bzip2 串流
    case xz                         // liblzma xz streams / xz 串流
    case lzip                       // lzip streams via CLI / 透過 CLI 產生 lzip 串流
    case zstd                       // libzstd frames / zstd frame
    case lz4                        // liblz4 standard frames / 標準 LZ4 frame

    var isLZFSEFamily: Bool {
#if EXCLUDE_LZFSE
        return false
#else
        switch self { case .other3, .bvx3: return true; default: return false }
#endif
    }

    /// Compress one chunk into an independent, self-contained unit.
    /// All non-LZFSE outputs are standard concatenatable streams.
    /// 將一個分塊壓成獨立自足的單元；非 LZFSE 輸出皆為可串接的標準串流。
    func compressChunk(_ chunk: Data) -> Data? {
        switch self {
        case .none:
            return chunk
#if !EXCLUDE_LZFSE
        case .other3(let opt):
            return LZFSEv1.compressBody(chunk, strong: true, optimal3: opt)
        case .bvx3(let opt):
            return LZFSEv1.compressBody(chunk, strong: true, bvx3: true, optimal: opt)
#endif
        case .gzip:
            return gzipCompressMember(chunk)
        case .bzip2:
            return bzip2CompressStream(chunk)
        case .xz:
            return xzCompressStream(chunk)
        case .lzip:
            return lzipCompressStream(chunk)
        case .zstd:
            return zstdCompressFrame(chunk)
        case .lz4:
            return lz4CompressFrame(chunk)
        }
    }
}

// =================================================================
// MARK: - Write-side chunk compressors / 寫入端分塊壓縮器
// =================================================================
// Container framing follows libarchive's write filters: the C library
// supplies the primitive, we assemble one standalone stream per chunk.
// 容器框架仿 libarchive 的 write filter：C 庫提供原語，每分塊組一個獨立串流。

/// One complete gzip member per chunk (zlib windowBits=31 emits the container).
/// 每分塊一個完整 gzip 成員（windowBits=31 由 zlib 直接輸出 gzip 容器）。
func gzipCompressMember(_ input: Data, level: Int32 = 6) -> Data? {
    var strm = z_stream()
    guard deflateInit2_(&strm, level, Z_DEFLATED, 31, 8, Z_DEFAULT_STRATEGY,
                        ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { return nil }
    defer { deflateEnd(&strm) }
    // The member header's OS byte is set to 3 (Unix) on every platform. Left to zlib it is
    // whatever the build host is -- 19 on macOS, 3 on Linux, 10 on Windows -- so the same
    // input gave a different archive on each: measured on 2026-10-13, where tar, zstd and
    // LZFSE output was byte-identical between macOS and Linux and gzip alone was not.
    // 3 is what libarchive's own gzip write filter stores. The other header fields stay
    // as zlib writes them without a header: no name, no comment, time 0.
    // 成員檔頭的 OS 位元組在每個平台都設為 3（Unix）。交給 zlib 決定時它是建置主機的代碼
    // ——macOS 為 19、Linux 為 3、Windows 為 10——於是同一份輸入在各平台得到不同的封存檔：
    // 2026-10-13 實測，tar、zstd、LZFSE 的輸出在 macOS 與 Linux 之間逐位元組相同，唯獨
    // gzip 不同。3 也是 libarchive 自己的 gzip write filter 寫入的值。其餘檔頭欄位維持
    // zlib 在沒有指定檔頭時的寫法：沒有檔名、沒有註解、時間為 0。
    //
    // zlib keeps the pointer it is given and reads the header during deflate(), so the
    // header has to stay at one address until deflate() has returned; hence the closure.
    // zlib 會留著傳入的指標，到 deflate() 時才讀檔頭，所以檔頭必須在 deflate() 返回之前
    // 都待在同一個位址——這就是外層那個 closure 的用途。
    var head = gz_header()
    head.os = 3
    var out = Data(count: Int(deflateBound(&strm, uLong(input.count))) + 32)
    var written = 0
    let ok = withUnsafeMutablePointer(to: &head) { (headPtr: UnsafeMutablePointer<gz_header>) -> Bool in
        guard deflateSetHeader(&strm, headPtr) == Z_OK else { return false }
        return input.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Bool in
            out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) -> Bool in
                strm.next_in = UnsafeMutablePointer(mutating: src.bindMemory(to: UInt8.self).baseAddress)
                strm.avail_in = uInt(input.count)
                strm.next_out = dst.bindMemory(to: UInt8.self).baseAddress
                strm.avail_out = uInt(dst.count)
                let rc = deflate(&strm, Z_FINISH)
                written = dst.count - Int(strm.avail_out)
                return rc == Z_STREAM_END
            }
        }
    }
    guard ok else { return nil }
    return out.prefix(written)
}

/// One complete bzip2 stream per chunk (pbzip2-style concatenation).
/// 每分塊一個完整 bzip2 串流（pbzip2 式串接）。
func bzip2CompressStream(_ input: Data, blockSize100k: Int32 = 9) -> Data? {
#if os(Windows)
    return winRunCompress(exe: "bzip2", args: ["-\(blockSize100k)", "-c"], input: input)
#else
    var destLen = UInt32(input.count + input.count / 100 + 600)
    var out = Data(count: Int(destLen))
    var src = input   // BZ2 API wants a mutable source pointer / BZ2 API 需要可變來源指標
    let rc: Int32 = src.withUnsafeMutableBytes { s in
        out.withUnsafeMutableBytes { d in
            BZ2_bzBuffToBuffCompress(d.bindMemory(to: CChar.self).baseAddress!, &destLen,
                                     s.bindMemory(to: CChar.self).baseAddress!,
                                     UInt32(input.count), blockSize100k, 0, 0)
        }
    }
    guard rc == BZ_OK else { return nil }
    return out.prefix(Int(destLen))
#endif
}

/// One complete xz stream per chunk (xz multi-stream concatenation).
/// 每分塊一個完整 xz 串流（xz 多串流串接）。
func xzCompressStream(_ input: Data, preset: UInt32 = 6) -> Data? {
#if os(Windows)
    let noCheck = tarWriteChecksum ? [] : ["--check=none"]
    return winRunCompress(exe: "xz", args: ["-\(preset)"] + noCheck + ["-c"], input: input)
#else
    let bound = lzma_stream_buffer_bound(input.count)
    var out = Data(count: bound)
    var outPos = 0
    let check = tarWriteChecksum ? LZMA_CHECK_CRC64 : LZMA_CHECK_NONE
    let rc: Int32 = input.withUnsafeBytes { s in
        out.withUnsafeMutableBytes { d in
            lzma_easy_buffer_encode(preset, check, nil,
                                    s.bindMemory(to: UInt8.self).baseAddress!, input.count,
                                    d.bindMemory(to: UInt8.self).baseAddress!, &outPos, bound)
        }
    }
    guard rc == LZMA_OK else { return nil }
    return out.prefix(outPos)
#endif
}

/// One complete lzip stream per chunk. liblzma decodes lzip but does not
/// expose a lzip encoder here, so creation shells out to the lzip CLI.
/// 每分塊一個完整 lzip 串流。liblzma 可解 lzip，但此處未提供 lzip encoder，
/// 因此建立端呼叫 lzip CLI。
func lzipCompressStream(_ input: Data, level: Int32 = 6) -> Data? {
#if os(Windows)
    return winRunCompress(exe: "lzip", args: ["-\(level)", "-c"], input: input)
#else
    return posixRunCompress(exe: "lzip", args: ["-\(level)", "-c"], input: input)
#endif
}

/// One complete zstd frame per chunk (frames concatenate per spec).
/// 每分塊一個完整 zstd frame（依規格可串接）。
/// zstd compression level, set once by `--zstd-level` during CLI parsing and
/// read-only from then on, so the concurrent chunk compressors all see the same
/// value. Default 9 rather than zstd's own default of 3: this tool is compared
/// against `zstd -9` throughout, and while the level was silently pinned at 3
/// those comparisons measured a level gap and were read as an implementation
/// gap. Matching the level the comparisons assume makes the default honest; use
/// `--zstd-level 3` for zstd CLI parity. The upper bound comes from
/// `ZSTD_maxCLevel()` (22 with libzstd 1.5.x) rather than a literal, so it
/// tracks the linked library. Note the zstd CLI silently caps at 19 unless
/// `--ultra` is passed; the C API has no such gate, so `--zstd-level 22` here
/// really is 22.
/// zstd 壓縮等級，於 CLI 解析時由 `--zstd-level` 設定一次，其後唯讀，因此並發的
/// 分塊壓縮器都看到同一個值。預設為 9 而非 zstd 自身的 3：本工具全程與 `zstd -9`
/// 對照，而等級被靜默固定在 3 的那段期間，這些對照量到的其實是等級差異，卻被解讀
/// 為實作差異。讓預設值符合對照所假設的等級才誠實；若需與 zstd CLI 一致請用
/// `--zstd-level 3`。上限取自 `ZSTD_maxCLevel()`（libzstd 1.5.x 為 22）而非寫死的
/// 常數，以隨連結的函式庫變動。注意 zstd CLI 未加 `--ultra` 時會靜默降到 19；
/// C API 無此限制，故此處的 `--zstd-level 22` 確實是 22。
// 儲存於 Mutex 而非全域可變狀態：這些值在引數解析期間寫入一次，其後由工作執行緒
// 讀取。Swift 6 的嚴格並行檢查看不出這個時序，而以 nonisolated(unsafe) 告訴它
// 「別管」等於把檢查關掉。改用 Mutex 讓保證成為真的，代價是每次存取一次無競爭的
// 加解鎖——這些值每串流僅讀取數次，不在任何熱迴圈上。外層維持同名的計算屬性，
// 因此既有的呼叫點一處都不必改。
// Held in a Mutex rather than as global mutable state: written once while parsing
// arguments, read afterwards by worker threads. Telling Swift 6 to ignore that with
// nonisolated(unsafe) would switch the check off; a Mutex makes the guarantee real.
// The cost is one uncontended lock per access, and these are read a few times per
// stream, never in a hot loop. The computed property keeps every call site unchanged.
let zstdCompressionLevelBox = Mutex<Int32>(9)
/// 已警告過的 ".." 前綴，每個只警告一次（見 archiveName）。/ ".." prefixes already warned about, once each (see archiveName).
let tarDotDotWarned = Mutex<Set<String>>([])
/// -u 的封存端時間：秒與奈秒。/ -u's archived time: seconds and nanoseconds.
typealias TarUpdateStamp = (sec: UInt64, nanos: UInt32)
/// A pax mtime too large even for Int64. The reader stores it as this value, and
/// restorableTime refuses it, so the member reports "out of range" as it did when times were
/// UInt64 -- the kernel itself accepts Int64.max seconds silently (measured on macOS 27.2).
/// pax mtime 連 Int64 都放不下時，讀取端存成這個值，restorableTime 拒絕它，所以該成員一如時間為
/// UInt64 時回報「超出範圍」——核心本身會默默接受 Int64.max 秒（macOS 27.2 實測）。
let tarMtimeOutOfRange = Int64.max
#if !os(Windows)
/// The time_t to restore, or nil when out of range. / 要還原的 time_t；超出範圍時為 nil。
func restorableTime(_ seconds: Int64) -> time_t? {
    seconds == tarMtimeOutOfRange ? nil : time_t(exactly: seconds)
}
#endif
var zstdCompressionLevel: Int32 {
    get { zstdCompressionLevelBox.withLock { $0 } }
    set { zstdCompressionLevelBox.withLock { $0 = newValue } }
}

/// 解出檔案時是否原樣還原封存中的權限位元。
///
/// 預設為 true，也就是既有行為：`posixWriteFile` 一直是無條件以封存的 mode 開檔並
/// `fchmod`，等同 GNU tar 恆常帶著 `-p`。改變這個預設會改變今天所有能運作的用法，
/// 因此新增的是另一側——`--no-same-permissions` 讓權限改為套用行程的 umask，這正是
/// GNU tar 以非 root 身分解壓時的預設。
///
/// 為何以檔案層級變數而非逐層傳參：`posixWriteFile` 只有一個呼叫點，但它與旗標解析
/// 之間隔著約十個簽章。本檔已有 `zstdCompressionLevel` 等同樣形式的設定，沿用它比
/// 為一個布林值穿過整條呼叫鏈更小、也更貼近既有寫法。
///
/// Whether extraction restores the archive's permission bits verbatim.
///
/// Defaults to true, which is the existing behaviour: `posixWriteFile` has always
/// opened with the archive's mode and `fchmod`ed to it unconditionally, the
/// equivalent of GNU tar with `-p` always on. Changing that default would change
/// every use that works today, so what is added is the other side --
/// `--no-same-permissions` applies the process umask instead, which is what GNU
/// tar does by default when extracting as a non-root user.
///
/// A file-scope variable rather than a threaded parameter because
/// `posixWriteFile` has a single call site but sits roughly ten signatures away
/// from where flags are parsed. This file already configures
/// `zstdCompressionLevel` and others the same way; following that is smaller
/// than threading a Bool through the whole chain.
// 儲存於 Mutex 而非全域可變狀態：這些值在引數解析期間寫入一次，其後由工作執行緒
// 讀取。Swift 6 的嚴格並行檢查看不出這個時序，而以 nonisolated(unsafe) 告訴它
// 「別管」等於把檢查關掉。改用 Mutex 讓保證成為真的，代價是每次存取一次無競爭的
// 加解鎖——這些值每串流僅讀取數次，不在任何熱迴圈上。外層維持同名的計算屬性，
// 因此既有的呼叫點一處都不必改。
// Held in a Mutex rather than as global mutable state: written once while parsing
// arguments, read afterwards by worker threads. Telling Swift 6 to ignore that with
// nonisolated(unsafe) would switch the check off; a Mutex makes the guarantee real.
// The cost is one uncontended lock per access, and these are read a few times per
// stream, never in a hot loop. The computed property keeps every call site unchanged.
// -h/--dereference：與 tarRestorePermissions 同樣的持有方式與理由。
// -h/--dereference: held the same way and for the same reason as tarRestorePermissions.
// --exclude：可重複給定，故持有的是清單而非旗標。與其他設定同樣置於 Mutex 中，理由
// 相同：於引數解析期間寫入一次，其後由工作執行緒讀取。
// --exclude is repeatable, so this holds a list rather than a flag. In a Mutex for the
// same reason as the rest: written once while parsing, read afterwards.
let tarExcludePatternsBox = Mutex<[String]>([])
var tarExcludePatterns: [String] {
    get { tarExcludePatternsBox.withLock { $0 } }
    set { tarExcludePatternsBox.withLock { $0 = newValue } }
}

let tarDereferenceBox = Mutex<Bool>(false)
var tarDereference: Bool {
    get { tarDereferenceBox.withLock { $0 } }
    set { tarDereferenceBox.withLock { $0 = newValue } }
}

let tarRestorePermissionsBox = Mutex<Bool>(true)
var tarRestorePermissions: Bool {
    get { tarRestorePermissionsBox.withLock { $0 } }
    set { tarRestorePermissionsBox.withLock { $0 = newValue } }
}

// --zstd-parallel: decode zstd frames on several cores. Opt-in, so plain --zstd keeps the
// single-threaded stream decoder it has always had. Held like the other settings: written
// while parsing, read on the decode thread.
// --zstd-parallel：以多核心解碼 zstd frame。需明確指定，所以單純的 --zstd 維持一向的單執行緒
// 串流解碼。持有方式與其他設定相同：解析參數時寫入，解碼執行緒上讀取。
let tarZstdParallelBox = Mutex<Bool>(false)
var tarZstdParallel: Bool {
    get { tarZstdParallelBox.withLock { $0 } }
    set { tarZstdParallelBox.withLock { $0 = newValue } }
}

// Content checksums in what -c writes, on by default; --no-checksum turns them off. Only
// zstd, lz4 and xz make them optional: gzip, bzip2, lzip and ZIP always carry a CRC, and
// plain tar and the LZFSE codecs have nowhere to put one. Until 2026-10-07 zstd and lz4
// frames were written without one, so a corrupted chunk decoded "successfully" to wrong
// bytes and exited 0. Held like the other settings: written while parsing, read by the
// chunk compressors.
// -c 寫出的內容校驗碼，預設開啟；--no-checksum 關閉。只有 zstd、lz4 與 xz 可選：gzip、
// bzip2、lzip 與 ZIP 一律帶 CRC，純 tar 與 LZFSE 系列則無處可放。在 2026-10-07 之前，zstd
// 與 lz4 的 frame 不帶校驗碼，於是損壞的分塊會「成功」解出錯誤的位元組並以 0 結束。持有方式
// 與其他設定相同：解析參數時寫入，分塊壓縮器讀取。
let tarWriteChecksumBox = Mutex<Bool>(true)
var tarWriteChecksum: Bool {
    get { tarWriteChecksumBox.withLock { $0 } }
    set { tarWriteChecksumBox.withLock { $0 = newValue } }
}

// -x exits non-zero when it skipped a member; --no-strict restores exit 0. Strict by default
// since 2026-10-08 (the user's decision): until then a skipped member left the status at 0,
// so multissh, which judges a transfer by the status alone, reported files that never
// landed as transferred. A member left out by --exclude is not a skip -- the caller asked
// for it -- and a member refused for an unsafe path is one: from the receiving end it is
// data that did not arrive. Held like the other settings.
// -x 略過成員時以非 0 結束；--no-strict 回到以 0 結束。自 2026-10-08 起預設嚴格（使用者決定）：
// 在此之前略過成員時退出碼維持 0，所以只看退出碼判斷傳輸的 multissh，會把沒有落地的檔案回報為
// 已傳輸。--exclude 排除的成員不算略過——那是呼叫端要求的；因不安全路徑而被拒絕的成員算——從
// 接收端看，那就是沒送到的資料。持有方式與其他設定相同。
let tarStrictBox = Mutex<Bool>(true)
var tarStrict: Bool {
    get { tarStrictBox.withLock { $0 } }
    set { tarStrictBox.withLock { $0 = newValue } }
}

// --no-links: -x creates no symlink or hard link member; each one is named on stderr instead.
// Added 2026-10-23 for LiveFiles, which extracts untrusted uploads: -x already refuses to
// write THROUGH a symlink, but it still created one pointing outside the destination
// (`portal -> ../..`, exit 0), leaving an outward link in the caller's tree. Like --exclude,
// a link dropped this way was asked for, so it is not a skip for --strict; a link with an
// unsafe name is still refused as unsafe and still counts. Held like the other settings.
// --no-links：-x 不建立任何符號連結或硬連結成員，改為逐一在 stderr 報出名稱。2026-10-23 為
// LiveFiles 加入，它要解開不可信的上傳：-x 本來就拒絕穿過 symlink 寫入，但仍會建立指向目的地之外
// 的 symlink（`portal -> ../..`，以 0 結束），在呼叫端的目錄樹裡留下向外的連結。與 --exclude
// 相同，以此丟掉的連結是呼叫端要求的，不算 --strict 的略過；名稱不安全的連結仍以不安全路徑拒絕，
// 仍然計數。持有方式與其他設定相同。
let tarNoLinksBox = Mutex<Bool>(false)
var tarNoLinks: Bool {
    get { tarNoLinksBox.withLock { $0 } }
    set { tarNoLinksBox.withLock { $0 = newValue } }
}

func zstdCompressFrame(_ input: Data, level: Int32 = zstdCompressionLevel) -> Data? {
    // ZSTD_compress has no way to ask for a checksum, hence a context and ZSTD_compress2.
    // ZSTD_compress 無法要求校驗碼，故改用 context 與 ZSTD_compress2。
    guard let cctx = ZSTD_createCCtx() else { return nil }
    defer { _ = ZSTD_freeCCtx(cctx) }
    guard ZSTD_isError(ZSTD_CCtx_setParameter(cctx, ZSTD_c_compressionLevel, level)) == 0,
          ZSTD_isError(ZSTD_CCtx_setParameter(cctx, ZSTD_c_checksumFlag,
                                              tarWriteChecksum ? 1 : 0)) == 0 else { return nil }
    let bound = ZSTD_compressBound(input.count)
    var out = Data(count: bound)
    let n: Int = input.withUnsafeBytes { s in
        out.withUnsafeMutableBytes { d in
            ZSTD_compress2(cctx, d.baseAddress!, bound, s.baseAddress!, input.count)
        }
    }
    guard ZSTD_isError(n) == 0 else { return nil }
    return out.prefix(n)
}

/// One standard LZ4 frame per chunk (magic 0x184D2204).
/// 每分塊一個標準 LZ4 frame（magic 0x184D2204）。
func lz4CompressFrame(_ input: Data) -> Data? {
#if os(Windows)
    // The lz4 CLI writes a content checksum unless told not to.
    // lz4 CLI 預設寫入內容校驗碼，需明確關閉。
    let noCrc = tarWriteChecksum ? [] : ["--no-frame-crc"]
    return winRunCompress(exe: "lz4", args: ["-9", "-q"] + noCrc + ["-c", "-"], input: input)
#else
    var prefs = LZ4FPreferences()
    prefs.contentChecksumFlag = tarWriteChecksum ? 1 : 0
    precondition(MemoryLayout<LZ4FPreferences>.size == 56, "LZ4F_preferences_t layout")
    let bound = withUnsafePointer(to: &prefs) { LZ4F_compressFrameBound(input.count, $0) }
    var out = Data(count: bound)
    let n: Int = input.withUnsafeBytes { src in
        out.withUnsafeMutableBytes { dst in
            withUnsafePointer(to: &prefs) { p in
                LZ4F_compressFrame(dst.baseAddress!, bound, src.baseAddress!, input.count, p)
            }
        }
    }
    guard LZ4F_isError(n) == 0 else { return nil }
    return out.prefix(n)
#endif
}

// =================================================================
// MARK: - ByteReader: buffered pull-reader for filter implementations
// MARK: - ByteReader：filter 實作用的緩衝式讀取器
// =================================================================

final class ByteReader {
    private let fh: FileHandle
    private var buf: Data
    private var pos = 0

    init(_ fh: FileHandle, prefix: Data) {
        self.fh = fh
        self.buf = prefix
    }

    /// Ensure at least n bytes are buffered; returns false at EOF-short.
    /// 確保緩衝內至少 n 位元組；資料不足時回傳 false。
    func ensure(_ n: Int) -> Bool {
        while buf.count - pos < n {
            guard let part = try? fh.read(upToCount: max(n - (buf.count - pos), 1 << 16)),
                  !part.isEmpty else { return false }
            if pos > 0 { buf.removeFirst(pos); pos = 0 }
            buf.append(part)
        }
        return true
    }

    // `buf` 的索引不從 0 開始：Data.removeFirst 以切片實作，之後 startIndex 等於移掉的位元組
    // 數；由前綴切片傳入時亦然。所以一律以 `buf.startIndex + pos` 取值，與 readByte 相同。
    // 0.1.4 的 peek 與 readSome 用相對位置當絕對索引：header 超過 64 KiB 的 RPM 讀到錯位
    // 的資料，或直接越界 trap。（2026-10-31 審查 M9）
    // `buf`'s indices do not start at 0: Data.removeFirst slices, leaving startIndex
    // at the count removed, and a prefix passed in as a slice is the same. So every
    // access is `buf.startIndex + pos`, as readByte already did. In 0.1.4 peek and
    // readSome used the relative position as an absolute index: an RPM with a header
    // over 64 KiB read shifted data or trapped out of bounds. (2026-10-31 review M9)
    func peek(_ n: Int) -> Data? {
        guard ensure(n) else { return nil }
        let at = buf.startIndex + pos
        return buf.subdata(in: at..<at + n)
    }

    func skip(_ n: Int) -> Bool {
        guard ensure(n) else { return false }
        pos += n
        return true
    }

    func readByte() -> UInt8? {
        guard ensure(1) else { return nil }
        let b = buf[buf.startIndex + pos]
        pos += 1
        return b
    }

    /// Read up to n bytes (whatever is available); nil at EOF.
    /// 讀取至多 n 位元組（有多少讀多少）；EOF 回傳 nil。
    func readSome(_ n: Int) -> Data? {
        if buf.count - pos == 0 {
            guard let part = try? fh.read(upToCount: n), !part.isEmpty else { return nil }
            return part
        }
        let take = min(n, buf.count - pos)
        let at = buf.startIndex + pos
        let out = buf.subdata(in: at..<at + take)
        pos += take
        return out
    }

    /// Read one text line (without "\n"); nil at EOF with no data.
    /// 讀取一行文字（不含換行）；EOF 且無資料時回傳 nil。
    func readLine(maxLen: Int = 1 << 16) -> String? {
        var line = Data()
        while line.count < maxLen, let b = readByte() {
            if b == UInt8(ascii: "\n") {
                if line.last == UInt8(ascii: "\r") { line.removeLast() }
                return String(decoding: line, as: UTF8.self)
            }
            line.append(b)
        }
        return line.isEmpty ? nil : String(decoding: line, as: UTF8.self)
    }
}

// =================================================================
// MARK: - Read filters (libarchive read-filter ports) / 讀取端 filter
// =================================================================
// All share one shape: (input, prefix, output) -> Bool.
// 統一介面：(輸入, 已嗅探前綴, 輸出) -> 成功與否。

/// Sequential multi-member gzip decode. / 循序解多成員 gzip。
func gzipDecodeStream(input: FileHandle, prefix: Data, output: FileHandle) -> Bool {
    var strm = z_stream()
    guard inflateInit2_(&strm, 15 + 32, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK
    else { return false }
    defer { inflateEnd(&strm) }
    var outBuf = [UInt8](repeating: 0, count: DECODE_CHUNK)
    var atBoundary = true
    // atBoundary alone cannot tell "nothing to decode" from "the stream was cut
    // before it produced anything". It starts true and only flips on output, so
    // a .tar.gz truncated to its 10-byte header decoded to zero bytes, returned
    // success, and the tar layer above saw a clean empty archive: `-t` printed
    // nothing and exited 0 where bsdtar exits 1. Measured on a 132-byte archive:
    // truncated to 10, 20 or 30 bytes it passed; from 50 bytes on there was
    // enough deflate data for inflate itself to fail, and the two agreed again.
    //
    // An empty source is a legal empty archive and must stay exit 0; a non-empty
    // source that never reaches Z_STREAM_END is truncated, whether or not it
    // managed to emit bytes first.
    // 單靠 atBoundary 無法分辨「沒有東西要解」與「串流在產出任何內容之前就被切斷」。
    // 它初值為 true 且僅在產出時翻轉，故一個被截斷至 10 位元組標頭的 .tar.gz 會解出零
    // 位元組並回報成功，上層 tar 因而看到一個乾淨的空封存：`-t` 不印任何內容並以 0
    // 結束，而 bsdtar 為 1。以 132 位元組的封存實測：截斷至 10、20、30 位元組時皆通過；
    // 自 50 位元組起 deflate 資料已足以讓 inflate 自身失敗，兩者遂又一致。
    //
    // 空來源是合法的空封存，必須維持離開碼 0；非空來源若從未抵達 Z_STREAM_END 即為
    // 截斷，無論它先前是否已吐出位元組。
    var sawInput = false
    var sawStreamEnd = false
    let reader = ByteReader(input, prefix: prefix)
    // autoreleasepool: per-chunk reads and Data(bytes:count:) writes are
    // autoreleased; drain each iteration to keep decode RSS bounded.
    // autoreleasepool：逐塊讀取與 Data(bytes:count:) 寫出皆為 autoreleased；
    // 每輪排空以維持 decode RSS 上限。
    while true {
        var eof = false
        var failed = false
        autoreleasepool {
            guard var inBuf = reader.readSome(DECODE_CHUNK).map({ [UInt8]($0) }) else {
                eof = true
                return
            }
            if !inBuf.isEmpty { sawInput = true }
            var consumed = 0
            let ok: Bool = inBuf.withUnsafeMutableBufferPointer { ib in
                while consumed < ib.count {
                    strm.next_in = ib.baseAddress! + consumed
                    strm.avail_in = uInt(ib.count - consumed)
                    var rc: Int32 = Z_OK
                    let produced: Int = outBuf.withUnsafeMutableBufferPointer { ob -> Int in
                        strm.next_out = ob.baseAddress
                        strm.avail_out = uInt(ob.count)
                        rc = inflate(&strm, Z_NO_FLUSH)
                        return ob.count - Int(strm.avail_out)
                    }
                    consumed = ib.count - Int(strm.avail_in)
                    if produced > 0 {
                        if (try? output.write(contentsOf: Data(bytes: outBuf, count: produced))) == nil { return false }
                        atBoundary = false
                    }
                    if rc == Z_STREAM_END {
                        inflateReset(&strm)
                        atBoundary = true
                        sawStreamEnd = true
                    } else if rc == Z_OK || rc == Z_BUF_ERROR {
                        if rc == Z_BUF_ERROR && strm.avail_in == 0 && produced == 0 { break }
                    } else {
                        return false
                    }
                }
                return true
            }
            if !ok { failed = true }
        }
        if failed { return false }
        if eof { break }
    }
    if sawInput && !sawStreamEnd { return false }
    return atBoundary
}

/// Sequential multi-stream bzip2 decode (pbzip2-style concatenation).
/// 循序解多串流 bzip2（pbzip2 式串接）。
func bzip2DecodeStream(input: FileHandle, prefix: Data, output: FileHandle) -> Bool {
#if os(Windows)
    return winRunDecompress(exe: "bzip2", args: ["-dc"], input: input, prefix: prefix, output: output)
#else
    var strm = BZStream()
    guard withUnsafeMutablePointer(to: &strm, { BZ2_bzDecompressInit($0, 0, 0) }) == BZ_OK
    else { return false }
    var open = true
    defer { if open { _ = withUnsafeMutablePointer(to: &strm) { BZ2_bzDecompressEnd($0) } } }
    var outBuf = [UInt8](repeating: 0, count: DECODE_CHUNK)
    var atBoundary = true
    let reader = ByteReader(input, prefix: prefix)
    while var inBuf = reader.readSome(DECODE_CHUNK).map({ [UInt8]($0) }) {
        var consumed = 0
        let ok: Bool = inBuf.withUnsafeMutableBufferPointer { ib in
            while consumed < ib.count {
                var rc: Int32 = BZ_OK
                var produced = 0
                let consumedBefore = consumed
                outBuf.withUnsafeMutableBufferPointer { ob in
                    withUnsafeMutablePointer(to: &strm) { sp in
                        sp.pointee.next_in = UnsafeMutableRawPointer(ib.baseAddress! + consumed)
                            .assumingMemoryBound(to: CChar.self)
                        sp.pointee.avail_in = UInt32(ib.count - consumed)
                        sp.pointee.next_out = UnsafeMutableRawPointer(ob.baseAddress!)
                            .assumingMemoryBound(to: CChar.self)
                        sp.pointee.avail_out = UInt32(ob.count)
                        rc = BZ2_bzDecompress(sp)
                        consumed = ib.count - Int(sp.pointee.avail_in)
                        produced = ob.count - Int(sp.pointee.avail_out)
                    }
                }
                // Consuming input leaves the boundary, not only producing output: libbz2 emits
                // nothing until a whole block (up to 900k) is in, so a stream cut inside its first
                // block consumed everything, produced nothing, and was reported as a clean end --
                // `head -c 500 x.tar.bz2` listed 0 members with exit 0 (2026-10-31 review M2; gzip
                // had the same shape, fixed in 48a44ec).
                // 吃進輸入就離開了邊界，不只產生輸出時才算：libbz2 要等整個區塊（最多 900k）到齊才吐出
                // 資料，所以在第一個區塊內截斷的串流會吃光輸入、什麼也不產生，並被當成正常結束——
                // `head -c 500 x.tar.bz2` 列出 0 個成員並以 0 結束（2026-10-31 審查 M2；gzip 有同形
                // 問題，已於 48a44ec 修正）。
                if consumed > consumedBefore { atBoundary = false }
                if produced > 0 {
                    if (try? output.write(contentsOf: Data(bytes: outBuf, count: produced))) == nil { return false }
                    atBoundary = false
                }
                if rc == BZ_STREAM_END {
                    // next concatenated stream: re-init / 換下一段串流：重新初始化
                    _ = withUnsafeMutablePointer(to: &strm) { BZ2_bzDecompressEnd($0) }
                    strm = BZStream()
                    guard withUnsafeMutablePointer(to: &strm, { BZ2_bzDecompressInit($0, 0, 0) }) == BZ_OK
                    else { open = false; return false }
                    atBoundary = true
                } else if rc != BZ_OK {
                    return false
                } else if produced == 0 && consumed == ib.count {
                    break
                }
            }
            return true
        }
        if !ok { return false }
    }
    return atBoundary
#endif
}

/// liblzma-family decode: .xz / .lzma (alone) / .lz (lzip).
/// liblzma 家族解碼：.xz／.lzma（alone）／.lz（lzip）。
enum LZMAKind { case xz, alone, lzip }
func lzmaDecodeStream(kind: LZMAKind, input: FileHandle, prefix: Data, output: FileHandle) -> Bool {
#if os(Windows)
    switch kind {
    case .xz:    return winRunDecompress(exe: "xz", args: ["-dc"], input: input, prefix: prefix, output: output)
    case .alone: return winRunDecompress(exe: "xz", args: ["-dc", "--format=lzma"], input: input, prefix: prefix, output: output)
    case .lzip:  return winRunDecompress(exe: "lzip", args: ["-dc"], input: input, prefix: prefix, output: output)
    }
#else
    var strm = LZMAStream()
    let initRC: Int32 = withUnsafeMutablePointer(to: &strm) { sp in
        switch kind {
        case .xz:    return lzma_stream_decoder(sp, UInt64.max, LZMA_CONCATENATED)
        case .alone: return lzma_alone_decoder(sp, UInt64.max)
        case .lzip:  return lzma_lzip_decoder(sp, UInt64.max, LZMA_CONCATENATED)
        }
    }
    guard initRC == LZMA_OK else { return false }
    defer { withUnsafeMutablePointer(to: &strm) { lzma_end($0) } }
    var outBuf = [UInt8](repeating: 0, count: DECODE_CHUNK)
    var ended = false
    let reader = ByteReader(input, prefix: prefix)
    var pending: [UInt8]? = reader.readSome(DECODE_CHUNK).map { [UInt8]($0) }
    while let inBuf = pending {
        let next = reader.readSome(DECODE_CHUNK).map { [UInt8]($0) }
        let action: Int32 = next == nil ? LZMA_FINISH : LZMA_RUN
        var consumed = 0
        let ok: Bool = inBuf.withUnsafeBufferPointer { ib in
            while consumed < ib.count || (action == LZMA_FINISH && !ended) {
                var rc: Int32 = LZMA_OK
                var produced = 0
                outBuf.withUnsafeMutableBufferPointer { ob in
                    withUnsafeMutablePointer(to: &strm) { sp in
                        sp.pointee.next_in = ib.baseAddress! + consumed
                        sp.pointee.avail_in = ib.count - consumed
                        sp.pointee.next_out = ob.baseAddress!
                        sp.pointee.avail_out = ob.count
                        rc = lzma_code(sp, action)
                        consumed = ib.count - sp.pointee.avail_in
                        produced = ob.count - sp.pointee.avail_out
                    }
                }
                if produced > 0 {
                    if (try? output.write(contentsOf: Data(bytes: outBuf, count: produced))) == nil { return false }
                }
                if rc == LZMA_STREAM_END { ended = true; break }
                if rc != LZMA_OK { return false }
                if produced == 0 && consumed == ib.count && action == LZMA_RUN { break }
            }
            return true
        }
        if !ok { return false }
        if ended { break }
        pending = next
        if next == nil { break }
    }
    // .alone has no CONCATENATED mode; reaching clean EOF is acceptable.
    // .alone 無 CONCATENATED 模式；讀至 EOF 即視為結束。
    return ended || kind == .alone
#endif
}

/// Read up to `count` bytes into memory the caller owns and reuses. 0 at end of input, nil
/// on a read error.
///
/// Why not FileHandle.read(upToCount:): it returns a fresh Data every call, and on macOS a
/// multi-MiB allocation is fresh VM, so every page of every chunk is faulted in once. On
/// incompressible input, where decoding is little more than a copy, that was most of the
/// time -- measured 2026-10-07 on 1 GiB of random data: `--cat --zstd` took 133k page
/// reclaims and `--zstd-parallel` 330k, i.e. 2 and 5 times the input, and the parallel
/// decoder ran slower than the single-threaded one. Windows keeps the FileHandle path.
///
/// 讀取至多 `count` 位元組，放進呼叫端持有並重複使用的記憶體。輸入結束時回傳 0，讀取錯誤時
/// 回傳 nil。
///
/// 為什麼不用 FileHandle.read(upToCount:)：它每次都回傳新的 Data，而在 macOS 上數 MiB 的配置
/// 是全新的 VM，所以每個區塊的每一頁都要 fault 一次。在不可壓縮的輸入上，解碼幾乎只是複製，
/// 這就成了大部分的時間——2026-10-07 以 1 GiB 隨機資料實測：`--cat --zstd` 有 133k 次 page
/// reclaim，`--zstd-parallel` 有 330k 次，分別是輸入的 2 倍與 5 倍，而平行解碼器比單執行緒的
/// 還慢。Windows 維持 FileHandle 的路徑。
private func readInto(_ fh: FileHandle, _ dst: UnsafeMutableRawPointer, _ count: Int) -> Int? {
#if os(Windows)
    guard let part = try? fh.read(upToCount: count), !part.isEmpty else { return 0 }
    part.copyBytes(to: dst.assumingMemoryBound(to: UInt8.self), count: part.count)
    return part.count
#else
    while true {
        let n = read(fh.fileDescriptor, dst, count)
        if n >= 0 { return n }
        if errno != EINTR { return nil }
    }
#endif
}

/// Write `count` bytes straight from memory the caller keeps, without copying them into a
/// Data first. / 直接從呼叫端持有的記憶體寫出 `count` 位元組，不先複製進 Data。
private func writeFrom(_ fh: FileHandle, _ src: UnsafeRawPointer, _ count: Int) -> Bool {
    let view = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: src), count: count,
                    deallocator: .none)
    return (try? fh.write(contentsOf: view)) != nil
}

/// zstd streaming decode (handles back-to-back frames). Both buffers are allocated once
/// and reused; see readInto for why.
/// zstd 串流解碼（自動處理背靠背 frame）。兩個緩衝區只配置一次並重複使用，原因見 readInto。
func zstdDecodeStream(input: FileHandle, prefix: Data, output: FileHandle) -> Bool {
    guard let zds = ZSTD_createDStream() else { return false }
    defer { _ = ZSTD_freeDStream(zds) }
    let inBuf = UnsafeMutableRawPointer.allocate(byteCount: DECODE_CHUNK, alignment: 64)
    let outBuf = UnsafeMutableRawPointer.allocate(byteCount: DECODE_CHUNK, alignment: 64)
    defer { inBuf.deallocate(); outBuf.deallocate() }
    var lastRet = 0
    // Keep calling while input remains or the last call filled the output buffer: in the
    // second case zstd may still hold decoded bytes it could not hand over.
    // 只要還有輸入、或上一次呼叫把輸出緩衝填滿，就繼續呼叫：後者表示 zstd 可能還留著解出
    // 卻來不及交出的位元組。
    func feed(_ src: UnsafeRawPointer?, _ count: Int) -> Bool {
        var inB = ZSTDInBuffer(src: src, size: count, pos: 0)
        var full = false
        while inB.pos < inB.size || full {
            var outB = ZSTDOutBuffer(dst: outBuf, size: DECODE_CHUNK, pos: 0)
            let inBefore = inB.pos
            let ret = ZSTD_decompressStream(zds, &outB, &inB)
            if ZSTD_isError(ret) != 0 { return false }
            // 只採用有進展的呼叫的回傳值。frame 剛好在輸出緩衝填滿時結束，會多呼叫一次；那次
            // 什麼都沒做，回傳的是下一個 frame 標頭大小的提示（非 0），蓋掉了表示「frame 完整」
            // 的 0。0.1.4 因此把解開後恰為 4 MiB 倍數、且高度可壓縮的合法 .zst 判為解碼失敗。
            // （2026-10-31，審查時另外發現）
            // Only a call that made progress sets lastRet. A frame ending exactly as the
            // output buffer fills costs one more call; that call does nothing and returns a
            // hint for the next frame header (non-zero), which overwrote the 0 meaning
            // "frame complete". 0.1.4 therefore failed a valid, highly compressible .zst
            // whose decoded size is a multiple of 4 MiB. (2026-10-31, found during review)
            if outB.pos > 0 || inB.pos != inBefore { lastRet = ret }
            if outB.pos > 0 && !writeFrom(output, outBuf, outB.pos) { return false }
            full = outB.pos == outB.size
            if outB.pos == 0 && inB.pos == inB.size { break }
        }
        return true
    }
    if !prefix.isEmpty {
        guard prefix.withUnsafeBytes({ feed($0.baseAddress, $0.count) }) else { return false }
    }
    while true {
        guard let n = readInto(input, inBuf, DECODE_CHUNK) else { return false }
        if n == 0 { break }
        guard feed(inBuf, n) else { return false }
    }
    return lastRet == 0   // 0 ⟺ frame boundary at EOF / EOF 落在 frame 邊界
}

/// Largest decoded size a --zstd-parallel worker decodes in one call. A frame above it, or
/// one whose header gives no size, never reaches a worker: zstdDecodeStreamParallel hands
/// it and everything after it to the stream decoder (2026-10-31 review M10).
/// --zstd-parallel 工作執行緒一次解開的最大大小。超過它、或標頭沒有載明大小的 frame 不會
/// 交給工作執行緒：zstdDecodeStreamParallel 從它起交給串流解碼器（2026-10-31 審查 M10）。
private let zstdOneShotLimit: UInt64 = 256 << 20

/// Decode one complete zstd frame whose header states a decoded size of at most
/// `zstdOneShotLimit` (swift_tar's per-chunk frames do, through ZSTD_compress), in one call.
/// Returns false on any error. Until 2026-10-31 a frame without a stated size was streamed
/// here into an output array doubled without bound; such frames no longer get here.
///
/// 一次解開一個完整的 zstd frame，其標頭載明的大小不超過 `zstdOneShotLimit`（swift_tar 逐塊
/// 寫出的 frame 經由 ZSTD_compress，都有載明）。任何錯誤回傳 false。2026-10-31 之前，沒有載明
/// 大小的 frame 會在這裡串流解進一個無上限倍增的輸出陣列；這種 frame 現在不會進到這裡。
///
/// The frame is `slot.input[0..<inputCount]` and the result goes to
/// `slot.output[0..<outputCount]`. Both arrays, and the decoding context, belong to the
/// slot and are reused frame after frame, so a steady stream allocates nothing:
/// ZSTD_decompress, used before, also created and freed a context on every call.
/// frame 位於 `slot.input[0..<inputCount]`，結果寫入 `slot.output[0..<outputCount]`。兩個
/// 陣列與解碼 context 都屬於槽位，一個 frame 接一個重複使用，所以穩定的串流不再配置任何
/// 記憶體——先前使用的 ZSTD_decompress 每次呼叫也都會建立並釋放一個 context。
private func zstdDecodeFrame(_ slot: inout ZstdSlot) -> Bool {
    let n = slot.inputCount
    // Unknown (UInt64.max) and error (UInt64.max - 1) are both above the limit.
    // 未知（UInt64.max）與錯誤（UInt64.max - 1）都大於上限。
    let size = slot.input.withUnsafeBytes { ZSTD_getFrameContentSize($0.baseAddress, n) }
    guard size <= zstdOneShotLimit else { return false }
    if slot.dctx == nil { slot.dctx = ZSTD_createDCtx() }
    guard let dctx = slot.dctx else { return false }
    let want = Int(size)
    if slot.output.count < want { slot.output = [UInt8](repeating: 0, count: want) }
    let got = slot.output.withUnsafeMutableBytes { o in
        slot.input.withUnsafeBytes { i in
            ZSTD_decompressDCtx(dctx, o.baseAddress, want, i.baseAddress, n)
        }
    }
    guard ZSTD_isError(got) == 0, got == want else { return false }
    slot.outputCount = want
    return true
}

/// One in-flight frame's buffers and decoding context; see zstdDecodeFrame.
/// 一個進行中 frame 的緩衝區與解碼 context；見 zstdDecodeFrame。
private struct ZstdSlot {
    var input: [UInt8] = []
    var inputCount = 0
    var output: [UInt8] = []
    var outputCount = 0
    var ok = false
    var dctx: OpaquePointer? = nil
}

/// zstd decode on several cores, for --zstd-parallel. Same contract as zstdDecodeStream:
/// `prefix` is what the sniffer already read, the output is written in order, and the
/// result is false on any decode error or a truncated input.
///
/// Why: zstdDecodeStream runs one ZSTD_DStream on one thread, and decoding is what limits
/// extraction -- measured 2026-10-07 on claw-code (1351 MiB) on a RAM disk: `--cat` used
/// 0.97-1.04 cores at about 1.2 GB/s, and multissh measured `-x --zstd` at ~800 MB/s on an
/// M4 whether it wrote to disk or to RAM. swift_tar writes one independent frame per 4 MiB
/// chunk, so frames can be decoded side by side.
///
/// How: this thread reads the input, cuts complete frames with ZSTD_findFrameCompressedSize,
/// hands each to a worker, and writes the results back in their original order. At most
/// `inflight` frames are between being cut and being written, which bounds memory; with
/// `-n 1` this is one frame at a time. Reading and writing stay on this one thread, so
/// order needs no coordination beyond a semaphore per frame.
///
/// Not every .zst comes from swift_tar. The zstd CLI usually writes a single frame, which
/// cannot be split: once `maxBuffered` bytes are held without a complete frame, or the input
/// ends on bytes that are not one, the rest is handed to zstdDecodeStream. That also makes
/// the stream decoder the judge of a truncated or corrupt tail, so errors read exactly as
/// they did before.
///
/// Memory: each of the `window` slots owns an input array, an output array and a ZSTD_DCtx,
/// reused for frame seq, seq + window, ...; input is read into one staging buffer that is
/// also reused. Until 2026-10-07 every frame got a fresh copy of its input, a fresh
/// zero-filled output and (inside ZSTD_decompress) a fresh context, and the staging Data
/// was shifted with removeSubrange -- on incompressible data that made this decoder slower
/// than the single-threaded one, almost all of it in sys time (see readInto).
///
/// --zstd-parallel 使用的多核心 zstd 解碼。契約與 zstdDecodeStream 相同：`prefix` 是嗅探時
/// 已讀取的部分，輸出依序寫出，任何解碼錯誤或輸入截斷都回傳 false。
///
/// 為什麼：zstdDecodeStream 在一條執行緒上用一個 ZSTD_DStream，而解碼正是解壓的瓶頸——
/// 2026-10-07 在 RAM disk 上以 claw-code（1351 MiB）量測：`--cat` 用 0.97–1.04 個核心、約
/// 1.2 GB/s；multissh 在 M4 上量到 `-x --zstd` 不論寫到磁碟或 RAM 都約 800 MB/s。swift_tar
/// 每 4 MiB 寫一個獨立的 frame，所以 frame 可以並排解碼。
///
/// 怎麼做：本執行緒讀取輸入，以 ZSTD_findFrameCompressedSize 切出完整的 frame 交給工作
/// 執行緒，再依原順序寫出結果。從切出到寫出之間最多 `inflight` 個 frame，以此限制記憶體；
/// `-n 1` 時一次一個。讀與寫都在本執行緒，所以順序只需要每個 frame 一個 semaphore。
///
/// 並非每個 .zst 都是 swift_tar 寫的。zstd CLI 通常只寫一個 frame，切不開：緩衝了
/// `maxBuffered` 位元組仍沒有完整 frame，或輸入在不成 frame 的位元組上結束時，其餘部分交給
/// zstdDecodeStream。這也讓串流解碼器成為截斷或損毀尾段的判定者，錯誤的呈現與以往完全相同。
///
/// 記憶體：`window` 個槽位各自持有一個輸入陣列、一個輸出陣列與一個 ZSTD_DCtx，供 frame
/// seq、seq + window……重複使用；輸入讀進同一個暫存緩衝區，也重複使用。在 2026-10-07 之前，
/// 每個 frame 都配一份新的輸入副本、一份新的填零輸出，以及（在 ZSTD_decompress 內）一個新的
/// context，暫存的 Data 還以 removeSubrange 搬移——在不可壓縮的資料上，這讓本解碼器比單執行緒
/// 的還慢，而時間幾乎都在 sys（見 readInto）。
func zstdDecodeStreamParallel(input: FileHandle, prefix: Data, output: FileHandle,
                              inflight: Int) -> Bool {
    // A slot is touched by one thread at a time -- this one while cutting into it and
    // writing from it, its worker in between, handed over by the frame's semaphore -- so
    // the Mutex is never contended. It is there because it makes the hand-over checkable
    // by the compiler rather than asserted by an annotation.
    // 槽位同一時間只被一條執行緒使用——切入與寫出時是本執行緒，其間是它的工作執行緒，以該
    // frame 的 semaphore 交接——所以 Mutex 從不發生競爭。用它是為了讓這個交接由編譯器檢查，
    // 而不是靠標註宣稱。
    final class Slot: Sendable { let m = Mutex(ZstdSlot()) }
    let maxBuffered = 64 << 20
    let window = max(1, inflight)
    let slots = (0..<window).map { _ in Slot() }
    defer { for slot in slots { slot.m.withLock { _ = ZSTD_freeDCtx($0.dctx); $0.dctx = nil } } }
    let workers = DispatchQueue(label: "swift_tar.zstd.decode", attributes: .concurrent)
    var done: [Int: DispatchSemaphore] = [:]
    var nextCut = 0, nextWrite = 0
    guard prefix.count <= maxBuffered else {
        return zstdDecodeStream(input: input, prefix: prefix, output: output)
    }
    let staging = UnsafeMutableRawPointer.allocate(byteCount: maxBuffered, alignment: 64)
    defer { staging.deallocate() }
    prefix.withUnsafeBytes { if let p = $0.baseAddress { staging.copyMemory(from: p, byteCount: $0.count) } }
    var filled = prefix.count              // bytes of `staging` holding input
    var start = 0                          // bytes of `staging` already cut into frames
    var atEOF = false
    var handOff = false                    // the rest goes to the stream decoder

    // Write frame `nextWrite` if it is decoded (or wait for it when `wait`). nil means
    // "not ready yet"; false means it failed to decode or to write.
    // 若 frame `nextWrite` 已解完就寫出（`wait` 為真時等它）。nil 表示尚未完成；false 表示
    // 解碼或寫出失敗。
    func writeNext(wait: Bool) -> Bool? {
        guard let sem = done[nextWrite] else { return nil }
        if wait { sem.wait() } else if sem.wait(timeout: .now()) != .success { return nil }
        done[nextWrite] = nil
        let slot = slots[nextWrite % window]
        nextWrite += 1
        return slot.m.withLock { s in
            guard s.ok else { return false }
            let count = s.outputCount
            if count == 0 { return true }
            return s.output.withUnsafeBytes { writeFrom(output, $0.baseAddress!, count) }
        }
    }

    var ok = true
    loop: while true {
        while let w = writeNext(wait: false) { if !w { ok = false; break loop } }
        if nextCut - nextWrite >= window {
            if writeNext(wait: true) != true { ok = false; break loop }
            continue
        }
        let avail = filled - start
        if avail > 0 {
            let n = ZSTD_findFrameCompressedSize(staging + start, avail)
            // 標頭沒有載明大小、或大於 zstdOneShotLimit 的 frame 不交給工作執行緒：那裡只能把
            // 整個 frame 解進記憶體，0.1.4 對一個 33 KB、解開為 1 GiB 的 frame 用到 3.2 GB RSS。
            // 改從這個 frame 起交給串流解碼器，記憶體固定。swift_tar 自己的 frame 都載明大小
            // （每個 4 MiB），不受影響。（2026-10-31 審查 M10）
            // A frame whose header gives no size, or one above zstdOneShotLimit, is not
            // handed to a worker: a worker can only decode a whole frame into memory, and
            // 0.1.4 reached 3.2 GB RSS on a 33 KB frame that decodes to 1 GiB. From that
            // frame on the stream decoder takes over, in fixed memory. swift_tar's own
            // frames all state their size (4 MiB each). (2026-10-31 review M10)
            if ZSTD_isError(n) == 0 && n > 0
                && ZSTD_getFrameContentSize(staging + start, n) > zstdOneShotLimit {
                handOff = true
                break loop
            }
            if ZSTD_isError(n) == 0 && n > 0 {
                let seq = nextCut
                nextCut += 1
                // The window check above means frame seq - window has been written, so its
                // slot is free. / 上方的視窗檢查保證 frame seq - window 已寫出，其槽位可用。
                let slot = slots[seq % window]
                let src = UnsafeRawPointer(staging + start)
                slot.m.withLock { s in
                    if s.input.count < n { s.input = [UInt8](repeating: 0, count: n) }
                    s.input.withUnsafeMutableBytes { $0.baseAddress!.copyMemory(from: src, byteCount: n) }
                    s.inputCount = n
                    s.ok = false
                }
                start += n
                let sem = DispatchSemaphore(value: 0)
                done[seq] = sem
                workers.async {
                    slot.m.withLock { s in s.ok = zstdDecodeFrame(&s) }
                    sem.signal()
                }
                continue
            }
        }
        if atEOF {
            if avail > 0 { handOff = true }
            break loop
        }
        if avail >= maxBuffered { handOff = true; break loop }
        if start > 0 {
            if avail > 0 { memmove(staging, staging + start, avail) }
            filled = avail
            start = 0
        }
        guard let got = readInto(input, staging + filled, min(maxBuffered - filled, DECODE_CHUNK)) else {
            ok = false
            break loop
        }
        if got == 0 { atEOF = true } else { filled += got }
    }
    // Everything already cut is accounted for before anything else happens, so no worker
    // is still running when this returns. Until the first failure each frame is written in
    // order; after it, frames are only waited for and dropped -- nothing past a bad frame
    // reaches the output, which is where the stream decoder stops as well.
    // 已切出的一律先處理完再做其他事，確保返回時沒有工作執行緒仍在跑。第一次失敗之前依序
    // 寫出；之後只等待並丟棄——壞掉的 frame 之後不會有任何東西寫出，與串流解碼器停下的
    // 位置相同。
    while nextWrite < nextCut {
        if ok {
            if writeNext(wait: true) != true { ok = false }
        } else {
            let seq = nextWrite
            done[seq]?.wait()
            done[seq] = nil
            nextWrite += 1
        }
    }
    guard ok else { return false }
    if handOff {
        return zstdDecodeStream(input: input, prefix: Data(bytes: staging + start, count: filled - start),
                                output: output)
    }
    return true
}

/// Sequential decode of concatenated LZ4 frames. / 循序解串接 LZ4 frame。
func lz4DecodeStream(input: FileHandle, prefix: Data, output: FileHandle) -> Bool {
#if os(Windows)
    return winRunDecompress(exe: "lz4", args: ["-dc", "-q"], input: input, prefix: prefix, output: output)
#else
    var ctx: OpaquePointer? = nil
    guard LZ4F_isError(LZ4F_createDecompressionContext(&ctx, LZ4F_VERSION)) == 0 else { return false }
    defer { _ = LZ4F_freeDecompressionContext(ctx) }
    var outBuf = [UInt8](repeating: 0, count: DECODE_CHUNK)
    var lastHint = 0
    let reader = ByteReader(input, prefix: prefix)
    while let chunk = reader.readSome(DECODE_CHUNK).map({ [UInt8]($0) }) {
        var srcPos = 0
        let ok: Bool = chunk.withUnsafeBufferPointer { ib in
            while srcPos < ib.count {
                var dstSize = outBuf.count
                var srcSize = ib.count - srcPos
                let hint: Int = outBuf.withUnsafeMutableBufferPointer { ob in
                    LZ4F_decompress(ctx, ob.baseAddress!, &dstSize,
                                    ib.baseAddress! + srcPos, &srcSize, nil)
                }
                if LZ4F_isError(hint) != 0 { return false }
                if dstSize > 0 {
                    if (try? output.write(contentsOf: Data(bytes: outBuf, count: dstSize))) == nil { return false }
                }
                srcPos += srcSize
                lastHint = hint
                if dstSize == 0 && srcSize == 0 { break }
            }
            return true
        }
        if !ok { return false }
    }
    return lastHint == 0
#endif
}

/// compress/LZW (.Z) decoder — pure-Swift port of libarchive's
/// archive_read_support_filter_compress.c (including the historical
/// junk-byte skip after each reset code).
/// compress/LZW（.Z）解碼器 —— libarchive 內建 filter 的純 Swift 移植
/// （含 reset code 之後跳過殘餘位元組的歷史怪癖）。
func lzwDecodeStream(input: FileHandle, prefix: Data, output: FileHandle) -> Bool {
    let reader = ByteReader(input, prefix: prefix)
    // header / 標頭
    guard reader.readByte() == 0x1F, reader.readByte() == 0x9D,
          let flags = reader.readByte(), (flags & 0x60) == 0 else { return false }
    let maxBits = Int(flags & 0x1F)
    guard maxBits >= 9 && maxBits <= 16 else { return false }
    let useReset = (flags & 0x80) != 0
    let maxCode = 1 << maxBits

    var bits = 9
    var sectionEnd = (1 << bits) - 1
    var bitBuffer: UInt32 = 0
    var bitsAvail = 0
    var bytesInSection = 0
    var freeEnt = useReset ? 257 : 256
    var oldCode = -1
    var finByte = 0
    var prefixTab = [Int](repeating: 0, count: 65536)
    var suffixTab = [UInt8](repeating: 0, count: 65536)
    for c in 0..<256 { suffixTab[c] = UInt8(c) }
    var stack = [UInt8]()
    stack.reserveCapacity(65536)
    var outBuf = Data(); outBuf.reserveCapacity(DECODE_CHUNK)

    func getbits(_ n: Int) -> Int? {
        while bitsAvail < n {
            guard let b = reader.readByte() else { return nil }
            bitBuffer |= UInt32(b) << bitsAvail
            bitsAvail += 8
            bytesInSection += 1
        }
        let code = Int(bitBuffer & ((1 << UInt32(n)) - 1))
        bitBuffer >>= UInt32(n)
        bitsAvail -= n
        return code
    }
    func flushOut() -> Bool {
        guard !outBuf.isEmpty else { return true }
        let ok = (try? output.write(contentsOf: outBuf)) != nil
        outBuf.removeAll(keepingCapacity: true)
        return ok
    }

    while true {
        // emit pending stack / 先倒出堆疊中的展開結果
        while let b = stack.popLast() {
            outBuf.append(b)
            if outBuf.count >= (DECODE_CHUNK) { if !flushOut() { return false } }
        }
        guard var code = getbits(bits) else { break }   // EOF = normal end / EOF 即正常結束
        let newCode = code
        if code == 256 && useReset {
            // historical junk-byte skip (a function of current bit length!)
            // 歷史怪癖：重置後要跳過的「位元組數」由當前位元長度決定
            var skip = (bits - (bytesInSection % bits)) % bits
            bitsAvail = 0; bitBuffer = 0
            while skip > 0 { guard reader.readByte() != nil else { return false }; skip -= 1 }
            bytesInSection = 0
            bits = 9; sectionEnd = (1 << bits) - 1
            freeEnt = 257; oldCode = -1
            continue
        }
        if code > freeEnt || (code == freeEnt && oldCode < 0) { return false }
        if code >= freeEnt {          // KwKwK special case / KwKwK 特例
            stack.append(UInt8(finByte))
            code = oldCode
        }
        while code >= 256 {
            stack.append(suffixTab[code])
            code = prefixTab[code]
        }
        finByte = code
        stack.append(UInt8(finByte))
        if freeEnt < maxCode && oldCode >= 0 {
            prefixTab[freeEnt] = oldCode
            suffixTab[freeEnt] = UInt8(finByte)
            freeEnt += 1
        }
        if freeEnt > sectionEnd {
            bits += 1
            bytesInSection = 0
            sectionEnd = bits == maxBits ? maxCode : (1 << bits) - 1
        }
        oldCode = newCode
    }
    while let b = stack.popLast() { outBuf.append(b) }
    return flushOut()
}

/// uudecode filter (classic uu and base64 variants), port of libarchive's
/// archive_read_support_filter_uu.c behavior.
/// uudecode filter（傳統 uu 與 base64 兩種變體），仿 libarchive 行為。
func uuDecodeStream(input: FileHandle, prefix: Data, output: FileHandle) -> Bool {
    let reader = ByteReader(input, prefix: prefix)
    var inBody = false
    var isBase64 = false
    var wroteAny = false
    while let line = reader.readLine() {
        if !inBody {
            if line.hasPrefix("begin-base64 ") { inBody = true; isBase64 = true; continue }
            if line.hasPrefix("begin ") { inBody = true; isBase64 = false; continue }
            continue   // skip leading garbage lines / 跳過前置雜訊行
        }
        if isBase64 {
            if line == "====" { inBody = false; wroteAny = true; continue }
            guard let d = Data(base64Encoded: line) else { return false }
            if (try? output.write(contentsOf: d)) == nil { return false }
        } else {
            if line == "end" || line == "end\r" { inBody = false; wroteAny = true; continue }
            var bytes = Array(line.utf8)
            if bytes.last == 0x0D { bytes.removeLast() }   // CRLF line / CRLF 行
            // Every body byte must be a uuencode character, 0x20...0x60. The decode below
            // subtracts 0x20 from a UInt8, which traps on anything lower: a tab in the body
            // killed -t with exit 133 instead of a format error (2026-10-31 review M3).
            // libarchive refuses such a byte through its uuchar table.
            // 內文每個位元組都必須是 uuencode 字元 0x20...0x60。下方解碼對 UInt8 減 0x20，遇到更小的
            // 值會 trap：內文裡的一個 tab 讓 -t 以 133 結束，而非回報格式錯誤（2026-10-31 審查 M3）。
            // libarchive 以其 uuchar 表拒絕這種位元組。
            guard bytes.allSatisfy({ $0 >= 0x20 && $0 <= 0x60 }) else { return false }
            guard let first = bytes.first else { continue }
            let len = Int((first - 0x20) & 0x3F)
            if len == 0 { continue }                    // "`" length-0 line / 長度 0 行
            var out = [UInt8](); out.reserveCapacity(len)
            var i = 1
            func dec(_ c: UInt8) -> UInt8 { (c - 0x20) & 0x3F }
            while out.count < len {
                guard i + 3 < bytes.count + 4 else { break }
                // tolerate short trailing groups (space-stripped lines)
                // 容忍結尾被截短的群組（有些工具會去掉尾端空白）
                let c0 = i < bytes.count ? dec(bytes[i]) : 0
                let c1 = i + 1 < bytes.count ? dec(bytes[i + 1]) : 0
                let c2 = i + 2 < bytes.count ? dec(bytes[i + 2]) : 0
                let c3 = i + 3 < bytes.count ? dec(bytes[i + 3]) : 0
                out.append((c0 << 2) | (c1 >> 4))
                if out.count < len { out.append((c1 << 4) | (c2 >> 2)) }
                if out.count < len { out.append((c2 << 6) | c3) }
                i += 4
            }
            guard out.count == len else { return false }
            if (try? output.write(contentsOf: Data(out))) == nil { return false }
        }
    }
    return wroteAny && !inBody   // must have seen a complete section / 必須有完整段落
}

/// RPM wrapper strip, port of libarchive archive_read_support_filter_rpm.c:
/// 96-byte lead → N×(header magic 8E AD E8 01, len = 16 + nindex·16 + hsize)
/// → zero padding → payload (typically cpio.gz/xz/zstd; use --cat for it).
/// RPM 外包裝剝除（仿 libarchive）：96 位元組 lead → 連續 header → 零填充
/// → payload（通常為 cpio.gz/xz/zstd；可用 --cat 取出）。
func rpmUnwrapStream(input: FileHandle, prefix: Data, output: FileHandle) -> Bool {
    let reader = ByteReader(input, prefix: prefix)
    guard reader.skip(96) else { return false }        // RPM lead
    var seenHeader = false
    while let intro = reader.peek(16) {
        let h = [UInt8](intro)
        guard h[0] == 0x8E && h[1] == 0xAD && h[2] == 0xE8 && h[3] == 0x01 else { break }
        seenHeader = true
        let nindex = Int(h[8]) << 24 | Int(h[9]) << 16 | Int(h[10]) << 8 | Int(h[11])
        let hsize = Int(h[12]) << 24 | Int(h[13]) << 16 | Int(h[14]) << 8 | Int(h[15])
        guard reader.skip(16 + nindex * 16 + hsize) else { return false }
        // skip zero padding up to the next section / 跳過零填充
        while let b = reader.peek(1), b[0] == 0 { _ = reader.skip(1) }
    }
    guard seenHeader else { return false }
    while let part = reader.readSome(DECODE_CHUNK) {
        if (try? output.write(contentsOf: part)) == nil { return false }
    }
    return true
}

// =================================================================
// MARK: - Filter sniffing & chain (libarchive bidder model)
// MARK: - Filter 嗅探與鏈式解包（仿 libarchive bidder 機制）
// =================================================================

/// How the reader obtains the key for an encrypted archive. Set once from the
/// parsed command line before any archive is opened; the filter chain is
/// resolved deep inside the reader, so threading a key through every call site
/// would touch far more code than this single hand-off.
/// 讀取端取得加密封存金鑰的方式。於解析命令列後、開啟封存前設定一次；filter 鏈
/// 在讀取端深處解析，若要逐層傳遞金鑰，改動範圍遠大於此單一交接點。
// 同上以 Mutex 持有。閉包型別加上 @Sendable：它由引數解析建立、由工作執行緒呼叫，
// 故「可跨執行緒呼叫」本來就是它必須滿足的條件，此處只是把它寫進型別裡。
// Held in a Mutex as above. The closure type gains @Sendable because it is built
// while parsing arguments and called from worker threads, so being callable across
// threads was always a requirement; this states it in the type.
let tarDecryptionSecretProviderBox = Mutex<(@Sendable () throws -> TarCrypto.KeySecret)?>(nil)
var tarDecryptionSecretProvider: (@Sendable () throws -> TarCrypto.KeySecret)? {
    get { tarDecryptionSecretProviderBox.withLock { $0 } }
    set { tarDecryptionSecretProviderBox.withLock { $0 = newValue } }
}

/// Set when `--encrypt` (or `--keyfile` with `-c`) is given; nil means the
/// archive is written in the clear. / 指定 `--encrypt`（或 `-c` 搭配 `--keyfile`）
/// 時設定；nil 表示封存不加密。
// 儲存於 Mutex 而非全域可變狀態：這些值在引數解析期間寫入一次，其後由工作執行緒
// 讀取。Swift 6 的嚴格並行檢查看不出這個時序，而以 nonisolated(unsafe) 告訴它
// 「別管」等於把檢查關掉。改用 Mutex 讓保證成為真的，代價是每次存取一次無競爭的
// 加解鎖——這些值每串流僅讀取數次，不在任何熱迴圈上。外層維持同名的計算屬性，
// 因此既有的呼叫點一處都不必改。
// Held in a Mutex rather than as global mutable state: written once while parsing
// arguments, read afterwards by worker threads. Telling Swift 6 to ignore that with
// nonisolated(unsafe) would switch the check off; a Mutex makes the guarantee real.
// The cost is one uncontended lock per access, and these are read a few times per
// stream, never in a hot loop. The computed property keeps every call site unchanged.
let tarEncryptionSecretBox = Mutex<TarCrypto.KeySecret?>(nil)
var tarEncryptionSecret: TarCrypto.KeySecret? {
    get { tarEncryptionSecretBox.withLock { $0 } }
    set { tarEncryptionSecretBox.withLock { $0 = newValue } }
}

enum ReadFilter {
#if EXCLUDE_LZFSE
    case gzip, bzip2, xz, lzmaAlone, lzip, lz4, zstd, compressLZW, uu, rpm, lzop, encrypted
#else
    case gzip, bzip2, xz, lzmaAlone, lzip, lz4, zstd, compressLZW, uu, rpm, lzfse, lzop, encrypted
#endif

    var name: String {
        switch self {
        case .gzip: return "gzip";        case .bzip2: return "bzip2"
        case .xz: return "xz";            case .lzmaAlone: return "lzma"
        case .lzip: return "lzip";        case .lz4: return "lz4"
        case .zstd: return "zstd";        case .compressLZW: return "compress (.Z)"
        case .uu: return "uudecode";      case .rpm: return "rpm"
#if !EXCLUDE_LZFSE
        case .lzfse: return "lzfse"
#endif
        case .lzop: return "lzop"
        case .encrypted: return "encrypted (ChaCha20-Poly1305)"
        }
    }
}

/// Magic-based detection over the first 16 bytes. / 依前 16 位元組 magic 偵測。
func sniffFilter(_ head: [UInt8]) -> ReadFilter? {
    let b = head + [UInt8](repeating: 0, count: max(0, 16 - head.count))
    // The encryption layer wraps everything else, so it is checked first.
    // 加密層包在最外層，故最先檢查。
    if Array(b[0..<8]) == TarCrypto.magic { return .encrypted }
    if b[0] == 0x1F && b[1] == 0x8B { return .gzip }
    if b[0] == 0x1F && b[1] == 0x9D { return .compressLZW }
    if b[0] == UInt8(ascii: "B") && b[1] == UInt8(ascii: "Z") && b[2] == UInt8(ascii: "h"),
       b[3] >= UInt8(ascii: "1") && b[3] <= UInt8(ascii: "9") { return .bzip2 }
    if b[0] == 0xFD && b[1] == 0x37 && b[2] == 0x7A && b[3] == 0x58
        && b[4] == 0x5A && b[5] == 0x00 { return .xz }
    if b[0] == UInt8(ascii: "L") && b[1] == UInt8(ascii: "Z")
        && b[2] == UInt8(ascii: "I") && b[3] == UInt8(ascii: "P") { return .lzip }
    if b[0] == 0x04 && b[1] == 0x22 && b[2] == 0x4D && b[3] == 0x18 { return .lz4 }
    if b[0] == 0x28 && b[1] == 0xB5 && b[2] == 0x2F && b[3] == 0xFD { return .zstd }
    if b[0] == 0x89 && b[1] == UInt8(ascii: "L") && b[2] == UInt8(ascii: "Z")
        && b[3] == UInt8(ascii: "O") && b[4] == 0x00 { return .lzop }
    if b[0] == 0xED && b[1] == 0xAB && b[2] == 0xEE && b[3] == 0xDB { return .rpm }
#if !EXCLUDE_LZFSE
    if b[0] == UInt8(ascii: "b") && b[1] == UInt8(ascii: "v") && b[2] == UInt8(ascii: "x") { return .lzfse }
#endif
    // .lzma alone: properties byte (commonly 0x5D) + LE dict size whose two
    // low bytes are zero for the usual power-of-two sizes.
    // .lzma alone：屬性位元組（常見 0x5D）+ LE 字典大小（常見 2 的冪，低位為零）。
    if b[0] == 0x5D && b[1] == 0x00 && b[2] == 0x00 { return .lzmaAlone }
    let text = String(decoding: head.prefix(13), as: UTF8.self)
    if text.hasPrefix("begin ") || text.hasPrefix("begin-base64 ") { return .uu }
    return nil
}

/// Thread-safe accumulated result of all decoder layers.
/// 各層解碼執行緒的共同結果（thread-safe）。
/// `Sendable` here is checked rather than asserted: the only stored property is a
/// `Mutex`, which is itself `Sendable`, so the compiler establishes the conformance.
/// The previous form was `@unchecked Sendable` over `NSLock` plus two bare `var`s,
/// which asked the reader to believe that every path took the lock -- and nothing
/// would have reported it if one had not.
/// 此處的 `Sendable` 是編譯器驗證的，不是宣稱：唯一的儲存屬性是 `Mutex`，而它本身
/// 即為 `Sendable`，故該符合由編譯器確立。先前的寫法是 `@unchecked Sendable` 加
/// `NSLock` 與兩個裸 `var`，要讀者自行相信每一條路徑都取了那把鎖——而若有一條沒取，
/// 不會有任何東西回報。
final class ChainResult: Sendable {
    private struct State {
        var ok = true
        var message: String? = nil
    }
    private let state = Mutex(State())
    var ok: Bool { state.withLock { $0.ok } }
    var message: String? { state.withLock { $0.message } }
    func fail(_ msg: String) {
        state.withLock { st in
            st.ok = false
            st.message = st.message ?? msg
        }
    }
}

struct FilteredStream {
    let handle: FileHandle       // read end after all filters / 過完所有 filter 的讀取端
    let prefix: Data             // sniffed bytes not yet consumed / 已嗅探未消費的前綴
    let names: [String]          // applied filter names / 已套用的 filter 名稱
}

/// Peel filters recursively until no bidder claims the stream.
/// 遞迴剝除 filter，直到沒有任何 bidder 認領。
func resolveFilterChain(input: FileHandle, prefix: Data, filePath: String?,
                        inflight: Int, group: DispatchGroup, result: ChainResult,
                        depth: Int = 0, names: [String] = []) -> FilteredStream {
    var head = prefix
    while head.count < 16, let part = try? input.read(upToCount: 16 - head.count), !part.isEmpty {
        head.append(part)
    }
    guard depth < 8, let filter = sniffFilter([UInt8](head)) else {
        return FilteredStream(handle: input, prefix: head, names: names)
    }
    if case .lzop = filter {
        // Same behavior as libarchive built without liblzo2: detected, then
        // reported as unavailable. / 與缺 liblzo2 的 libarchive 行為一致。
        result.fail("lzop detected but liblzo2 is not available (brew install lzop) / 偵測到 lzop，但缺 liblzo2")
        return FilteredStream(handle: input, prefix: head, names: names + [filter.name])
    }
    // Resolve the key before going async: prompting for a passphrase from the
    // decode thread would interleave with the reader's own output.
    // 在轉入背景執行緒前先取得金鑰：於解碼執行緒提示輸入密語會與讀取端輸出交錯。
    // `let`，不是 `var`：它其後會被背景執行緒上的閉包捕獲，而捕獲一個可變變數意味著
    // 「該值可能在別處改變」——此處並不會。以確定性初始化在每個分支各賦值一次，即可讓
    // 型別本身說出這件事，無需標註。
    // `let`, not `var`: it is captured by a closure running on a background thread, and
    // capturing a mutable variable says the value might change elsewhere, which it does
    // not. Definite initialisation assigns it once per branch, so the type states that.
    let encryptionSecret: TarCrypto.KeySecret?
    if case .encrypted = filter {
        guard let provider = tarDecryptionSecretProvider else {
            result.fail("archive is encrypted — supply --keyfile <path>, or run on a terminal to be prompted"
                        + " / 封存已加密——請以 --keyfile <path> 提供金鑰，或於終端機執行以輸入密語")
            return FilteredStream(handle: input, prefix: head, names: names + [filter.name])
        }
        do { encryptionSecret = try provider() } catch {
            result.fail(error.localizedDescription)
            return FilteredStream(handle: input, prefix: head, names: names + [filter.name])
        }
    } else {
        encryptionSecret = nil
    }

    let pipe = Pipe()
    let w = pipe.fileHandleForWriting
    let capturedHead = head
    group.enter()
    DispatchQueue.global(qos: .userInitiated).async {
        let ok: Bool
        switch filter {
        case .gzip:        ok = gzipDecodeStream(input: input, prefix: capturedHead, output: w)
        case .bzip2:       ok = bzip2DecodeStream(input: input, prefix: capturedHead, output: w)
        case .xz:          ok = lzmaDecodeStream(kind: .xz, input: input, prefix: capturedHead, output: w)
        case .lzmaAlone:   ok = lzmaDecodeStream(kind: .alone, input: input, prefix: capturedHead, output: w)
        case .lzip:        ok = lzmaDecodeStream(kind: .lzip, input: input, prefix: capturedHead, output: w)
        case .lz4:         ok = lz4DecodeStream(input: input, prefix: capturedHead, output: w)
        case .zstd:
            // --zstd-parallel opts in to the multi-core decoder; plain --zstd, or no flag at
            // all, keeps the single-threaded stream decoder. / --zstd-parallel 才啟用多核心
            // 解碼；單純的 --zstd 或不帶旗標時，維持單執行緒串流解碼。
            ok = tarZstdParallel
                ? zstdDecodeStreamParallel(input: input, prefix: capturedHead, output: w,
                                           inflight: inflight)
                : zstdDecodeStream(input: input, prefix: capturedHead, output: w)
        case .compressLZW: ok = lzwDecodeStream(input: input, prefix: capturedHead, output: w)
        case .uu:          ok = uuDecodeStream(input: input, prefix: capturedHead, output: w)
        case .rpm:         ok = rpmUnwrapStream(input: input, prefix: capturedHead, output: w)
#if !EXCLUDE_LZFSE
        case .lzfse:
            // Top layer + real file → multi-core chunk-parallel file decoder.
            // 最外層且輸入為檔案 → 多核心分塊平行檔案解碼。
            if depth == 0, let p = filePath, p != "-" {
                switch LZFSEv1.decodeStreamFromFile(path: p, chunkRaw: LZFSEv1.parallelChunkSize,
                                                    inflight: inflight, output: w) {
                case .ok:       ok = true
                case .error:    ok = false
                case .fallback: ok = wholeBufferLZFSEDecode(input: input, head: capturedHead,
                                                            filePath: p, inflight: inflight, output: w)
                }
            } else {
                ok = wholeBufferLZFSEDecode(input: input, head: capturedHead, filePath: nil,
                                            inflight: inflight, output: w)
            }
#endif
        case .lzop:
            ok = false
        case .encrypted:
            // Authenticated decryption; the decrypted bytes are then re-sniffed
            // by the recursive call below, so an encrypted .tar.gz still works.
            // 認證解密；解密後的位元組由下方遞迴再次嗅探，因此加密的 .tar.gz 亦可運作。
            do {
                try TarCrypto.decryptStream(input: input, prefix: capturedHead, output: w,
                                            secret: encryptionSecret!, inflight: inflight)
                ok = true
            } catch {
                result.fail(error.localizedDescription)
                ok = false
            }
        }
        if !ok { result.fail("\(filter.name) decode failed / \(filter.name) 解碼失敗") }
        try? w.close()
        group.leave()
    }
    return resolveFilterChain(input: pipe.fileHandleForReading, prefix: Data(),
                              filePath: nil, inflight: inflight, group: group,
                              result: result, depth: depth + 1, names: names + [filter.name])
}

#if !EXCLUDE_LZFSE
/// Whole-buffer LZFSE-family decode (nested layers / stdin / foreign streams).
/// 整檔緩衝的 LZFSE 家族解碼（巢狀層、標準輸入或外來串流）。
func wholeBufferLZFSEDecode(input: FileHandle, head: Data, filePath: String?,
                            inflight: Int, output: FileHandle) -> Bool {
    var src: [UInt8]
    if let p = filePath, let fh = FileHandle(forReadingAtPath: p) {
        defer { try? fh.close() }
        src = []
        if let attrs = try? FileManager.default.attributesOfItem(atPath: p),
           let size = (attrs[.size] as? NSNumber)?.intValue { src.reserveCapacity(size) }
        while let part = try? fh.read(upToCount: DECODE_CHUNK), !part.isEmpty {
            src.append(contentsOf: part)
        }
    } else {
        src = [UInt8](head)
        while let part = try? input.read(upToCount: DECODE_CHUNK), !part.isEmpty {
            src.append(contentsOf: part)
        }
    }
    return LZFSEv1.decodeStreamToHandle(src, parallel: true,
                                        chunkRaw: LZFSEv1.parallelChunkSize,
                                        inflight: inflight, output: output)
}
#endif

// =================================================================
// MARK: - Multi-core chunked compression sink
// MARK: - 多核心分塊壓縮匯出端（同 lzfse2 runParallelEncode 的平行模式）
// =================================================================
// Push-based variant of runParallelEncode: the tar serializer streams bytes
// in; every full 4MiB chunk is compressed on a concurrent queue and written
// back in order (semaphore bounds in-flight chunks, lock + writeIndex keeps
// output ordered) — identical concurrency skeleton to lzfse2.
// runParallelEncode 的推送式變體：tar 序列化器持續灌入位元組，每滿 4MiB
// 便丟進併發佇列壓縮、按序寫回（semaphore 限制在途分塊、lock + writeIndex
// 保序）—— 與 lzfse2 完全相同的併發骨架。

final class ParallelChunkSink {
    private let codec: TarCodec
    private let output: FileHandle
    private let chunkSize: Int
    private let sem: DispatchSemaphore
    private let queue = DispatchQueue(label: "swifttar.parallel", qos: .userInitiated,
                                      attributes: .concurrent)
    private let group = DispatchGroup()
    private var buffer = Data()
    private var readIndex = 0

    // State 由 class + NSLock + @unchecked Sendable 改為 struct + Mutex。前者要讀者
    // 自行相信「每一處存取都取了那把鎖」，而 @unchecked 正是把那份相信寫進型別；Mutex
    // 使「不取鎖就拿不到值」成為型別本身的規則。
    // State moves from class + NSLock + @unchecked Sendable to struct + Mutex. The former
    // asked the reader to believe every access took that lock, and @unchecked wrote that
    // belief into the type; Mutex makes "no lock, no value" the rule.
    // buffer 與 readIndex 留在外面不加鎖：只有生產端執行緒觸碰它們，而下方的閉包改為
    // 只捕獲所需成員而非 self，故無需整個類別 Sendable。
    // buffer and readIndex stay unlocked: only the producer touches them, and the closure
    // below captures the members it uses rather than self, so the class need not be Sendable.
    private struct State {
        var results: [Int: Data] = [:]
        var writeIndex = 0
        var failure: String? = nil
    }
    // Mutex 是 ~Copyable，無法被複製進閉包的捕獲清單，故以一個 Sendable 的 box
    // class 持有它——class 參考可複製，而其唯一儲存屬性 Mutex 本身即為 Sendable，
    // 因此該 box 的 Sendable 是編譯器驗證的結果，不是宣稱。
    // Mutex is ~Copyable and cannot be copied into a capture list, so a Sendable box
    // class holds it: a class reference copies, and its one stored property is itself
    // Sendable, so the box's conformance is checked rather than asserted.
    private final class Shared: Sendable { let m = Mutex(State()) }
    private let shared = Shared()

    init(codec: TarCodec, output: FileHandle, inflight: Int,
         chunkSize: Int = TAR_CHUNK_SIZE) {
        self.codec = codec
        self.output = output
        self.chunkSize = chunkSize
        // `inflight`, not `max(2, inflight)`. `-n` is already clamped to at least 1
        // where it is parsed, so the floor here only ever raised 1 to 2 -- which made
        // `-n 1` run two tasks concurrently, the one thing `-n 1` is asked for.
        //
        // Lowering it cannot deadlock: each task does exactly one `sem.wait()`, and
        // the same task signals once on completion. No task holds two slots, and the
        // workers never call back into the producer, so a value of 1 serialises rather
        // than blocking.
        //
        // 用 `inflight` 而非 `max(2, inflight)`。`-n` 在解析處已夾限為至少 1，故此處的
        // 下限唯一的作用就是把 1 抬成 2——而那使 `-n 1` 併發跑兩個任務，正是 `-n 1` 唯一
        // 被要求別做的事。
        //
        // 調降不會死結：每個任務只做一次 `sem.wait()`，並由同一個任務在完成時 signal
        // 一次；沒有任務同時持有兩個名額，工作者也不會回頭呼叫生產者。值為 1 的結果是
        // 序列化，不是卡住。
        self.sem = DispatchSemaphore(value: inflight)
    }

    func write(_ data: Data) throws {
        if case .none = codec {          // passthrough / 純 tar 直寫
            try output.write(contentsOf: data)
            return
        }
        // Fill the staging buffer to exactly chunkSize, then hand the whole
        // Data to the worker and start a fresh one. The old append +
        // removeFirst pattern kept extending one backing store to the size
        // of the entire tar stream (removeFirst retains storage), which
        // showed up as a single ~1GB malloc node.
        // 將暫存緩衝填到剛好 chunkSize 後整塊交給 worker，再換一塊新的。
        // 舊的 append + removeFirst 模式會讓同一塊 backing store 延長到
        // 整條 tar stream 的大小（removeFirst 保留儲存空間），實測出現
        // 單筆約 1GB 的 malloc 節點。
        var rest = data[data.startIndex...]
        while !rest.isEmpty {
            let take = min(chunkSize - buffer.count, rest.count)
            buffer.append(rest.prefix(take))
            rest = rest.dropFirst(take)
            if buffer.count == chunkSize {
                let chunk = buffer
                buffer = Data()
                buffer.reserveCapacity(chunkSize)
                dispatch(chunk)
            }
        }
        if let f = shared.m.withLock({ $0.failure }) { throw TarError.io(f) }
    }

    private func dispatch(_ chunk: Data) {
        sem.wait()
        let idx = readIndex
        readIndex += 1
        let codec = self.codec
        group.enter()
        // 捕獲所需成員而非 [self]：每一項都是 Sendable，故此閉包不要求整個類別 Sendable。
        // Capture the members used rather than [self]: each is Sendable, so the closure
        // does not require the whole class to be.
        let shared = self.shared
        let output = self.output
        let sem = self.sem
        let group = self.group
        queue.async {
            // autoreleasepool: GCD worker threads drain pools lazily; compressed
            // chunk buffers otherwise linger past their ordered write.
            // autoreleasepool：GCD worker 執行緒的 pool 排空時機不定；壓縮後的
            // chunk 緩衝區會在按序寫出後仍滯留。
            autoreleasepool {
                let body = codec.compressChunk(chunk)
                shared.m.withLock { st in
                    if let body = body {
                        st.results[idx] = body
                        while let r = st.results.removeValue(forKey: st.writeIndex) {
                            do { try output.write(contentsOf: r) }
                            catch { st.failure = st.failure ?? "\(error)" }
                            st.writeIndex += 1
                        }
                    } else {
                        st.failure = st.failure ?? "chunk compression failed"
                    }
                }
            }
            sem.signal()
            group.leave()
        }
    }

    /// Flush the tail chunk, wait for all workers, write the stream terminator.
    /// 沖出尾塊、等待所有 worker，寫入串流終止符。
    func finish() throws {
        if case .none = codec { return }
        if !buffer.isEmpty {
            let chunk = buffer
            buffer = Data()
            dispatch(chunk)
        }
        group.wait()
        if let f = shared.m.withLock({ $0.failure }) { throw TarError.io(f) }
        if codec.isLZFSEFamily {
            try output.write(contentsOf: Data([0x62, 0x76, 0x78, 0x24]))  // 'bvx$'
        }
    }
}

// =================================================================
// MARK: - Tar format shared bits / Tar 格式共用工具
// =================================================================

enum TarError: LocalizedError {
    case io(String)
    case format(String)
    var errorDescription: String? {
        switch self {
        case .io(let m):     return "I/O error: \(m)"
        case .format(let m): return "Tar format error: \(m)"
        }
    }
}

let TAR_BLOCK = 512

/// Zero-padded octal field with trailing NUL, e.g. "%07o\0" for width 8.
/// 零填充八進位欄位、尾隨 NUL，例如寬度 8 時為 "%07o\0"。
private func octalField(_ value: UInt64, width: Int) -> [UInt8] {
    let digits = String(value, radix: 8)
    let pad = String(repeating: "0", count: max(0, width - 1 - digits.count))
    var bytes = Array((pad + digits).utf8.suffix(width - 1))
    bytes.append(0)
    return bytes
}

/// Parse an octal field; also accepts GNU base-256 (first byte high bit set).
/// 解析八進位欄位；同時接受 GNU base-256（首位元組最高位為 1）。
private func parseTarNumber(_ field: ArraySlice<UInt8>) -> UInt64 {
    let bytes = Array(field)
    if let first = bytes.first, first & 0x80 != 0 {
        var v: UInt64 = UInt64(first & 0x7f)
        for b in bytes.dropFirst() { v = (v << 8) | UInt64(b) }
        return v
    }
    var v: UInt64 = 0
    for b in bytes {
        if b == 0 { break }
        if b == UInt8(ascii: " ") { continue }
        guard b >= UInt8(ascii: "0"), b <= UInt8(ascii: "7") else { break }
        v = (v << 3) | UInt64(b - UInt8(ascii: "0"))
    }
    return v
}

/// `size` bytes rounded up to a whole number of 512-byte blocks, as an Int; nil when that
/// arithmetic cannot be done. Callers turn nil into TarError.format, which is what a declared
/// size no reader could satisfy is: a malformed header, not a reason to die.
///
/// `size` comes from parseTarNumber, so a base-256 field may carry up to UInt64.max and then
/// `size + 511` overflows. Swift traps on that, and a 1.5 KB archive whose checksum verifies
/// was enough to crash `-t` with an illegal instruction (exit 132, the 2026-10-22 review; the
/// fixture's 12-byte size field is 80 00 00 00 followed by eight ff). A tar reader takes
/// untrusted input by definition, so the padded length has to be computed, not assumed.
///
/// Returning the Int also makes `Int(size)` safe at the call sites: padded is size rounded UP,
/// so if padded fits in an Int then size does too, and no caller needs its own check.
///
/// 把 `size` 位元組向上取整為 512 的倍數後以 Int 回傳；無法完成該運算時回 nil。呼叫端將 nil
/// 轉為 TarError.format——一個沒有讀取器能滿足的宣告長度正是「標頭格式錯誤」，不是該當掉的理由。
///
/// `size` 來自 parseTarNumber，base-256 欄位可帶到 UInt64.max，此時 `size + 511` 會溢位。
/// Swift 對此 trap，而一個校驗和正確的 1.5 KB 封存就足以讓 `-t` 以非法指令崩潰（exit 132，
/// 2026-10-22 審查；夾具的 12 位元組 size 欄為 80 00 00 00 後接八個 ff）。tar 讀取器本質上就在
/// 吃不可信的輸入，所以補齊後的長度必須算出來，不能假設。
///
/// 回傳 Int 也讓呼叫端的 `Int(size)` 變安全：padded 是 size 向上取整的結果，padded 放得進 Int
/// 就代表 size 也放得進，呼叫端不需要各自再檢查一次。
private func tarPaddedLength(_ size: UInt64) -> Int? {
    let (sum, overflow) = size.addingReportingOverflow(511)
    guard !overflow else { return nil }
    return Int(exactly: (sum / 512) * 512)
}

/// The largest extended header (pax x/g, GNU L/K) read into memory. Those are read whole, so
/// without a bound the archive's own size field picks the allocation: a few-KB .tar.gz
/// declaring 2^40 made -t hold everything it read, measured at about twice the declared size
/// (2026-10-30 review). 16 MiB is libarchive's xattr_limit, so any record it accepts fits.
/// Past it the archive is refused, not skipped: dropping a pax header would silently change
/// the next member's name or size, and a wrong size desynchronizes the rest of the stream.
///
/// 讀進記憶體的擴充標頭（pax x/g、GNU L/K）的上限。這些標頭整段讀入，沒有上限時就由封存自己的
/// size 欄位決定配置多少：一個宣告 2^40 的數 KB .tar.gz 會讓 -t 留住讀到的一切，實測約為宣告
/// 長度的兩倍（2026-10-30 審查）。16 MiB 是 libarchive 的 xattr_limit，它接受的記錄都放得下。
/// 超過時拒絕整個封存而非略過：丟掉一個 pax 標頭會悄悄改變下一個成員的名稱或長度，而長度錯了
/// 會讓後續整條串流錯位。
private let tarExtendedHeaderMax: UInt64 = 16 << 20

// =================================================================
// MARK: - Windows file identity (stat/lstat/symlink/link replacement)
// MARK: - Windows 版檔案識別（取代 stat/lstat/symlink/link）
// =================================================================
// Windows has no POSIX stat()/lstat()/S_IFLNK/symlink()/link()/chmod(), but
// no raw WinSDK calls are needed either: swift-corelibs-foundation's Windows
// port already exposes everything through portable FileManager APIs —
// attributesOfItem's .type/.systemFileNumber/.systemNumber/.referenceCount
// map to lstat's S_IFLNK/dev/ino/nlink, and createSymbolicLink(atPath:
// withDestinationPath:) already passes the modern unprivileged-creation flag
// (verified: succeeds under Developer Mode without admin, same as our old
// manual CreateSymbolicLinkW call). The one gap is hardlinks: Foundation's
// linkItem(atPath:toPath:) silently creates a *symlink* on Windows instead of
// a true hardlink (verified empirically), which would be a correctness
// regression for tar's hardlink-dedup entries — so hardlink creation shells
// out to `fsutil hardlink create` instead (no admin required, verified).
// There is no Unix permission bit to preserve — directories/files get
// conventional 0o755/0o644 on archive, and chmod is a no-op on extract.
// Windows 沒有 POSIX stat()/lstat()/S_IFLNK/symlink()/link()/chmod()，但也不
// 需要原始 WinSDK 呼叫：swift-corelibs-foundation 的 Windows 版本已經透過
// 可攜的 FileManager API 全部曝露——attributesOfItem 的
// .type/.systemFileNumber/.systemNumber/.referenceCount 對應 lstat 的
// S_IFLNK/dev/ino/nlink；createSymbolicLink(atPath:withDestinationPath:) 本身
// 已經帶了現代版「免權限建立」旗標（實測：在開發者模式下不需系統管理員權限
// 就能成功，跟舊版手動呼叫 CreateSymbolicLinkW 效果相同）。唯一的缺口是硬連
// 結：Foundation 的 linkItem(atPath:toPath:) 在 Windows 上實測會靜默建立
// symlink 而非真正的硬連結，對 tar 的硬連結去重項目來說是正確性倒退——因此
// 硬連結改為呼叫外部 `fsutil hardlink create`（不需系統管理員權限，已實測）。
// 沒有 Unix 權限位元可保留，打包時目錄/檔案一律給慣例值 0o755/0o644，解壓時
// chmod 為 no-op。
#if os(Windows)

private struct WinStat {
    var isDir: Bool
    var isSymlink: Bool
    var size: UInt64
    var mtime: UInt64
    /// The sub-second part of `mtime`, to match `st_mtim.tv_nsec` on the POSIX branch. Read
    /// from the FILETIME, not from a Date -- see winFileTime for why a Date cannot carry it.
    /// `mtime` 的小數部分，對應 POSIX 分支的 `st_mtim.tv_nsec`。取自 FILETIME 而非 Date，
    /// 理由見 winFileTime。
    var mtimeNanos: UInt32
    /// `mtime` before it is clamped at 0: negative for a time before 1970, with mtimeNanos
    /// counted upward from it, as st_mtim.tv_sec is on the POSIX branch.
    /// 夾到 0 之前的 `mtime`：1970 年以前為負，mtimeNanos 由它往上算，一如 POSIX 分支的
    /// st_mtim.tv_sec。
    var signedMtime: Int64
    var nlink: UInt32
    var volumeSerial: UInt64
    var fileIndex: UInt64
    /// The reparse tag winStat already read, kept so winStatFollowing does not ask
    /// FindFirstFileW a second time per hop (2026-10-30 review, item 8).
    /// winStat 已讀到的 reparse tag，保留下來，讓 winStatFollowing 不必每一跳再問一次
    /// FindFirstFileW（2026-10-30 審查第 8 項）。
    var reparseTag: UInt32?
}

/// lstat()-equivalent via FileManager.attributesOfItem, which (verified) does
/// NOT follow the final reparse point, so a symlink reports itself (matching
/// lstat's S_IFLNK) even when it targets a directory.
/// 等同 lstat()：透過 FileManager.attributesOfItem（實測不會追隨最後一層
/// reparse point），symlink 一律回報自身（對應 lstat 的 S_IFLNK），即使目標
/// 是目錄。
private func winStat(_ path: String) -> WinStat? {
    // winUcrtPath, not the raw path: Foundation resolves a bare `con`/`aux`/`nul`, and `nul`
    // under any directory, to the DOS device, so `-c nul` or a walk reaching `sub/nul` reported
    // "cannot stat" and exited 1 for a file that exists (2026-10-30 review, finding H). bsdtar
    // and GNU tar both store it. `top/con` was never affected: Windows 11 reserves only `nul`
    // past the first component.
    // 用 winUcrtPath 而非原始路徑：Foundation 會把裸的 `con`／`aux`／`nul`，以及任何目錄下的
    // `nul`，解析成 DOS 裝置，於是 `-c nul` 或走訪到 `sub/nul` 時，對一個存在的檔案回報
    // 「cannot stat」並以 1 結束（2026-10-30 審查，發現 H）。bsdtar 與 GNU tar 都會收入它。
    // `top/con` 從未受影響：Windows 11 在第一段之後只保留 `nul`。
    guard let attrs = try? FileManager.default.attributesOfItem(atPath: winUcrtPath(path)) else { return nil }
    let type = attrs[.type] as? FileAttributeType
    let size = (attrs[.size] as? UInt64) ?? 0
    let nlink = UInt32((attrs[.referenceCount] as? UInt64) ?? 1)
    let volumeSerial = (attrs[.systemNumber] as? UInt64) ?? 0
    let fileIndex = (attrs[.systemFileNumber] as? UInt64) ?? 0
    // attributesOfItem reports .typeSymbolicLink for a symlink whose target exists, but
    // (measured on Swift 6.4 / windows-msvc) .typeRegular for a DANGLING one: it resolves the
    // reparse point to classify, and a missing target falls back to "regular". So a dangling
    // link has to be recognised some other way, or it goes down the regular-file write path and
    // `-c` fails trying to open its absent target.
    //
    // The reparse-point attribute bit alone cannot do it: junctions, cloud placeholders, dedup
    // stubs, WSL files and AppExecLinks set it too and are NOT links -- treating them as links
    // stored each as a type '2' entry with an empty target, dropping its content with exit 0.
    // destinationOfSymbolicLink cannot do it either: it returns nil for a dangling symlink
    // exactly as it does for those non-symlink reparse points (measured on Windows 2026-10-14),
    // so through it the two are indistinguishable -- gating on it reintroduces the dangling-link
    // failure while fixing the junction one. Only the reparse TAG separates them:
    // IO_REPARSE_TAG_SYMLINK -- and IO_REPARSE_TAG_LX_SYMLINK, the WSL/MSYS form a dangling
    // `ln -s` produces -- is a symlink whatever its target's state; a junction is MOUNT_POINT,
    // a placeholder a CLOUD tag, and so on. winReparseTag reads it from FindFirstFileW's
    // dwReserved0 (cheap, no handle), and only for an entry whose .type did not already answer --
    // a live symlink is .typeSymbolicLink and skips it. isDir stays on .type; a reparse point
    // that is not a symlink keeps its .type (a junction is descended as a directory). The
    // dangling target itself is read in add(path:) via winReadSymlinkTarget, since
    // destinationOfSymbolicLink returns nil there.
    // attributesOfItem 對「目標存在」的 symlink 回報 .typeSymbolicLink，但（於 Swift 6.4／
    // windows-msvc 實測）對 dangling 回報 .typeRegular：它解析 reparse point 來分類，目標不存在時
    // 退回「regular」。故 dangling link 必須用別的方式辨識，否則會走進一般檔案寫入路徑、`-c` 開不
    // 到其不存在的目標而失敗。
    //
    // 光靠 reparse-point 屬性位元不行：junction、雲端佔位、dedup stub、WSL 檔、AppExecLink 也都設
    // 這個位元，卻不是連結——把它們當連結會各自存成空目標的 type '2'，內容遺失而結束碼為 0。
    // destinationOfSymbolicLink 也不行：它對 dangling symlink 與對那些非 symlink 的 reparse point
    // 一樣回 nil（2026-10-14 於 Windows 實測），透過它無法區分兩者——以它為條件會在修好 junction 的
    // 同時把 dangling 連結弄壞。只有 reparse TAG 能分開：IO_REPARSE_TAG_SYMLINK——以及 dangling
    // `ln -s` 產生的 WSL/MSYS 形式 IO_REPARSE_TAG_LX_SYMLINK——無論目標狀態都是 symlink，junction 是
    // MOUNT_POINT、佔位是 CLOUD tag 等等。winReparseTag 從 FindFirstFileW 的
    // dwReserved0 讀取（便宜、不開 handle），且只在 .type 尚未給出答案時才查——有效 symlink 是
    // .typeSymbolicLink，直接略過。isDir 維持只看 .type；非 symlink 的 reparse point 保留其 .type
    // （junction 會以目錄遞迴）。dangling 的目標本身在 add(path:) 以 winReadSymlinkTarget 讀取，因為
    // destinationOfSymbolicLink 在那裡回 nil。
    // ONE call for both the attribute bits and the timestamp. winStat runs for every member,
    // and finding 4 of the 2026-10-14 review was specifically about not adding a per-member
    // Win32 query, so the precise mtime comes from GetFileAttributesExW -- which hands back
    // ftLastWriteTime beside the attributes GetFileAttributesW was already being called for
    // here -- rather than from a second lookup. Like GetFileAttributesW it does not follow
    // the final reparse point, so a symlink reports its own time: lstat semantics, matching
    // the attributesOfItem call above.
    //
    // 屬性位元與時間戳以**一次**呼叫取得。winStat 對每個成員都會跑，而 2026-10-14 審查的第 4
    // 項正是「不要為每個成員多加一次 Win32 查詢」，故精確的 mtime 取自 GetFileAttributesExW
    // ——它連同此處原本就要呼叫 GetFileAttributesW 取得的屬性一起帶回 ftLastWriteTime——而不是
    // 另外查一次。它與 GetFileAttributesW 一樣不追隨最後一層 reparse point，故 symlink 回報
    // 自身的時間：即 lstat 語意，與上方的 attributesOfItem 一致。
    var fad = WIN32_FILE_ATTRIBUTE_DATA()
    let wide = Array(winUcrtPath(path).utf16) + [0]
    let gotFad = withUnsafeMutablePointer(to: &fad) { p in
        wide.withUnsafeBufferPointer {
            GetFileAttributesExW($0.baseAddress!, GetFileExInfoStandard, UnsafeMutableRawPointer(p))
        }
    }
    let fa = gotFad ? fad.dwFileAttributes : INVALID_FILE_ATTRIBUTES
    // FILETIME counts 100ns ticks from 1601-01-01; the Unix epoch is 11644473600 seconds
    // later. A time before that epoch is a negative Unix time, kept as signedMtime with the
    // fraction counted upward from the second below it -- st_mtim's convention, so -1.5 s is
    // -2 and 500000000 ns -- and add(path:) hands it to writeEntryHeader as negativeMtime,
    // the one encoder the POSIX branch already uses. Until 2026-10-31 such a time fell to the
    // Date path and was clamped to 0, so `-c` stored a 1960 file as 1970-01-01 on Windows
    // only (GNU tar -tv and WSL bsdtar both read 1970).
    // FILETIME 以 100ns 為單位自 1601-01-01 起算，Unix epoch 晚它 11644473600 秒。早於該
    // epoch 的時間是負的 Unix 時間，存成 signedMtime，小數由其下方那一秒往上算——即 st_mtim
    // 的慣例，-1.5 秒為 -2 與 500000000 奈秒——再由 add(path:) 以 negativeMtime 交給
    // writeEntryHeader，也就是 POSIX 分支已在使用的同一個編碼器。2026-10-31 之前這種時間
    // 會落到 Date 路徑並夾成 0，於是只有 Windows 上的 `-c` 把 1960 年的檔案存成 1970-01-01
    //（GNU tar -tv 與 WSL 的 bsdtar 讀出的都是 1970）。
    let signedMtime: Int64
    let mtimeNanos: UInt32
    let ticks = gotFad
        ? (UInt64(fad.ftLastWriteTime.dwHighDateTime) << 32)
            | UInt64(fad.ftLastWriteTime.dwLowDateTime)
        : 0
    // Win32 documents FILETIMEs above 0x7FFFFFFFFFFFFFFF as invalid, so `exactly` fails only
    // for a value no valid time has; that and a failed query keep the Date path.
    // Win32 文件載明大於 0x7FFFFFFFFFFFFFFF 的 FILETIME 無效，故 `exactly` 只會在任何有效時間
    // 都不是的值上失敗；該情形與查詢失敗都沿用 Date 路徑。
    if gotFad, let signedTicks = Int64(exactly: ticks) {
        let rel = signedTicks - 116_444_736_000_000_000
        var sec = rel / 10_000_000, rem = rel % 10_000_000
        if rem < 0 { sec -= 1; rem += 10_000_000 }
        signedMtime = sec
        mtimeNanos = UInt32(rem * 100)
    } else if let date = attrs[.modificationDate] as? Date {
        signedMtime = Int64(clamping: UInt64(max(0, date.timeIntervalSince1970)))
        mtimeNanos = 0
    } else {
        signedMtime = 0
        mtimeNanos = 0
    }
    let mtime = UInt64(max(0, signedMtime))
    let isReparse = fa != INVALID_FILE_ATTRIBUTES
        && (fa & UInt32(FILE_ATTRIBUTE_REPARSE_POINT)) != 0
    let tag = isReparse ? winReparseTag(path) : nil
    let isLink = type == .typeSymbolicLink
        || tag == IO_REPARSE_TAG_SYMLINK_VALUE || tag == IO_REPARSE_TAG_LX_SYMLINK_VALUE
    return WinStat(isDir: type == .typeDirectory,
                   isSymlink: isLink,
                   size: size, mtime: mtime, mtimeNanos: mtimeNanos,
                   signedMtime: signedMtime, nlink: nlink,
                   volumeSerial: volumeSerial, fileIndex: fileIndex, reparseTag: tag)
}

/// stat()-equivalent for -h: follow the link chain to what it finally names, at most 40
/// hops (Linux's MAXSYMLINKS), and stat that. nil for a broken link or a chain too long.
/// A relative destination is relative to the link's own directory, as on POSIX.
///
/// Also returns the path the CALLER must read through. For an all-native chain that is `path`
/// itself, because NT traverses those: reading the link reads the target. For a chain with an LX
/// hop it is the resolved path, because NT does not traverse those at all -- `type` on one gives
/// "The file cannot be accessed by the system" (measured 2026-10-22). Without that distinction,
/// teaching this function to resolve an LX link would have made -h store a member with the
/// target's size and no readable bytes, which is worse than the skip it replaced.
///
/// 等同 stat()，供 -h 使用：沿連結鏈走到最終指向的對象再取其資訊，最多 40 層（同 Linux 的
/// MAXSYMLINKS）。斷鏈或鏈過長時回傳 nil。相對的目的地以連結自身所在目錄為基準，同 POSIX。
///
/// 另外回傳呼叫端該用來讀取的路徑。全為原生連結的鏈回傳 `path` 本身，因為 NT 會穿過它們：讀連結
/// 即讀到目標。鏈中含 LX 一跳時回傳解析後的路徑，因為 NT 完全不穿過那種連結——對它執行 `type` 得到
/// 「The file cannot be accessed by the system」（2026-10-22 實測）。少了這個區分，光是讓本函式
/// 解析得出 LX 連結，只會讓 -h 寫出一個帶著目標大小卻讀不到位元組的成員，比它取代掉的「略過」更糟。
private func winStatFollowing(_ path: String) -> (st: WinStat, readPath: String)? {
    var p = path
    var viaLX = false
    for _ in 0..<40 {
        guard let st = winStat(p) else { return nil }
        if !st.isSymlink { return (st, viaLX ? p : path) }
        // Whether NT can traverse this hop is decided by the tag, not by whether Foundation
        // happened to read it, so the tag is what is tested.
        // NT 能否穿過這一跳由 tag 決定，而非 Foundation 恰好讀不讀得出來，故以 tag 判定。
        if st.reparseTag == IO_REPARSE_TAG_LX_SYMLINK_VALUE { viaLX = true }
        // Foundation reads a native IO_REPARSE_TAG_SYMLINK but returns nil for an LX symlink
        // (IO_REPARSE_TAG_LX_SYMLINK, what MSYS/WSL `ln -s` leaves behind), so winStat classified
        // one as a link -- it checks the tag -- and this then could not read its target, and -h
        // dropped the member from the archive with exit 0. winReadSymlinkTarget already parses
        // both tags and add(path:) already falls back to it for the stored linkname; this is the
        // same fallback, which -h was missing. Measured 2026-10-22: a valid LX symlink was absent
        // from the archive (3 members where GNU tar stored 4) while the native one beside it was
        // followed correctly.
        // Foundation 讀得出原生 IO_REPARSE_TAG_SYMLINK，但對 LX symlink（IO_REPARSE_TAG_LX_SYMLINK，
        // MSYS／WSL `ln -s` 留下的那種）回 nil。於是 winStat 會把它判為連結——它看的是 tag——而這裡
        // 讀不出目標，-h 就把該成員從封存裡丟掉並以 0 結束。winReadSymlinkTarget 本來就解析兩種 tag，
        // add(path:) 存 linkname 時也早已退回用它；此處補的就是 -h 漏掉的同一個後援。2026-10-22 實測：
        // 一個有效的 LX symlink 不在封存裡（3 個成員，GNU tar 存了 4 個），而旁邊的原生連結跟隨正常。
        guard let dest = (try? FileManager.default.destinationOfSymbolicLink(atPath: p))
            ?? winReadSymlinkTarget(p) else { return nil }
        let u = Array(dest.utf8)
        let absolute = dest.hasPrefix("/") || dest.hasPrefix("\\")
            || (u.count >= 2 && u[1] == UInt8(ascii: ":"))
        if absolute {
            p = dest
        } else if let cut = p.lastIndex(where: { $0 == "/" || $0 == "\\" }) {
            p = String(p[...cut]) + dest
        } else {
            p = dest
        }
    }
    return nil
}

/// Best-effort symlink creation; Windows requires admin rights or Developer
/// Mode for FileManager.createSymbolicLink to succeed. On failure this only
/// warns and skips the entry, per project decision — archive extraction
/// should not hard-fail just because symlinks are unavailable in the current
/// environment.
/// 盡力嘗試建立 symlink；FileManager.createSymbolicLink 在 Windows 上需要系統
/// 管理員權限或開發者模式才會成功。失敗時僅警告並略過該項目，不中止整個
/// 解壓——避免因環境缺乏 symlink 權限而讓整個 extract 失敗。
/// Returns false when the link was skipped, so --strict can count it.
/// 連結被略過時回傳 false，供 --strict 計數。
private func winCreateSymlink(dest: String, target: String) -> Bool {
    do {
        try FileManager.default.createSymbolicLink(atPath: dest, withDestinationPath: target)
        return true
    } catch {
        eprint("swift_tar: warning: failed to create symlink '\(dest)' -> '\(target)' (needs admin rights or Developer Mode), skipping / 警告：無法建立符號連結 '\(dest)' -> '\(target)'（需要系統管理員權限或開發者模式），已略過")
        return false
    }
}

/// 設定「符號連結自身」的 mtime，而不是它所指向的目標。
///
/// `FILE_FLAG_OPEN_REPARSE_POINT` 是這裡的全部重點：少了它，`CreateFileW` 會跟隨連結，
/// `SetFileTime` 便會蓋掉*目標檔*的時間——一個封存從未要求修改的檔案。這與 POSIX 端使用
/// `utimensat(AT_SYMLINK_NOFOLLOW)` 而非 `FileManager.setAttributes` 是同一個理由，也是
/// 同一種無聲的破壞方式。`FILE_FLAG_BACKUP_SEMANTICS` 則是開啟「目錄形態的 reparse
/// point」所必需。
///
/// 失敗時靜默略過，政策同 winCreateSymlink：連結本身已經建立，時間戳不正確不值得中止
/// 整次解壓。
///
/// Set the mtime of the symlink itself rather than of what it points at.
///
/// `FILE_FLAG_OPEN_REPARSE_POINT` is the whole point here: without it
/// `CreateFileW` follows the link and `SetFileTime` stamps the TARGET -- a file
/// the archive never asked to modify. Same reason, and the same silent
/// corruption, as the POSIX side using `utimensat(AT_SYMLINK_NOFOLLOW)` rather
/// than `FileManager.setAttributes`. `FILE_FLAG_BACKUP_SEMANTICS` is required to
/// open a directory-shaped reparse point.
///
/// Failure is skipped silently, the same policy as winCreateSymlink: the link
/// itself exists, and a wrong timestamp does not justify ending the extraction.
/// A Unix mtime as FILETIME, or nil if the conversion overflows.
/// 將 Unix mtime 轉為 FILETIME；轉換溢位時回傳 nil。
///
/// FILETIME 以 100ns 為單位、自 1601-01-01 起算；與 Unix epoch 相差 11644473600 秒。
/// FILETIME counts 100ns ticks from 1601-01-01; the Unix epoch is 11644473600 seconds later.
///
/// Reporting overflow rather than wrapping (`&+`, `&*`): the multiplication wraps for any
/// mtime past about year 30828, and a wrapped value is a *plausible* date somewhere else
/// entirely, which SetFileTime then accepts. The callers' contract is that an unrepresentable
/// time is refused, not quietly relocated.
/// 以溢位回報取代環繞運算（`&+`、`&*`）：約 30828 年之後的 mtime 會讓乘法環繞，而環繞後的值
/// 是「另一個看起來完全合理的日期」，SetFileTime 會照單全收。呼叫端的約定是：表示不了的時間
/// 要被拒絕，而不是被悄悄搬到別處。
/// `nanos` is the sub-second part. FILETIME's own unit is 100ns, so it contributes
/// `nanos / 100` ticks and anything finer is truncated -- which is NTFS's own granularity,
/// not a shortfall introduced here: a file touched to `.123456789` reads back `.123456700`
/// through the Win32 path. Passing it through a Date instead would lose far more: Date is a
/// double, so at today's epoch values it resolves only to about 238ns.
/// `nanos` 為小數部分。FILETIME 本身以 100ns 為單位，故它貢獻 `nanos / 100` 個 tick，更細的
/// 部分被截去——那是 NTFS 自身的粒度，不是這裡引入的損失：touch 成 `.123456789` 的檔案，經
/// Win32 路徑讀回來就是 `.123456700`。改用 Date 傳遞反而損失更大：Date 是 double，在今日的
/// 時間值上只分辨得出約 238ns。
private func winFileTime(_ mtime: Int64, _ nanos: UInt32 = 0) -> FILETIME? {
    // Signed since 2026-10-31, so a time before 1970 (back to 1601, FILETIME's epoch) is
    // restored rather than unrepresentable. / 自 2026-10-31 起為有號數，1970 年以前（可回溯到
    // FILETIME 起點 1601 年）的時間也能還原。
    let (signedSecs, addOverflow) = mtime.addingReportingOverflow(11_644_473_600)
    guard !addOverflow, signedSecs >= 0 else { return nil }
    let secs = UInt64(signedSecs)
    let (base, mulOverflow) = secs.multipliedReportingOverflow(by: 10_000_000)
    guard !mulOverflow else { return nil }
    let (ticks, tickOverflow) = base.addingReportingOverflow(UInt64(nanos / 100))
    guard !tickOverflow else { return nil }
    return FILETIME(dwLowDateTime: DWORD(truncatingIfNeeded: ticks),
                    dwHighDateTime: DWORD(truncatingIfNeeded: ticks >> 32))
}

/// Set the write time of `path` ITSELF -- a regular file, a directory or a symlink -- to
/// `mtime.nanos`, returning nil on success or a reason on failure. The one Windows mtime
/// setter that is path-based; the pooled/inline write path sets the time on its own open
/// descriptor instead, which costs no extra open.
///
/// This exists because `FileManager.setAttributes([.modificationDate:])` cannot express a
/// sub-second mtime: its Date is a double, good for about 238ns at today's epoch values, so
/// every pax `mtime=` fraction came back as `.000000000` on Windows. SetFileTime takes a
/// FILETIME, whose 100ns unit holds everything NTFS can store.
///
/// `FILE_FLAG_OPEN_REPARSE_POINT` makes a symlink report itself rather than its target, so
/// the archive never silently modifies a file it did not mention; on a plain file or
/// directory there is no reparse point to follow and the flag is inert.
/// `FILE_FLAG_BACKUP_SEMANTICS` is what allows a directory to be opened at all.
///
/// 將 `path` **自身**（一般檔案、目錄或 symlink）的寫入時間設為 `mtime.nanos`，成功回 nil，
/// 失敗回原因。這是 Windows 上唯一以路徑為準的 mtime 設定函式；寫入池與 inline 路徑改在自己
/// 已開啟的 descriptor 上設定，不必多開一次檔。
///
/// 它存在的理由是 `FileManager.setAttributes([.modificationDate:])` 表達不出子秒 mtime：
/// 其 Date 是 double，在今日的時間值上僅約 238ns 精度，於是每一筆 pax `mtime=` 的小數在
/// Windows 上都還原成 `.000000000`。SetFileTime 收 FILETIME，其 100ns 單位足以容納 NTFS
/// 存得下的一切。
@discardableResult
private func winSetPathMtime(_ path: String, _ mtime: Int64, _ nanos: UInt32 = 0) -> String? {
    guard var ft = winFileTime(mtime, nanos) else { return "out of range: \(mtime)" }
    // winUcrtPath, not the raw path: without `\\?\` a path past MAX_PATH fails to open, and a
    // member named `nul` or `con` opens the device -- the same two failures winUcrtPath was
    // written for, which this one setter had missed (2026-10-30 review, item 2).
    // 用 winUcrtPath 而非原始路徑：少了 `\\?\`，超過 MAX_PATH 的路徑開不起來，名為 `nul`、`con`
    // 的成員則會開到裝置——正是 winUcrtPath 要解決的兩種失敗，唯獨這個設定函式漏了（2026-10-30
    // 審查第 2 項）。
    let handle = winUcrtPath(path).withCString(encodedAs: UTF16.self) { wide in
        CreateFileW(wide,
                    DWORD(FILE_WRITE_ATTRIBUTES),
                    DWORD(FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE),
                    nil,
                    DWORD(OPEN_EXISTING),
                    DWORD(FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_BACKUP_SEMANTICS),
                    nil)
    }
    guard handle != INVALID_HANDLE_VALUE else { return "cannot open: GetLastError \(GetLastError())" }
    defer { CloseHandle(handle) }
    guard SetFileTime(handle, nil, nil, &ft) else {
        return "SetFileTime: GetLastError \(GetLastError())"
    }
    return nil
}

/// Thin wrapper for the callers whose existing policy is to skip a failed mtime silently
/// rather than report it. Only the write time is set, as before -- `winWriteFile` sets both
/// access and write time, and that difference is kept rather than quietly aligned.
/// 供「mtime 設定失敗時沿既有政策靜默略過」的呼叫端使用的薄包裝。一如既往只設寫入時間——
/// `winWriteFile` 會同時設存取與寫入時間，該差異予以保留，不順手對齊。
private func winSetLinkMtime(_ path: String, _ mtime: Int64, _ nanos: UInt32 = 0) {
    _ = winSetPathMtime(path, mtime, nanos)
}

/// The reparse tag of `path`, or nil if it is not a reparse point. Only the tag tells a symlink
/// (IO_REPARSE_TAG_SYMLINK, dangling or not) from a junction, cloud placeholder, dedup stub or
/// AppExecLink, which share the reparse-point attribute bit but are not links. FindFirstFileW's
/// dwReserved0 carries it without opening a handle. Used by winStat; see the note there for why
/// neither the bit nor destinationOfSymbolicLink can classify a dangling link.
/// 回傳 `path` 的 reparse tag，非 reparse point 則回 nil。只有 tag 能分辨 symlink
/// （IO_REPARSE_TAG_SYMLINK，無論是否 dangling）與 junction、雲端佔位、dedup stub、AppExecLink
/// ——後者共用 reparse-point 屬性位元卻不是連結。FindFirstFileW 的 dwReserved0 不開 handle 即可帶出。
private let IO_REPARSE_TAG_SYMLINK_VALUE: UInt32 = 0xA000_000C
private let IO_REPARSE_TAG_LX_SYMLINK_VALUE: UInt32 = 0xA000_001D   // WSL/MSYS symlink (dangling `ln -s`)
private func winReparseTag(_ path: String) -> UInt32? {
    var data = WIN32_FIND_DATAW()
    let h = winUcrtPath(path).withCString(encodedAs: UTF16.self) { FindFirstFileW($0, &data) }
    guard h != INVALID_HANDLE_VALUE else { return nil }
    FindClose(h)
    guard (data.dwFileAttributes & DWORD(FILE_ATTRIBUTE_REPARSE_POINT)) != 0 else { return nil }
    return data.dwReserved0
}

/// Whether `path` is a reparse point that stands for another named entity -- the
/// name-surrogate bit (0x20000000, IsReparseTagNameSurrogate) of its tag. That one bit covers a
/// symlink (0xA000000C), a junction (0xA0000003) and an LX symlink (0xA000001D), and none of the
/// cloud placeholders, dedup stubs or AppExecLinks, which are files in their own right. It is
/// what -x must refuse to write through: a junction reports as an ordinary directory to
/// FileManager, so `dest/j` pointing outside let `j/evil.txt` land outside -C with exit 0
/// (2026-10-24 review). Asking the tag rather than listing junctions keeps the rule from
/// missing the next surrogate kind.
/// `path` 是否為「代表另一個具名對象」的 reparse point——即其 tag 的 name-surrogate 位元
/// （0x20000000，IsReparseTagNameSurrogate）。這一個位元涵蓋 symlink（0xA000000C）、junction
/// （0xA0000003）與 LX symlink（0xA000001D），且不含雲端佔位、dedup stub、AppExecLink——那些本身
/// 就是檔案。這正是 -x 不可穿過寫出的對象：junction 在 FileManager 看來是一般目錄，於是指向外部
/// 的 `dest/j` 讓 `j/evil.txt` 落在 -C 之外並以 0 結束（2026-10-24 審查）。問 tag 而非列舉
/// junction，下一種 surrogate 也不會漏掉。
private func winIsNameSurrogate(_ path: String) -> Bool {
    guard let tag = winReparseTag(path) else { return false }
    return (tag & 0x2000_0000) != 0
}

/// A symlink's target read straight from its reparse buffer, so a DANGLING link (target absent)
/// still round-trips with its real linkname instead of an empty one: destinationOfSymbolicLink
/// returns nil for it (measured on Windows 2026-10-14). FSCTL_GET_REPARSE_POINT needs no existing
/// target. Returns the PrintName when present, else the SubstituteName with any `\??\` device
/// prefix stripped. nil if `path` is not a symlink reparse point or the buffer cannot be parsed.
/// 直接從 reparse buffer 讀 symlink 目標，使 dangling 連結（目標不存在）仍能帶著真正的 linkname
/// 往返，而非空字串：destinationOfSymbolicLink 對它回 nil（2026-10-14 於 Windows 實測）。
/// FSCTL_GET_REPARSE_POINT 不需目標存在。有 PrintName 時回 PrintName，否則回去掉 `\??\` 裝置
/// 前綴的 SubstituteName；非 symlink reparse point 或無法解析時回 nil。
private func winReadSymlinkTarget(_ path: String) -> String? {
    let FSCTL_GET_REPARSE_POINT: DWORD = 0x0009_00A8
    let handle = winUcrtPath(path).withCString(encodedAs: UTF16.self) { wide in
        CreateFileW(wide, 0,
                    DWORD(FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE),
                    nil, DWORD(OPEN_EXISTING),
                    DWORD(FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_BACKUP_SEMANTICS), nil)
    }
    guard handle != INVALID_HANDLE_VALUE else { return nil }
    defer { CloseHandle(handle) }
    var buf = [UInt8](repeating: 0, count: 16384)   // MAXIMUM_REPARSE_DATA_BUFFER_SIZE
    var returned: DWORD = 0
    let ok = buf.withUnsafeMutableBytes { raw in
        DeviceIoControl(handle, FSCTL_GET_REPARSE_POINT, nil, 0,
                        raw.baseAddress, DWORD(raw.count), &returned, nil)
    }
    // Bounds below are checked against `returned`, the bytes the call actually wrote, not
    // buf.count: with the capacity a corrupt length read the zero fill past the data and put
    // NULs into the stored linkname (2026-10-30 review, item 9).
    // 以下的邊界檢查對照 `returned`——呼叫實際寫入的位元組數——而非 buf.count：用容量檢查時，
    // 損壞的長度會讀到資料之後填零的部分，把 NUL 寫進存下的 linkname（2026-10-30 審查第 9 項）。
    guard ok, Int(returned) >= 8 else { return nil }
    let limit = Int(returned)
    func u16(_ o: Int) -> Int { Int(buf[o]) | (Int(buf[o + 1]) << 8) }
    func u32(_ o: Int) -> UInt32 {
        UInt32(buf[o]) | (UInt32(buf[o + 1]) << 8) | (UInt32(buf[o + 2]) << 16) | (UInt32(buf[o + 3]) << 24)
    }
    let tag = u32(0)
    let dataLen = u16(4)   // REPARSE_DATA_BUFFER.ReparseDataLength: bytes after the 8-byte header
    if tag == IO_REPARSE_TAG_SYMLINK_VALUE {
        guard Int(returned) >= 20 else { return nil }
        // SymbolicLinkReparseBuffer: PathBuffer begins at offset 20 (tag 4 + dataLength 2 +
        // reserved 2 + substOff 2 + substLen 2 + printOff 2 + printLen 2 + flags 4).
        let substOff = u16(8), substLen = u16(10), printOff = u16(12), printLen = u16(14)
        let base = 20
        func str(_ off: Int, _ len: Int) -> String? {
            guard len >= 2, base + off + len <= limit else { return nil }
            var units: [UInt16] = []
            var i = base + off
            let end = i + len
            while i + 1 < end { units.append(UInt16(buf[i]) | (UInt16(buf[i + 1]) << 8)); i += 2 }
            return String(decoding: units, as: UTF16.self)
        }
        if let p = str(printOff, printLen), !p.isEmpty { return p }
        if var s = str(substOff, substLen) {
            if s.hasPrefix("\\??\\") { s.removeFirst(4) }
            return s
        }
        return nil
    }
    if tag == IO_REPARSE_TAG_LX_SYMLINK_VALUE {
        // WSL/LX symlink: after the 8-byte header the data is a ULONG version (== 2) then the
        // target as UTF-8 (not null-terminated), length ReparseDataLength - 4. MSYS `ln -s` to a
        // MISSING target makes one of these -- for an existing target it makes a native
        // IO_REPARSE_TAG_SYMLINK instead -- and Foundation understands neither the type nor the
        // target of an LX link, so both the classification and this read have to be done by hand.
        // WSL/LX symlink：8 位元組標頭之後是 ULONG 版本（== 2），再接 UTF-8 目標（不帶結尾 NUL），
        // 長度為 ReparseDataLength - 4。MSYS `ln -s` 指向不存在目標時建的就是這種（目標存在時則建
        // 原生 IO_REPARSE_TAG_SYMLINK），而 Foundation 既不懂 LX 連結的型別也讀不出其目標，故分類與
        // 這裡的讀取都得手工處理。
        let start = 8 + 4
        let len = dataLen - 4
        guard len > 0, start + len <= limit else { return nil }
        return String(decoding: buf[start ..< start + len], as: UTF8.self)
    }
    return nil
}

/// Best-effort hardlink creation via `fsutil hardlink create` (no admin
/// required, verified); warns and skips on failure, same policy as
/// winCreateSymlink. Not FileManager.linkItem: verified to silently create a
/// symlink instead of a true hardlink on Windows, which would defeat tar's
/// hardlink-dedup semantics.
/// 透過 `fsutil hardlink create` 盡力嘗試建立硬連結（不需系統管理員權限，已
/// 實測）；失敗時警告並略過，政策同 winCreateSymlink。不用
/// FileManager.linkItem：實測在 Windows 上會靜默建立 symlink 而非真正的硬連
/// 結，會破壞 tar 硬連結去重的語意。
///
/// Returns false when the link was skipped, so --strict can count it.
/// 連結被略過時回傳 false，供 --strict 計數。
private func winCreateHardlink(dest: String, target: String) -> Bool {
    guard let fsutil = resolveExecutable("fsutil") ?? {
        let sysPath = "\(ProcessInfo.processInfo.environment["SystemRoot"] ?? "C:\\Windows")\\System32\\fsutil.exe"
        return FileManager.default.isExecutableFile(atPath: sysPath) ? sysPath : nil
    }() else {
        eprint("swift_tar: warning: fsutil not found, cannot create hardlink '\(dest)' -> '\(target)', skipping / 警告：找不到 fsutil，無法建立硬連結 '\(dest)' -> '\(target)'，已略過")
        return false
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: fsutil)
    process.arguments = ["hardlink", "create", dest, target]
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else {
        eprint("swift_tar: warning: failed to launch fsutil for hardlink '\(dest)' -> '\(target)', skipping / 警告：無法啟動 fsutil 建立硬連結 '\(dest)' -> '\(target)'，已略過")
        return false
    }
    process.waitUntilExit()
    if process.terminationStatus != 0 {
        eprint("swift_tar: skipping hardlink '\(dest)' -> '\(target)': fsutil failed / 略過硬連結 '\(dest)' -> '\(target)'：fsutil 失敗")
        return false
    }
    return true
}

/// Cached process cwd for building absolute paths in the ucrt backend
/// (swift_tar never chdirs during extraction; lazy global init is
/// thread-safe).
/// 供 ucrt 後端組絕對路徑用的 cwd 快取（解壓過程不會 chdir；Swift 全域
/// lazy 初始化為執行緒安全）。
private let winProcessCwd = FileManager.default.currentDirectoryPath

/// The root a rooted path (`\x`: no drive, one leading backslash) hangs from: the working
/// directory's drive (`C:`), or `\\server\share` when the working directory is UNC. Taken from the
/// real drive or share when the working directory is in `\\?\` or `\\?\UNC\` form too -- a process
/// can be started in one (CreateProcessW's lpCurrentDirectory accepts it; measured 2026-10-31), and
/// the root is not `\\?\` itself.
/// 有根路徑（`\x`：沒有磁碟代號、開頭一個反斜線）所掛的根：工作目錄的磁碟機（`C:`），或工作目錄為
/// UNC 時的 `\\server\share`。工作目錄是 `\\?\` 或 `\\?\UNC\` 形式時也取真正的磁碟機或共用——行程可以
/// 在這種目錄下啟動（CreateProcessW 的 lpCurrentDirectory 接受；2026-10-31 實測），而根不是 `\\?\` 本身。
private let winCwdRoot: String = {
    var c = winProcessCwd.replacingOccurrences(of: "/", with: "\\")
    if c.hasPrefix("\\\\?\\UNC\\") {
        c = "\\\\" + c.dropFirst(8)
    } else if c.hasPrefix("\\\\?\\") {
        c = String(c.dropFirst(4))
    }
    if c.hasPrefix("\\\\") {
        let parts = c.dropFirst(2).split(separator: "\\", maxSplits: 2, omittingEmptySubsequences: false)
        return "\\\\" + parts.prefix(2).joined(separator: "\\")
    }
    return String(c.prefix(2))
}()

/// CRT calls receive the path verbatim — unlike Foundation they do not handle
/// long paths automatically — so: normalize to backslashes, make absolute,
/// and past MAX_PATH resolve "."/".." lexically and add the \\?\ prefix
/// (which disables normalization and requires a fully resolved path).
/// CRT 呼叫拿到的路徑不做任何加工——不像 Foundation 會自動處理長路徑——因此：
/// 統一反斜線、轉絕對路徑；超過 MAX_PATH 時詞法解析 "."/".." 並加 \\?\ 前綴
/// （該前綴會停用正規化，路徑必須已完全解析）。
private func winUcrtPath(_ path: String) -> String {
    var p = path.replacingOccurrences(of: "/", with: "\\")
    let u = Array(p.utf16)
    let hasDrive = u.count >= 2 && u[1] == UInt16(UInt8(ascii: ":"))
    // A rooted path hangs from the working directory's root, not from the working directory.
    // Prefixing it with the cwd gave `<cwd>\\Users\x`, and once the empty segment was dropped below,
    // `-x -C \Users\x` wrote into <cwd>\Users\x and exited 0 (0.1.4 failed with errno 22 instead;
    // 2026-10-31). Known gap: a drive-relative `C:x` is left as it was, not resolved against the
    // current directory on C:.
    // 有根路徑掛在工作目錄的根上，而不是工作目錄上。把 cwd 接在前面會得到 `<cwd>\\Users\x`，而下方丟掉
    // 空段之後，`-x -C \Users\x` 就寫進 <cwd>\Users\x 並以 0 結束（0.1.4 則以 errno 22 失敗；2026-10-31）。
    // 已知缺口：磁碟相對的 `C:x` 維持原樣，不會依 C: 上的目前目錄解析。
    if !hasDrive && !p.hasPrefix("\\\\") {
        p = p.hasPrefix("\\") ? winCwdRoot + p : winProcessCwd + "\\" + p
    }
    // Always prefix, not only past MAX_PATH. The `\\?\` form does two jobs: it
    // lifts the length limit, and it turns off DOS path parsing -- including the
    // reserved device namespace. Applied by length alone, a member named `nul`
    // (or con, aux, prn, com1, lpt1) resolved to the device instead of a file:
    // extracting a Linux-made archive holding all seven names wrote six files,
    // silently dropped `nul` into the null device, and exited 0. GNU tar and
    // bsdtar both produced seven from the same archive, so this was never a
    // Windows limitation -- bsdtar is a native Windows binary too.
    // 一律加上前綴，而非僅在超過 MAX_PATH 時。`\\?\` 形式有兩個作用：解除長度限制，
    // 以及關閉 DOS 路徑解析——其中包含保留裝置名稱空間。若僅依長度套用，名為 `nul`
    // 的成員（或 con、aux、prn、com1、lpt1）會解析為裝置而非檔案：解出一個含這七個
    // 名稱、於 Linux 建立的封存時，只寫出六個檔案，`nul` 被無聲地丟進空裝置，且離開碼
    // 為 0。GNU tar 與 bsdtar 對同一封存都產出七個，故此非 Windows 的限制——bsdtar
    // 同樣是原生 Windows 程式。
    // Already `\\?\` or a `\\.\` device path: the caller meant it as written.
    // 已是 `\\?\` 或 `\\.\` 裝置路徑：呼叫端就是要這個寫法。
    if p.hasPrefix("\\\\?\\") || p.hasPrefix("\\\\.\\") { return p }
    // A UNC path `\\server\share\x` becomes `\\?\UNC\server\share\x`, and `..` stops at the share
    // as it stops at the drive. This produced `\\?\\\server\share\x`, which names nothing, so
    // `-x -C \\server\share\dir` wrote no file (0.1.4 already); and once finding H sent winStat and
    // the readers here, `-c` from a share said "cannot stat" too (2026-10-30, measured through
    // `//localhost/C$/...`: 0.1.4 stored 4 members, ab1b4e9 none).
    // UNC 路徑 `\\server\share\x` 轉成 `\\?\UNC\server\share\x`，且 `..` 停在共用資料夾，如同停在磁碟
    // 機。原本產生的是 `\\?\\\server\share\x`，什麼也不指向，於是 `-x -C \\server\share\dir` 一個檔案都
    // 寫不出（0.1.4 即如此）；發現 H 讓 winStat 與讀取函式也走這裡之後，從共用資料夾 `-c` 也回報
    // 「cannot stat」（2026-10-30 以 `//localhost/C$/...` 實測：0.1.4 收入 4 個成員，ab1b4e9 為 0）。
    let isUNC = p.hasPrefix("\\\\")
    let floor = isUNC ? 2 : 1
    var comps: [Substring] = []
    // Empty segments are doubled separators (`tree/` + member gives `tree//a.txt`), which `\\?\`
    // does not normalise: dropping them is what fixed `-c tree/` leaving every file out as
    // "cannot open" in the first version of finding H's fix.
    // 空段落是重複的分隔符（`tree/` 加成員名得到 `tree//a.txt`），`\\?\` 不會將其正規化：發現 H 修正
    // 的第一版讓 `-c tree/` 把每個檔案都以「cannot open」略過，就是靠丟掉它們修好的。
    for c in p.split(separator: "\\") {
        if c == "." { continue }
        if c == ".." { if comps.count > floor { comps.removeLast() }; continue }
        comps.append(c)
    }
    return (isUNC ? "\\\\?\\UNC\\" : "\\\\?\\") + comps.joined(separator: "\\")
}

/// Create `path` and every missing parent, one component at a time, each call
/// made on a `\\?\`-prefixed absolute path so no single call is bound by
/// MAX_PATH. Returns whether the directory exists afterwards.
///
/// Foundation cannot do this job: measured on Windows,
/// `createDirectory(atPath:withIntermediateDirectories: true)` fails on a
/// 503-character target **with or without** the prefix ("The file name is
/// invalid"). Extraction used it anyway, through `try?`, so a directory that
/// could not be created failed silently and the first visible symptom was the
/// *file* write reporting errno 2 (ENOENT) for a parent that had never been
/// made. swift_tar could therefore write archives it could not extract, while
/// GNU tar read the very same archives without trouble.
///
/// 逐一建立 `path` 及其所有缺失的父層，每次呼叫都用 `\\?\` 前綴的絕對路徑，
/// 因此沒有任何一次呼叫受 MAX_PATH 限制。回傳該目錄事後是否存在。
///
/// Foundation 做不到這件事：Windows 上實測，
/// `createDirectory(atPath:withIntermediateDirectories: true)` 對 503 字元的
/// 目標**無論加不加前綴**都失敗（「檔案名稱無效」）。解壓端卻仍使用它，且包在
/// `try?` 中，於是建不出來的目錄無聲失敗，最先看得見的症狀是**檔案**寫入回報
/// errno 2（ENOENT）——父層根本不存在。swift_tar 因此會寫出自己解不開的封存，
/// 而 GNU tar 讀同一批封存卻毫無問題。
private func winMakeDirectories(_ path: String) -> Bool {
    // winUcrtPath does the resolving, so there is one conversion to keep right. This kept its own
    // copy, which took a UNC path's server for the drive and built `\\?\server\share`; with the
    // root now the drive or `UNC\server\share`, `-x -C \\server\share\dir` works (2026-10-30).
    // 由 winUcrtPath 負責解析，只留一份轉換要維持正確。這裡原本有自己的一份，把 UNC 路徑的 server 當成
    // 磁碟機，組出 `\\?\server\share`；如今根是磁碟機或 `UNC\server\share`，`-x -C \\server\share\dir`
    // 得以運作（2026-10-30）。
    let full = winUcrtPath(path)
    let prefix = full.hasPrefix("\\\\?\\UNC\\") ? "\\\\?\\UNC\\" : "\\\\?\\"
    guard full.hasPrefix(prefix) else {
        return full.withCString(encodedAs: UTF16.self) { _waccess($0, 0) == 0 }
    }
    let comps = full.dropFirst(prefix.count).split(separator: "\\")
    let rootCount = prefix.count > 4 ? 2 : 1   // server + share, or the drive
    guard comps.count >= rootCount else { return false }
    var built = prefix + comps[..<rootCount].joined(separator: "\\")
    for c in comps.dropFirst(rootCount) {
        built += "\\" + c
        // Ignore the return: EEXIST is the common and correct outcome, and the
        // one answer that matters is the _waccess check below.
        // 忽略回傳值：EEXIST 是常見且正確的結果，真正算數的是下方的 _waccess。
        _ = built.withCString(encodedAs: UTF16.self) { _wmkdir($0) }
    }
    return built.withCString(encodedAs: UTF16.self) { _waccess($0, 0) == 0 }
}

/// Write one extracted regular file with the selected backend; returns an
/// error message on failure, nil on success. Called from FileWriterPool
/// workers (distinct paths only, no shared state).
/// 以選定後端寫出一個解壓檔案；失敗回傳錯誤訊息，成功回傳 nil。由
/// FileWriterPool 的 worker 呼叫（路徑各自獨立，無共享狀態）。
private func winWriteFile(dest: String, data: Data, mtime: Int64, mtimeNanos: UInt32 = 0,
                          backend: WriteBackend, restoreMtime: Bool = true) -> String? {
    clearNonRegular(dest)
    switch backend {
    case .foundation:
        // Single-call create+write+close (ONE open), then mtime via
        // setAttributes (second open). Current inline path costs three opens.
        // 一次呼叫完成建檔＋寫入＋關檔（單次開檔），再以 setAttributes 設
        // mtime（第二次開檔）。原 inline 路徑每檔要開三次。
        do {
            try data.write(to: URL(fileURLWithPath: dest), options: [])
        } catch {
            // A read-only destination is replaceable; retry once with the
            // attribute cleared before treating this as a real failure.
            // 唯讀目的地是可取代的；在視為真正失敗之前，清除屬性後重試一次。
            winClearReadOnly(dest)
            do {
                try data.write(to: URL(fileURLWithPath: dest), options: [])
            } catch {
                return createFailureMessage(dest, errnoValue: Int32(errno))
            }
        }
        // Reported, not `try?`: see the .ucrt case below for the measurement.
        // 回報而非 `try?`：實測見下方 .ucrt 分支。
        //
        // SetFileTime via winSetPathMtime, not setAttributes([.modificationDate:]): that
        // one takes a Date, a double that resolves to roughly 238ns at today's epoch
        // values, so every pax `mtime=` fraction was restored as `.000000000`. The second
        // open this costs is the same one setAttributes was already paying.
        // 以 winSetPathMtime（SetFileTime）取代 setAttributes([.modificationDate:])：後者收
        // Date，是 double，在今日的時間值上僅約 238ns 精度，於是每一筆 pax `mtime=` 的小數都
        // 還原成 `.000000000`。這多出的一次開檔，正是 setAttributes 原本就已付出的那一次。
        if restoreMtime {
            if let why = winSetPathMtime(dest, mtime, mtimeNanos) {
                return "cannot restore mtime on '\(dest)' (\(why))"
                     + " / 無法還原 mtime '\(dest)'"
            }
        }
        return nil
    case .ucrt:
        // One CRT open per file; mtime set on the same fd — no extra opens.
        // (_wsopen itself is variadic and unavailable to Swift; _wsopen_s is
        // the fixed-arity form.)
        // 每檔僅一次 CRT 開檔；mtime 直接設在同一 fd 上——零額外開檔。
        // （_wsopen 本身是可變參數，Swift 無法呼叫；_wsopen_s 為固定參數版。）
        var fd: Int32 = -1
        let openIt: () -> Int32 = {
            winUcrtPath(dest).withCString(encodedAs: UTF16.self) { w in
                _wsopen_s(&fd, w, _O_WRONLY | _O_CREAT | _O_TRUNC | _O_BINARY | _O_SEQUENTIAL,
                          _SH_DENYNO, _S_IREAD | _S_IWRITE)
            }
        }
        var openErr = openIt()
        if openErr == EACCES {
            // Found by the round 49 blind test: re-extracting over a tree whose
            // files had been marked read-only stopped at the first such file
            // with errno 13, and every later member was left stale. The POSIX
            // side of this was fixed in 335d20e; this path was missed because
            // the regression test had been grouped behind an mkfifo guard that
            // Windows skips.
            // 由 round 49 盲測發現：重新解出到已被標為唯讀的樹時，會停在第一個
            // 這種檔案並回報 errno 13，其後所有成員維持舊內容。POSIX 端已於
            // 335d20e 修正；此路徑當時被遺漏，因為該回歸測試被歸在 Windows 會
            // 跳過的 mkfifo 守衛之下。
            winClearReadOnly(dest)
            openErr = openIt()
        }
        guard openErr == 0, fd >= 0 else {
            return createFailureMessage(dest, errnoValue: openErr)
        }
        var writeOK = true
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            var off = 0
            while off < raw.count {
                let n = _write(fd, raw.baseAddress! + off, UInt32(min(raw.count - off, 1 << 30)))
                if n <= 0 { writeOK = false; return }
                off += Int(n)
            }
        }
        // The Windows half of 0614a89's [P3]. That commit made posixWriteFile report a
        // failed fchmod/futimens, but posixWriteFile sits inside `#if !os(Windows)`, so
        // this function -- the one Windows actually runs -- kept `_ = _futime64(...)` and
        // `try? setAttributes(...)`, and a failed mtime restore still exited 0 with no
        // message. The reasoning is the one written at posixWriteFile; not repeated here.
        //
        // Unlike on macOS, where 0614a89 could only force the failure, it occurs naturally
        // here. Measured 2026-09-17 with GNU-format archives (base-256 mtime):
        //   mtime in year 3237   _futime64 rejects anything past 3000-12-31 (EINVAL);
        //                        the file kept its extraction time, rc=0, no output.
        //                        The foundation backend restored it correctly.
        //   mtime in year 33658  past SetFileTime's range as well: both backends kept
        //                        the extraction time, rc=0, no output.
        // Both rows are the record as taken, not current behaviour: this backend moved off
        // _futime64 two days later (see below), so 3237 now succeeds and only 33658 fails.
        // The reporting is what the rows argued for, and it is what remains.
        //
        // 0614a89 [P3] 的 Windows 那一半。該 commit 讓 posixWriteFile 回報 fchmod／futimens
        // 失敗，但 posixWriteFile 位於 `#if !os(Windows)` 之內，於是本函式——Windows 實際
        // 執行的那一個——仍是 `_ = _futime64(...)` 與 `try? setAttributes(...)`，mtime 還原
        // 失敗照樣以 0 結束且無任何訊息。理由見 posixWriteFile，不在此重述。
        //
        // 與 macOS 不同（0614a89 在那裡只能強制觸發），此處會自然發生。2026-09-17 以 GNU
        // 格式封存（base-256 mtime）實測：
        //   mtime 在 3237 年    _futime64 拒絕 3000-12-31 之後的時間（EINVAL）；檔案留著
        //                       解壓當下的時間，rc=0，無輸出。foundation 後端則正確還原。
        //   mtime 在 33658 年   亦超出 SetFileTime 的範圍：兩個後端都留著解壓當下的時間，
        //                       rc=0，無輸出。
        // 以上兩列是當時的記錄，不是現行行為：本後端兩天後改用 SetFileTime（見下方），故 3237
        // 年現在會成功，只有 33658 年仍失敗。那兩列論證的是「要回報」，而回報保留至今。
        //
        // SetFileTime on this descriptor's handle, not _futime64.
        //
        // _futime64 refuses anything past 3000-12-31 with EINVAL, which is a limit of the
        // CRT and of nothing else here: NTFS stores to year 30828, bsdtar 3.8.8 restores a
        // 3237 date on the same volume, and so do this extractor's other three time paths,
        // which all go through SetFileTime already -- directories and symlinks via
        // winSetLinkMtime, and the .foundation backend via setAttributes. Only the default
        // backend disagreed, and only about dates the writer could not produce until the
        // truncation above it was fixed, which is why it stayed hidden.
        //
        // _get_osfhandle converts the descriptor, it does not open anything, so the one
        // open per file that this backend exists for is unchanged. The handle comes from
        // _O_WRONLY, whose GENERIC_WRITE includes FILE_WRITE_ATTRIBUTES.
        //
        // Both access and write times are set, matching what _futime64 did with
        // __utimbuf64(actime:modtime:); winSetLinkMtime sets only the write time, and that
        // difference is kept rather than quietly aligned.
        //
        // 對本 fd 的 handle 呼叫 SetFileTime，不用 _futime64。
        //
        // _futime64 以 EINVAL 拒絕 3000-12-31 之後的一切，而那是 CRT 的限制，此處無他：NTFS
        // 存得到 30828 年，bsdtar 3.8.8 在同一個磁碟區上還原得了 3237 年的日期，本解壓端另外
        // 三條時間路徑也都做得到——它們本來就走 SetFileTime：目錄與 symlink 經 winSetLinkMtime，
        // .foundation 後端經 setAttributes。只有預設後端不一致，而且只在「寫入端截斷修好之前
        // 根本產生不出來」的日期上不一致，所以它一直沒被看見。
        //
        // _get_osfhandle 只是轉換 fd，不會開啟任何東西，故本後端賴以存在的「每檔一次開檔」
        // 不變。handle 來自 _O_WRONLY，其 GENERIC_WRITE 已含 FILE_WRITE_ATTRIBUTES。
        //
        // 存取時間與寫入時間都設定，與 _futime64 搭配 __utimbuf64(actime:modtime:) 的行為一致；
        // winSetLinkMtime 只設寫入時間，該差異予以保留，不順手對齊。
        var mtimeFailure: String? = nil
        if writeOK && restoreMtime {
            if var ft = winFileTime(mtime, mtimeNanos) {
                let handle = HANDLE(bitPattern: _get_osfhandle(fd))
                if handle == nil || handle == INVALID_HANDLE_VALUE {
                    mtimeFailure = "no handle for descriptor"
                } else if !SetFileTime(handle, nil, &ft, &ft) {
                    mtimeFailure = "GetLastError \(GetLastError())"
                }
            } else {
                mtimeFailure = "out of range: \(mtime)"
            }
        }
        _ = _close(fd)
        guard writeOK else { return "write failed for '\(dest)' / 寫入失敗 '\(dest)'" }
        if let why = mtimeFailure {
            return "cannot restore mtime on '\(dest)' (\(why))"
                 + " / 無法還原 mtime '\(dest)'"
        }
        return nil
    }
}

#endif // os(Windows)

/// Remove whatever sits at `dest` unless it is a regular file, before a member
/// is written there. Opening a FIFO for writing blocks until a reader appears,
/// so extracting a regular member over an existing pipe hangs forever rather
/// than failing: measured at rc=124 under a 10 s timeout, where GNU tar --
/// which unlinks first -- finished in 110 ms. A pre-existing pipe is enough to
/// trigger it; the archive does not have to be hostile. The same unlink closes
/// a second hole, because a symlink at the *final* component would otherwise
/// be followed by `open` and the member written through it to the target.
/// Directories are left alone: `unlink` refuses them, and an error there is
/// the correct outcome. lstat, never stat -- stat would resolve the symlink
/// this exists to catch. Defined outside the platform conditional because the
/// inline streaming path that calls it is shared; the body is a no-op on
/// Windows, which has no FIFOs.
///
/// 在寫入成員之前，移除 `dest` 上任何非一般檔案的東西。對 FIFO 開啟寫入會阻塞
/// 到有讀者出現，因此在既有管線上解出一般成員不會失敗、而是永久卡住：實測在
/// 10 秒 timeout 下 rc=124，而先 unlink 的 GNU tar 只花 110 ms。觸發它只需要
/// 一個既存的管線，封存本身不必有惡意。同一個 unlink 也堵住第二個洞——否則
/// 位於**最後一段**的 symlink 會被 open 跟隨，成員就穿透寫到目標去。目錄不動：
/// unlink 本來就拒絕目錄，在那裡報錯才是對的結果。用 lstat 而非 stat——stat 會
/// 解析掉這裡正要抓的那個 symlink。定義在平台條件之外，因為呼叫它的 inline 串流
/// 路徑是共用的；在沒有 FIFO 的 Windows 上其內容為空操作。
private func clearNonRegular(_ dest: String) {
#if os(Windows)
    // Windows has no FIFOs, but it does have symlinks, and `_wsopen_s` follows
    // one at the final component exactly as `open` does: found by the test
    // backing the README's "a symlink is removed, not followed" row, which
    // passed on Linux and failed here -- the link's target received the
    // member's bytes while the destination kept a harmless-looking link. A
    // symlink already sitting at the destination is enough; the archive does
    // not have to carry one. A directory symlink needs RemoveDirectoryW, since
    // DeleteFileW refuses it.
    // Windows 沒有 FIFO，但有 symlink，而 `_wsopen_s` 對最後一段的 symlink 會如同
    // `open` 一樣跟隨：由撐住 README「symlink 會被移除而非跟隨」那一列的測試發現，
    // 該測試在 Linux 通過、在此失敗——連結目標收到了成員的內容，而目的地留下一個
    // 看似無害的連結。目的地上已存在的 symlink 就足以觸發，封存不必自帶。目錄
    // symlink 需用 RemoveDirectoryW，因為 DeleteFileW 拒絕它。
    let wide = Array(winUcrtPath(dest).utf16) + [0]
    let attrs = wide.withUnsafeBufferPointer { GetFileAttributesW($0.baseAddress!) }
    guard attrs != INVALID_FILE_ATTRIBUTES,
          attrs & UInt32(FILE_ATTRIBUTE_REPARSE_POINT) != 0 else { return }
    if attrs & UInt32(FILE_ATTRIBUTE_DIRECTORY) != 0 {
        _ = wide.withUnsafeBufferPointer { RemoveDirectoryW($0.baseAddress!) }
    } else {
        _ = wide.withUnsafeBufferPointer { DeleteFileW($0.baseAddress!) }
    }
#else
    var st = stat()
    guard dest.withCString({ lstat($0, &st) }) == 0 else { return }
    if st.st_mode & S_IFMT != S_IFREG { _ = dest.withCString { unlink($0) } }
#endif
}

/// Make sure a directory exists at `path`, removing a non-directory that stands
/// in its way. A project whose `config` file becomes a `config/` directory is an
/// ordinary event, and the archive says plainly which one it holds. Both
/// reference tars replace the file: measured on the same archive, `bsdtar` and
/// GNU `tar` both end 0 with `config` a directory, while this tool ended 1 with
/// the member unwritten and reported `errno 2` -- ENOENT, which names neither
/// the path that was occupied nor the fact that something occupied it.
///
/// Refusing was not a policy, it was an omission: extraction already replaces a
/// read-only file, a FIFO and a symlink at a destination (see `clearNonRegular`),
/// so singling out "a file where a directory is wanted" was the inconsistency.
/// Nothing new is exposed -- only names the archive itself claims, inside the
/// destination, are touched.
///
/// The existence check comes first because it is the common case and costs one
/// stat; the component walk runs only when creation has already failed, so an
/// ordinary extraction never pays for it.
///
/// 確保 `path` 處存在一個目錄，並移除擋在路上的非目錄。一個專案的 `config` 檔案演變成
/// `config/` 目錄是尋常事件，而封存本身已明白指出它持有的是哪一種。兩個參照實作都會
/// 取代該檔案：以同一份封存實測，`bsdtar` 與 GNU `tar` 皆以 0 結束且 `config` 成為
/// 目錄，而本工具以 1 結束、成員未寫入，並回報 `errno 2`——ENOENT，既沒指出被占用的
/// 路徑，也沒說明有東西占用了它。
///
/// 拒絕並非政策，而是遺漏：解出時本就會取代目的地上的唯讀檔案、FIFO 與 symlink（見
/// `clearNonRegular`），因此單獨把「該是目錄之處卻是檔案」挑出來拒絕，才是不一致之處。
/// 這不會擴大任何暴露面——被動到的只有封存自己聲稱的名稱，且都在目的地之內。
///
/// 先做存在性檢查，因為那是常見情形且只花一次 stat；逐段走訪僅在建立已經失敗時才執行，
/// 故尋常的解出永遠不必為它付出代價。
private func ensureDirectory(_ path: String, below root: String = "") -> Bool {
    let fm = FileManager.default
    // Never clear the destination root itself. Everything this function removes
    // is a name the archive claims; the root is a name the user typed, and
    // deleting it would turn a mistyped `-C notes.txt` into data loss. The
    // caller checks that case up front too -- this is the second line, kept
    // because the first one lives far away from here.
    // 絕不清除目的地根目錄本身。本函式所移除的一切，都是封存自己聲稱的名稱；根目錄
    // 則是使用者鍵入的名稱，刪掉它會讓打錯的 `-C notes.txt` 變成資料遺失。呼叫端亦
    // 已在前方檢查該情形——此處是第二道防線，之所以保留，是因為第一道離這裡很遠。
    let isRoot = !root.isEmpty && path == root
    var isDir: ObjCBool = false
    if fm.fileExists(atPath: path, isDirectory: &isDir) {
        if isDir.boolValue { return true }
        if isRoot { return false }
        winClearReadOnly(path)
        try? fm.removeItem(atPath: path)
    }
    if makeDirectories(path) { return true }

    // An interior component is a non-directory, not the last one. Clear each
    // blocker along the way and try once more.
    // 擋路的是中間某一段而非最後一段。逐段清掉阻礙後再試一次。
    // Only components strictly below `root` are the archive's to clear. The walk starts at
    // the first component of the whole path, so `-C thesis.docx/restore` reached
    // `thesis.docx` -- a file the user owns, above the root -- and deleted it, exit 0
    // (2026-10-31 review H3). The isRoot guard above covers the root itself, not its parents.
    // 只有嚴格位於 `root` 之下的段落才歸封存清理。走訪從整條路徑的第一段開始，於是
    // `-C thesis.docx/restore` 走到 `thesis.docx`——使用者的檔案，位於根目錄之上——並把它刪掉、
    // 以 0 結束（2026-10-31 審查 H3）。上方的 isRoot 守門只涵蓋根目錄本身，不涵蓋它的上層。
    // The prefix starts as nil, not "": with "" an absolute path's leading empty component
    // was dropped, so `/tmp/out/cfg` was walked as `tmp`, `tmp/out`, ... relative to the
    // working directory.
    // prefix 從 nil 而非 "" 開始：用 "" 時絕對路徑開頭的空段會被丟掉，於是 `/tmp/out/cfg` 被當成
    // 相對於工作目錄的 `tmp`、`tmp/out`……來走訪。
    let below = root.isEmpty ? "" : root + "/"
    var prefix: String? = nil
    for comp in path.split(separator: "/", omittingEmptySubsequences: false) {
        let next = prefix.map { $0 + "/" + comp } ?? String(comp)
        prefix = next
        if next.isEmpty { continue }
        if !below.isEmpty && !next.hasPrefix(below) { continue }
        var interior: ObjCBool = false
        if fm.fileExists(atPath: next, isDirectory: &interior), !interior.boolValue {
            winClearReadOnly(next)
            try? fm.removeItem(atPath: next)
        }
    }
    return makeDirectories(path)
}

/// Explain why a member could not be written at `dest`. The errno alone
/// misleads when a directory occupies the name: Windows reports EACCES (13) and
/// POSIX EISDIR, and neither number says "something is already there, and it is
/// a directory". Refusing is correct and unanimous -- measured on one archive,
/// bsdtar says `Can't remove already-existing dir: Directory not empty` and GNU
/// tar says `Cannot open: File exists`, both preserving the directory's contents
/// exactly as this tool does -- so the behaviour was never the problem. Only the
/// message was, and it was the least informative of the three.
///
/// This is the third message of the same shape found in one blind-test run: an
/// RGB1 field reported as "invalid" without saying which rule, a blocked parent
/// directory reported as errno 2, and this. A number that names a symptom is
/// worse than no number, because it sends the reader to look at permissions.
///
/// 說明成員為何無法寫到 `dest`。當該名稱被一個目錄占用時，單看 errno 會誤導：Windows
/// 回報 EACCES（13）、POSIX 回報 EISDIR，兩個數字都沒說出「那裡已經有東西，而且是個
/// 目錄」。拒絕本身是正確且三方一致的——以同一份封存實測，bsdtar 說
/// `Can't remove already-existing dir: Directory not empty`、GNU tar 說
/// `Cannot open: File exists`，且都與本工具一樣完整保留該目錄的內容——所以問題從來不在
/// 行為，只在訊息，而它是三者中最不具資訊量的一個。
///
/// 這是同一次盲測中找到的第三則同形狀訊息：RGB1 欄位僅回報「invalid」而不說違反哪條規則、
/// 被擋住的父目錄回報 errno 2，以及本則。一個只點出症狀的數字比沒有數字更糟，因為它會把
/// 讀者引去查權限。
private func createFailureMessage(_ dest: String, errnoValue: Int32) -> String {
    var isDir: ObjCBool = false
    if FileManager.default.fileExists(atPath: dest, isDirectory: &isDir), isDir.boolValue {
        return "cannot write '\(dest)': a directory is already there and this archive "
             + "holds a file of that name; remove the directory if you meant to replace it / "
             + "無法寫入 '\(dest)'：該處已是一個目錄，而本封存持有同名的檔案；"
             + "若確實要取代，請先移除該目錄"
    }
    return "cannot create '\(dest)' (errno \(errnoValue)) / 無法建立 '\(dest)'"
}

/// The platform's "create with intermediates", as one name.
/// 平台各自的「連同中間層一起建立」，收攏為單一名稱。
private func makeDirectories(_ path: String) -> Bool {
#if os(Windows)
    return winMakeDirectories(path)
#else
    return (try? FileManager.default.createDirectory(
        atPath: path, withIntermediateDirectories: true)) != nil
#endif
}

/// Clear the read-only attribute on `dest` so an existing file there can be
/// replaced. Write permission on a file is not needed to replace it -- only on
/// its directory -- but Windows enforces the attribute on open *and* on delete,
/// so the POSIX answer of unlinking first does not work here: that is exactly
/// why bsdtar reports "Can't unlink already-existing object: Permission denied"
/// and leaves the member unwritten. Clearing the attribute is the Windows
/// analogue of that unlink. Called only after a failed open, never before.
/// Outside the platform conditional for the same reason as `clearNonRegular`:
/// the shared inline streaming path calls it, and the body is empty elsewhere.
///
/// 清除 `dest` 的唯讀屬性，使該處既有檔案可被取代。取代一個檔案不需要對該檔有
/// 寫入權——只需要對其目錄有——但 Windows 在開檔**與刪除**兩處都會強制該屬性，
/// 因此 POSIX 那套「先 unlink」在此行不通：這正是 bsdtar 回報
/// "Can't unlink already-existing object: Permission denied" 並讓該成員未被寫入的
/// 原因。清除屬性即為該 unlink 在 Windows 上的對應作法。僅在開檔失敗後呼叫，
/// 絕不預先呼叫。置於平台條件之外的理由與 `clearNonRegular` 相同：共用的 inline
/// 串流路徑會呼叫它，而在其他平台其內容為空。
private func winClearReadOnly(_ dest: String) {
#if os(Windows)
    _ = winUcrtPath(dest).withCString(encodedAs: UTF16.self) { w in
        _wchmod(w, _S_IREAD | _S_IWRITE)
    }
#endif
}

#if !os(Windows)
/// 解出時要套用的 mode：預設原樣，`--no-same-permissions` 時套用行程 umask。檔案（池內與
/// 大於 4 MiB 的 inline 路徑）、目錄與 FIFO 都經過這裡；0.1.4 只有池內的檔案經過，其餘
/// 三者一律原樣還原。（2026-10-31 審查 M8）
/// The mode extraction applies: verbatim by default, masked by the process umask
/// under `--no-same-permissions`. Files (pooled and the inline path above 4 MiB),
/// directories and FIFOs all come through here; in 0.1.4 only pooled files did,
/// and the other three kept the archive's mode. (2026-10-31 review M8)
private func extractedMode(_ mode: UInt32) -> mode_t {
    guard !tarRestorePermissions else { return mode_t(mode & 0o7777) }
    // umask(2) 沒有唯讀形式，設定後再設回。/ umask(2) has no read-only form; set it and set it back.
    let current = umask(0)
    umask(current)
    // setuid／setgid／sticky 也一併去掉，與 GNU tar、bsdtar 相同：0.1.4 在 umask 027 下把 4755
    // 解成 -rwsr-x---，它們給 -rwxr-x---。（2026-10-31，比較文件發現，N3）
    // setuid/setgid/sticky go too, as in GNU tar and bsdtar: at umask 027 0.1.4 made 4755
    // -rwsr-x---, where they give -rwxr-x---. (2026-10-31, found by the comparison document, N3)
    return mode_t(mode & 0o777) & ~current
}

/// Set a path's atime and mtime to `seconds.nanos` without following a final symlink,
/// as posixWriteFile's futimens already does for pool-written files. Used where extraction
/// had called FileManager.setAttributes, whose Date is a double and cannot hold a pax
/// mtime's nanoseconds exactly (about 238 ns resolution at today's epoch values). Returns
/// false for an out-of-range value or a failed call; callers keep their existing policy of
/// skipping rather than reporting, which is what `try? setAttributes` did.
/// 將路徑的 atime 與 mtime 設為 `seconds.nanos`，不跟隨最後一層 symlink——與 posixWriteFile
/// 對寫入池檔案所用的 futimens 相同。用於解壓時原本呼叫 FileManager.setAttributes 的地方：
/// 它的 Date 是 double，無法精確容納 pax mtime 的奈秒（以今日的時間值約只有 238 ns 精度）。
/// 值超出範圍或呼叫失敗時回傳 false；呼叫端維持原本「略過而不回報」的政策，與
/// `try? setAttributes` 相同。
@discardableResult
private func posixSetTimes(_ path: String, _ seconds: Int64, _ nanos: UInt32) -> Bool {
    guard let t = restorableTime(seconds) else { return false }
    var ts = [timespec(tv_sec: t, tv_nsec: Int(nanos)),
              timespec(tv_sec: t, tv_nsec: Int(nanos))]
    return utimensat(AT_FDCWD, path, &ts, AT_SYMLINK_NOFOLLOW) == 0
}

/// Write one extracted regular file on POSIX; returns an error message on
/// failure, nil on success. Called from FileWriterPool workers (distinct
/// paths only, no shared state).
///
/// ONE open per file, against three on the inline path this replaces
/// (`createFile`, then `FileHandle(forWritingAtPath:)`, then `setAttributes`).
///
/// `fchmod`/`futimens` act on the already-open descriptor rather than the
/// path. That is not only cheaper -- it is also the correct choice here,
/// because a path-based `chmod` after the fact would race with any other
/// worker that has since replaced the file at that name. The mode must be
/// applied explicitly rather than relying on `open`'s mode argument: that one
/// is masked by umask and only honoured on creation, so an archive member
/// marked 0755 would come out 0755 & ~umask, and would not be corrected at
/// all when overwriting an existing file.
///
/// 在 POSIX 上寫出一個解壓檔案；失敗回傳錯誤訊息，成功回傳 nil。由
/// FileWriterPool 的 worker 呼叫（路徑各自獨立，無共享狀態）。
/// 每檔僅一次開檔，取代原 inline 路徑的三次（createFile、FileHandle、
/// setAttributes）。fchmod/futimens 作用於已開啟的 fd 而非路徑：這不只較便宜，
/// 在此更是正確的選擇——事後以路徑 chmod 會與「其間已把同名檔案換掉」的其他
/// worker 競態。權限必須明確套用而不能依賴 open 的 mode 參數：後者受 umask
/// 遮罩且僅在建立時生效，因此標記為 0755 的成員會變成 0755 & ~umask，覆蓋既有
/// 檔案時更完全不會被修正。
private func posixWriteFile(dest: String, data: Data, mtime: Int64, mtimeNanos: UInt32 = 0,
                            mode: UInt32, restoreMtime: Bool) -> String? {
    // Apply the umask when permissions are not being restored. Both the open()
    // and the fchmod() below have to use the same value: open() alone would be
    // undone by the fchmod, and fchmod alone would leave a window in which the
    // file exists with the archive's mode -- briefly world-writable for an
    // archive that contains such a member.
    //
    // umask(2) has no read-only form, so the value is read by setting it and
    // setting it back. That is the standard idiom and not a race worth guarding
    // here: extraction is the only thing running in this process.
    //
    // 不還原權限時套用 umask。下方的 open() 與 fchmod() 必須使用同一個值：只改 open()
    // 會被 fchmod 蓋回去，而只改 fchmod 則會留下一段「檔案已存在且帶著封存中 mode」的
    // 空窗——若封存內含全域可寫的成員，那一瞬間它就是全域可寫的。
    //
    // umask(2) 沒有唯讀形式，因此以「設定後再設回」讀取其值。那是標準慣用法，此處不值得
    // 為它加防護：本行程中除了解壓沒有別的東西在跑。
    let effectiveMode = UInt32(extractedMode(mode))
    clearNonRegular(dest)
    var fd = dest.withCString { open($0, O_WRONLY | O_CREAT | O_TRUNC, mode_t(effectiveMode)) }
    if fd < 0 && (errno == EACCES || errno == EPERM) {
        // The destination exists but its mode forbids writing. Write permission
        // on a file is not needed to replace it -- only on the directory -- so
        // unlink and create anew, which is what GNU tar does. Found against the
        // claw-code corpus: git stores loose objects 0444, so re-extracting any
        // tree containing a .git aborted on the first such object with errno 13
        // while GNU tar completed. Only after a failed open, never before: the
        // unconditional unlink would break a hard-linked member for no reason.
        //
        // 目的地存在但其權限不允許寫入。取代一個檔案不需要對該檔有寫入權——只需要
        // 對其目錄有——所以 unlink 後重建，這也是 GNU tar 的作法。以 claw-code
        // 語料發現：git 的鬆散物件為 0444，因此重新解出任何含 .git 的樹都會在第一個
        // 這種物件上以 errno 13 中止，而 GNU tar 能完成。僅在 open 失敗後才做，
        // 絕不預先做：無條件 unlink 會平白拆掉硬連結成員。
        _ = dest.withCString { unlink($0) }
        fd = dest.withCString { open($0, O_WRONLY | O_CREAT | O_TRUNC, mode_t(mode)) }
    }
    guard fd >= 0 else {
        return createFailureMessage(dest, errnoValue: errno)
    }
    defer { close(fd) }

    var writeOK = true
    data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
        guard let base = raw.baseAddress else { return }
        var off = 0
        while off < raw.count {
            // write(2) may return a short count on a signal or a full pipe
            // buffer; looping is required, not defensive.
            // write(2) 可能因訊號或緩衝已滿而寫入不足，必須迴圈，這不是防禦性寫法。
            let n = write(fd, base + off, raw.count - off)
            if n <= 0 {
                if errno == EINTR { continue }
                writeOK = false
                return
            }
            off += n
        }
    }
    guard writeOK else { return "write failed for '\(dest)' / 寫入失敗 '\(dest)'" }

    // These two were `_ =`. Discarding them meant a file whose permissions or mtime
    // could not be restored was reported as extracted successfully -- the exit status
    // said 0 and nothing named the file.
    //
    // That matters here more than it would elsewhere, because this tool restores the
    // archive's mode unconditionally (see restorePermissions above: the behaviour is
    // GNU tar with `-p` always on). A silent fchmod failure is that documented promise
    // quietly not being kept.
    //
    // The tradeoff, stated rather than hidden: extraction onto a filesystem that does
    // not implement chmod or utimes now fails where it used to succeed with the wrong
    // attributes. That is the intended direction -- the alternative is a success that
    // is not one -- and `--no-same-permissions` remains for callers who do not want
    // the archive's modes applied at all.
    //
    // 這兩處原本是 `_ =`。丟棄回傳值的後果是：一個權限或 mtime 還原失敗的檔案，會被回報
    // 為解出成功——離開碼是 0，而且沒有任何訊息指出是哪個檔案。
    //
    // 這件事在此處比在別處更要緊，因為本工具是**無條件**還原封存中的 mode（見上方
    // restorePermissions：行為等同 GNU tar 恆常帶著 `-p`）。一個無聲的 fchmod 失敗，
    // 就是那個明載的承諾被靜默地不履行。
    //
    // 取捨寫出來而不是藏起來：解壓到不實作 chmod 或 utimes 的檔案系統時，現在會失敗，
    // 而先前會「帶著錯誤的屬性成功」。這是刻意選的方向——另一邊是一個名不副實的成功
    // ——且不想套用封存 mode 的呼叫端仍有 `--no-same-permissions` 可用。
    if fchmod(fd, mode_t(effectiveMode)) != 0 {
        return "cannot restore permissions on '\(dest)' (errno \(errno))"
             + " / 無法還原權限 '\(dest)'"
    }
    if restoreMtime {
        // mtimeOutOfRange. `time_t(mtime)` used to trap here for any value past
        // Int64.max, and the archive decides that value: a base-256 header field can
        // hold one, and since 2026-09-17 so can a pax `mtime` record. Measured on WSL
        // with a field of 0x80 followed by eleven 0xff bytes: rc=132, "Illegal
        // instruction", the whole extraction gone. GNU tar reports "Archive base-256
        // value is out of time_t range" and carries on. `exactly:` turns the trap into
        // this member's error, reported like any other failed restore.
        // The same conversion is guarded in winWriteFile and at the symlink restore.
        //
        // mtimeOutOfRange。`time_t(mtime)` 過去會在此對任何超過 Int64.max 的值 trap，而那個
        // 值由封存決定：base-256 標頭欄位裝得下，自 2026-09-17 起 pax 的 `mtime` 記錄也
        // 裝得下。於 WSL 以 0x80 後接十一個 0xff 的欄位實測：rc=132、「Illegal instruction」，
        // 整次解壓就此中斷。GNU tar 回報「Archive base-256 value is out of time_t range」
        // 並繼續。`exactly:` 把 trap 變成該成員的錯誤，與其他還原失敗一樣回報。
        // winWriteFile 與 symlink 還原處的同一個轉型亦已加上防護。
        guard let t = restorableTime(mtime) else {
            return "cannot restore mtime on '\(dest)' (out of range: \(mtime))"
                 + " / 無法還原 mtime '\(dest)'"
        }
        var ts = [timespec(tv_sec: t, tv_nsec: Int(mtimeNanos)),
                  timespec(tv_sec: t, tv_nsec: Int(mtimeNanos))]
        if futimens(fd, &ts) != 0 {
            return "cannot restore mtime on '\(dest)' (errno \(errno))"
                 + " / 無法還原 mtime '\(dest)'"
        }
    }
    return nil
}
#endif // !os(Windows)

/// Extraction writer pool. The per-file cost it overlaps is fixed latency, so
/// N files in flight overlap it nearly linearly. Same idiom as
/// ParallelChunkSink: concurrent queue + group + semaphore backpressure +
/// locked first-failure. The semaphore also bounds memory: inflight ×
/// smallFileMax.
///
/// On Windows that fixed cost is ~2ms of kernel/filter-driver latency
/// (OPTIMIZATION.md R43-Win §4). On macOS/Linux it is smaller but the shape is
/// the same: extraction of many small files is syscall-bound, not CPU-bound --
/// measured at sys 1390ms against user 280ms, with CPU/wall pinned at 1.01
/// before this pool existed on POSIX. See verifications/extract_write_path.zsh.
///
/// 解壓寫入池。它重疊掉的是「每檔固定延遲」，故 N 檔並行可近乎線性重疊。與
/// ParallelChunkSink 同一 idiom：concurrent queue + group + semaphore 反壓
/// + 鎖保護 first-failure。semaphore 同時就是記憶體上限：inflight × 小檔上限。
/// Windows 上該固定成本約 2ms（kernel/filter driver 延遲）。macOS/Linux 上較小，
/// 但形狀相同：大量小檔的解壓是 syscall-bound 而非 CPU-bound——實測 sys 1390ms
/// 對 user 280ms，且在 POSIX 尚無此池之前 CPU/wall 固定為 1.01。
/// 見 verifications/extract_write_path.zsh。
final class FileWriterPool {
    static let smallFileMax = 4 << 20        // ≤4 MiB buffered / 小檔緩衝上限

    private let backend: WriteBackend
    private let restoreMtime: Bool
    private let sem: DispatchSemaphore
    private let queue = DispatchQueue(label: "swifttar.extract", qos: .userInitiated,
                                      attributes: .concurrent)
    private let group = DispatchGroup()

    // State 由 class + NSLock + @unchecked Sendable 改為 struct + Mutex。前者要讀者
    // 自行相信「每一處存取都取了那把鎖」，而 @unchecked 正是把那份相信寫進型別；Mutex
    // 使「不取鎖就拿不到值」成為型別本身的規則。
    // State moves from class + NSLock + @unchecked Sendable to struct + Mutex. The former
    // asked the reader to believe every access took that lock, and @unchecked wrote that
    // belief into the type; Mutex makes "no lock, no value" the rule.
    // Mutex 是 ~Copyable，無法被複製進閉包的捕獲清單，故以一個 Sendable 的 box
    // class 持有它——class 參考可複製，而其唯一儲存屬性 Mutex 本身即為 Sendable，
    // 因此該 box 的 Sendable 是編譯器驗證的結果，不是宣稱。
    // Mutex is ~Copyable and cannot be copied into a capture list, so a Sendable box
    // class holds it: a class reference copies, and its one stored property is itself
    // Sendable, so the box's conformance is checked rather than asserted.
    private final class Shared: Sendable { let m = Mutex<String?>(nil) }
    private let shared = Shared()

    init(backend: WriteBackend, inflight: Int, restoreMtime: Bool = true) {
        self.backend = backend
        self.restoreMtime = restoreMtime
        // `inflight`, not `max(2, inflight)`. `-n` is already clamped to at least 1
        // where it is parsed, so the floor here only ever raised 1 to 2 -- which made
        // `-n 1` run two tasks concurrently, the one thing `-n 1` is asked for.
        //
        // Lowering it cannot deadlock: each task does exactly one `sem.wait()`, and
        // the same task signals once on completion. No task holds two slots, and the
        // workers never call back into the producer, so a value of 1 serialises rather
        // than blocking.
        //
        // 用 `inflight` 而非 `max(2, inflight)`。`-n` 在解析處已夾限為至少 1，故此處的
        // 下限唯一的作用就是把 1 抬成 2——而那使 `-n 1` 併發跑兩個任務，正是 `-n 1` 唯一
        // 被要求別做的事。
        //
        // 調降不會死結：每個任務只做一次 `sem.wait()`，並由同一個任務在完成時 signal
        // 一次；沒有任務同時持有兩個名額，工作者也不會回頭呼叫生產者。值為 1 的結果是
        // 序列化，不是卡住。
        self.sem = DispatchSemaphore(value: inflight)
    }

    var failure: String? { shared.m.withLock { $0 } }

    /// `mode` is ignored on Windows, which has no POSIX permission bits.
    /// `mode` 在 Windows 上被忽略：該平台沒有 POSIX 權限位元。
    func submit(dest: String, data: Data, mtime: Int64, mtimeNanos: UInt32 = 0, mode: UInt32) {
        sem.wait()                            // backpressure / 反壓
        group.enter()
        let restoreMtime = self.restoreMtime
        // 捕獲所需成員而非 [self]，理由同 ParallelChunkSink。
        // Capture the members used rather than [self], as in ParallelChunkSink.
        //
        // `backend` 只宣告一次。此處原本在上方多了一個 `#if os(Windows)` 的
        // `let backend = self.backend`，而下方那一行是無條件的——兩者在 Windows 上
        // 同時成立，於是只有 Windows 會以 `invalid redeclaration of 'backend'` 失敗，
        // 而 POSIX 三個節點完全正常。這類「只在一個平台成立」的重複，最容易在別處
        // 綠燈時活下來。
        //
        // `backend` is declared once. There used to be a `#if os(Windows)`
        // `let backend = self.backend` above this, with the unconditional one
        // below still in place -- both hold on Windows, so only Windows failed,
        // with `invalid redeclaration of 'backend'`, while the three POSIX nodes
        // built fine. A duplicate that is live on exactly one platform is the
        // kind that survives while everything else is green.
        let shared = self.shared
        let sem = self.sem
        let group = self.group
        let backend = self.backend
        queue.async {
#if os(Windows)
            let err = winWriteFile(dest: dest, data: data, mtime: mtime, mtimeNanos: mtimeNanos,
                                   backend: backend, restoreMtime: restoreMtime)
#else
            let err = posixWriteFile(dest: dest, data: data, mtime: mtime, mtimeNanos: mtimeNanos,
                                     mode: mode, restoreMtime: restoreMtime)
#endif
            if let err = err {
                shared.m.withLock { $0 = $0 ?? err }
            }
            sem.signal()
            group.leave()
        }
    }

    /// Barrier: wait until every queued write has completed.
    /// 屏障：等待所有已排入的寫入完成。
    func drain() { group.wait() }
}

/// Extraction write backend, selected by -write_foundation / -write_ucrt.
/// Only affects Windows extraction; other platforms keep the POSIX path.
/// 解壓寫檔後端，由 -write_foundation / -write_ucrt 選擇。僅影響 Windows
/// 解壓；其他平台維持 POSIX 路徑。
enum WriteBackend {
    case foundation   // Data.write + setAttributes（每檔 2 次開檔 / 2 opens per file）
    case ucrt         // _wsopen_s + _write + _futime64 + _close（每檔 1 次開檔 / 1 open per file）
}

// =================================================================
// MARK: - Tar writer (ustar + pax) / Tar 寫入端（ustar + pax）
// =================================================================

/// Reads the next small files of a `-c` walk in the background, so opening and reading them
/// overlaps with writing the ones before. M6-Multissh measured `-c` without a codec at one
/// core -- user + sys equal to wall time -- because the walk opened and read each file in
/// turn; on a tree of many small files that, not the pipe, set multissh's ceiling.
///
/// The archive does not change. TarWriter still decides every header and the order; this only
/// changes where a regular file's bytes come from. Its stack mirrors the walk: a directory's
/// children are pushed when the directory is entered, so the top is always the next path
/// `add` will reach, and `claim` pops it there. Only files up to `fileMax` are read ahead.
/// Anything not ready, too large, or of a different size from the writer's own stat is read
/// in place as before.
///
/// Reads start only within the top `window` stack positions -- the next paths in walk order
/// -- and the limits are separate: `maxInFlight` reads at once, and `byteBudget` for bytes
/// held plus a fileMax reservation per read in flight. The first version had one limit,
/// `window` started items, and on a 24,131-file tree it barely helped (451 -> 473 MB/s):
/// entering a directory left the parent's later files holding every slot for the whole
/// subtree, and directories held slots too, so 192 of 358 main-thread samples were still
/// in the synchronous open-and-read. At the budget, nothing new starts and the walk reads
/// in place; it never waits for a read that has not started, so it cannot deadlock.
///
/// 在背景讀取 `-c` 走訪中接下來的小檔，使開檔與讀檔和寫出前面的檔案重疊。M6-Multissh 量到
/// 不帶 codec 的 `-c` 只用一個核心——user + sys 等於實際耗時——因為走訪時逐一開檔、讀檔；在
/// 大量小檔的樹上，決定 multissh 上限的是它，而不是管線。
///
/// 封存內容不變。標頭與順序仍全由 TarWriter 決定，這裡只改變一般檔案的位元組從哪裡來。堆疊
/// 與走訪同步：進入一個目錄時把它的子項目推入，所以堆疊頂端永遠是 `add` 下一個會到達的路徑，
/// 由 `claim` 在那裡取出。只預讀不超過 `fileMax` 的檔案。尚未讀好、太大、或大小與寫入端自己
/// stat 的結果不同者，一律照舊就地讀取。
///
/// 只在堆疊頂端 `window` 個位置內開始讀取——也就是走訪順序中接下來的路徑——而且限制分開：
/// 同時最多 `maxInFlight` 個讀取，以及 `byteBudget`（已持有的位元組，加上每個進行中讀取預留
/// 的 fileMax）。第一版只有一個限制：已開始的項目數 `window`。在 24,131 個檔案的樹上幾乎沒有
/// 幫助（451 -> 473 MB/s）：進入一個目錄後，父目錄中後面的檔案在整個子樹期間占住所有名額，
/// 目錄也占名額，於是主執行緒 358 個樣本中仍有 192 個落在同步的開檔與讀檔。達到預算時不再
/// 開始新的讀取，走訪就地讀取；它絕不等待尚未開始的讀取，所以不會死結。
final class ReadAhead: Sendable {
    static let window = 32
    static let maxInFlight = 16
    static let fileMax = 1 << 20
    static let byteBudget = 64 << 20

    final class Item: Sendable {
        let path: String
        fileprivate let ready = DispatchSemaphore(value: 0)
        // nil until read; .some(nil) when the worker declined it (not a small regular file).
        // 讀好之前為 nil；worker 放棄時（不是小的一般檔案）為 .some(nil)。
        fileprivate let data = Mutex<Data??>(nil)
        init(path: String) { self.path = path }
    }

    private struct State {
        var stack: [Item] = []           // top = next path the walk reaches / 頂端＝走訪下一個到達的路徑
        var started = Set<ObjectIdentifier>()
        var inFlight = 0
        var heldBytes = 0                // read, not yet claimed / 已讀取、尚未被取走
        var held: [ObjectIdentifier: Int] = [:]
    }
    private let state = Mutex(State())
    private let followLinks: Bool

    init(followLinks: Bool) { self.followLinks = followLinks }

    /// Children of the directory just entered, in the order `add` will visit them.
    /// 剛進入之目錄的子項目，順序與 `add` 走訪的順序相同。
    func hint(_ paths: [String]) {
        state.withLock { s in
            for p in paths.reversed() { s.stack.append(Item(path: p)) }
        }
        schedule()
    }

    /// The prefetched bytes for `path` if `add` is at the top of the stack and the read
    /// finished with a regular file; nil means read it in place. Waits only for a read that
    /// has already started.
    /// 若 `add` 正處於堆疊頂端，且該次讀取以一般檔案完成，回傳 `path` 預讀好的位元組；nil 表示
    /// 就地讀取。只會等待已經開始的讀取。
    func claim(_ path: String) -> Data? {
        let item: Item? = state.withLock { s in
            guard let top = s.stack.last, top.path == path else { return nil }
            s.stack.removeLast()
            guard s.started.remove(ObjectIdentifier(top)) != nil else { return nil }
            return top
        }
        guard let item else {
            schedule()
            return nil
        }
        item.ready.wait()
        let bytes = item.data.withLock { $0 } ?? nil
        state.withLock { s in
            if let n = s.held.removeValue(forKey: ObjectIdentifier(item)) { s.heldBytes -= n }
        }
        schedule()
        return bytes
    }

    /// Start reads within the top `window` stack positions, while under maxInFlight and the
    /// byte budget.
    /// 在堆疊頂端 `window` 個位置內開始讀取，前提是未超過 maxInFlight 與位元組預算。
    private func schedule() {
        let toStart: [Item] = state.withLock { s in
            var picked: [Item] = []
            let lowest = max(0, s.stack.count - Self.window)
            var i = s.stack.count - 1
            while i >= lowest && s.inFlight < Self.maxInFlight
                    && s.heldBytes + (s.inFlight + 1) * Self.fileMax <= Self.byteBudget {
                let item = s.stack[i]
                if s.started.insert(ObjectIdentifier(item)).inserted {
                    s.inFlight += 1
                    picked.append(item)
                }
                i -= 1
            }
            return picked
        }
        for item in toStart {
            DispatchQueue.global(qos: .userInitiated).async {
                let bytes = ReadAhead.readSmallRegularFile(item.path, followLinks: self.followLinks)
                item.data.withLock { $0 = .some(bytes) }
                // Account before signalling, so the claim that wakes finds the bytes to release.
                // 先記帳再發出訊號，使被喚醒的 claim 找得到要釋放的位元組。
                self.state.withLock { s in
                    s.inFlight -= 1
                    if let b = bytes {
                        s.held[ObjectIdentifier(item)] = b.count
                        s.heldBytes += b.count
                    }
                }
                item.ready.signal()
                self.schedule()
            }
        }
    }

    /// The whole file if it is a regular file of at most fileMax bytes, else nil. Never
    /// blocks on a FIFO: POSIX opens non-blocking and checks the type on the open fd.
    /// 若為不超過 fileMax 位元組的一般檔案則回傳整個檔案，否則 nil。絕不會卡在 FIFO 上：
    /// POSIX 以非阻塞方式開啟，並在已開啟的 fd 上檢查型別。
    private static func readSmallRegularFile(_ path: String, followLinks: Bool) -> Data? {
#if os(Windows)
        // winUcrtPath for the same reason as winStat (finding H): the raw `nul` is the device.
        // 用 winUcrtPath，理由同 winStat（發現 H）：原始路徑的 `nul` 是裝置。
        let path = winUcrtPath(path)
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              attrs[.type] as? FileAttributeType == .typeRegular,
              let size = (attrs[.size] as? NSNumber)?.intValue, size <= fileMax,
              let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? fh.close() }
        return (try? fh.read(upToCount: fileMax + 1)) ?? Data()
#else
        let flags = O_RDONLY | O_NONBLOCK | O_CLOEXEC | (followLinks ? 0 : O_NOFOLLOW)
        let fd = open(path, flags)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var st = stat()
        guard fstat(fd, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG,
              st.st_size <= off_t(fileMax) else { return nil }
        let size = Int(st.st_size)
        var data = Data(count: size)
        let got = data.withUnsafeMutableBytes { buf -> Int in
            var total = 0
            while total < size {
                let n = read(fd, buf.baseAddress! + total, size - total)
                if n <= 0 { break }
                total += n
            }
            return total
        }
        return got == size ? data : nil
#endif
    }
}

final class TarWriter {
    private let sink: ParallelChunkSink
    private let verbose: Bool
    /// Hardlink tracking: (dev, ino) → archived name, for st_nlink > 1 files.
    /// 硬連結追蹤：(dev, ino) → 已入檔名稱，用於 st_nlink > 1 的檔案。
    private var seenInodes: [String: String] = [:]
    /// Update (-u) baseline: archived name → mtime. When set, an entry whose mtime is
    /// not newer than the archived copy is skipped, directories included
    /// (GNU tar --update semantics). nil for plain append (-r) / create (-c).
    /// 更新（-u）基準：檔內名稱 → mtime。設定後，mtime 未比封存副本新的項目會被略過，
    /// 目錄亦然（GNU tar --update 語意）。純追加（-r）／建立（-c）為 nil。
    private let updateBaseline: [String: TarUpdateStamp]?
    /// 目前這個項目的 mtime 若早於 1970，這裡是它的（秒，奈秒），由 POSIX 走訪設定、
    /// writeEntryHeader 讀取。0.1.4 把它夾成 0（1970-01-01），現在以 pax `mtime=-N.frac`
    /// 寫出，與 bsdtar 相同；標頭欄位仍為 0。本工具的讀取端還不會還原負的時間。
    /// （2026-10-31 審查低風險項）
    /// The current entry's (seconds, nanoseconds) when its mtime is before 1970, set by
    /// the POSIX walk and read by writeEntryHeader. 0.1.4 clamped it to 0 (1970-01-01);
    /// it is now written as pax `mtime=-N.frac`, as bsdtar does, with 0 in the header
    /// field. This tool's reader does not restore a negative time yet. (2026-10-31 review, low)
    private var negativeMtime: (sec: Int64, nanos: UInt32)? = nil
    /// Filesystem identity of the archive being written, so the walk can leave
    /// it out of itself. `tar -cf backup.tar .` run inside the directory being
    /// backed up is a standing footgun: the output file is created first, the
    /// directory scan then finds it, and a partial snapshot of the archive ends
    /// up inside the archive. Measured on the same tree -- GNU tar refuses it
    /// (`./backup.tar: archive cannot contain itself; not dumped`), while
    /// bsdtar and this tool both stored it. Matching the reference that guards:
    /// the embedded copy is truncated, useless, and grows with the archive.
    ///
    /// Identity, not the path string: a name can reach the same file through a
    /// symlink, `./`, or a different spelling of the same directory, and the
    /// dedup key already in use for hardlinks answers exactly this question.
    /// nil when writing to stdout, which cannot be walked into.
    ///
    /// 正在寫出的封存的檔案系統身分，讓走訪能把它排除在自己之外。在要備份的目錄內執行
    /// `tar -cf backup.tar .` 是長年的陷阱：輸出檔先被建立，目錄掃描隨後找到它，於是
    /// 封存的一份半截快照就進到封存裡面。以同一棵樹實測——GNU tar 會拒絕
    /// （`./backup.tar: archive cannot contain itself; not dumped`），而 bsdtar 與本
    /// 工具都會存進去。此處跟隨會防守的那個參照實作：內嵌的副本是截斷的、無用的，且會
    /// 隨封存一起變大。
    ///
    /// 比對的是身分而非路徑字串：同一個檔案可以透過 symlink、`./`、或同一目錄的不同
    /// 寫法被走到，而硬連結去重已在使用的鍵正是回答這個問題的東西。寫往 stdout 時為
    /// nil，因為那走不進去。
    private let archiveIdentity: String?

    /// -h/--dereference：以 stat 取代 lstat，使符號連結被當成它指向的目標。連結本身
    /// 因而不會進入封存，其目標的內容則會。
    /// -h/--dereference: stat instead of lstat, so a symlink is treated as its target.
    /// The link itself does not enter the archive; the target's contents do.
    private let dereference: Bool
    /// 跟隨連結時走訪過的目錄身分（dev/ino）。連結指回祖先目錄會形成迴圈，而 lstat
    /// 模式下不可能發生——連結不會被走進去。此集合使迴圈成為「跳過並回報」而非無限展開。
    /// Directory identities already walked while following links. A link pointing back at
    /// an ancestor is a cycle, which cannot arise under lstat because links are never
    /// entered. This makes a cycle a reported skip rather than unbounded expansion.
    private var walkedDirs = Set<String>()

    /// See ReadAhead. / 見 ReadAhead。
    private let readAhead: ReadAhead

    init(sink: ParallelChunkSink, verbose: Bool, updateBaseline: [String: TarUpdateStamp]? = nil,
         archivePath: String? = nil, dereference: Bool = false) {
        self.sink = sink
        self.verbose = verbose
        self.updateBaseline = updateBaseline
        self.dereference = dereference
        self.archiveIdentity = archivePath.flatMap { TarWriter.fileIdentity($0) }
        self.readAhead = ReadAhead(followLinks: dereference)
    }

    /// Add every operand, in order. The operands are handed to ReadAhead first, so a long
    /// list of files -- a multissh shard -- is read ahead too, not only directory contents.
    /// 依序加入每個運算元。運算元會先交給 ReadAhead，所以一長串檔案——multissh 的分片——也會
    /// 被預讀，而不只是目錄內容。
    func add(paths: [String]) throws {
        try add(walk: paths.map { (path: $0, readPath: $0) })
    }

    /// The same list, with the member's name separated from the path reads go through.
    ///
    /// The two differ only beneath a symlink that `-h` had to resolve on the platform's behalf
    /// because the platform will not traverse it: an LX reparse point on Windows. The member
    /// keeps the name the user can see and type, while every filesystem call goes through the
    /// resolved path -- which is what GNU tar does, and what makes a directory reached that way
    /// descendable at all. Holding both in one string is exactly what limited the 2026-10-22
    /// fix to regular files and left such a directory skipped.
    ///
    /// ReadAhead is keyed on the read side, not the name side: that is the path it opens. Its
    /// stack is positional, so two names resolving to the same file are not a problem.
    ///
    /// 同一份清單，但成員名稱與讀取所經路徑已分離。
    ///
    /// 兩者只在「`-h` 必須代替平台解析的 symlink」底下才不同：Windows 上的 LX reparse point。
    /// 成員保留使用者看得到、打得出來的名稱，而每一個檔案系統呼叫都走解析後的路徑——GNU tar
    /// 即如此，也正是經由該處抵達的目錄得以被走進去的原因。把兩者放在同一個字串裡，正是
    /// 2026-10-22 那次修正只能涵蓋一般檔案、而讓該種目錄仍被略過的原因。
    ///
    /// ReadAhead 以讀取側為鍵而非名稱側：那才是它開啟的路徑。它的堆疊是位置式的，故兩個名稱
    /// 解析到同一個檔案並無妨。
    private func add(walk: [(path: String, readPath: String)]) throws {
        readAhead.hint(walk.map(\.readPath))
        for w in walk { try add(path: w.path, readPath: w.readPath) }
    }

    /// Members that could not be read and were left out: an unreadable directory's contents,
    /// an unreadable file. The walk reports each one and carries on, as bsdtar and GNU tar do;
    /// the caller turns a non-zero count into exit 1 once the archive is complete.
    ///
    /// Until 2026-10-22 a directory read failure was `(try? ...) ?? []`: the directory read
    /// as empty, its contents vanished, nothing was printed and the exit status was 0. An
    /// unreadable file was not silent, but it threw after its header was written and left a
    /// truncated archive. Measured on macOS against a `chmod 000` directory: bsdtar prints
    /// `Couldn't visit directory: Permission denied` and exits 1, with the same members.
    ///
    /// 讀不到而被略過的成員：讀不到的目錄的內容、讀不到的檔案。走訪會逐一回報並繼續，與 bsdtar
    /// 及 GNU tar 相同；呼叫端在封存完成之後，把非零的計數轉成結束碼 1。
    ///
    /// 2026-10-22 之前，讀目錄失敗是 `(try? ...) ?? []`：目錄被當成空的，內容消失，沒有任何
    /// 訊息，結束碼 0。讀不到的檔案不是靜默的，但它在標頭寫出之後才擲出，留下一份不完整的封存。
    /// 於 macOS 對 `chmod 000` 的目錄實測：bsdtar 印出 `Couldn't visit directory: Permission
    /// denied` 並以 1 結束，成員相同。
    private(set) var unreadableCount = 0

    /// The system's short reason for `error` ("Permission denied") when Foundation carries
    /// one, else its own description.
    /// 若 Foundation 帶有系統的簡短原因（"Permission denied"）就用它，否則用錯誤本身的描述。
    private static func shortReason(_ error: Error) -> String {
        let ns = error as NSError
        if let u = ns.userInfo[NSUnderlyingErrorKey] as? NSError, u.domain == NSPOSIXErrorDomain {
            #if os(Windows)
            // The MSVC CRT deprecates strerror; strerror_s is its replacement.
            // MSVC CRT 已棄用 strerror，改用其替代品 strerror_s。
            var buf = [CChar](repeating: 0, count: 256)
            if strerror_s(&buf, buf.count, Int32(u.code)) == 0 {
                return buf.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
            }
            #else
            return String(cString: strerror(Int32(u.code)))
            #endif
        }
        return ns.localizedDescription
    }

    private func noteUnreadable(_ name: String, _ what: String, _ zh: String, _ error: Error) {
        unreadableCount += 1
        let reason = Self.shortReason(error)
        eprint("swift_tar: \(name): \(what): \(reason) / \(zh)：\(reason)")
    }

    /// A directory's entries, or none after reporting why they could not be read. The
    /// directory's own header is already written, as bsdtar keeps it too.
    /// 目錄的項目；讀不到時回報原因並回傳空清單。目錄自身的標頭已經寫出，bsdtar 也保留它。
    private func listDirectory(_ readPath: String, name: String) -> [String] {
        do {
#if os(Windows)
            // A directory named `con` or `nul` is a device to the raw path; see winStat (finding H).
            // 名為 `con` 或 `nul` 的目錄，以原始路徑看是裝置；見 winStat（發現 H）。
            return try FileManager.default.contentsOfDirectory(atPath: winUcrtPath(readPath))
#else
            return try FileManager.default.contentsOfDirectory(atPath: readPath)
#endif
        } catch {
            noteUnreadable(name + "/", "cannot read directory, contents left out",
                           "無法讀取目錄，內容未收入", error)
            return []
        }
    }

    /// Where a regular file's bytes come from. Opened before its header is written, so a
    /// file that cannot be opened is left out whole instead of leaving a header with no data.
    /// 一般檔案的位元組來源。在寫出標頭之前開啟，使開不了的檔案整個略過，而不是留下一個沒有
    /// 資料的標頭。
    private enum Contents {
        case bytes(Data)
        case handle(FileHandle)
    }

    /// The prefetched bytes when they match `size`, else the file opened for reading; nil
    /// after reporting why it could not be opened.
    /// 預讀的位元組與 `size` 相符時用它，否則開啟檔案以讀取；開不了時回報原因並回傳 nil。
    private func openContents(_ path: String, name: String, size: UInt64,
                              prefetched: Data?) -> Contents? {
        if let data = prefetched, UInt64(data.count) == size { return .bytes(data) }
        do {
#if os(Windows)
            // A large `nul` is not prefetched and arrives here; see winStat (finding H).
            // 大的 `nul` 不會預讀而走到這裡；見 winStat（發現 H）。
            return .handle(try FileHandle(forReadingFrom: URL(fileURLWithPath: winUcrtPath(path))))
#else
            return .handle(try FileHandle(forReadingFrom: URL(fileURLWithPath: path)))
#endif
        } catch {
            noteUnreadable(name, "cannot open, left out", "無法開啟，未收入", error)
            return nil
        }
    }

    /// Write a regular file's contents and padding from what openContents returned.
    /// 依 openContents 的結果寫出一般檔案的內容與補齊。
    private func writeContents(_ contents: Contents, path: String, size: UInt64) throws {
        switch contents {
        case .bytes(let data):
            if size > 0 { try sink.write(data) }
        case .handle(let fh):
            defer { try? fh.close() }
            var remaining = size
            var shrankBy: UInt64 = 0
            while remaining > 0 {
                // autoreleasepool: FileHandle.read returns autoreleased buffers;
                // without draining per chunk, RSS grows to ~corpus size.
                // autoreleasepool：FileHandle.read 回傳 autoreleased 緩衝區；
                // 不逐塊排空的話 RSS 會膨脹到接近整個語料大小。
                try autoreleasepool {
                    let want = Int(min(remaining, UInt64(TAR_CHUNK_SIZE)))
                    if let part = try fh.read(upToCount: want), !part.isEmpty {
                        try sink.write(part)
                        remaining -= UInt64(part.count)
                    } else {
                        // The file shrank after its header promised `size` bytes. Pad with zeros
                        // so the archive stays well-formed, as GNU tar does, and count it. This
                        // used to throw after the header was out, leaving a short member and no
                        // terminator -- and under -r/-u, inside the user's existing archive
                        // (2026-10-31 review M1).
                        // 標頭宣告了 `size` 位元組之後檔案縮小了。與 GNU tar 相同，以零補齊讓封存保持
                        // 格式正確，並計數。過去此處在標頭寫出之後才丟出例外，留下短少的成員且沒有結尾
                        // ——在 -r/-u 下就落在使用者既有的封存裡（2026-10-31 審查 M1）。
                        shrankBy = remaining
                        let zeros = Data(count: want)
                        while remaining > 0 {
                            let n = Int(min(remaining, UInt64(want)))
                            try sink.write(n == want ? zeros : zeros.prefix(n))
                            remaining -= UInt64(n)
                        }
                    }
                }
            }
            if shrankBy > 0 {
                unreadableCount += 1
                eprint("swift_tar: \(path): file shrank by \(shrankBy) bytes; padded with zeros / 檔案縮小了 \(shrankBy) 位元組；以零補齊")
            }
        }
        let rem = Int(size % UInt64(TAR_BLOCK))
        if rem != 0 { try sink.write(Data(count: TAR_BLOCK - rem)) }
    }

    /// -u gate: true ⟺ an archived copy exists and is at least as new, so this
    /// entry should be skipped. A directory's header is gated like any other entry;
    /// the descent into it is not, so a newer child is still found.
    /// -u 閘門：true ⟺ 已有同名且不比其舊的封存副本，故此項目應略過。目錄自身的標頭
    /// 與其他項目一樣受閘門限制；向下遞迴則不受限，故較新的子檔仍會被找到。
    ///
    /// 比較到奈秒：0.1.4 只比整秒，同一秒內從 .1 改到 .9 的檔案不會被重新加入，而 bsdtar 會。
    /// 封存端的奈秒來自 pax `mtime=` 的小數，本工具寫出的每個帶小數的成員都有。
    /// （2026-10-31 審查低風險項）
    /// Compared to the nanosecond: 0.1.4 compared whole seconds, so a file changed
    /// from .1 to .9 within one second was not re-added, where bsdtar re-adds it. The
    /// archive side's nanoseconds come from the pax `mtime=` fraction, which this tool
    /// writes for every member that has one. (2026-10-31 review, low)
    private func skipForUpdate(_ name: String, _ mtime: UInt64, _ nanos: UInt32) -> Bool {
        guard let base = updateBaseline, let old = base[name] else { return false }
        return (mtime, nanos) <= (old.sec, old.nanos)
    }

    // ---- pax helpers / pax 輔助 ----

    /// "len key=value\n" where len counts the whole record including itself.
    /// pax 記錄格式 "len key=value\n"，len 含記錄全長（包括 len 自身位數）。
    private static func paxRecord(_ key: String, _ value: String) -> Data {
        let body = " \(key)=\(value)\n"
        var len = body.utf8.count + 1
        while true {
            let total = String(len).utf8.count + body.utf8.count
            if total == len { break }
            len = total
        }
        return Data((String(len) + body).utf8)
    }

    /// Emit a pax 'x' extended header block + its data blocks.
    /// 送出 pax 'x' 擴充標頭區塊與其資料區塊。
    private func writePaxHeader(records: Data, mtime: UInt64) throws {
        let paxName = "PaxHeaders.0/swift_tar"
        let hdr = buildHeader(name: paxName, prefix: "", mode: 0o644, uid: 0, gid: 0,
                              size: UInt64(records.count), mtime: mtime,
                              typeflag: UInt8(ascii: "x"), linkname: "")
        try sink.write(Data(hdr))
        try writePadded(records)
    }

    private func writePadded(_ data: Data) throws {
        try sink.write(data)
        let rem = data.count % TAR_BLOCK
        if rem != 0 {
            try sink.write(Data(count: TAR_BLOCK - rem))
        }
    }

    // ---- ustar header assembly / ustar 標頭組裝 ----

    private func buildHeader(name: String, prefix: String, mode: UInt32,
                             uid: UInt32, gid: UInt32, size: UInt64, mtime: UInt64,
                             typeflag: UInt8, linkname: String) -> [UInt8] {
        var h = [UInt8](repeating: 0, count: TAR_BLOCK)
        func put(_ s: String, at off: Int, max len: Int) {
            let b = Array(s.utf8.prefix(len))
            h.replaceSubrange(off..<off + b.count, with: b)
        }
        func putNum(_ v: UInt64, at off: Int, width: Int) {
            h.replaceSubrange(off..<off + width, with: octalField(v, width: width))
        }
        put(name, at: 0, max: 100)
        putNum(UInt64(mode & 0o7777), at: 100, width: 8)
        putNum(UInt64(uid), at: 108, width: 8)
        putNum(UInt64(gid), at: 116, width: 8)
        putNum(size, at: 124, width: 12)
        putNum(mtime, at: 136, width: 12)
        // chksum computed with the field as spaces / 校驗和先以空白計算
        for i in 148..<156 { h[i] = UInt8(ascii: " ") }
        h[156] = typeflag
        put(linkname, at: 157, max: 100)
        put("ustar", at: 257, max: 6)      // magic "ustar\0" (last byte already 0)
        h[263] = UInt8(ascii: "0"); h[264] = UInt8(ascii: "0")  // version "00"
        putNum(0, at: 329, width: 8)       // devmajor
        putNum(0, at: 337, width: 8)       // devminor
        put(prefix, at: 345, max: 155)
        let sum = h.reduce(0) { $0 + UInt64($1) }
        var chk = octalField(sum, width: 7)  // "%06o\0"
        chk.append(UInt8(ascii: " "))        // POSIX: NUL then space / NUL 後接空白
        h.replaceSubrange(148..<156, with: chk)
        return h
    }

    /// Split a long path at a "/" into (prefix ≤155, name ≤100) if possible.
    /// 嘗試在 "/" 處把長路徑拆為（prefix ≤155，name ≤100）。
    private static func splitUstarPath(_ path: String) -> (prefix: String, name: String)? {
        let bytes = Array(path.utf8)
        if bytes.count <= 100 { return ("", path) }
        var idx = bytes.count - 101          // earliest slash giving name ≤ 100
        if idx < 0 { idx = 0 }
        for i in idx..<bytes.count where bytes[i] == UInt8(ascii: "/") {
            let p = i, n = bytes.count - i - 1
            if p <= 155 && n <= 100 && n > 0 {
                return (String(decoding: bytes[0..<p], as: UTF8.self),
                        String(decoding: bytes[(p + 1)...], as: UTF8.self))
            }
        }
        return nil
    }

    /// Emit one entry header (+ pax header first if needed).
    /// 送出一筆項目標頭（必要時先送 pax 擴充標頭）。
    private func writeEntryHeader(name: String, mode: UInt32, uid: UInt32, gid: UInt32,
                                  size: UInt64, mtime: UInt64, mtimeNanos: UInt32 = 0,
                                  typeflag: UInt8, linkname: String) throws {
        // A pax "path" record is required for two separate reasons, and only the
        // first is about length. pax records are defined to be UTF-8, so the
        // record is also what tells a reader the name is UTF-8 rather than bytes
        // in some local code page. Without it a short non-ASCII name travels as
        // bare ustar bytes and each reader guesses: GNU tar passes them through
        // and gets it right, while bsdtar on Windows decodes them through the
        // active code page and extracted "unicode-資料夾/檔案.txt" as
        // "unicode-Φ│çµûÖσñ╛/µ¬öµíê.txt". Measured: the same tree written by
        // GNU tar with --format=pax extracts correctly under bsdtar, and with
        // --format=ustar it does not -- so the pax record is the whole
        // difference, not anything about the bytes themselves.
        // pax 的 "path" 記錄有兩個各自獨立的必要理由，只有第一個與長度有關。pax
        // 記錄依規範即為 UTF-8，故該記錄同時也是「這個名稱是 UTF-8，而非某個本地
        // 碼頁的位元組」的唯一宣告。若缺少它，短的非 ASCII 名稱會以裸 ustar 位元組
        // 傳遞，各家讀取器只能自行猜測：GNU tar 原樣通過因而正確，Windows 上的
        // bsdtar 則以當前碼頁解碼，把 "unicode-資料夾/檔案.txt" 解成
        // "unicode-Φ│çµûÖσñ╛/µ¬öµíê.txt"。實測：同一棵樹由 GNU tar 以
        // --format=pax 寫出時 bsdtar 解得正確，以 --format=ustar 寫出則否——可見
        // 差別全在該 pax 記錄，而不在位元組本身。
        func isPureASCII(_ s: String) -> Bool { !s.utf8.contains { $0 >= 0x80 } }

        var pax = Data()
        var hdrName = name
        var hdrPrefix = ""
        if let split = TarWriter.splitUstarPath(name) {
            hdrPrefix = split.prefix
            hdrName = split.name
            if !isPureASCII(name) { pax.append(TarWriter.paxRecord("path", name)) }
        } else {
            pax.append(TarWriter.paxRecord("path", name))
            hdrName = String(decoding: Array(name.utf8.prefix(100)), as: UTF8.self)
        }
        var hdrLink = linkname
        if linkname.utf8.count > 100 {
            pax.append(TarWriter.paxRecord("linkpath", linkname))
            hdrLink = String(decoding: Array(linkname.utf8.prefix(100)), as: UTF8.self)
        } else if !linkname.isEmpty && !isPureASCII(linkname) {
            pax.append(TarWriter.paxRecord("linkpath", linkname))
        }
        var hdrSize = size
        if size >= (1 << 33) {                       // 8 GiB octal-field ceiling / 八進位欄位上限
            pax.append(TarWriter.paxRecord("size", String(size)))
            hdrSize = 0
        }
        // The mtime field has the same 11-digit ceiling as size, 8^11 s, which ends at
        // 2242-03-16 -- and until 2026-09-17 nothing checked it. octalField keeps the
        // *last* eleven digits, so a later time lost its leading digit: a file dated
        // 3237 (octal 452013710000) was archived as 52013710000, year 2148, with rc=0,
        // and GNU tar then read 2148 as well, so the archive itself was wrong, not one
        // reader. A pax record carries the full value, as it already does for size.
        //
        // The header keeps 0o77777777777 rather than 0, which is what GNU tar writes in
        // the same case: a reader that ignores the record lands on the nearest time the
        // field can say, not 1970. The pax header's own mtime gets the same value, since
        // it goes through the same field.
        //
        // mtime 欄位與 size 有相同的 11 位數上限 8^11 秒，止於 2242-03-16——而在 2026-09-17
        // 之前沒有任何地方檢查它。octalField 保留的是*最後* 11 位，於是更晚的時間會丟掉最前面
        // 那一位：日期為 3237 年的檔案（八進位 452013710000）被寫成 52013710000，即 2148 年，
        // rc=0；GNU tar 隨後也讀成 2148 年，所以錯的是封存本身，不是某個讀取器。pax 記錄帶的
        // 是完整值，一如它已為 size 所做的。
        //
        // 標頭填 0o77777777777 而非 0，與 GNU tar 在同一情況下的寫法相同：忽略該記錄的讀取器
        // 會落在欄位能表達的最接近時間，而不是 1970 年。pax 標頭自己的 mtime 也用同一個值，
        // 因為它走的是同一個欄位。
        //
        // Sub-second precision goes in the same record, as bsdtar writes it: seconds, a
        // dot, nine digits of nanoseconds. Decided 2026-09-27 to follow bsdtar's result
        // rather than its trigger. bsdtar only adds the fraction when it already writes a
        // pax header for another reason, and on macOS 27.2 every file carries the
        // com.apple.provenance xattr, so every one of its entries has it. swift_tar stored
        // whole seconds, so `bsdtar -u` over a swift_tar archive re-added any file whose
        // mtime had a fraction -- nearly all of them. The cost is a pax header per such
        // entry, about 1 KB each; the header field still holds the whole seconds for a
        // reader that ignores the record.
        //
        // 子秒精度放在同一筆記錄裡，寫法與 bsdtar 相同：秒、小數點、九位奈秒。2026-09-27 決定
        // 跟隨 bsdtar 的結果而非其觸發條件。bsdtar 只在本來就要為其他原因寫 pax 標頭時才順帶
        // 寫小數，而 macOS 27.2 上每個檔案都帶 com.apple.provenance 延伸屬性，所以它的每個成員都
        // 有。swift_tar 原本只存整秒，於是對 swift_tar 封存執行 `bsdtar -u`，凡 mtime 有小數的
        // 檔案——幾乎全部——都會被重新加入。代價是每個這類成員多一個 pax 標頭，約 1 KB；標頭
        // 欄位仍存整秒，給忽略該記錄的讀取器用。
        var hdrMtime = mtime
        if let neg = negativeMtime {
            // -1.5 s is sec -2, nanos 500000000: the value is sec + nanos / 1e9.
            // -1.5 秒是 sec -2、nanos 500000000：值為 sec + nanos / 1e9。
            let total = neg.sec * 1_000_000_000 + Int64(neg.nanos)
            let mag = total.magnitude
            let whole = mag / 1_000_000_000, frac = mag % 1_000_000_000
            let text = (total < 0 ? "-" : "") + String(whole)
                + (frac != 0 ? "." + String(format: "%09llu", frac) : "")
            pax.append(TarWriter.paxRecord("mtime", text))
            hdrMtime = 0
        } else if mtime >= (1 << 33) || mtimeNanos != 0 {
            let fraction = mtimeNanos != 0 ? "." + String(format: "%09u", mtimeNanos) : ""
            pax.append(TarWriter.paxRecord("mtime", String(mtime) + fraction))
            if mtime >= (1 << 33) { hdrMtime = (1 << 33) - 1 }
        }
        // uid/gid 欄位只有 7 位八進位，上限 2097151；octalField 保留最後 7 位，更大的值
        // 會被靜默截斷成別人的 id。超過時以 pax 記錄帶完整值，欄位夾在上限，與 mtime 同法。
        // （2026-10-31 審查 M6）
        // The uid/gid fields hold 7 octal digits, at most 2097151; octalField keeps
        // the last 7, so a larger id was silently truncated into someone else's.
        // Past that, a pax record carries the full value and the field is clamped,
        // as for mtime. (2026-10-31 review M6)
        let idMax: UInt32 = 0o7777777
        var hdrUid = uid, hdrGid = gid
        if uid > idMax { pax.append(TarWriter.paxRecord("uid", String(uid))); hdrUid = idMax }
        if gid > idMax { pax.append(TarWriter.paxRecord("gid", String(gid))); hdrGid = idMax }
        if !pax.isEmpty {
            try writePaxHeader(records: pax, mtime: hdrMtime)
        }
        let hdr = buildHeader(name: hdrName, prefix: hdrPrefix, mode: mode,
                              uid: hdrUid, gid: hdrGid, size: hdrSize, mtime: hdrMtime,
                              typeflag: typeflag, linkname: hdrLink)
        try sink.write(Data(hdr))
    }

    // ---- entry walkers / 項目走訪 ----

    /// Archive-internal name: on Windows normalize "\" to "/" and strip a drive
    /// letter (e.g. "C:"); everywhere strip a leading "/" -- keeps entries
    /// portable POSIX-relative paths regardless of platform, matching
    /// bsdtar's own behavior when given an absolute Windows path.
    ///
    /// A leading "./" is kept, because every other writer in reach keeps it.
    /// `-C src .` stored `a.txt` here until 2026-09-20 while GNU tar 1.35 and
    /// bsdtar 3.8.8 both store `./a.txt` from the same tree and operand -- and so
    /// does this tool's own ZIP backend, which hands the operand to libarchive's
    /// disk reader rather than coming through here. So the spelling disagreed with
    /// two reference implementations and with the other half of this program.
    ///
    /// What it cost, measured in both directions: `-u` keys on the member name, so
    /// an update run across two tools re-added every member once --
    /// `./ ./a.txt ./b.txt` gained `a.txt b.txt` under this tool, and `./ a.txt
    /// b.txt` gained `./a.txt ./b.txt` under GNU tar. Only the second run settled,
    /// once both spellings were present. Nothing showed within one tool, which is
    /// how it survived: create and update agreed with each other while agreeing
    /// with nobody else.
    ///
    /// Only "./" is affected. An explicit operand (`-C src a.txt`) already agreed
    /// with both references and still does.
    ///
    /// 檔內名稱：把 "\" 正規化成 "/"、去除 Windows 磁碟機代號（例如 "C:"），再去除開頭
    /// 的 "/"——不論平台，項目一律維持可攜的 POSIX 相對路徑，與 bsdtar 收到 Windows
    /// 絕對路徑時的行為一致。
    ///
    /// 開頭的 "./" 予以保留，因為觸目所及的每一個寫入端都保留它。在 2026-09-20 之前，
    /// `-C src .` 在此存成 `a.txt`，而 GNU tar 1.35 與 bsdtar 3.8.8 對同一棵樹、同一個
    /// 運算元都存成 `./a.txt`——本工具自己的 ZIP 後端亦然，因為它把運算元交給 libarchive
    /// 的 disk reader，並不經過這裡。也就是說，這個拼法同時與兩個參照實作、以及本程式的
    /// 另一半不一致。
    ///
    /// 代價，雙向實測：`-u` 以成員名為鍵，故跨兩種工具的更新會把每個成員各重新加入一次
    /// ——`./ ./a.txt ./b.txt` 在本工具下多出 `a.txt b.txt`，而 `./ a.txt b.txt` 在 GNU
    /// tar 下多出 `./a.txt ./b.txt`。要到第二次執行才穩定，因為此時兩種拼法都已在封存中。
    /// 單一工具內部看不出任何異狀，這正是它得以存活的方式：建立與更新彼此一致，卻與其他
    /// 所有人都不一致。
    ///
    /// 只影響 "./"。明確指定的運算元（`-C src a.txt`）本來就與兩個參照實作一致，現在依然。
    fileprivate static func archiveName(_ path: String, warn: Bool = false) -> String {
        // "\" 與 "X:" 只在 Windows 上是路徑語法；POSIX 上它們是檔名的一部分，
        // `foo\bar.txt` 必須照原名存入，與 GNU tar、bsdtar 相同。（2026-10-31 審查 M4）
        // "\" and "X:" are path syntax only on Windows; on POSIX they are part
        // of a file name, and `foo\bar.txt` is stored as is, as GNU tar and
        // bsdtar do. (2026-10-31 review M4)
        #if os(Windows)
        var p = path.replacingOccurrences(of: "\\", with: "/")
        if p.count >= 2, p[p.startIndex].isLetter, p[p.index(after: p.startIndex)] == ":" {
            p.removeFirst(2)
        }
        #else
        var p = path
        #endif
        while p.hasPrefix("/") { p.removeFirst() }
        // Collapse repeated "/" and drop a trailing one. `tar -c tree/` must
        // store "tree/a.txt" as bsdtar does, but the walker recurses with
        // path + "/" + child on the argument as given, so a trailing slash
        // would reach every entry below as an interior "//" -- stripping only
        // the trailing slash here is therefore not enough. Left unnormalized
        // this is not cosmetic: --delete could not match the name the user
        // types, and -u judged every member absent and doubled the archive.
        // 摺疊重複的 "/" 並去除結尾的 "/"。bsdtar 對 `tar -c tree/` 存的是
        // "tree/a.txt"，但走訪器是以原引數做 path + "/" + child 遞迴，故尾隨
        // 斜線會以中間的 "//" 形式抵達底下每一個項目——因此只去尾隨斜線並不
        // 足夠。若不正規化，這並非外觀問題：--delete 會比對不到使用者鍵入的
        // 名稱，而 -u 會判定所有成員皆不存在，使封存翻倍。
        while p.contains("//") { p = p.replacingOccurrences(of: "//", with: "/") }
        while p.hasSuffix("/") && p.count > 1 { p.removeLast() }
        // 去掉到最後一個 ".." 為止的前綴，與 GNU tar 相同（`../x` → `x`、`a/../../b` → `b`）。
        // 0.1.4 照存 `../x` 且不警告，寫出一個本工具自己拒絕解出的封存。（2026-10-31，N5）
        // Drop the prefix through the last "..", as GNU tar does (`../x` → `x`,
        // `a/../../b` → `b`). 0.1.4 stored `../x` silently, writing an archive this
        // tool itself refuses to extract. (2026-10-31, N5)
        let comps = p.split(separator: "/", omittingEmptySubsequences: false)
        if let last = comps.lastIndex(of: "..") {
            let dropped = comps[...last].joined(separator: "/") + "/"
            p = comps[(last + 1)...].joined(separator: "/")
            if p.isEmpty { p = "." }   // `..` itself names the top: stored as "./" / `..` 本身即頂層，存成 "./"
            if warn && tarDotDotWarned.withLock({ $0.insert(dropped).inserted }) {
                eprint("swift_tar: removing leading '\(dropped)' from member names / 從成員名稱去掉開頭的 '\(dropped)'")
            }
        }
        return p
    }

    /// The key that answers "are these two names the same file", reused from the
    /// hardlink dedup rather than invented.
    /// 回答「這兩個名稱是不是同一個檔案」的鍵，沿用硬連結去重的作法而非另創一套。
    private static func fileIdentity(_ path: String) -> String? {
        // Resolve the path lexically first. The kernel walks `a/../b` by
        // entering `a`, so lstat fails with ENOENT when an intermediate
        // component does not exist -- even though the file itself is right
        // there. Writing `-f ./out/../backup.tar` in a directory with no `out/`
        // did exactly that: the archive was created (the writer opens a
        // normalised path), lstat on the literal string failed, the identity
        // came back nil, and self-exclusion was disabled entirely, so the
        // archive collected itself. The open path was normalised and the
        // identity path was not.
        //
        // 先以字面方式解析路徑。核心走訪 `a/../b` 時會實際進入 `a`，故當中間組件不存在
        // 時 lstat 會以 ENOENT 失敗——即使該檔案就在那裡。在沒有 `out/` 的目錄中寫
        // `-f ./out/../backup.tar` 正是如此：封存被建立（寫入端開啟的是正規化後的
        // 路徑）、對字面字串的 lstat 失敗、身分回傳 nil，自我排除遂被整個停用，封存
        // 因而把自己收了進去。開檔路徑做了正規化，身分路徑沒有。
        let resolved = (path as NSString).standardizingPath
#if os(Windows)
        guard let st = winStat(resolved) ?? winStat(path) else { return nil }
        return "\(st.volumeSerial)/\(st.fileIndex)"
#else
        var st = stat()
        if lstat(resolved, &st) != 0 {
            guard lstat(path, &st) == 0 else { return nil }
        }
        return "\(st.st_dev)/\(st.st_ino)"
#endif
    }

    /// Does `name` match any `--exclude` pattern?
    ///
    /// Matched with `fnmatch` and no flags, so `*` crosses `/` — that is bsdtar's
    /// behaviour, verified rather than assumed: `--exclude 'src/*.log'` there also
    /// drops `src/sub/deep.log`. A pattern holding no `/` is additionally tried
    /// against every path component, which is why bare `sub` and bare `deep.log`
    /// both work in bsdtar.
    ///
    /// `name` 是否命中任一 `--exclude` 樣式？
    ///
    /// 以 `fnmatch` 不帶旗標比對，故 `*` 會跨越 `/`——那是 bsdtar 的行為，且經實測
    /// 而非臆測：該處的 `--exclude 'src/*.log'` 同樣會丟掉 `src/sub/deep.log`。不含
    /// `/` 的樣式另外會逐一比對每個路徑元件，這正是 bsdtar 中單獨的 `sub` 與單獨的
    /// `deep.log` 都能生效的原因。
    /// A leading "./" is dropped from both sides before matching, so the spelling of
    /// the operand cannot change which files an exclusion covers. Measured on GNU tar
    /// 1.35 with `-C src .`, whose members are `./sub/b.txt`: `--exclude='sub/*'` and
    /// `--exclude='./sub/*'` both drop them. Without this, `sub/*` would stop matching
    /// the moment archiveName started keeping the prefix -- an exclusion that silently
    /// covers nothing is the shape that puts files into an archive that were meant to
    /// stay out of it.
    /// 比對前先把兩邊開頭的 "./" 去掉，使運算元的拼法無法改變一條排除規則涵蓋哪些檔案。
    /// 以 GNU tar 1.35、`-C src .`（成員為 `./sub/b.txt`）實測：`--exclude='sub/*'` 與
    /// `--exclude='./sub/*'` 都會排除它們。若不這麼做，`sub/*` 會在 archiveName 開始保留
    /// 該前綴的當下失效——而一條靜默地什麼都不涵蓋的排除規則，正是「本應留在封存外的檔案
    /// 被收了進去」的那種形狀。
    ///
    /// Static, and fileprivate rather than private, so the ZIP backend's walk can ask this
    /// same function (see zipEntryIsExcluded). It never used instance state; there is one
    /// matcher for both backends, not a second one to drift from it.
    /// 設為 static 且 fileprivate（而非 private），使 ZIP 後端的走訪能呼叫同一個函式（見
    /// zipEntryIsExcluded）。它本來就不使用實例狀態；兩個後端共用一個比對器，而不是另寫
    /// 一個日後與它分歧的版本。
    fileprivate static func isExcluded(_ name: String) -> Bool {
        let patterns = tarExcludePatterns
        guard !patterns.isEmpty else { return false }
        func withoutDotSlash(_ s: String) -> String {
            var t = s
            while t.hasPrefix("./") && t.count > 2 { t.removeFirst(2) }
            return t
        }
        let name = withoutDotSlash(name)
        for pattern in patterns {
            let p = withoutDotSlash(pattern)
            if globNoFlags(p, name) { return true }
            guard !p.contains("/") else { continue }
            for comp in name.split(separator: "/") {
                if globNoFlags(p, String(comp)) { return true }
            }
        }
        return false
    }

    /// 以 fnmatch(3)、不帶旗標的語意比對一個樣式。
    ///
    /// POSIX 上直接用 fnmatch，因為那正是 `--exclude` 的行為所對齊的東西，而該行為
    /// 已在 macOS、WSL 與 Buildroot guest 上驗證過——沒有理由在那裡改用自己的實作。
    ///
    /// Windows 沒有 fnmatch。少了這條分支，整個檔案在 Windows 上根本編不過
    /// （`cannot find 'fnmatch' in scope`），於是 `--exclude` 一落地就讓該平台無法建置，
    /// 而其他三個節點全綠。此處的替代只實作 flags=0 的語意：`*` 與 `?` 都會跨越 `/`、
    /// `[...]` 支援 `!`／`^` 反向與範圍、反斜線跳脫下一個字元。回溯式比對，沒有遞迴，
    /// 因此病態樣式不會炸掉堆疊。
    ///
    /// 正確性由 test/test_exclude.zsh 釘住——那支測試本來就是以 bsdtar 為準逐一實測
    /// 對齊的，所以「Windows 與其他平台行為分歧」會被它抓到，而不是靠這段註解保證。
    ///
    /// Match one pattern with fnmatch(3) semantics and no flags.
    ///
    /// POSIX uses fnmatch itself, because that is what `--exclude`'s behaviour was
    /// aligned to and that behaviour is already verified on macOS, WSL and the
    /// Buildroot guest -- there is no reason to substitute an own implementation
    /// there.
    ///
    /// Windows has no fnmatch. Without this branch the file does not compile
    /// there at all (`cannot find 'fnmatch' in scope`), so `--exclude` made that
    /// platform unbuildable the moment it landed while the other three stayed
    /// green. The replacement implements flags=0 semantics only: `*` and `?` both
    /// cross `/`, `[...]` supports `!`/`^` negation and ranges, and a backslash
    /// escapes the next character. It backtracks rather than recurses, so a
    /// pathological pattern cannot blow the stack.
    ///
    /// Correctness is pinned by test/test_exclude.zsh, which was itself aligned
    /// to bsdtar by measurement -- so a divergence between Windows and the rest
    /// is caught there rather than promised here.
    private static func globNoFlags(_ pattern: String, _ name: String) -> Bool {
#if os(Windows)
        let p = Array(pattern), s = Array(name)
        var pi = 0, si = 0, starP = -1, starS = 0
        while si < s.count {
            var advanced = false
            if pi < p.count {
                switch p[pi] {
                case "\\" where pi + 1 < p.count:
                    if p[pi + 1] == s[si] { pi += 2; si += 1; advanced = true }
                case "?":
                    pi += 1; si += 1; advanced = true
                case "*":
                    starP = pi; starS = si; pi += 1; advanced = true
                case "[":
                    if let end = Self.classEnd(p, pi) {
                        if Self.classMatches(p, pi, end, s[si]) {
                            pi = end + 1; si += 1; advanced = true
                        }
                    } else if p[pi] == s[si] {
                        // 未終結的 `[` 視為字面字元，與 fnmatch 相同。
                        // An unterminated `[` is a literal, as in fnmatch.
                        pi += 1; si += 1; advanced = true
                    }
                default:
                    if p[pi] == s[si] { pi += 1; si += 1; advanced = true }
                }
            }
            if advanced { continue }
            guard starP >= 0 else { return false }
            starS += 1
            si = starS
            pi = starP + 1
        }
        while pi < p.count, p[pi] == "*" { pi += 1 }
        return pi == p.count
#else
        return pattern.withCString { pat in
            name.withCString { fnmatch(pat, $0, 0) == 0 }
        }
#endif
    }

#if os(Windows)
    /// `[` 所開啟的字元類在何處結束；未終結時回傳 nil。
    /// Where the class opened by `[` ends; nil when it is unterminated.
    private static func classEnd(_ p: [Character], _ start: Int) -> Int? {
        var i = start + 1
        if i < p.count, p[i] == "!" || p[i] == "^" { i += 1 }
        // 緊接在開頭的 `]` 是成員而非結尾。 / A `]` right at the start is a member.
        if i < p.count, p[i] == "]" { i += 1 }
        while i < p.count, p[i] != "]" { i += 1 }
        return i < p.count ? i : nil
    }

    private static func classMatches(_ p: [Character], _ start: Int, _ end: Int,
                                     _ c: Character) -> Bool {
        var i = start + 1
        var negate = false
        if i < end, p[i] == "!" || p[i] == "^" { negate = true; i += 1 }
        var hit = false
        while i < end {
            if i + 2 < end, p[i + 1] == "-" {
                if p[i] <= c, c <= p[i + 2] { hit = true }
                i += 3
            } else {
                if p[i] == c { hit = true }
                i += 1
            }
        }
        return negate ? !hit : hit
    }
#endif

    /// `path` decides the member's name; `readPath` is what every filesystem call uses. They
    /// are the same string except beneath a resolved LX hop -- see add(walk:).
    /// `path` 決定成員名稱；`readPath` 是每個檔案系統呼叫實際使用的路徑。除了在解析掉的 LX
    /// 一跳底下，兩者是同一個字串——詳見 add(walk:)。
    func add(path: String, readPath incomingReadPath: String) throws {
        // First, before any early return: every path ReadAhead was told about must be
        // claimed here, in walk order, or its stack would fall out of step with the walk.
        // Keyed on the read side, matching what add(walk:) hinted.
        // 最先執行，早於任何提前返回：ReadAhead 得知的每個路徑都必須在此依走訪順序取走，
        // 否則它的堆疊會與走訪脫節。以讀取側為鍵，與 add(walk:) 給出的提示一致。
        let prefetched = readAhead.claim(incomingReadPath)
        let name = TarWriter.archiveName(path, warn: true)
        // Checked before stat, so an excluded entry costs nothing and an excluded
        // directory is never descended into -- which is what makes `--exclude` able
        // to step around an unreadable subtree rather than merely omit its listing.
        // 於 stat 之前檢查，故被排除的項目不付出任何代價，被排除的目錄也不會被走進去
        // ——那正是 `--exclude` 得以繞開讀不到的子樹、而非僅僅略去其列表的原因。
        if Self.isExcluded(name) {
            if verbose { eprint("skipping \(name) / 略過 \(name)") }
            return
        }
        // bsdtar 的目錄成員名帶結尾斜線，故 `--exclude 'src/sub/*'` 的 `*` 會匹配到空
        // 字串而命中 `src/sub/` 本身，整棵子樹連目錄一併消失。此處在確知是目錄之後補上
        // 該形式的比對——實測 bsdtar 確實如此，六種樣式中只有這一種會顯露差異。
        // bsdtar names directory members with a trailing slash, so `--exclude 'src/sub/*'`
        // has its `*` match the empty string and drops `src/sub/` itself along with the
        // subtree. This adds that spelling once the entry is known to be a directory --
        // measured against bsdtar, where it is the one shape of six that reveals the gap.
        let excludedAsDirectory = { Self.isExcluded(name + "/") }
#if os(Windows)
        // Report and go on, as on POSIX below (2026-10-31 review M1). / 回報後繼續，同下方 POSIX。
        guard var st = winStat(incomingReadPath) else {
            unreadableCount += 1
            eprint("swift_tar: \(name): Cannot stat / 無法讀取檔案資訊")
            return
        }
        // -h：與 POSIX 分支相同——跟隨後連結即被當成其目標，下方各分支不需改動。直到
        // 2026-10-07 此分支完全不看 dereference，Windows 上的 -h 一律存成連結。
        // -h: as in the POSIX branch, a followed link is then just its target and the
        // branches below need no change. Until 2026-10-07 this branch never looked at
        // dereference, so -h on Windows always stored the link itself.
        // Reads below go through readPath, which differs from `path` only when the chain had an
        // LX hop that NT cannot traverse. See winStatFollowing.
        // 下方的讀取一律走 readPath；它只在鏈中含有 NT 無法穿過的 LX 一跳時與 `path` 不同。
        // 詳見 winStatFollowing。
        var readPath = incomingReadPath
        if dereference, st.isSymlink {
            // A resolved hop moves only the read side; `path` still names the member, so a
            // DIRECTORY reached through an LX hop is now descended into under its own name --
            // the recursion below passes the pair on. Until 2026-10-22 it was skipped outright,
            // because name and read path were one string and descending the resolved path would
            // have renamed every member beneath it. Measured on an LX link `dlink -> realdir`:
            // 3 members before, 5 after, matching GNU tar, which stores the content read from
            // `realdir` under `./dlink/`.
            // 解析掉的一跳只移動讀取側；`path` 仍決定成員名稱，故經由 LX 一跳抵達的「目錄」現在
            // 會以它自己的名稱被走進去——下方的遞迴把這一對往下傳。2026-10-22 之前它會被整個略過，
            // 因為名稱與讀取路徑是同一個字串，改走解析後的路徑會讓其下每個成員都被改名。以 LX
            // 連結 `dlink -> realdir` 實測：修正前 3 個成員，修正後 5 個，與 GNU tar 相同——它把
            // 從 `realdir` 讀到的內容存在 `./dlink/` 之下。
            if let target = winStatFollowing(incomingReadPath) {
                // Would following it re-enter a directory already on the recursion stack? Then
                // do NOT follow: leave st as the link's own winStat and let the symlink branch
                // below store the link. The cycle is in the target, but the MEMBER is a link,
                // and the link entry is what would otherwise be lost. The content behind the
                // cycle is already in the archive under its real path, so the link name and its
                // target string are the only things at stake.
                //
                // Deciding it here rather than at the cycle check below is what keeps this to
                // four lines: the cycle check runs on the resolved st, where the member is no
                // longer a link and the existing symlink branch is out of reach. Doing it there
                // would mean duplicating the whole typeflag '2' write.
                //
                // The cycle check below still skips, and must: measured 2026-10-22 with a
                // self-referencing JUNCTION (`mklink /J d\up <root>`, tag 0xa0000003), NT
                // traverses it, winStat reports a directory rather than a symlink, and the entry
                // the cycle check drops is `./d/up/d` -- a real directory, not a link. There is
                // no link to store in that case, and its content is already archived under
                // `./d/`. So "store the link instead" applies only when the member really is one.
                //
                // 跟隨它會不會重新進入已在遞迴堆疊上的目錄？那就「不要」跟隨：讓 st 保持為該連結
                // 自己的 winStat，交給下方的 symlink 分支把連結存下來。迴圈在「目標」那一邊，但
                // 「成員」是一個連結，而會被丟掉的正是這個連結項目。迴圈背後的內容早已以其真實
                // 路徑存在封存裡，所以真正有風險的只有連結的名稱與它的目標字串。
                //
                // 在此處判斷而非在下方的迴圈檢查處，是本次只需四行的原因：迴圈檢查跑在解析後的
                // st 上，那時成員已不是連結，既有的 symlink 分支也觸及不到。在那裡做就得把整段
                // typeflag '2' 的寫出邏輯複製一份。
                //
                // 下方的迴圈檢查仍然會略過，而且必須如此：2026-10-22 以自我指涉的 JUNCTION 實測
                // （`mklink /J d\up <root>`，tag 0xa0000003），NT 穿得過去，winStat 回報的是目錄
                // 而非 symlink，而迴圈檢查丟掉的項目是 `./d/up/d`——一個真實目錄，不是連結。那種
                // 情況下沒有連結可存，其內容也早已存在 `./d/` 之下。所以「改存連結」只適用於成員
                // 真的是連結的情形。
                if target.st.isDir,
                   walkedDirs.contains("\(target.st.volumeSerial)/\(target.st.fileIndex)") {
                    eprint("swift_tar: '\(name)': --dereference would loop here, storing the link itself / '\(name)'：--dereference 於此形成迴圈，改存連結本身")
                } else {
                    st = target.st
                    readPath = target.readPath
                }
            } else {
                // -h cannot be honoured for this link, so store the LINK ITSELF rather than
                // dropping the member. st is still the winStat of the link, so falling through
                // reaches the `st.isSymlink` branch below and writes a typeflag '2' entry with
                // its target string. Until 2026-10-22 this reported a skip and returned, which
                // lost the entry outright: the one thing -h is allowed to fail at is
                // dereferencing, not keeping the name in the archive. bsdtar does the same
                // fallback (measured on macOS 2026-10-22) but says nothing; this reports it,
                // because an archive built with -h is documented to hold no symlink entries and
                // a caller that gets one needs to know why.
                // 這個連結無法滿足 -h，於是存下「連結本身」而非丟掉該成員。st 仍是該連結的
                // winStat，故往下落會抵達下方的 `st.isSymlink` 分支，寫出一個帶目標字串的
                // typeflag '2' 項目。2026-10-22 之前這裡是回報略過並 return，等於整個項目消失：
                // -h 唯一被允許失敗的是「解參照」，不是「把名稱留在封存裡」。bsdtar 有同樣的
                // 後援（2026-10-22 於 macOS 實測）但不作聲；此處會回報，因為以 -h 建立的封存按
                // 文件不含任何 symlink 項目，拿到一個的呼叫者需要知道原因。
                eprint("swift_tar: '\(name)': --dereference cannot follow it, storing the link itself / '\(name)'：--dereference 無法跟隨，改存連結本身")
            }
        }
        // 迴圈偵測：同 POSIX 分支，只看目前遞迴堆疊上的祖先。Windows 上不加 -h 也要做：junction
        // 會被當成目錄走進去，0.1.4 遇到指回上層的 junction 就無限遞迴。（2026-10-31 審查 M12）
        // Cycle detection: as in the POSIX branch, ancestors on the current stack only. On
        // Windows it runs without -h too: a junction is walked as a directory, and 0.1.4
        // recursed forever on one pointing back up. (2026-10-31 review M12)
        var pushedDirID: String? = nil
        if st.isDir {
            let id = "\(st.volumeSerial)/\(st.fileIndex)"
            if walkedDirs.contains(id) {
                // 不計入退出碼，與 POSIX 分支的 -h 迴圈相同。/ Not counted toward the exit status, as the POSIX -h loop.
                eprint("swift_tar: skipping '\(name)': it would loop here, a directory already being archived above it / 略過 '\(name)'：於此形成迴圈，它是上層正在收入的目錄")
                return
            }
            walkedDirs.insert(id)
            pushedDirID = id
        }
        defer { if let id = pushedDirID { walkedDirs.remove(id) } }
        if let ai = archiveIdentity, ai == "\(st.volumeSerial)/\(st.fileIndex)" {
            eprint("swift_tar: skipping '\(name)': it is the archive being written / 略過 '\(name)'：它就是正在寫出的封存")
            return
        }
        // No Unix permission bits on Windows; use conventional defaults.
        // Windows 沒有 Unix 權限位元，使用慣例預設值。
        let mode: UInt32 = st.isDir ? 0o755 : 0o644
        let uid: UInt32 = 0, gid: UInt32 = 0
        let mtime = st.mtime
        // Carried to every header below, as st_mtim.tv_nsec is on the POSIX branch. Without
        // it writeEntryHeader's `mtimeNanos != 0` never held on Windows, so no pax `mtime=`
        // record was written for any member and `bsdtar -u` re-added every file with a
        // fractional mtime -- the defect this whole feature exists to prevent.
        // 一如 POSIX 分支的 st_mtim.tv_nsec，往下傳給每一個標頭。少了它，writeEntryHeader 的
        // `mtimeNanos != 0` 在 Windows 上永不成立，任何成員都不會寫出 pax `mtime=` 記錄，
        // 於是 `bsdtar -u` 會把每個帶小數 mtime 的檔案重新加入——正是本功能要防止的缺陷。
        let mtimeNanos = st.mtimeNanos
        // 1970 年以前的時間：與 POSIX 分支相同，writeEntryHeader 以 pax `mtime=-N` 寫出（見
        // negativeMtime 與 winStat）。
        // A time before 1970: as on the POSIX branch, writeEntryHeader writes it as pax
        // `mtime=-N` (see negativeMtime and winStat).
        negativeMtime = st.signedMtime < 0 ? (st.signedMtime, mtimeNanos) : nil
        defer { negativeMtime = nil }

        // -u: skip non-directory entries that are not newer than the archived
        // copy. / -u：略過不比封存副本新的非目錄項目。
        if !st.isDir && skipForUpdate(name, mtime, mtimeNanos) { return }

        if st.isSymlink {
            if verbose { eprint("a \(name)") }
            // tar 的 linkname 以 `/` 分隔；Windows 回傳的目的地用 `\`，原樣存入會使 Unix 上
            // 解出的連結指向一個名字裡帶反斜線的檔案。只在此分支轉換：POSIX 上 `\` 是合法
            // 的檔名字元。
            // A tar linkname is `/`-separated; Windows reports `\`, which stored verbatim
            // makes the link extracted on Unix name a file with backslashes in it. Converted
            // only here: on POSIX `\` is a legal filename character.
            // destinationOfSymbolicLink returns nil for a DANGLING link (measured on Windows
            // 2026-10-14), which would store an empty linkname; winReadSymlinkTarget reads the
            // target straight from the reparse buffer in that case. winStat has already confirmed
            // this is a symlink by its reparse tag, so a nil here means dangling, not "not a link".
            // readPath, not path: a link *inside* an LX-resolved subtree is unreachable under
            // its own member name, so reading its target has to go through the resolved path.
            // 用 readPath 而非 path：位於 LX 解析後子樹*內部*的連結，以它自己的成員名稱是觸及
            // 不到的，故讀取其目標必須走解析後的路徑。
            let dest = ((try? FileManager.default.destinationOfSymbolicLink(atPath: readPath))
                        ?? winReadSymlinkTarget(readPath) ?? "")
                .replacingOccurrences(of: "\\", with: "/")
            // An empty target is not a link, it is a malformed member. Added 2026-10-22, when
            // the `--dereference cannot follow it` sites began storing the link instead of
            // dropping it: before that change an unreadable target meant a missing member,
            // after it the entry gets written, so the empty case had to stop being writable.
            // winStat's and winReadSymlinkTarget's tag sets match exactly (0xA000000C and
            // 0xA000001D), so an unhandled tag is not the gap; the gap is winStat's
            // `type == .typeSymbolicLink` disjunct, which could classify something Foundation
            // calls a link and neither reader can resolve. No reproduction was found -- a
            // dangling LX link resolves, a junction is a directory, and an AppExecLink is
            // classified as a regular file -- so this is a guard against a path that is
            // reachable on paper, not one that has been seen.
            // 空目標不是連結，而是一個格式壞掉的成員。2026-10-22 新增，因為
            // `--dereference cannot follow it` 兩處改為存下連結而非丟棄：在那次改動之前，
            // 讀不出目標等於少一個成員，之後則會真的寫出該項目，所以空目標必須不再可寫。
            // winStat 與 winReadSymlinkTarget 的 tag 集合完全一致（0xA000000C 與
            // 0xA000001D），故未處理的 tag 不是缺口；缺口是 winStat 的
            // `type == .typeSymbolicLink` 這一條，它可能把 Foundation 認定為連結、而兩個
            // 讀取器都解不開的東西判為連結。沒有找到重現方式——斷掉的 LX 連結解得開、
            // junction 是目錄、AppExecLink 被判為一般檔案——故這是對「紙上可達」的防護，
            // 不是對已發生情形的修補。
            guard !dest.isEmpty else {
                unreadableCount += 1   // 計入退出碼（審查低風險項）/ counts toward the exit status (review, low)
                eprint("swift_tar: skipping '\(name)': cannot read the symlink target / 略過 '\(name)'：讀不出 symlink 的目標")
                return
            }
            try writeEntryHeader(name: name, mode: mode, uid: uid, gid: gid,
                                 size: 0, mtime: mtime, mtimeNanos: mtimeNanos,
                                 typeflag: UInt8(ascii: "2"), linkname: dest)
            return
        }
        if st.isDir {
            if excludedAsDirectory() {
                if verbose { eprint("skipping \(name)/ / 略過 \(name)/") }
                return
            }
            // The gate applies to the directory's own header, never to the descent: the
            // entry is what -u should leave alone when it is not newer, while its children
            // still have to be examined one by one.
            //
            // Until 2026-09-19 directories bypassed the gate entirely, so every `-u` run
            // appended one header per directory for ever. Measured on an unchanged tree:
            // `./` appeared four times after two runs and the archive grew 512 bytes each
            // time, while GNU tar's listing stayed `./ ./norm.txt ./late.txt` across the
            // same runs. GNU tar's *size* looked constant either way, because its
            // 10240-byte blocking hides growth this small -- the entry list is what shows
            // it, which is why the check here is a listing and not a byte count.
            //
            // 閘門作用於目錄自身的標頭，絕不作用於遞迴：不比封存新時，-u 該放著不動的是這個
            // 項目本身，其子項目仍必須逐一檢視。
            //
            // 在 2026-09-19 之前，目錄完全不經過閘門，於是每次 `-u` 都為每個目錄永久追加一個
            // 標頭。在未改動的樹上實測：兩次執行之後 `./` 出現四次，封存每次長 512 bytes，而
            // GNU tar 在同樣的執行下清單始終是 `./ ./norm.txt ./late.txt`。GNU tar 的*大小*
            // 無論如何看起來都不變，因為它 10240 位元組的區塊化會蓋掉這種程度的成長——能看出
            // 差異的是項目清單，這也是此處以清單而非位元組數檢驗的原因。
            if !skipForUpdate(name, mtime, mtimeNanos) {
                if verbose { eprint("a \(name)/") }
                try writeEntryHeader(name: name + "/", mode: mode, uid: uid, gid: gid,
                                     size: 0, mtime: mtime, mtimeNanos: mtimeNanos,
                                     typeflag: UInt8(ascii: "5"), linkname: "")
            }
            // The child's name hangs off `path`, its reads off `readPath`. The two are the same
            // string everywhere except below an LX hop -h resolved, and that is the one place
            // where keeping them joined lost the whole subtree.
            // 子項目的名稱接在 `path` 之後，讀取接在 `readPath` 之後。除了在 -h 解析掉的 LX
            // 一跳底下，兩者處處相同——而那一處正是把它們綁在一起會整棵子樹盡失的地方。
            // A listing that fails is NOT an empty directory. Until 2026-10-22 this was
            // `(try? ...) ?? []`: a chmod 000 directory gave exit 0, an empty stderr, and its
            // contents gone. listDirectory reports it and counts it, the rest is archived, and
            // the run exits 1 at the end -- as bsdtar does. The directory's own header is
            // already written above, so the archive still names it, as bsdtar's does.
            // 列目錄失敗不等於空目錄。2026-10-22 之前這裡是 `(try? ...) ?? []`：chmod 000 的
            // 目錄得到 exit 0、stderr 全空、內容消失。listDirectory 會回報並計數，其餘照常
            // 封存，最後以 1 結束——與 bsdtar 相同。該目錄自身的標頭已在上方寫出，故封存仍列出它。
            let children = listDirectory(readPath, name: name)
            try add(walk: children.sorted().map {
                (path: path + "/" + $0, readPath: readPath + "/" + $0)
            })
            return
        }
        // Regular file. Hardlink dedup, same behavior as bsdtar (volume serial
        // + file index stand in for dev/ino).
        // 一般檔案。硬連結去重，行為同 bsdtar（volume serial + file index 取代 dev/ino）。
        let key = "\(st.volumeSerial)/\(st.fileIndex)"
        if st.nlink > 1, let first = seenInodes[key] {
            if verbose { eprint("a \(name) link to \(first)") }
            try writeEntryHeader(name: name, mode: mode, uid: uid, gid: gid,
                                 size: 0, mtime: mtime, mtimeNanos: mtimeNanos,
                                 typeflag: UInt8(ascii: "1"),
                                 linkname: first)
            return
        }
        let size = st.size
        // Opened before the header and before it can become a hardlink target: a file left
        // out must not be what a later link points at.
        // 在標頭之前、也在它能成為硬連結目標之前開啟：被略過的檔案不可成為後續連結的指向。
        guard let contents = openContents(readPath, name: name, size: size,
                                          prefetched: prefetched) else { return }
        if st.nlink > 1 { seenInodes[key] = name }
        if verbose { eprint("a \(name)") }
        try writeEntryHeader(name: name, mode: mode, uid: uid, gid: gid,
                             size: size, mtime: mtime, mtimeNanos: mtimeNanos,
                             typeflag: UInt8(ascii: "0"), linkname: "")
        try writeContents(contents, path: readPath, size: size)
#else
        // Identity on POSIX: nothing here ever resolves a hop itself, because stat() traverses
        // every kind of symlink the platform has. Named and used anyway so that both branches
        // read the same way and a future divergence has one obvious place to appear.
        // 在 POSIX 上恆等：這裡從不自行解析任何一跳，因為 stat() 會穿過本平台所有種類的
        // symlink。仍然命名並使用它，使兩個分支讀起來一致，日後若出現分歧也只有一個明顯的落點。
        let readPath = incomingReadPath
        var st = stat()
        // 跟隨模式用 stat：它解析最後一層，故 S_IFLNK 不會出現，下方的 switch 自然把
        // 連結當成它的目標處理——不需要為此新增任何分支。
        // stat in follow mode resolves the final component, so S_IFLNK never appears and
        // the switch below treats a link as its target without a new branch.
        var statRC = dereference ? stat(readPath, &st) : lstat(readPath, &st)
        // 跟隨模式下，跟不上的連結會使 stat 失敗，而 lstat 能好好地存下它。此時存下「連結
        // 本身」而非丟掉該成員：lstat 已把 st 填成該連結自己的狀態，故往下落會抵達
        // `case S_IFLNK` 並寫出帶目標字串的項目。2026-10-22 之前這裡是回報略過並 return，
        // 等於整個項目消失——-h 唯一被允許失敗的是「解參照」，不是「把名稱留在封存裡」。
        // In follow mode a link we cannot follow makes stat fail where lstat succeeds. Store
        // the LINK ITSELF rather than dropping the member: lstat has already filled st with the
        // link's own status, so falling through reaches `case S_IFLNK` and writes an entry with
        // its target string. Until 2026-10-22 this reported a skip and returned, losing the
        // entry outright -- the one thing -h is allowed to fail at is dereferencing, not keeping
        // the name in the archive.
        if statRC != 0, dereference, lstat(readPath, &st) == 0 {
            eprint("swift_tar: '\(name)': --dereference cannot follow it, storing the link itself / '\(name)'：--dereference 無法跟隨，改存連結本身")
            statRC = 0
        } else if statRC == 0, dereference, (st.st_mode & S_IFMT) == S_IFDIR,
                  walkedDirs.contains("\(st.st_dev)/\(st.st_ino)") {
            // Following it would re-enter a directory already on the stack. Store the link
            // itself instead of dropping the member; see the Windows branch above for why this
            // is decided here and not at the cycle check below, and for the junction case that
            // keeps the cycle check necessary. `own` is a separate struct so a failed probe
            // cannot leave st half-written: st is replaced only once the probe has confirmed a
            // symlink, and otherwise the cycle check below skips as before -- which is the right
            // answer for a directory reached without a link, where there is nothing to store.
            // 跟隨它會重新進入已在堆疊上的目錄。改存連結本身而非丟掉該成員；為何在此判斷而不是
            // 在下方的迴圈檢查處、以及讓迴圈檢查仍然必要的 junction 情形，見上方 Windows 分支。
            // `own` 用獨立的結構，使探測失敗不會讓 st 處於半寫狀態：只有在探測確認是 symlink
            // 之後才替換 st，否則下方的迴圈檢查照舊略過——對於「不經連結抵達的目錄」而言那才是
            // 正解，因為那時沒有東西可存。
            var own = stat()
            if lstat(readPath, &own) == 0, (own.st_mode & S_IFMT) == S_IFLNK {
                eprint("swift_tar: '\(name)': --dereference would loop here, storing the link itself / '\(name)'：--dereference 於此形成迴圈，改存連結本身")
                st = own
            }
        }
        // Report, count, and go on to the next entry, as for an unreadable file. Throwing here
        // ended the whole run: `-cf x.tar d missing b` never stored b, left no end blocks, and
        // under -r/-u left the existing archive without a terminator; a file deleted between
        // listing its directory and this lstat did the same to a live tree (2026-10-31 review
        // M1). bsdtar and GNU tar warn, store the rest, and exit 1, which failIfUnreadable does.
        // 回報、計數，然後繼續下一項，與讀不到的檔案相同。在此丟出例外會結束整次執行：
        // `-cf x.tar d missing b` 永遠收不到 b、也沒有結尾區塊，在 -r/-u 下更讓既有封存失去結尾；
        // 列出目錄之後、lstat 之前被刪掉的檔案，對一棵正在變動的樹也是如此（2026-10-31 審查 M1）。
        // bsdtar 與 GNU tar 都是警告、收入其餘並以 1 結束，failIfUnreadable 正是這樣做。
        guard statRC == 0 else {
            let reason = String(cString: strerror(errno))
            unreadableCount += 1
            eprint("swift_tar: \(name): Cannot stat: \(reason) / 無法讀取檔案資訊：\(reason)")
            return
        }
        // 迴圈偵測只在跟隨模式需要，且只對目錄——檔案再怎麼重複收錄都會終止。
        // Cycle detection is needed only in follow mode and only for directories.
        // 迴圈是「連結指回*當前路徑上的祖先*」，不是「這個目錄先前出現過」。第一版用了
        // 後者，於是 `swift_tar -c --dereference src real` 會把 real 跳掉——因為 src/link
        // 已經走過同一個 dev/ino——即使 real 是使用者明確指定的操作元。合法的重複收錄
        // 與迴圈的差別，只在於那個目錄是否還在目前的遞迴堆疊上。
        // A cycle is a link back to an ancestor *on the current path*, not a directory seen
        // before. The first version used the latter and dropped an explicitly named operand
        // because a link had already reached the same dev/ino. What separates legitimate
        // duplication from a cycle is whether the directory is still on the recursion stack.
        var pushedDirID: String? = nil
        if dereference, (st.st_mode & S_IFMT) == S_IFDIR {
            let id = "\(st.st_dev)/\(st.st_ino)"
            if walkedDirs.contains(id) {
                eprint("swift_tar: skipping '\(name)': --dereference would loop here / 略過 '\(name)'：--dereference 於此形成迴圈")
                return
            }
            walkedDirs.insert(id)
            pushedDirID = id
        }
        // 離開此目錄時退出堆疊，包含因擲出而離開的路徑。
        // Pop on the way out, including the path that leaves by throwing.
        defer { if let id = pushedDirID { walkedDirs.remove(id) } }
        if let ai = archiveIdentity, ai == "\(st.st_dev)/\(st.st_ino)" {
            eprint("swift_tar: skipping '\(name)': it is the archive being written / 略過 '\(name)'：它就是正在寫出的封存")
            return
        }
        let mode = UInt32(st.st_mode & 0o7777)
        let uid = UInt32(st.st_uid), gid = UInt32(st.st_gid)
        // st_mtimespec is the Darwin spelling; POSIX/Linux uses st_mtim.
        // Both are struct timespec, so only the member name differs.
        // st_mtimespec 為 Darwin 的欄位名，POSIX/Linux 使用 st_mtim；
        // 兩者型別同為 struct timespec，僅名稱不同。
        #if os(Linux)
        let mtime = UInt64(max(0, st.st_mtim.tv_sec))
        let mtimeNanos = UInt32(clamping: max(0, st.st_mtim.tv_nsec))
        let signedSec = Int64(st.st_mtim.tv_sec)
        #else
        let mtime = UInt64(max(0, st.st_mtimespec.tv_sec))
        let mtimeNanos = UInt32(clamping: max(0, st.st_mtimespec.tv_nsec))
        let signedSec = Int64(st.st_mtimespec.tv_sec)
        #endif
        // 1970 年以前的時間：writeEntryHeader 以 pax `mtime=-N` 寫出（見 negativeMtime）。
        // A time before 1970: writeEntryHeader writes it as pax `mtime=-N` (see negativeMtime).
        negativeMtime = signedSec < 0 ? (signedSec, mtimeNanos) : nil
        defer { negativeMtime = nil }

        // -u: skip non-directory entries that are not newer than the archived
        // copy. / -u：略過不比封存副本新的非目錄項目。
        if (st.st_mode & S_IFMT) != S_IFDIR && skipForUpdate(name, mtime, mtimeNanos) { return }

        switch st.st_mode & S_IFMT {
        case S_IFDIR:
            if excludedAsDirectory() {
                if verbose { eprint("skipping \(name)/ / 略過 \(name)/") }
                return
            }
            // Gate the header, not the descent; see the Windows branch above for the
            // measurement. / 閘門作用於標頭而非遞迴；實測見上方 Windows 分支。
            if !skipForUpdate(name, mtime, mtimeNanos) {
                if verbose { eprint("a \(name)/") }
                try writeEntryHeader(name: name + "/", mode: mode, uid: uid, gid: gid,
                                     size: 0, mtime: mtime, mtimeNanos: mtimeNanos,
                                     typeflag: UInt8(ascii: "5"), linkname: "")
            }
            // The child's name hangs off `path`, its reads off `readPath`. The two are the same
            // string everywhere except below an LX hop -h resolved, and that is the one place
            // where keeping them joined lost the whole subtree.
            // 子項目的名稱接在 `path` 之後，讀取接在 `readPath` 之後。除了在 -h 解析掉的 LX
            // 一跳底下，兩者處處相同——而那一處正是把它們綁在一起會整棵子樹盡失的地方。
            // A listing that fails is NOT an empty directory. Until 2026-10-22 this was
            // `(try? ...) ?? []`: a chmod 000 directory gave exit 0, an empty stderr, and its
            // contents gone. listDirectory reports it and counts it, the rest is archived, and
            // the run exits 1 at the end -- as bsdtar does. The directory's own header is
            // already written above, so the archive still names it, as bsdtar's does.
            // 列目錄失敗不等於空目錄。2026-10-22 之前這裡是 `(try? ...) ?? []`：chmod 000 的
            // 目錄得到 exit 0、stderr 全空、內容消失。listDirectory 會回報並計數，其餘照常
            // 封存，最後以 1 結束——與 bsdtar 相同。該目錄自身的標頭已在上方寫出，故封存仍列出它。
            let children = listDirectory(readPath, name: name)
            try add(walk: children.sorted().map {
                (path: path + "/" + $0, readPath: readPath + "/" + $0)
            })
        case S_IFLNK:
            if verbose { eprint("a \(name)") }
            // An empty target is not a link but a malformed member; see the Windows branch
            // above for why this became writable on 2026-10-22. On POSIX lstat has already
            // said S_IFLNK, so a readlink failure here is an I/O error or a race, not a
            // misclassification.
            // 空目標不是連結，而是格式壞掉的成員；它為何在 2026-10-22 變成可寫，見上方
            // Windows 分支。POSIX 上 lstat 已判定為 S_IFLNK，故此處 readlink 失敗是 I/O
            // 錯誤或競態，不是分類錯誤。
            let dest = (try? FileManager.default.destinationOfSymbolicLink(atPath: readPath)) ?? ""
            guard !dest.isEmpty else {
                unreadableCount += 1   // 計入退出碼（審查低風險項）/ counts toward the exit status (review, low)
                eprint("swift_tar: skipping '\(name)': cannot read the symlink target / 略過 '\(name)'：讀不出 symlink 的目標")
                return
            }
            try writeEntryHeader(name: name, mode: mode, uid: uid, gid: gid,
                                 size: 0, mtime: mtime, mtimeNanos: mtimeNanos,
                                 typeflag: UInt8(ascii: "2"), linkname: dest)
        case S_IFREG:
            // Hardlink dedup, same behavior as bsdtar / 硬連結去重，行為同 bsdtar
            let key = "\(st.st_dev)/\(st.st_ino)"
            if st.st_nlink > 1, let first = seenInodes[key] {
                if verbose { eprint("a \(name) link to \(first)") }
                try writeEntryHeader(name: name, mode: mode, uid: uid, gid: gid,
                                     size: 0, mtime: mtime, mtimeNanos: mtimeNanos,
                                     typeflag: UInt8(ascii: "1"), linkname: first)
                return
            }
            let size = UInt64(st.st_size)
            // Opened first, as in the Windows branch: before the header, and before it can be
            // a hardlink target. / 先開啟，同 Windows 分支：早於標頭，也早於成為硬連結目標。
            guard let contents = openContents(readPath, name: name, size: size,
                                              prefetched: prefetched) else { return }
            if st.st_nlink > 1 { seenInodes[key] = name }
            if verbose { eprint("a \(name)") }
            try writeEntryHeader(name: name, mode: mode, uid: uid, gid: gid,
                                 size: size, mtime: mtime, mtimeNanos: mtimeNanos,
                                 typeflag: UInt8(ascii: "0"), linkname: "")
            try writeContents(contents, path: readPath, size: size)
        case S_IFIFO:
            // A FIFO carries no data: size 0, no payload, no block padding --
            // the same shape as the symlink case above. It is stored rather
            // than skipped because `mkfifo` needs no privilege on any POSIX
            // system, so the entry can always be restored. Device nodes and
            // sockets stay in `default:` below: the first needs root, and a
            // socket cannot be meaningfully recreated from an archive.
            // FIFO 不帶資料：size 為 0、無內容、無區塊填補——與上方 symlink 相同的
            // 形狀。之所以存下而非略過，是因為任何 POSIX 系統上的 `mkfifo` 都不需
            // 權限，該項目必定還原得回來。裝置節點與 socket 留在下方的 `default:`：
            // 前者需要 root，後者無法由封存有意義地重建。
            if verbose { eprint("a \(name)") }
            try writeEntryHeader(name: name, mode: mode, uid: uid, gid: gid,
                                 size: 0, mtime: mtime, mtimeNanos: mtimeNanos,
                                 typeflag: UInt8(ascii: "6"), linkname: "")
        default:
            eprint("swift_tar: skipping special file '\(path)' / 略過特殊檔案 '\(path)'")
        }
#endif
    }

    /// Two zero blocks terminate the archive, then flush the sink.
    /// 兩個全零區塊作為結尾，再沖出壓縮匯出端。
    func finish() throws {
        try sink.write(Data(count: TAR_BLOCK * 2))
        try sink.finish()
    }
}

// =================================================================
// MARK: - Tar reader (list / extract) / Tar 讀取端（列出／解出）
// =================================================================

final class TarReader {
    private let input: FileHandle
    private var pending = Data()
    // Consumed bytes at the front of `pending`. The old removeFirst pattern
    // kept extending one backing store to the size of the whole tar stream
    // (removeFirst retains storage); an explicit offset + subdata compaction
    // keeps the backing bounded.
    // `pending` 前端已消耗的位元組數。舊的 removeFirst 模式會讓同一塊
    // backing store 延長到整條 tar stream 的大小（removeFirst 保留儲存
    // 空間）；改用明確 offset + subdata 壓實可讓 backing 保持有界。
    private var offset = 0

    init(input: FileHandle, prefix: Data = Data()) {
        self.input = input
        // Copy into a fresh zero-based Data: `prefix` may be a slice with a
        // non-zero startIndex, which would break the integer offset math.
        // 複製到全新的零基底 Data：`prefix` 可能是 startIndex 非零的
        // slice，會破壞整數 offset 的索引計算。
        self.pending = Data()
        self.pending.append(prefix)
    }

    /// Bytes left over after a read failed to fill its request. readExactly
    /// leaves what it did get in `pending`, so this distinguishes "the source
    /// ended exactly on a boundary" from "the source ended part-way through".
    /// 某次讀取未能填滿其請求後所餘的位元組數。readExactly 會把已取得的部分留在
    /// `pending`，故此值可區分「來源正好在邊界結束」與「來源在中途結束」。
    private var leftover: Int { pending.count - offset }

    private func readExactly(_ n: Int) -> Data? {
        while pending.count - offset < n {
            // Compact the consumed prefix before growing (subdata copies into
            // a fresh backing store, releasing the old one).
            // 追加前先壓實已消耗前綴（subdata 複製到新 backing store，釋放舊的）。
            if offset > 0 {
                pending = pending.subdata(in: offset..<pending.count)
                offset = 0
            }
            // autoreleasepool: keep pipe-read buffers from accumulating
            // across the whole archive walk.
            // autoreleasepool：避免 pipe 讀取緩衝在整個 archive 掃描期間累積。
            let got = autoreleasepool { () -> Bool in
                guard let part = try? input.read(upToCount: max(n - pending.count, 1 << 16)),
                      !part.isEmpty else { return false }
                pending.append(part)
                return true
            }
            if !got { return nil }
        }
        let out = pending.subdata(in: offset..<(offset + n))
        offset += n
        if offset == pending.count {
            pending = Data()
            offset = 0
        }
        return out
    }

    /// Members this extraction skipped, for --strict (see tarStrict). A member left out by
    /// --exclude is not counted. / 本次解出略過的成員數，供 --strict 使用（見 tarStrict）。
    /// --exclude 排除的成員不計入。
    private var skippedMembers = 0

    /// Report a skipped member and count it. / 回報一個被略過的成員並計數。
    private func skipMember(_ message: String) {
        eprint(message)
        skippedMembers += 1
    }

    /// Reused by copyExactly; allocated on first use. / 供 copyExactly 重複使用，首次使用時配置。
    private var copyBuffer: UnsafeMutableRawPointer? = nil
    deinit { copyBuffer?.deallocate() }

    /// Copy exactly `n` bytes of member data to `out`: false if the input ends first, a
    /// thrown error if `out` cannot be written.
    ///
    /// For the inline (large file) path. readExactly hands back a fresh Data and builds it
    /// from another fresh Data per read, so streaming a member 4 MiB at a time allocated and
    /// faulted in its every page twice over -- measured 2026-10-07 on a 512 MiB member:
    /// 34k page reclaims for `-x` against 763 for `--cat` on the same archive. Bytes already
    /// buffered in `pending` go out first, so the stream position is the same either way.
    ///
    /// 把成員資料恰好 `n` 位元組複製到 `out`：輸入先結束時回傳 false，`out` 寫不進去時擲出錯誤。
    ///
    /// 供 inline（大檔）路徑使用。readExactly 回傳新的 Data，而且每次讀取都再由另一份新的 Data
    /// 組成，所以以 4 MiB 為單位串流一個成員時，每一頁都被配置並 fault 兩次——2026-10-07 以
    /// 512 MiB 的成員實測：同一個封存，`-x` 有 34k 次 page reclaim，`--cat` 只有 763 次。已在
    /// `pending` 中的位元組先寫出，所以兩種方式結束時的串流位置相同。
    ///
    /// `out` nil discards the bytes, which is how skipData passes over a member.
    /// `out` 為 nil 時丟棄這些位元組，skipData 以此略過成員。
    private func copyExactly(_ n: UInt64, to out: FileHandle?) throws -> Bool {
        var remaining = n
        let buffered = pending.count - offset
        if buffered > 0 && remaining > 0 {
            let take = Int(min(UInt64(buffered), remaining))
            let start = offset
            if let out {
                let wrote = pending.withUnsafeBytes { writeFrom(out, $0.baseAddress! + start, take) }
                guard wrote else { throw TarError.io("cannot write extracted data / 無法寫出解出的資料") }
            }
            offset += take
            remaining -= UInt64(take)
            if offset == pending.count {
                pending = Data()
                offset = 0
            }
        }
        if remaining == 0 { return true }
        let buf: UnsafeMutableRawPointer
        if let b = copyBuffer {
            buf = b
        } else {
            buf = UnsafeMutableRawPointer.allocate(byteCount: DECODE_CHUNK, alignment: 64)
            copyBuffer = buf
        }
        while remaining > 0 {
            let want = Int(min(remaining, UInt64(DECODE_CHUNK)))
            guard let got = readInto(input, buf, want), got > 0 else { return false }
            if let out, !writeFrom(out, buf, got) {
                throw TarError.io("cannot write extracted data / 無法寫出解出的資料")
            }
            remaining -= UInt64(got)
        }
        return true
    }

    /// Reject absolute paths and ".." traversal on extract (libarchive-style hardening).
    /// 解出時拒絕絕對路徑與 ".." 逃逸（仿 libarchive 的防護）。
    /// Reduce an archived member name to a path that cannot escape the
    /// extraction directory, or nil if it tries to.
    ///
    /// This must normalise exactly what `archiveName()` normalises on the way in
    /// — backslashes, drive letters, leading separators — because an archive is
    /// not required to have been written by this tool. Splitting on "/" alone
    /// let three shapes through, each writing outside the target with exit 0 and
    /// no message:
    ///
    ///   ..\..\x.txt        one component to a "/"-only split, so the ".." test
    ///                      never saw a ".."; landed two levels above the -C dir
    ///   C:\Windows\...     no "/" at all, so it passed through whole and the
    ///                      Windows layer then honoured the drive letter
    ///   /tmp/x.txt         leading "/" was stripped, but the result still
    ///                      resolved outside the destination
    ///
    /// 將封存中的成員名稱化簡為無法逃出解出目錄的路徑，若其意圖逃逸則回傳 nil。
    ///
    /// 此處必須正規化的項目，與 `archiveName()` 在寫入端所做的完全相同——反斜線、
    /// 磁碟機代號、開頭的分隔符——因為封存不保證是本工具寫出的。僅以 "/" 分割會放行
    /// 三種形態，每一種都會寫到目標之外，且離開碼為 0、毫無訊息：
    ///
    ///   ..\..\x.txt        對「僅以 / 分割」而言是單一組件，".." 的檢查根本沒看到
    ///                      ".."；結果落在 -C 目錄之上兩層
    ///   C:\Windows\...     完全不含 "/"，整段原樣通過，Windows 層隨後採納了磁碟機代號
    ///   /tmp/x.txt         開頭的 "/" 雖被去除，結果仍解析到目的地之外
    /// `--exclude` on reading (-x, -t), for the tar and ZIP backends alike.
    ///
    /// Matched against the name as stored, before --strip-components, which is where
    /// bsdtar matches it. The create side never descends into an excluded directory, so
    /// nothing under one reaches an archive; on reading every member arrives on its own,
    /// so each leading directory of the name is asked too -- otherwise `--exclude src/sub`
    /// would drop the directory entry and still extract `src/sub/b.txt`. Until 2026-09-27
    /// reading ignored `--exclude` entirely: `-x --exclude '*.log'` extracted `a.log` and
    /// exited 0, while bsdtar left it out.
    ///
    /// 讀取端（-x、-t）的 `--exclude`，tar 與 ZIP 後端共用。
    ///
    /// 以封存中儲存的名稱比對，在 --strip-components 之前，那也是 bsdtar 比對的位置。建立端
    /// 從不走進被排除的目錄，所以其下的東西不會進入封存；讀取時每個成員各自出現，所以名稱的
    /// 每一層上層目錄也要問一次——否則 `--exclude src/sub` 只會丟掉目錄項目，仍然解出
    /// `src/sub/b.txt`。2026-09-27 之前讀取端完全不看 `--exclude`：`-x --exclude '*.log'`
    /// 解出了 `a.log` 並以 0 結束，而 bsdtar 會排除它。
    fileprivate static func memberIsExcluded(_ name: String, isDirectory: Bool) -> Bool {
        guard !tarExcludePatterns.isEmpty else { return false }
        var base = name
        while base.count > 1, base.hasSuffix("/") { base.removeLast() }
        if TarWriter.isExcluded(base) || (isDirectory && TarWriter.isExcluded(base + "/")) {
            return true
        }
        var prefix = ""
        for comp in base.split(separator: "/").dropLast() {
            prefix += prefix.isEmpty ? String(comp) : "/" + comp
            if TarWriter.isExcluded(prefix) || TarWriter.isExcluded(prefix + "/") { return true }
        }
        return false
    }

    private static func safeRelativePath(_ name: String) -> String? {
        var p = name.replacingOccurrences(of: "\\", with: "/")
        // Drive-relative and drive-absolute forms both start "X:"; drop it.
        // "X:" 開頭涵蓋磁碟機相對與絕對兩種形式，一律去除。
        // Repeat until nothing changes: done once, `/C:/Windows/x`, `\C:\x` and `C:C:/x` all
        // came out as `C:/...`, an absolute drive path, which without -C is used as the
        // destination itself (2026-10-31 review H9).
        // 重複到不再變化為止：只做一次時，`/C:/Windows/x`、`\C:\x` 與 `C:C:/x` 都會變成
        // `C:/...`——絕對磁碟路徑，而沒有 -C 時它就直接成為目的地（2026-10-31 審查 H9）。
        while true {
            let before = p
            if p.count >= 2, p[p.startIndex].isLetter, p[p.index(after: p.startIndex)] == ":" {
                p.removeFirst(2)
            }
            while p.hasPrefix("/") { p.removeFirst() }
            if p == before { break }
        }
        var comps = p.split(separator: "/")
        if comps.contains("..") { return nil }
#if os(Windows)
        // On Windows a colon in any component is a drive (`./C:/x` once "." is dropped) or an
        // alternate data stream (`a:b` writes stream b of file a); neither is a plain name.
        // Windows 上任何一段含冒號，不是磁碟代號（去掉 "." 之後的 `./C:/x`）就是替代資料流
        // （`a:b` 寫進檔案 a 的資料流 b）；兩者都不是單純的名稱。
        if comps.contains(where: { $0.contains(":") }) { return nil }
#endif
        // Drop "." components. They carry no meaning in a path, and keeping them
        // made `./` -- the first entry in every archive written as
        // `tar -C dir .` -- resolve to a destination of exactly ".", which
        // crashed extraction with an illegal instruction whenever -C was absent.
        // `-C anything` masked it, including `-C .`, so the failure only appeared
        // in the plainest possible command: `swift_tar -x -f archive.tar`.
        // Dropping them makes `./` resolve to empty, which the caller's
        // !safeRel.isEmpty guard already skips -- correctly, since that entry
        // names the destination directory itself.
        // 丟棄 "." 組件。它在路徑中不帶任何意義，而保留它會使 `./`——凡是以
        // `tar -C dir .` 寫出的封存，其第一個項目——解析出恰為 "." 的目的地，導致在
        // 未給 -C 時解出以非法指令崩潰。任何 `-C` 都會掩蓋此問題，連 `-C .` 也一樣，
        // 因此該失敗只出現在最單純的指令上：`swift_tar -x -f archive.tar`。
        // 丟棄之後 `./` 解析為空字串，呼叫端既有的 !safeRel.isEmpty 守門便會略過它
        // ——這是正確的，因為該項目指的就是目的地目錄本身。
        comps.removeAll { $0 == "." }
        return comps.joined(separator: "/")
    }

    /// True when any directory on the way to `dest` is a symlink, meaning a
    /// write there would land wherever that link points.
    ///
    /// Sanitising the member's own name is not enough. An archive can carry two
    /// entries — a symlink `portal -> ../../..`, then a regular file
    /// `portal/pwned.txt` — and neither name contains `..` after the link is
    /// resolved, so a name-only check passes both while the write lands three
    /// directories above the destination. Measured on that exact pair: GNU tar
    /// 1.35 refuses with exit 2, bsdtar 3.8.4 lets it through, and swift_tar used
    /// to as well. Matching bsdtar is not a defence when the other reference this
    /// project claims interoperability with declines.
    ///
    /// Only the components below the destination are examined: `-C` itself may
    /// legitimately be reached through a symlink the user chose.
    ///
    /// 當通往 `dest` 路徑上的任一目錄為 symlink 時回傳 true，代表寫入該處會落到該
    /// 連結所指之地。
    ///
    /// 只清理成員自身的名稱並不足夠。封存可攜帶兩個項目——symlink `portal -> ../../..`，
    /// 接著一個一般檔案 `portal/pwned.txt`——在連結解析後兩者的名稱皆不含 `..`，故僅
    /// 檢查名稱會讓兩者都通過，而寫入卻落在目的地之上三層。以該組合實測：GNU tar 1.35
    /// 以離開碼 2 拒絕，bsdtar 3.8.4 放行，swift_tar 過去亦然。當本專案同樣宣稱互通的
    /// 另一個參照拒絕它時，「與 bsdtar 一致」並不構成辯護。
    ///
    /// 僅檢查目的地之下的各層：`-C` 本身可能是使用者自行選擇、經由 symlink 抵達的路徑。
    /// `cleared` remembers the directories already shown not to be symlinks, so
    /// each one is asked about once per extraction rather than once per member
    /// beneath it. Without it this walk is O(members x depth) lstat calls, and
    /// on a 41,576-member archive that cost dominated extraction: decode went
    /// from 3.07 s to 12.34 s, a 4x regression traced to this function by
    /// bisect. A 5,402-member archive lost 50% -- the price scales with member
    /// count, which is what identified it.
    ///
    /// The entry is safe to keep because the threat is a symlink planted by an
    /// earlier entry *of this same archive*, and only this extraction can plant
    /// one. `VerifiedDirectories.forget` is therefore called wherever a symlink
    /// or a hardlink is created, which is the only way a cached path can stop
    /// being what it was. A symlink planted by a *different* process mid-extraction was never
    /// covered: the original form re-checked before each member but still left
    /// a window between its check and the open, so this changes how wide that
    /// window is, not whether it exists.
    ///
    /// `cleared` 記住已確認不是 symlink 的目錄，使每個目錄在一次解壓中只被詢問一次，
    /// 而不是其下每個成員各問一次。少了它，這個走訪是 O(成員數 x 深度) 次 lstat；在
    /// 41,576 個成員的封存上，該成本主導了整個解壓：decode 由 3.07 秒變成 12.34 秒，
    /// 經 bisect 定位到本函式。5,402 個成員的封存慢 50%——代價與成員數成正比，而那
    /// 正是它被辨識出來的線索。
    ///
    /// 快取之所以安全，是因為威脅是「同一封存中較早的項目」所植入的 symlink，而只有
    /// 本次解壓能植入。故凡建立 symlink 或硬連結之處皆呼叫 VerifiedDirectories.forget
    /// ——那是快取中的路徑唯一可能不再是原本那個東西的途徑。至於「解壓進行中由*其他行程*植入」，
    /// 原本就未被涵蓋：舊寫法雖在每個成員前重新檢查，檢查與開檔之間仍留有空隙。本次
    /// 改動改變的是該空隙的寬度，而非它是否存在。
    /// Directories this extraction has already shown not to be symlinks.
    ///
    /// Looked up by exact spelling, forgotten by every spelling that differs only in
    /// case. A plain `Set<String>` forgot only the symlink's own spelling, so on a
    /// case-insensitive volume -- APFS by default, NTFS -- a symlink `A` replaced the
    /// directory cached as `a` while `a` stayed cached, and a later member under `a/`
    /// skipped the check (2026-09-27 review).
    ///
    /// Folding is applied to forgetting only, never to lookup. A folded lookup would be
    /// unsafe on a case-sensitive volume: `a` verified, then an unrelated symlink `A`,
    /// and a member under `A/` would hit `a`'s entry. Forgetting too much only costs a
    /// repeated lstat. Canonically equivalent spellings (NFC/NFD) already compare equal
    /// as Swift strings, so APFS's normalisation-insensitivity needs no extra step.
    ///
    /// 本次解壓已確認不是 symlink 的目錄。
    ///
    /// 以確切拼法查詢，以「僅大小寫不同」的所有拼法失效。原本的 `Set<String>` 只移除 symlink
    /// 自己的拼法，於是在不分大小寫的卷宗上（預設的 APFS、NTFS），symlink `A` 取代了快取中的
    /// 目錄 `a`，而 `a` 仍留在快取裡，其後位於 `a/` 之下的成員便略過了檢查（2026-09-27 審查）。
    ///
    /// 摺疊大小寫只用於失效，絕不用於查詢。以摺疊後的鍵查詢在區分大小寫的卷宗上並不安全：
    /// `a` 已驗證，接著一個無關的 symlink `A`，位於 `A/` 之下的成員就會命中 `a` 的項目。
    /// 失效範圍過大只會多一次 lstat。標準等價的拼法（NFC／NFD）作為 Swift 字串本就相等，故
    /// APFS 不分正規化形式這一點不需要額外處理。
    struct VerifiedDirectories {
        private var exact = Set<String>()
        private var byFolded: [String: Set<String>] = [:]

        func contains(_ path: String) -> Bool { exact.contains(path) }

        mutating func insert(_ path: String) {
            exact.insert(path)
            byFolded[path.lowercased(), default: []].insert(path)
        }

        /// Call wherever an entry replaces `path` with something that may be a symlink.
        /// 凡有項目以「可能是 symlink 的東西」取代 `path` 之處皆須呼叫。
        mutating func forget(_ path: String) {
            guard let spellings = byFolded.removeValue(forKey: path.lowercased()) else { return }
            exact.subtract(spellings)
        }
    }

    private static func passesThroughSymlink(dest: String, below root: String,
                                             cleared: inout VerifiedDirectories) -> Bool {
        let fm = FileManager.default
        let rootPrefix = root.isEmpty ? "" : (root.hasSuffix("/") ? root : root + "/")
        var walked = rootPrefix
        let tail = rootPrefix.isEmpty ? dest : String(dest.dropFirst(rootPrefix.count))
        for comp in tail.split(separator: "/").dropLast() {
            walked += (walked.isEmpty || walked.hasSuffix("/")) ? String(comp) : "/" + String(comp)
            if !cleared.contains(walked) {
                if let attrs = try? fm.attributesOfItem(atPath: walked),
                   attrs[.type] as? FileAttributeType == .typeSymbolicLink {
                    return true
                }
                #if os(Windows)
                // A junction reads as .typeDirectory above; see winIsNameSurrogate.
                // junction 在上方讀作 .typeDirectory；見 winIsNameSurrogate。
                if winIsNameSurrogate(walked) { return true }
                #endif
                cleared.insert(walked)
            }
            walked += "/"
        }
        return false
    }

    /// Return the earlier member this one would destroy, or nil.
    ///
    /// `seen` maps the case-folded destination to the spelling written under it.
    /// A hit with the *same* spelling is an ordinary duplicate name and is not a
    /// clash. A hit with a different spelling is only a clash if the file is
    /// already there, which is asked of the filesystem rather than assumed --
    /// on a case-sensitive volume the two names are separate files and nothing
    /// is lost. `drain` flushes queued writes first, so the existence test sees
    /// what has actually landed.
    ///
    /// 回傳本成員將摧毀的較早成員，若無則回傳 nil。
    ///
    /// `seen` 將摺疊大小寫後的目的地對應到實際寫出的拼法。以「相同」拼法命中者屬一般
    /// 的同名成員，不算碰撞。以不同拼法命中者，唯有該檔案確實已存在時才算碰撞——此點
    /// 詢問檔案系統而非逕行假設：在區分大小寫的卷宗上，那兩個名稱是各自獨立的檔案，
    /// 不會有任何損失。`drain` 先讓佇列中的寫入落地，使存在性檢查看到的是實際已寫出的
    /// 狀態。
    private static func caseClash(dest: String, seen: inout [String: String],
                                  drain: () -> Void) -> String? {
        let folded = dest.lowercased()
        if let previous = seen[folded], previous != dest {
            drain()
            if FileManager.default.fileExists(atPath: dest) {
                seen[folded] = dest
                return previous
            }
        }
        seen[folded] = dest
        return nil
    }

    private static func stripComponents(_ rel: String, count: Int) -> String? {
        guard count > 0 else { return rel }
        let comps = rel.split(separator: "/", omittingEmptySubsequences: true)
        guard comps.count > count else { return nil }
        return comps.dropFirst(count).joined(separator: "/")
    }

    struct Options {
        var extract: Bool          // false = list only / false 表僅列出
        var destDir: String        // -C target / -C 目的地
        var verbose: Bool
        // Windows extraction only: parallel writer count (-n) and write
        // backend (-write_foundation / -write_ucrt); unused elsewhere.
        // 僅 Windows 解壓使用：平行寫入數（-n）與寫檔後端；其他平台不使用。
        var inflight: Int = 1
        var writeBackend: WriteBackend = .ucrt
        var stripComponents: Int = 0
        // false (--touch) leaves extracted entries at the current time,
        // GNU tar --touch semantics. / false（--touch）時解出項目維持目前
        // 時間，語意同 GNU tar --touch。
        var restoreMtime: Bool = true
        // -so: write each regular member's contents to stdout and touch no
        // filesystem at all -- bsdtar's -O / --to-stdout. Distinct from --cat,
        // which emits the tar stream itself rather than the members' contents.
        // -so：將各一般成員的內容輸出至 stdout，完全不動檔案系統——即 bsdtar 的
        // -O / --to-stdout。與 --cat 不同：後者輸出的是 tar 串流本身，而非成員內容。
        var toStdout: Bool = false
        // -i / --ignore-zeros: keep reading past the two zero blocks that mark
        // end-of-archive, for concatenated archives and for ones truncated mid
        // stream. Same meaning as in bsdtar and GNU tar.
        // -i / --ignore-zeros：略過標示封存結尾的兩個零區塊繼續讀取，用於串接的
        // 封存或中途截斷的封存。語意與 bsdtar、GNU tar 相同。
        var ignoreZeros: Bool = false
        // --force: allow a member to overwrite one written earlier in this same
        // extraction. Only that case; a file already on disk from a previous run
        // is overwritten as usual, which is what every tar does. Declared last so
        // the memberwise initializer's argument order matches the call site.
        // --force：允許某成員覆蓋「同一次解出中較早寫出」的檔案。僅限此情形；先前執行
        // 留下的既有檔案照常覆寫，與所有 tar 的行為一致。宣告於最後，使 memberwise
        // initializer 的引數順序與呼叫端一致。
        var force: Bool = false
        // 命令列上的成員名稱；空 = 全部。見 run() 裡的選取。/ Member operands; empty = all. See the selection in run().
        var members: [String] = []
    }

    /// 列出用的名稱：控制字元印成 `\n`、`\t` 或 `\ooo`，與 GNU tar 預設的 escape 風格相同，
    /// 讓成員名稱無法送出終端機控制序列。反斜線不跳脫，`foo\bar.txt` 照原樣列出。0.1.4 原樣印出。
    /// （2026-10-31 審查低風險項）
    /// A name for listing: control bytes print as `\n`, `\t` or `\ooo`, as in GNU tar's
    /// default escape style, so a member name cannot send terminal control sequences.
    /// Backslashes are left alone; `foo\bar.txt` lists as is. 0.1.4 printed names raw.
    /// (2026-10-31 review, low)
    fileprivate static func displayName(_ s: String) -> String {
        guard s.utf8.contains(where: { $0 < 0x20 || $0 == 0x7f }) else { return s }
        var out = ""
        for u in s.unicodeScalars {
            switch u.value {
            case 0x0a: out += "\\n"
            case 0x09: out += "\\t"
            case 0..<0x20, 0x7f: out += "\\" + String(format: "%03o", u.value)
            default: out.unicodeScalars.append(u)
            }
        }
        return out
    }

    /// 選取比較用的名稱：去掉開頭的 "./" 與結尾的 "/"。/ A name as selection compares it: no leading "./", no trailing "/".
    fileprivate static func selectionKey(_ s: String) -> String {
        var t = Substring(s)
        while t.hasPrefix("./") { t = t.dropFirst(2) }
        while t.count > 1 && t.hasSuffix("/") { t = t.dropLast() }
        return String(t)
    }

    func run(options: Options) throws {
        var zeroBlocks = 0
        let selection = options.members.map(TarReader.selectionKey)
        var selected = Set<String>()
        var paxPath: String? = nil, paxLink: String? = nil, paxSize: UInt64? = nil
        var paxMtime: Int64? = nil
        var paxMtimeNanos: UInt32 = 0
        var gnuLongName: String? = nil, gnuLongLink: String? = nil
        // Deferred directory mtimes (children would bump them) / 目錄 mtime 延後套用
        var dirTimes: [(path: String, mtime: Int64, nanos: UInt32)] = []
        let fm = FileManager.default
        // Parallel small-file writer pool + dests already handed to it (for
        // ordering barriers: duplicate paths, hardlink targets).
        //
        // The pool runs on every platform. It used to be Windows-only because
        // that is where the per-file latency was first measured, but the cost
        // is syscall latency rather than anything Windows-specific, and
        // POSIX extraction was confirmed single-threaded (CPU/wall 1.01 with
        // any -n) before this changed.
        //
        // 平行小檔寫入池＋已交付路徑集合（供順序屏障用：重複路徑、硬連結目標）。
        // 此池在所有平台皆啟用。它原本僅限 Windows，是因為每檔延遲最早在該平台
        // 量到；但那個成本是 syscall 延遲而非 Windows 特有，且在此改動之前已確認
        // POSIX 解壓為單執行緒（不論 -n 為何，CPU/wall 皆為 1.01）。
        let pool: FileWriterPool? = options.extract
            ? FileWriterPool(backend: options.writeBackend, inflight: options.inflight,
                             restoreMtime: options.restoreMtime) : nil
        var submitted = Set<String>()
        // Free `dest` for a symlink, hard link or FIFO member. False when a non-empty directory
        // is there: both reference tars refuse that ("Directory not empty" / "File exists"), as
        // the regular-file path here already did, while these three used a recursive removeItem
        // that deleted the directory and everything in it, exit 0 (2026-10-31 review H1).
        // A directory is also the only place a queued pool write can sit below `dest`, so the
        // pool is drained before looking inside: otherwise a write queued for `d/x` could open
        // its path after `d` became a symlink and land outside -C (review H7).
        // 讓 `dest` 空出來給 symlink、硬連結或 FIFO 成員。該處是非空目錄時回傳 false：兩個參照
        // 實作都拒絕（「Directory not empty」／「File exists」），此處的一般檔案路徑本來也拒絕；
        // 這三個分支卻用遞迴的 removeItem，把目錄連同其內容刪掉並以 0 結束（2026-10-31 審查 H1）。
        // 目錄也是佇列中的寫入唯一可能位於 `dest` 之下的情形，所以先排空寫入池再看裡面：否則
        // 為 `d/x` 排隊的寫入可能在 `d` 已變成 symlink 之後才開檔，落到 -C 之外（審查 H7）。
        func clearForLink(_ dest: String) -> Bool {
            let fm = FileManager.default
            let type = (try? fm.attributesOfItem(atPath: dest))?[.type] as? FileAttributeType
            if type == .typeDirectory {
                pool?.drain()
                guard let children = try? fm.contentsOfDirectory(atPath: dest),
                      children.isEmpty else { return false }
            } else if submitted.contains(dest) {
                pool?.drain()
            }
            try? fm.removeItem(atPath: dest)
            return true
        }
        // Case-folded path -> the exact spelling written under it. Used to catch
        // two members of one archive landing on the same file because the
        // destination filesystem folds case: an archive from Linux can hold
        // file.txt and File.txt, and on NTFS (or a default macOS volume) the
        // second silently destroys the first, exit 0, no message.
        //
        // Two things this must NOT do. It must not fire on a genuine duplicate
        // name -- the same spelling twice is legal tar and the last copy wins by
        // design. And it must not guess whether the filesystem folds case: on
        // Linux those two names are distinct files and refusing would be wrong.
        // So a folded hit with a different spelling is only a collision if the
        // path we are about to write already exists, which is the filesystem
        // answering the question instead of us assuming it.
        //
        // 大小寫摺疊後的路徑 -> 實際寫出的拼法。用於偵測「同一封存的兩個成員因目的地
        // 檔案系統摺疊大小寫而落到同一個檔案」：來自 Linux 的封存可同時持有 file.txt
        // 與 File.txt，在 NTFS（或預設設定的 macOS 卷宗）上，後者會無聲摧毀前者，
        // 離開碼 0、毫無訊息。
        //
        // 有兩件事它絕不能做。不得對真正的同名成員觸發——相同拼法出現兩次是合法的 tar，
        // 且依設計由最後一份勝出。也不得「猜測」檔案系統是否摺疊大小寫：在 Linux 上那
        // 兩個名稱是相異檔案，擋下它是錯的。故「摺疊後相同但拼法不同」唯有在即將寫入的
        // 路徑已經存在時才算碰撞——那是由檔案系統回答此問題，而非由我們假設。
        var foldedWritten: [String: String] = [:]

        func skipData(_ size: UInt64) throws {
            // `+ TAR_BLOCK - 1` is the same overflow as `+ 511` in another spelling, which is why
            // grepping for the literal 511 missed this site and the two scanners. This one is
            // reached by -t on a regular file, by typeflag g, and by any member whose pax
            // `size=` record overrode the header, so it is the widest of the three.
            // `+ TAR_BLOCK - 1` 與 `+ 511` 是同一個溢位的另一種拼法，這也是用字面 511 搜尋時漏掉
            // 本處與另兩個掃描器的原因。此處會由 -t 對一般檔案、typeflag g，以及任何以 pax `size=`
            // 覆寫標頭長度的成員走到，是三者中涵蓋最廣的一處。
            guard let padded = tarPaddedLength(size) else {
                throw TarError.format("member size out of range / 成員長度超出範圍")
            }
            guard try copyExactly(UInt64(padded), to: nil) else {
                throw TarError.format("truncated archive / 檔案不完整")
            }
        }

        // A source shorter than one header block is not an empty archive. Zero
        // bytes is -- that is the convention, and bsdtar agrees -- but 100 bytes
        // of arbitrary data was read the same way: nothing was examined, `-t`
        // printed nothing and exited 0, so an unrecognised file passed for a
        // valid empty one. The boundary was exact at 512, because that is where
        // the first readExactly could finally fail on content rather than on
        // length. bsdtar rejects every size below it with "Unrecognized archive
        // format".
        // 短於一個標頭區塊的來源並不是空封存。零位元組才是——那是慣例，bsdtar 亦同——
        // 但 100 位元組的任意資料先前被以相同方式看待：不檢查任何東西，`-t` 不印任何
        // 內容並以 0 結束，於是一個無法辨識的檔案被當成合法的空封存。分界點精確落在
        // 512，因為那正是第一次 readExactly 得以因「內容」而非因「長度」失敗之處。
        // bsdtar 對其下的每一種大小都以「Unrecognized archive format」拒絕。
        // Directories this extraction has already shown not to be symlinks.
        // 本次解壓已確認不是 symlink 的目錄。
        var clearedDirs = VerifiedDirectories()
        while true {
            guard let block = readExactly(TAR_BLOCK) else {
                // Ran out mid-block. Zero bytes left means the source ended on a
                // clean boundary, which for an empty file is a legal empty
                // archive. Anything left is a partial header: the source is
                // shorter than one block, or ends part-way through one.
                // 在區塊中途耗盡。餘 0 表示來源在乾淨的邊界結束，對空檔案而言即合法的
                // 空封存。有殘餘則代表標頭不完整：來源短於一個區塊，或在區塊中途結束。
                if leftover > 0 {
                    throw TarError.format("not an archive: ends after \(leftover) bytes, mid-header / 並非封存：於第 \(leftover) 位元組處中止，標頭不完整")
                }
                break
            }
            if block.allSatisfy({ $0 == 0 }) {
                zeroBlocks += 1
                if zeroBlocks >= 2 && !options.ignoreZeros { break }
                continue
            }
            zeroBlocks = 0
            let h = [UInt8](block)

            // checksum verify / 校驗和驗證
            var sum: UInt64 = 0
            for i in 0..<TAR_BLOCK { sum += UInt64(i >= 148 && i < 156 ? UInt8(ascii: " ") : h[i]) }
            let stored = parseTarNumber(h[148..<156])
            guard sum == stored else {
                throw TarError.format("header checksum mismatch / 標頭校驗和不符")
            }

            func str(_ range: Range<Int>) -> String {
                let slice = h[range]
                let end = slice.firstIndex(of: 0) ?? range.upperBound
                return String(decoding: slice[range.lowerBound..<end], as: UTF8.self)
            }
            var name = str(0..<100)
            let prefix = str(345..<500)
            if !prefix.isEmpty { name = prefix + "/" + name }
            // UInt32(_:) traps on anything above UInt32.max, and the 8-byte mode field is
            // base-256 capable, so it can carry one. The 2026-10-22 review's fixture holds
            // 80 00 00 01 00 00 00 00 == 2^32, one past the limit, and crashed -t with an
            // illegal instruction (exit 132) on an archive whose checksum verified.
            // UInt32(_:) 遇到超過 UInt32.max 的值會 trap，而 8 位元組的 mode 欄支援 base-256，
            // 帶得出這種值。2026-10-22 審查的夾具是 80 00 00 01 00 00 00 00 == 2^32，剛好超出
            // 上限一，就讓一個校驗和正確的封存把 -t 以非法指令打掛（exit 132）。
            guard let rawMode = UInt32(exactly: parseTarNumber(h[100..<108])) else {
                throw TarError.format("mode field out of range / mode 欄位超出範圍")
            }
            // Keep only the permission bits. Fitting in UInt32 is not enough: Darwin's mode_t
            // is UInt16, so every later `mode_t(mode)` trapped on a value of 0o200000 or more,
            // a plain octal field with a valid checksum (2026-10-31 review H4, exit 133). The
            // high bits are file-type bits some writers copy from st_mode; bsdtar ignores them.
            // 只留權限位元。能放進 UInt32 還不夠：Darwin 的 mode_t 是 UInt16，其後每個
            // `mode_t(mode)` 遇到 0o200000 以上的值都會 trap——那只是一個校驗和正確的普通八進位
            // 欄位（2026-10-31 審查 H4，exit 133）。高位是部分工具從 st_mode 照抄的檔案型別位元，
            // bsdtar 也忽略它們。
            let mode = rawMode & 0o7777
            var size = parseTarNumber(h[124..<136])
            let headerMtime = parseTarNumber(h[136..<148])
            let typeflag = h[156]
            var linkname = str(157..<257)

            switch typeflag {
            case UInt8(ascii: "x"):     // pax extended header / pax 擴充標頭
                guard let padded = tarPaddedLength(size) else {
                    throw TarError.format("pax header size out of range / pax 標頭長度超出範圍")
                }
                guard size <= tarExtendedHeaderMax else {
                    throw TarError.format("pax header too large (\(size) bytes) / pax 標頭過大（\(size) 位元組）")
                }
                guard let data = readExactly(padded) else {
                    throw TarError.format("truncated pax header / pax 標頭不完整")
                }
                let records = data.prefix(Int(size))
                var pos = records.startIndex
                while pos < records.endIndex {
                    // `len` counts the whole record, so it must at least reach past the
                    // space to a trailing "\n": pos + len >= sp + 2. Without that check a
                    // too-small length made the slice below upside down and trapped; and
                    // `len <= endIndex - pos` replaces `pos + len <= endIndex`, which could
                    // itself overflow for a huge length. Same guard at the two other pax
                    // parsers (scanTarEntries, runDelete). (2026-09-27 review.)
                    // `len` 是整筆記錄的長度，所以至少要越過空白到結尾的 "\n"：
                    // pos + len >= sp + 2。少了這個檢查，過小的長度會讓下方的切片上下顛倒而
                    // trap；另外以 `len <= endIndex - pos` 取代 `pos + len <= endIndex`，後者
                    // 在長度極大時本身就會溢位。另外兩處 pax 解析（scanTarEntries、runDelete）
                    // 採同一個守門。（2026-09-27 審查）
                    guard let sp = records[pos...].firstIndex(of: UInt8(ascii: " ")),
                          let len = Int(String(decoding: records[pos..<sp], as: UTF8.self)),
                          len > 0, len <= records.endIndex - pos, pos + len >= sp + 2 else { break }
                    let rec = records[sp + 1..<pos + len - 1]   // strip trailing "\n"
                    if let eq = rec.firstIndex(of: UInt8(ascii: "=")) {
                        let key = String(decoding: rec[rec.startIndex..<eq], as: UTF8.self)
                        let val = String(decoding: rec[rec.index(after: eq)...], as: UTF8.self)
                        // 名稱截在第一個 NUL，讓每道檢查看到的就是 C 呼叫實際收到的字串。0.1.4 保留
                        // NUL：`..\0AAAA/` 不等於 ".."、通過 ".." 檢查，而任何 C 呼叫收到的都是 `..`。
                        // macOS 上 FileManager 拒絕含 NUL 的路徑，所以實測沒有寫到 -C 之外；但檢查與
                        // 動作看到不同的名稱，安全就只靠那個巧合。GNU L/K 同理，見下方。
                        // （2026-10-31 審查 M17）
                        // A name ends at its first NUL, so every check sees the string the C
                        // calls receive. 0.1.4 kept the NUL: `..\0AAAA/` is not "..", passed the
                        // ".." check, and every C call received `..`. On macOS FileManager refuses
                        // a path holding a NUL, so nothing landed outside -C as measured; but with
                        // the check and the action seeing different names, safety rested on that
                        // accident. The same for GNU L/K below. (2026-10-31 review M17)
                        let name = String(decoding: rec[rec.index(after: eq)...].prefix(while: { $0 != 0 }), as: UTF8.self)
                        switch key {
                        case "path":     paxPath = name
                        case "linkpath": paxLink = name
                        case "size":     paxSize = UInt64(val)
                        // A pax `mtime` record was read and dropped until 2026-09-17,
                        // so every entry kept its header field instead. Two ways that
                        // is wrong, both measured on Windows with rc=0 and no output:
                        // a fixture holding `mtime=1700000000` over a zero field
                        // extracted as 1970, and a GNU tar pax archive dated 2300 --
                        // which must use the record, since 8^11 s ends in 2242 --
                        // extracted as 1970 too. GNU tar honoured both.
                        //
                        // The value is decimal seconds with an optional fraction
                        // ("1789598174.9740288" is what GNU tar writes); the fraction
                        // is dropped, as the header field has no room for it either.
                        // A negative (pre-1970) or unparsable value leaves the header
                        // field in effect: UInt64 cannot hold the former, and the rest
                        // of the extractor is UInt64 throughout.
                        //
                        // pax 的 `mtime` 記錄在 2026-09-17 之前是讀到後就丟掉的，於是每個
                        // 項目都沿用標頭欄位。兩種錯法皆於 Windows 實測，rc=0 且無輸出：在
                        // 零欄位上帶 `mtime=1700000000` 的 fixture 解出為 1970 年；GNU tar
                        // 寫出、日期為 2300 年的 pax 封存——8^11 秒止於 2242 年，故必須靠
                        // 該記錄——同樣解出為 1970 年。GNU tar 兩者皆正確。
                        //
                        // 值為十進位秒數，可帶小數（GNU tar 寫的是 "1789598174.9740288"）；
                        // 小數捨去，標頭欄位同樣沒有容納它的空間。負值（1970 年之前）或無法
                        // 解析的值，沿用標頭欄位：UInt64 表示不了前者，而解壓端通篇都是 UInt64。
                        // The fraction is kept now, as nanoseconds (up to nine digits,
                        // padded on the right: GNU's seven-digit ".9740288" is 974028800 ns),
                        // and restored on extraction. Until 2026-09-27 it was dropped, so a
                        // file came back at whole seconds even though swift_tar itself now
                        // writes the fraction, and bsdtar restores it.
                        // 小數部分現在會保留為奈秒（至多九位，右側補零：GNU 的七位
                        // ".9740288" 即 974028800 ns），並在解壓時還原。2026-09-27 之前它被捨去，
                        // 所以檔案解出後只有整秒——即使 swift_tar 自己現在會寫入小數，而
                        // bsdtar 會還原它。
                        case "mtime":
                            let parts = val.split(separator: ".", maxSplits: 1,
                                                  omittingEmptySubsequences: false)
                            // Signed: "-1.5" is a time before 1970 and means sec -2 plus 0.5 s, so a
                            // negative value with a fraction borrows one second. swift_tar and
                            // bsdtar write such records; until 2026-10-31 the reader refused the
                            // "-" and fell back to the header field, 0, so the file came out dated
                            // 1970-01-01.
                            // 有號：「-1.5」是 1970 年以前的時間，等於 sec -2 加 0.5 秒，所以帶小數的
                            // 負值要借一秒。swift_tar 與 bsdtar 都會寫這種記錄；2026-10-31 之前讀取端
                            // 不接受「-」而退回標頭欄位的 0，檔案於是被標成 1970-01-01。
                            // A number too large for Int64 is still a number: it becomes Int64.max,
                            // which no setter accepts, so it is reported as that member's error as
                            // before -- not dropped in favour of the header field.
                            // 超出 Int64 的數字仍是數字：它成為 Int64.max，任何設定函式都不接受，所以
                            // 照舊回報為該成員的錯誤——而不是被丟掉、改用標頭欄位。
                            if let whole = parts.first, Int64(whole) == nil, UInt64(whole) != nil {
                                paxMtime = tarMtimeOutOfRange
                                paxMtimeNanos = 0
                            } else if let whole = parts.first, let v = Int64(whole) {
                                paxMtime = v
                                paxMtimeNanos = 0
                                if parts.count == 2 {
                                    let digits = parts[1].prefix(9)
                                    if !digits.isEmpty, digits.allSatisfy({ ("0"..."9").contains($0) }),
                                       let n = UInt32(digits) {
                                        var scale: UInt32 = 1
                                        for _ in digits.count..<9 { scale *= 10 }
                                        paxMtimeNanos = n * scale
                                        if whole.hasPrefix("-") && paxMtimeNanos != 0 {
                                            paxMtime = v - 1
                                            paxMtimeNanos = 1_000_000_000 - paxMtimeNanos
                                        }
                                    }
                                }
                            }
                        default:         break
                        }
                    }
                    pos += len
                }
                continue
            case UInt8(ascii: "g"):     // pax global header: skip / 全域標頭：略過
                try skipData(size)
                continue
            case UInt8(ascii: "L"):     // GNU long name / GNU 長檔名
                guard let padded = tarPaddedLength(size) else {
                    throw TarError.format("GNU longname size out of range / GNU 長檔名長度超出範圍")
                }
                guard size <= tarExtendedHeaderMax else {
                    throw TarError.format("GNU longname too large (\(size) bytes) / GNU 長檔名過大（\(size) 位元組）")
                }
                guard let data = readExactly(padded) else {
                    throw TarError.format("truncated GNU longname / GNU 長檔名不完整")
                }
                // 截在第一個 NUL，見上方 pax path（審查 M17）。/ Ends at the first NUL; see pax path above (review M17).
                gnuLongName = String(decoding: data.prefix(Int(size)).prefix(while: { $0 != 0 }), as: UTF8.self)
                continue
            case UInt8(ascii: "K"):     // GNU long linkname / GNU 長連結名
                guard let padded = tarPaddedLength(size) else {
                    throw TarError.format("GNU longlink size out of range / GNU 長連結名長度超出範圍")
                }
                guard size <= tarExtendedHeaderMax else {
                    throw TarError.format("GNU longlink too large (\(size) bytes) / GNU 長連結名過大（\(size) 位元組）")
                }
                guard let data = readExactly(padded) else {
                    throw TarError.format("truncated GNU longlink / GNU 長連結名不完整")
                }
                gnuLongLink = String(decoding: data.prefix(Int(size)).prefix(while: { $0 != 0 }), as: UTF8.self)
                continue
            default:
                break
            }

            // apply pax / GNU overrides, then reset them / 套用 pax 與 GNU 覆寫後歸零
            if let p = paxPath { name = p }
            if let l = paxLink { linkname = l }
            if let s = paxSize { size = s }
            let mtime = paxMtime ?? Int64(bitPattern: headerMtime)
            // The header field holds whole seconds only; a fraction exists only with a pax record.
            // 標頭欄位只有整秒；只有帶 pax 記錄時才有小數。
            let mtimeNanos: UInt32 = paxMtime != nil ? paxMtimeNanos : 0
            paxPath = nil; paxLink = nil; paxSize = nil; paxMtime = nil; paxMtimeNanos = 0
            if let n = gnuLongName { name = n; gnuLongName = nil }
            if let l = gnuLongLink { linkname = l; gnuLongLink = nil }

            let isDir = typeflag == UInt8(ascii: "5") || name.hasSuffix("/")
            // 這個成員的 size 是否代表後面跟著資料。每一條路徑——列表、-O、每個守門、每個型別
            // 分支——都必須用這同一個答案，否則同一個封存在不同路徑上讀到不同的成員序列，
            // `-t` 就看不到 `-x` 會寫出的東西。規則依 bsdtar 3.8.8 實測（2026-10-31）：目錄
            // （含以 "/" 結尾的類型 0）與類型 1–6 的 size 不帶資料，其餘類型都帶。
            // 0.1.4 中守門略過資料、型別分支卻不略過，而 `-t` 只略過類型 0/7。（2026-10-31 審查 M7）
            // Whether this member's size means data follows. Every path -- listing,
            // -O, each guard, each type branch -- must use this one answer, or the
            // same archive yields different member sequences on different paths and
            // `-t` cannot see what `-x` writes. Rule as measured on bsdtar 3.8.8
            // (2026-10-31): a directory (a type 0 ending in "/" included) and types
            // 1-6 carry no data; every other type does. In 0.1.4 the guards
            // skipped data that the type branches did not, and `-t` skipped only
            // types 0/7. (2026-10-31 review M7)
            let hasData = !isDir && !(UInt8(ascii: "1")...UInt8(ascii: "6")).contains(typeflag)
            // 命令列上的成員名稱，列表、-O 與解出皆適用：完全相符，或位在該目錄之下，與 GNU tar
            // 相同（不展開萬用字元）。0.1.4 完全忽略它們：`-xf t.tar b.log` 解出整個封存並以 0
            // 結束。找不到的名稱在最後回報。（2026-10-31，比較文件發現，N2）
            // Member operands, for listing, -O and extraction alike: an exact match or
            // anything under that directory, as GNU tar does (no wildcards). 0.1.4 ignored
            // them entirely: `-xf t.tar b.log` extracted the whole archive and exited 0.
            // Names never matched are reported at the end. (2026-10-31, found by the
            // comparison document, N2)
            if !selection.isEmpty {
                let key = TarReader.selectionKey(name)
                guard let hit = selection.first(where: { key == $0 || key.hasPrefix($0 + "/") }) else {
                    if hasData { try skipData(size) }
                    continue
                }
                selected.insert(hit)
            }
            // --exclude, for listing and extraction alike; see memberIsExcluded.
            // --exclude，列表與解出皆適用；見 memberIsExcluded。
            if TarReader.memberIsExcluded(name, isDirectory: isDir) {
                if hasData { try skipData(size) }
                continue
            }
            // 列表用與解出相同的 hasData（見上方）。/ Listing uses the same hasData as extraction (above).
            guard options.extract else {
                print(TarReader.displayName(name))
                if hasData { try skipData(size) }
                continue
            }

            // nil means the name tried to escape; empty means it resolved to the
            // destination itself, which "./" does -- the first entry of every
            // archive written as `tar -C dir .`. Only the first deserves a
            // warning: calling an ordinary "./" entry "unsafe" would put a
            // security-shaped message on almost every archive, which is how
            // people learn to ignore the real ones.
            // nil 代表該名稱意圖逃逸；空字串代表它解析為目的地本身，`./` 即屬此類
            // ——凡是以 `tar -C dir .` 寫出的封存，其第一個項目都是它。只有前者值得
            // 警告：把尋常的 `./` 項目稱為「不安全」，等於在幾乎每個封存上都掛一則
            // 安全性質的訊息，而那正是人們學會忽略真警告的方式。
            guard let safeRel = TarReader.safeRelativePath(name) else {
                skipMember("swift_tar: skipping unsafe path '\(name)' / 略過不安全路徑 '\(name)'")
                if hasData { try skipData(size) }
                continue
            }
            guard !safeRel.isEmpty else {
                if hasData { try skipData(size) }
                continue
            }
            guard let rel = TarReader.stripComponents(safeRel, count: options.stripComponents),
                  !rel.isEmpty else {
                if hasData { try skipData(size) }
                continue
            }
            // --no-links (see tarNoLinks). After the unsafe-name check, so a link named
            // `../x` is still refused and counted as unsafe; not a skip for --strict. With
            // -O nothing reaches the disk anyway, so there is nothing to report.
            // --no-links（見 tarNoLinks）。放在不安全名稱檢查之後，所以名為 `../x` 的連結仍以不安全
            // 拒絕並計數；不算 --strict 的略過。-O 本來就不寫磁碟，因此沒有可回報的東西。
            if tarNoLinks, !options.toStdout,
               typeflag == UInt8(ascii: "1") || typeflag == UInt8(ascii: "2") {
                let kind = typeflag == UInt8(ascii: "2") ? ("symlink", "符號連結") : ("hardlink", "硬連結")
                eprint("swift_tar: skipping link '\(name)' (\(kind.0) -> \(linkname)) / 略過連結 '\(name)'（\(kind.1) -> \(linkname)）")
                if hasData { try skipData(size) }
                continue
            }
            if options.verbose {
                print("x \(TarReader.displayName(rel))")
            }
            let dest = options.destDir.isEmpty ? rel : options.destDir + "/" + rel

            // Refuse to write through a symlink planted by an earlier entry in
            // this same archive. See passesThroughSymlink for the two-entry
            // attack this stops.
            // 拒絕穿過「同一封存中較早項目所植入的 symlink」寫入。該兩項目攻擊的說明見
            // passesThroughSymlink。
            if TarReader.passesThroughSymlink(dest: dest, below: options.destDir,
                                              cleared: &clearedDirs) {
                skipMember("swift_tar: skipping '\(rel)': path passes through a symlink / 略過 '\(rel)'：路徑穿過 symlink")
                if hasData { try skipData(size) }
                continue
            }

            // -so is handled before any filesystem call: no parent directories,
            // no symlinks, no hardlinks, nothing removed. Only the contents of
            // regular members reach stdout; every other entry type is skipped,
            // which is what bsdtar -O does.
            // -so 在任何檔案系統呼叫之前處理：不建上層目錄、不建符號連結與硬連結、
            // 不刪除任何東西。僅一般成員的內容會送到 stdout，其餘型別一律略過，
            // 與 bsdtar -O 的行為相同。
            if options.toStdout {
                switch typeflag {
                case UInt8(ascii: "0"), 0, UInt8(ascii: "7"):
                    if isDir { continue }
                    guard try copyExactly(size, to: FileHandle.standardOutput) else {
                        throw TarError.format("truncated file data / 檔案資料不完整")
                    }
                    let rem = Int(size % UInt64(TAR_BLOCK))
                    if rem != 0 { _ = readExactly(TAR_BLOCK - rem) }
                default:
                    if hasData { try skipData(size) }
                }
                continue
            }

            // 父目錄以字串切分求得，不走 NSString 的路徑 API。
            //
            // `(dest as NSString).deletingLastPathComponent` 在 Linux 的
            // swift-corelibs-foundation 上，對**相對**路徑會以 SIGILL 崩潰，堆疊停在
            // `String._startOfLastPathComponent`。而 dest 恰好在未給 `-C` 時就是相對
            // 路徑——上方那一行是 `options.destDir.isEmpty ? rel : ...`，且 tar 的目錄
            // 成員帶尾斜線，於是 `t/` 這種值會直接讓行程死掉。
            //
            // 症狀因此是：先 cd 進目的地再 `swift_tar -x -f a.tar` 整個崩潰，而
            // `swift_tar -x -f a.tar -C dir` 完全正常。macOS 走 Apple 的 Foundation，
            // 不受影響，所以這件事在 macOS 上一次也測不出來。multiscp 一律傳 `-C`，
            // 這是整個網格都沒有察覺它的原因。
            //
            // The parent comes from a string split rather than NSString's path API.
            //
            // `(dest as NSString).deletingLastPathComponent` crashes with SIGILL on
            // Linux's swift-corelibs-foundation for a *relative* path, with the
            // stack ending in `String._startOfLastPathComponent`. And dest is
            // exactly that when no `-C` is given -- the line above reads
            // `options.destDir.isEmpty ? rel : ...`, and tar stores directory
            // members with a trailing slash, so a value like `t/` killed the
            // process outright.
            //
            // The symptom is therefore that `cd dest && swift_tar -x -f a.tar`
            // crashes while `swift_tar -x -f a.tar -C dest` is fine. macOS uses
            // Apple's Foundation and never sees it, so this could not be caught
            // there. multiscp always passes `-C`, which is why the whole mesh
            // stayed unaware of it.
            let parent: String = {
                var trimmed = dest
                while trimmed.count > 1, trimmed.hasSuffix("/") { trimmed.removeLast() }
                guard let slash = trimmed.lastIndex(of: "/") else { return "" }
                if slash == trimmed.startIndex { return "/" }
                return String(trimmed[trimmed.startIndex..<slash])
            }()
            if !parent.isEmpty {
                // Skip just this member when its parent cannot be made a
                // directory, rather than aborting: the rest of the archive is
                // unaffected and should still land. The POSIX side used to
                // ignore the failure entirely (`try?`), so the real cause was
                // never reported and the member died later with ENOENT.
                // 父目錄無法建立時只略過此成員而不中止整次執行：封存其餘部分不受影響，
                // 理應照常落地。POSIX 端原本完全忽略該失敗（`try?`），因此真正的原因
                // 從未被回報，而該成員稍後才以 ENOENT 死去。
                guard ensureDirectory(parent, below: options.destDir) else {
                    skipMember("swift_tar: skipping '\(rel)': cannot make '\(parent)' a directory / 略過 '\(rel)'：無法使 '\(parent)' 成為目錄")
                    if hasData { try skipData(size) }
                    continue
                }
            }

            switch typeflag {
            case UInt8(ascii: "5"):
                // A symlink at `dest` itself is replaced, never followed. passesThroughSymlink
                // checks only the parents and ensureDirectory's fileExists follows a link, so
                // `l -> <outside>` then `l/` made the chmod below change a directory outside
                // -C, exit 0 (2026-10-31 review H2). bsdtar and GNU tar replace the link with a
                // real directory; removeItem on a symlink removes the link, not its target.
                // `dest` 本身若是 symlink，就取代它而不跟隨。passesThroughSymlink 只檢查上層，而
                // ensureDirectory 的 fileExists 會跟隨連結，於是 `l -> <外部>` 接著 `l/`，讓下方的
                // chmod 改到 -C 之外的目錄並以 0 結束（2026-10-31 審查 H2）。bsdtar 與 GNU tar 都把
                // 連結換成真正的目錄；對 symlink 呼叫 removeItem 移除的是連結本身，不是它的目標。
                if (try? fm.attributesOfItem(atPath: dest))?[.type] as? FileAttributeType == .typeSymbolicLink {
                    if submitted.contains(dest) { pool?.drain() }
                    try? fm.removeItem(atPath: dest)
                    clearedDirs.forget(dest)
                }
                guard ensureDirectory(dest, below: options.destDir) else {
                    skipMember("swift_tar: skipping directory '\(rel)': cannot create it / 略過目錄 '\(rel)'：無法建立")
                    continue
                }
#if !os(Windows)
                chmod(dest, extractedMode(mode))
#endif
                dirTimes.append((dest, mtime, mtimeNanos))
            case UInt8(ascii: "2"):
                // A queued write to the same name must land before removeItem,
                // or the worker would recreate the file after the symlink was
                // put there. Platform-independent: the hazard is the queue, not
                // the filesystem.
                // 同名寫入若仍在佇列，須先落地才能 removeItem，否則 worker 會在
                // 符號連結建立之後又把檔案寫回去。與平台無關：危險來自佇列本身，
                // 不是檔案系統。
                guard clearForLink(dest) else {
                    skipMember("swift_tar: skipping symlink '\(rel)': a non-empty directory is already there / 略過符號連結 '\(rel)'：該處已有非空目錄")
                    continue
                }
#if os(Windows)
                if !winCreateSymlink(dest: dest, target: linkname) { skippedMembers += 1 }
#else
                if symlink(linkname, dest) != 0 {
                    throw TarError.io("symlink failed for '\(dest)' / 建立符號連結失敗")
                }
#endif
                // dest is now a symlink, so drop whatever the cache concluded
                // about it. This is bookkeeping about swift_tar's own data
                // structure and has nothing to do with the platform, but it
                // used to sit inside the POSIX branch.
                //
                // The comment here used to say no test could make this line
                // matter, because replacing an existing directory with a
                // symlink fails earlier in symlink() itself and the run stops --
                // adding "that is a side effect, not a designed guarantee, so
                // the line stays rather than resting the cache's safety on an
                // accident." That reasoning was right and the placement made it
                // moot: on Windows there is no symlink() to refuse, and
                // FileManager.createSymbolicLink replaces the directory
                // happily. The accident the comment declined to rely on is a
                // POSIX accident, and Windows never had it.
                //
                // Measured 2026-09-04: with this line unreachable there,
                // test_blind_findings' "a symlink replacing a directory written
                // earlier in the same archive" failed on Windows alone -- every
                // other traversal guard passed. A stale cache entry said the
                // path was a cleared directory, so the member after the link
                // was written through it.
                //
                // dest 現已是 symlink，故丟棄快取對它的結論。這是關於 swift_tar 自身
                // 資料結構的簿記，與平台無關，但它原本被放在 POSIX 分支裡面。
                //
                // 此處的註解原本寫著「沒有測試能讓這一行產生作用」，理由是以 symlink
                // 取代既有目錄會更早在 symlink() 本身失敗而中止，並補充「那並非設計上的
                // 保證而是副作用，因此保留此行，不讓快取的安全性建立在一個意外之上」。
                // 那個推理是對的，而它的擺放位置讓它落空了：Windows 上沒有 symlink()
                // 可以拒絕，FileManager.createSymbolicLink 會直接取代該目錄。那個註解
                // 不願依賴的「意外」是 POSIX 的意外，Windows 從來就沒有。
                //
                // 2026-09-04 實測：這一行在該處無法執行時，test_blind_findings 的
                // 「同一封存中稍早寫入的目錄被符號連結取代」單獨在 Windows 上失敗，而
                // 其餘每一項 traversal 守門都通過。過期的快取項目宣稱該路徑是已清空的
                // 目錄，於是連結之後的那個成員就穿過它寫了出去。
                clearedDirs.forget(dest)
                // A symlink's own mtime was left at "now". Every other entry
                // type here restores it -- the FIFO case below, the regular
                // file's futimens, the directory pass -- so a link was the one
                // thing an extraction could not reproduce. bsdtar restores it,
                // which is what makes the difference visible: extracting the
                // same archive with both tools gave trees that differed only in
                // link mtimes, and lz4bench's manifest comparison read that as
                // the two codecs disagreeing.
                //
                // utimensat with AT_SYMLINK_NOFOLLOW, not FileManager's
                // setAttributes: the latter follows the link and would stamp
                // the TARGET, silently corrupting a file the archive never
                // asked to modify.
                //
                // 符號連結自身的 mtime 原本停在「現在」。此處其他每一種項目都會還原它
                // ——下方的 FIFO 分支、一般檔的 futimens、目錄的收尾——唯獨連結是解壓
                // 重現不出來的那一個。bsdtar 會還原，這正是差異得以顯現的原因：以兩種
                // 工具解開同一個封存，得到的樹只在連結的 mtime 上不同，而 lz4bench 的
                // manifest 比對把它讀成「兩個 codec 結果不一致」。
                //
                // 使用 utimensat 加 AT_SYMLINK_NOFOLLOW，而非 FileManager 的
                // setAttributes：後者會跟隨連結，改到*目標檔*的 mtime，無聲地動了封存
                // 從未要求修改的檔案。
                //
                // Windows 端的等價作法是以 FILE_FLAG_OPEN_REPARSE_POINT 開啟該連結本身
                // 再 SetFileTime。原本這整段（連同上面的快取失效）都在 POSIX 分支內，
                // 因此 Windows 的連結 mtime 停在「現在」——test_touch_alias 在該處以
                // 「expected 2020, got 2026」失敗，而其他三個節點通過。
                //
                // The Windows equivalent opens the link itself with
                // FILE_FLAG_OPEN_REPARSE_POINT and calls SetFileTime. This whole
                // block, like the cache invalidation above it, used to live
                // inside the POSIX branch, so a link's mtime stayed at "now" on
                // Windows -- test_touch_alias failed there with "expected 2020,
                // got 2026" while the other three nodes passed.
                if options.restoreMtime {
#if os(Windows)
                    winSetLinkMtime(dest, mtime, mtimeNanos)
#else
                    // `exactly:` for the trap described at "mtimeOutOfRange" in
                    // posixWriteFile. An out-of-range value is skipped rather than
                    // reported, which is this branch's existing policy for a failed
                    // utimensat, not a new one.
                    // 使用 `exactly:`，理由見 posixWriteFile 中的「mtimeOutOfRange」。超出範圍
                    // 的值是略過而非回報，那是本分支對 utimensat 失敗的既有政策，並非新訂。
                    posixSetTimes(dest, mtime, mtimeNanos)
#endif
                }
            case UInt8(ascii: "6"):
#if os(Windows)
                // Windows has no FIFOs at all, so this is reported and skipped
                // rather than failed: an archive holding one is a perfectly
                // ordinary archive, and the rest of it extracts correctly. The
                // exit code is deliberately left alone, matching how a skipped
                // unsupported type has always behaved.
                // Windows 完全沒有 FIFO，故此處回報後略過而非失敗：含有 FIFO 的封存
                // 是再尋常不過的封存，其餘部分都能正確解出。離開碼刻意不變，與一向
                // 略過未支援型別的作法一致。
                skipMember("swift_tar: skipping FIFO '\(rel)': Windows has no FIFOs / 略過 FIFO '\(rel)'：Windows 沒有 FIFO")
#else
                // Same queue hazard as the symlink case: a pool write to this
                // name must land first, or the worker recreates a regular file
                // on top of the pipe we are about to make.
                // 與 symlink 相同的佇列風險：同名的寫入池工作須先落地，否則 worker
                // 會在我們即將建立的管線之上又蓋回一個一般檔案。
                guard clearForLink(dest) else {
                    skipMember("swift_tar: skipping FIFO '\(rel)': a non-empty directory is already there / 略過 FIFO '\(rel)'：該處已有非空目錄")
                    continue
                }
                if mkfifo(dest, extractedMode(mode)) != 0 {
                    // Warn and carry on rather than throw. Not every filesystem
                    // has FIFOs -- DrvFs under /mnt/c, FAT and exFAT do not --
                    // and extracting there is a normal thing to do. Aborting the
                    // whole run over one unsupported entry would rebuild exactly
                    // the failure fixed in 1eb21d4, where a single unwritable
                    // member left every later one stale.
                    // 警告後繼續，而非丟出例外。並非每個檔案系統都有 FIFO——/mnt/c 的
                    // DrvFs、FAT 與 exFAT 都沒有——而解出到那些地方是尋常操作。為單一
                    // 不支援的項目中止整次執行，等於重建 1eb21d4 修掉的那個失敗：一個
                    // 寫不進去的成員讓其後每一個都停在舊內容。
                    skipMember("swift_tar: cannot create FIFO '\(rel)' (errno \(errno)) / 無法建立 FIFO '\(rel)'")
                    continue
                }
                // mkfifo's mode argument is masked by umask, exactly as open's
                // is (see posixWriteFile). Without this chmod a 0666 pipe comes
                // out 0666 & ~umask, which is a silent difference from what the
                // archive recorded.
                // mkfifo 的 mode 參數會被 umask 遮罩，與 open 完全相同（見
                // posixWriteFile）。少了這個 chmod，0666 的管線會變成 0666 & ~umask，
                // 與封存所記錄的內容產生一個無聲的差異。
                chmod(dest, extractedMode(mode))
                if options.restoreMtime {
                    posixSetTimes(dest, mtime, mtimeNanos)
                }
#endif
            case UInt8(ascii: "1"):
                // Say so when the target is refused. This guard used to drop the
                // entry with a bare `continue`: a hardlink aimed at
                // ../../../secret produced no stdout, no stderr and exit 0, so a
                // caller could not tell the archive had been altered at all.
                // The same tool already warns when a hardlink target is merely
                // missing, which made the security-relevant case the quiet one.
                // GNU tar reports both and exits 2.
                // 目標遭拒時要說出來。此守門原本以裸 `continue` 丟棄項目：指向
                // ../../../secret 的硬連結不產生任何 stdout 與 stderr，離開碼為 0，
                // 呼叫端因而完全無從得知封存曾被更動。同一支程式對「目標僅是不存在」
                // 的硬連結早已會發出警告，於是與安全相關的那個案例反而是沉默的那個。
                // GNU tar 兩者皆回報並以 2 結束。
                guard let safeLink = TarReader.safeRelativePath(linkname),
                      let strippedLink = TarReader.stripComponents(safeLink, count: options.stripComponents),
                      !strippedLink.isEmpty else {
                    skipMember("swift_tar: skipping hardlink '\(rel)': unsafe target '\(linkname)' / 略過硬連結 '\(rel)'：目標不安全 '\(linkname)'")
                    continue
                }
                let target = options.destDir.isEmpty ? strippedLink : options.destDir + "/" + strippedLink
                // The target's name being clean is not enough: a directory on the way
                // to it can be a symlink this archive planted, and then link() makes
                // `dest` a second name for a file outside the destination. The same
                // guard the member's own path gets, applied to the target's path.
                // GNU tar 1.35 and bsdtar 3.5.3 both refuse. (2026-09-27 review.)
                // 目標名稱乾淨並不足夠：通往它的某一層目錄可能是本封存植入的 symlink，
                // 此時 link() 會讓 `dest` 成為目的地之外某個檔案的第二個名字。對目標路徑
                // 套用與成員自身路徑相同的守門。GNU tar 1.35 與 bsdtar 3.5.3 都拒絕。
                if TarReader.passesThroughSymlink(dest: target, below: options.destDir,
                                                  cleared: &clearedDirs) {
                    skipMember("swift_tar: skipping hardlink '\(rel)': target '\(linkname)' passes through a symlink / 略過硬連結 '\(rel)'：目標 '\(linkname)' 穿過 symlink")
                    continue
                }
                // The link target may still be queued in the pool -- barrier
                // before linking, or link(2) fails with ENOENT on a target that
                // is about to exist. Hardlinks are rare, so the drain is cheap.
                // 連結目標可能仍在寫入池佇列——建連結前先屏障，否則 link(2) 會對
                // 一個「即將存在」的目標回 ENOENT。硬連結稀少，drain 成本低。
                pool?.drain()
                guard clearForLink(dest) else {
                    skipMember("swift_tar: skipping hardlink '\(rel)': a non-empty directory is already there / 略過硬連結 '\(rel)'：該處已有非空目錄")
                    continue
                }
                // `dest` may now be a symlink: see linkat below.
                // `dest` 此時可能是 symlink：見下方 linkat。
                clearedDirs.forget(dest)
#if os(Windows)
                if !winCreateHardlink(dest: dest, target: target) { skippedMembers += 1 }
#else
                // linkat with no AT_SYMLINK_FOLLOW, not link(). When the target is
                // itself a symlink, macOS's link() follows it and Linux's does not;
                // on macOS that let `L -> ../escape/victim` then `hard H L` make
                // out/H share an inode with a file outside the destination, with no
                // later member needed. linkat(..., 0) links the symlink itself on
                // both, which is what GNU tar and bsdtar produce: out/H is a symlink.
                // 使用不帶 AT_SYMLINK_FOLLOW 的 linkat，而非 link()。目標本身是 symlink
                // 時，macOS 的 link() 會跟隨它而 Linux 的不會；在 macOS 上這讓
                // `L -> ../escape/victim` 接著 `hard H L` 使 out/H 與目的地之外的檔案
                // 共用 inode，不需要任何後續成員。linkat(..., 0) 在兩者上都連結 symlink
                // 本身，與 GNU tar、bsdtar 的結果相同：out/H 是一個 symlink。
                // 失敗只略過這一個成員，不中止整次解壓：目標不存在（或被 --exclude 排除）時，
                // 0.1.4 在此 throw，其後所有成員都沒寫出。GNU tar 報錯後繼續。（2026-10-31 審查 M13）
                // A failure skips this member only rather than ending the run: with the
                // target missing (or excluded), 0.1.4 threw here and nothing after it was
                // written. GNU tar reports it and carries on. (2026-10-31 review M13)
                if linkat(AT_FDCWD, target, AT_FDCWD, dest, 0) != 0 {
                    let why = String(cString: strerror(errno))
                    skipMember("swift_tar: skipping hardlink '\(rel)' -> '\(linkname)': \(why) / 略過硬連結 '\(rel)' -> '\(linkname)'：\(why)")
                    continue
                }
#endif
            case UInt8(ascii: "0"), 0, UInt8(ascii: "7"):
                if isDir {   // some writers mark dirs with '0' + trailing "/" / 某些工具以 '0'+尾斜線表目錄
#if os(Windows)
                    guard winMakeDirectories(dest) else {
                        throw TarError.io("cannot create directory '\(dest)' / 無法建立目錄 '\(dest)'")
                    }
#else
                    try? fm.createDirectory(atPath: dest, withIntermediateDirectories: true)
#endif
                    dirTimes.append((dest, mtime, mtimeNanos))
                    continue
                }
                // Small files go to the pool, large ones stream inline. The
                // split is not about speed alone: the pool buffers each file
                // whole, so its memory ceiling is inflight × smallFileMax and a
                // multi-gigabyte member must not go through it.
                // 小檔交給寫入池，大檔 inline 串流。這個分界不只為了速度：池會把
                // 每個檔案整份緩衝，記憶體上限為 inflight × smallFileMax，因此
                // 數 GB 的成員絕不能走它。
                var wroteViaPool = false
                if let pool = pool, size <= UInt64(FileWriterPool.smallFileMax) {
                    var data = Data()
                    if size > 0 {
                        guard let d = readExactly(Int(size)) else {
                            throw TarError.format("truncated file data / 檔案資料不完整")
                        }
                        data = d
                    }
                    // No mid-loop failure check. There used to be one here, and
                    // because the workers are asynchronous it made the result a
                    // race: whether a member *after* a failing one got written
                    // depended on when that worker's error became visible.
                    // Measured on Windows with a directory blocking one member,
                    // 10 identical runs: the following member landed in 1 of
                    // them. A nondeterministic tree is worse than either policy,
                    // so the failure is now surfaced only by the drain at the
                    // end of the run -- every member is attempted, each failure
                    // is reported, and the run still exits non-zero. That is
                    // also what GNU tar and bsdtar do.
                    // 此處不做迴圈中的失敗檢查。原本有一個，而因為 worker 是非同步的，
                    // 它使結果成為競態：失敗成員**之後**的成員會不會被寫出，取決於該
                    // worker 的錯誤何時變得可見。在 Windows 上以一個目錄擋住某成員實測，
                    // 相同條件跑 10 次：後續成員只有 1 次落地。不確定的結果比任一種
                    // 政策都糟，故失敗改為僅由執行結尾的 drain 浮現——每個成員都會嘗試、
                    // 每個失敗都會回報，且整次執行仍以非 0 結束。GNU tar 與 bsdtar
                    // 亦是如此。
                    if !submitted.insert(dest).inserted {
                        // Duplicate path: earlier queued write must land first
                        // so the later entry wins (tar overwrite semantics).
                        // 重複路徑：先前佇列中的寫入須先落地，後者才能覆蓋
                        // （tar 的覆蓋語意）。
                        pool.drain()
                    }
                    if let clash = TarReader.caseClash(dest: dest, seen: &foldedWritten,
                                                       drain: { pool.drain() }) {
                        guard options.force else {
                            throw TarError.io(
                                "'\(rel)' would overwrite '\(clash)', written earlier in this archive "
                                + "(the destination does not distinguish case); pass --force to allow it / "
                                + "'\(rel)' 會覆蓋本封存稍早寫出的 '\(clash)'（目的地不區分大小寫）；"
                                + "如要允許請加上 --force")
                        }
                        eprint("swift_tar: warning: '\(rel)' overwrites '\(clash)' (case-insensitive destination) / 警告：'\(rel)' 覆蓋了 '\(clash)'（目的地不區分大小寫）")
                    }
                    pool.submit(dest: dest, data: data, mtime: mtime, mtimeNanos: mtimeNanos, mode: mode)
                    wroteViaPool = true
                } else {
                    // Large file (or list mode): inline streaming. A queued
                    // write to this same name must land first, otherwise the
                    // worker overwrites what is streamed here.
                    // 大檔（或列出模式）：inline 串流。同名的佇列中寫入必須先落地，
                    // 否則 worker 會覆蓋掉此處串流出來的內容。
                    if submitted.contains(dest) { pool?.drain() }
                    clearNonRegular(dest)
                    _ = fm.createFile(atPath: dest, contents: nil)
                    var handle = FileHandle(forWritingAtPath: dest)
                    if handle == nil {
                        // Same read-only destination as posixWriteFile: remove
                        // it and create anew rather than failing the extract.
                        // The attribute has to be cleared first on Windows,
                        // where it blocks the delete as well as the open.
                        // 與 posixWriteFile 相同的唯讀目的地情形：移除後重建，
                        // 而不是讓整個解壓失敗。在 Windows 上必須先清除該屬性，
                        // 因為它同時擋住開檔與刪除。
                        winClearReadOnly(dest)
                        try? fm.removeItem(atPath: dest)
                        _ = fm.createFile(atPath: dest, contents: nil)
                        handle = FileHandle(forWritingAtPath: dest)
                    }
                    guard let out = handle else {
                        throw TarError.io(createFailureMessage(dest, errnoValue: Int32(errno)))
                    }
                    guard try copyExactly(size, to: out) else {
                        throw TarError.format("truncated file data / 檔案資料不完整")
                    }
                    try? out.close()
#if os(Windows)
                    // winSetPathMtime, not setAttributes([.modificationDate:]): a Date is a
                    // double and cannot carry the fraction, so this path restored every pax
                    // `mtime=` as `.000000000`. Discarded rather than reported, which is
                    // this call site's existing policy (it was a `try?`), not a new one.
                    // 用 winSetPathMtime 而非 setAttributes([.modificationDate:])：Date 是
                    // double，帶不住小數，故此路徑把每一筆 pax `mtime=` 都還原成
                    // `.000000000`。失敗時丟棄而不回報，那是本呼叫點的既有政策（原本是
                    // `try?`），並非新訂。
                    if options.restoreMtime {
                        winSetLinkMtime(dest, mtime, mtimeNanos)
                    }
#endif
                }
                let rem = Int(size % UInt64(TAR_BLOCK))
                if rem != 0 { _ = readExactly(TAR_BLOCK - rem) }
#if !os(Windows)
                // Only for the inline path. Applying these here for a pooled
                // file would be both redundant and WRONG: the write may not
                // have happened yet, and by the time it does these path-based
                // calls could be acting on a different file.
                // 僅適用於 inline 路徑。對已入池的檔案在此套用不只多餘，而且是
                // 錯的：該寫入可能尚未發生，而等它發生時，這些以路徑為準的呼叫
                // 可能已作用在另一個檔案上。
                if !wroteViaPool {
                    chmod(dest, extractedMode(mode))
                    if options.restoreMtime {
                        posixSetTimes(dest, mtime, mtimeNanos)
                    }
                }
#endif
            default:
                skipMember("swift_tar: skipping type '\(Character(UnicodeScalar(typeflag)))' entry '\(name)' / 略過未支援型別")
                if hasData { try skipData(size) }
            }
        }

        // Drain remainder so upstream decoder threads can finish cleanly.
        // 把殘餘輸入讀完，讓上游解碼執行緒能正常收尾。
        while autoreleasepool(invoking: {
            ((try? input.read(upToCount: DECODE_CHUNK))?.isEmpty == false)
        }) {}

        // All file writes must land before directory mtimes are applied
        // (each write bumps its parent directory's mtime). This drain is also
        // what surfaces a worker failure: without it, extraction could return
        // success while a write was still in flight or had already failed.
        // 所有檔案寫入須先完成，才能套用目錄 mtime（寫檔會更動父目錄 mtime）。
        // 這個 drain 同時是 worker 失敗的浮現點：少了它，解壓可能在寫入仍在途中
        // 或早已失敗的情況下回報成功。
        if let pool = pool {
            pool.drain()
            if let f = pool.failure { throw TarError.io(f) }
        }

        // Directory mtimes last, deepest first / 目錄 mtime 最後套用、先深後淺
        //
        // Windows 用 `winSetLinkMtime`，不用 `FileManager.setAttributes`：在 Windows 上
        // 後者對**目錄**沒有效果，而且不回報任何錯誤。`try?` 吞掉的不是拋出的例外——它根本
        // 沒有拋，只是沒有做到。因此順序、drain、先深後淺全都正確，而目錄仍然帶著解壓當下
        // 的時間，看起來就像「tar 不保留目錄 mtime」這個設計決定。
        //
        // 實測（2026-09-04，macOS → Windows → macOS 往返，四種 codec 各一次）：來源目錄
        // 設為 2001-02-03，其下檔案設為 2010-11-12。檔案的時間戳逐秒保住，三層目錄全部變成
        // 解壓當下的時間；同一份封存在 macOS 本機解壓則目錄與檔案都正確。**兩端都沒有任何
        // 錯誤輸出，退出碼皆為 0。**
        //
        // 需要的 handle 開法此檔已經有了：`winSetLinkMtime` 為了 symlink 而使用
        // `FILE_FLAG_BACKUP_SEMANTICS`，而那個旗標正是「開啟目錄以設定其屬性」所必需的
        // 同一個。`FILE_FLAG_OPEN_REPARSE_POINT` 對一般目錄無害——沒有 reparse point 可
        // 跟隨時，它就只是開啟該目錄本身。
        //
        // On Windows use `winSetLinkMtime` rather than `FileManager.setAttributes`:
        // there, the latter has no effect on *directories* and reports no error.
        // The `try?` is not swallowing a thrown exception -- nothing is thrown; the
        // call simply does not do it. So the ordering, the drain and the
        // deepest-first sort are all correct and the directories still carry
        // extraction time, which reads like a deliberate decision not to restore
        // directory mtimes at all.
        //
        // Measured 2026-09-04 over a macOS -> Windows -> macOS round trip, once per
        // codec: source directories stamped 2001-02-03 with a file beneath them
        // stamped 2010-11-12. The file's timestamp survived to the second; all
        // three directory levels came back as extraction time. The same archive
        // extracted locally on macOS restored both. Neither side printed anything
        // and both exited zero.
        //
        // The handle this needs already exists in this file: `winSetLinkMtime`
        // opens with `FILE_FLAG_BACKUP_SEMANTICS` for symlinks, and that is the
        // same flag required to open a directory in order to set its attributes.
        // `FILE_FLAG_OPEN_REPARSE_POINT` is harmless on a plain directory -- with
        // no reparse point to follow, it opens the directory itself.
        if options.restoreMtime {
            // Fields by name rather than destructured, which both branches now need:
            // winSetLinkMtime takes nanoseconds as of the sub-second mtime fix, so the two
            // platforms differ only in which setter they call.
            // 以欄位名稱取值而不解構，現在兩個分支都用得到：winSetLinkMtime 自子秒 mtime 修正
            // 起已收奈秒，兩個平台的差別只剩呼叫哪一個設定函式。
            for d in dirTimes.sorted(by: { $0.path.count > $1.path.count }) {
#if os(Windows)
                winSetLinkMtime(d.path, d.mtime, d.nanos)
#else
                posixSetTimes(d.path, d.mtime, d.nanos)
#endif
            }
        }

        // --strict (the default): report skipped members at the very end, after everything
        // else has landed and every directory time is set, so strict changes the exit status
        // and nothing about what gets written.
        // --strict（預設）：在最後才回報略過的成員——其他一切都已落地、目錄時間也都設好之後——
        // 所以嚴格模式只改變退出碼，不改變寫出的內容。
        // 找不到的成員名稱一律是錯誤，不受 --no-strict 影響（GNU tar rc=2、bsdtar rc=1）。
        // A member operand never found is always an error, --no-strict or not (GNU tar rc=2, bsdtar rc=1).
        let missing = selection.filter { !selected.contains($0) }
        for m in missing { eprint("swift_tar: \(m): not found in archive / 封存中找不到 \(m)") }
        if !missing.isEmpty {
            throw TarError.io("\(missing.count) member name(s) not found in archive / 封存中找不到 \(missing.count) 個成員名稱")
        }
        if tarStrict && skippedMembers > 0 {
            throw TarError.io("\(skippedMembers) member(s) skipped; pass --no-strict to exit 0 anyway / 略過了 \(skippedMembers) 個成員；如仍要以 0 結束請加 --no-strict")
        }
    }
}

// =================================================================
// MARK: - CLI / 命令列介面
// =================================================================

private func printTarUsage() {
    // The usage is assembled from segments so the LZFSE-family lines can be
    // excluded from the string literal at COMPILE time under --no-lzfse — a
    // runtime filter would still leave "bvx3" text in the binary.
    // 說明文字以分段組裝，讓 LZFSE 家族說明行在 --no-lzfse 時於「編譯期」自字串
    // 常數排除——僅靠執行期過濾仍會把 "bvx3" 文字留在 binary 內。
    let head = """
    Usage: swift_tar -c|-x|-t|-r|-u|--delete|--identify|--cat [-f <archive>] [codec] [-C <dir>] [-n N] [-v] [files...]
           swift_tar --rgb1-pack --width <W> --height <H> --lat <deg> --lng <deg> --height-m <m> --title <text> --country <text> --creator-email <email> --right <text> --created-ms <unix_ms> -f <out.rgb1> <raw.rgb>
           swift_tar --rgb1-info -f <image.rgb1>
           swift_tar --rgb1-raw -f <image.rgb1> > image.rgb

    Commands:
      -c              : Create an archive / 建立封存檔
      -x              : Extract an archive / 解出封存檔
      -t              : List archive contents / 列出封存內容
      -r              : Append files to the end of an archive (uncompressed
                        tar only; needs a seekable -f archive)
                        將檔案追加到封存檔尾端（僅未壓縮 tar，需可定位的 -f）
      -u              : Append files that are newer than the archived copy
                        (or not yet present); uncompressed tar only
                        僅追加比封存副本新（或尚不存在）的檔案；僅未壓縮 tar
      --delete        : Remove named members from an archive in place
                        (swift_tar-only; BSD tar has no --delete); uncompressed
                        tar only, needs a seekable -f archive
                        就地從封存移除指定項目（swift_tar 獨有，BSD tar 無此
                        功能）；僅未壓縮 tar，需可定位的 -f
      --identify      : Detect the compression format by magic bytes and print
                        the filter chain (e.g. "gzip → tar"), then stop — no
                        extraction. Works on any filename; codec is auto-detected.
                        依 magic 位元組偵測壓縮格式並印出 filter 鏈（例如
                        「gzip → tar」）後即停，不解壓。任何檔名皆可，格式自動偵測。
      --cat           : Decompress filter chain only, raw payload to stdout
                        (bsdcat equivalent; use for RPM payloads etc.)
                        僅解壓 filter 鏈、原始內容輸出至 stdout（等同 bsdcat；
                        RPM payload 等非 tar 內容可用此模式取出）
      --encrypt-only  : Encrypt the -f file as-is (no tar, no codec) to stdout
                        原樣加密 -f 指定的檔案（不做 tar、不壓縮）並輸出至 stdout
      --decrypt-only  : Strip ONLY the encryption layer from -f to stdout; a
                        compressed payload stays compressed (an encrypted
                        .tar.gz comes back as .tar.gz). Use --cat instead to
                        also undo the compression.
                        僅剝除 -f 的加密層並輸出至 stdout；壓縮內容維持壓縮
                        （加密的 .tar.gz 會還原成 .tar.gz）。若連壓縮也要解開，
                        請改用 --cat。
      --rgb1-pack     : Wrap raw RGB bytes with an RGB1 header
                        將 raw RGB bytes 包成 RGB1 標頭格式
      --rgb1-info     : Print RGB1 width, height, geo, and payload size
                        輸出 RGB1 寬、高、地理資訊與 payload 大小
      --rgb1-raw      : Strip RGB1 header and write raw RGB payload to stdout
                        移除 RGB1 標頭，將 raw RGB payload 輸出至 stdout

    Codec (create only; reading auto-detects, see below):
    壓縮引擎（僅建立時指定；讀取自動偵測，見下）:
    """
#if !EXCLUDE_LZFSE
    let lzfseCodecs = "\n" + """
      --other3-fast    : LZFSE other3, multi-core (standard bvx2, Apple-decodable)
                         等同 lzfse -algo other3 / 多核心，輸出標準 bvx2
      --other3-optimal : other3 + optimal parsing (= lzfse -algo other3 -optimal3)
                         other3 + 最優解析（DP），仍是標準 bvx2
      --bvx3-fast      : Private bvx3 blocks, multi-core (= lzfse -algo bvx3)
                         私有 bvx3 區塊／多核心（僅本工具可解）
      --bvx3-optimal   : bvx3 + optimal parsing (= lzfse -algo bvx3 -optimal)
                         bvx3 + 最優解析（壓縮率最高、最慢）
    """
#else
    let lzfseCodecs = ""
#endif
    let externalCodecs = "\n" + """
      --zip            : True ZIP container via libarchive (Deflate; auto ZIP64)
                         透過 libarchive 建立真實 ZIP 容器（Deflate；需要時自動 ZIP64）
      --zip64          : True ZIP container with ZIP64 records forced
                         建立真實 ZIP 容器並強制寫入 ZIP64 記錄
      --zip-unsorted   : With --zip/--zip64: write members in the order the
                         filesystem lists them. Without it members are sorted,
                         the same on every filesystem
                         搭配 --zip／--zip64：依檔案系統列出的順序寫出成員。不加時
                         成員經過排序，在任何檔案系統上都相同
      --gzip, -z       : zlib, one gzip member per 4MiB chunk (pigz-style .tar.gz)
                         每 4MiB 分塊一個 gzip 成員（pigz 式標準 .tar.gz）
      --bzip2, -j      : libbz2, one stream per chunk (pbzip2-style .tar.bz2)
                         每分塊一個 bzip2 串流（pbzip2 式標準 .tar.bz2）
      --xz, -J         : liblzma, one xz stream per chunk (xz multi-stream)
                         每分塊一個 xz 串流（標準 xz 多串流）
      --lzip           : lzip CLI, one lzip stream per chunk
                         每分塊一個 lzip 串流（需 lzip CLI）
      --zstd           : libzstd, one frame per chunk / 每分塊一個 zstd frame
      --zstd-parallel  : as --zstd; when reading, decode frames on several cores (-n)
                         同 --zstd；讀取時以多核心解碼各 frame（數量依 -n）
      --zstd-level <N> : zstd level, 1 to ZSTD_maxCLevel; default 9
                         zstd 等級，1 至 ZSTD_maxCLevel；預設 9
      --lz4            : liblz4 standard frames / 標準 LZ4 frame
      --no-checksum    : zstd/lz4/xz: omit content checksums (on by default);
                         gzip/bzip2/lzip/ZIP always carry a CRC
                         zstd/lz4/xz：不寫入內容校驗碼（預設寫入）；
                         gzip/bzip2/lzip/ZIP 一律帶 CRC
      --no-strict      : -x exits 0 even when it skipped members (strict is the
                         default: a skipped member makes -x exit non-zero;
                         --exclude is not a skip)
                         -x 略過成員時仍以 0 結束（預設為嚴格：略過成員則以非 0
                         結束；--exclude 不算略過）
      --no-links       : -x creates no symlink or hard link member; each one is
                         named on stderr as "skipping link '<name>' (symlink ->
                         <target>)" or "(hardlink -> <target>)"; not a skip
                         -x 不建立符號連結與硬連結成員，逐一在 stderr 報出；
                         不算略過
      --skip-compressed: -c with a codec and one already-compressed file (by
                         suffix; see README) writes it without the codec
                         -c 搭配 codec 且只有一個已壓縮檔案（依後綴，見 README）
                         時，不套用 codec 直接寫出
      (none)           : Plain uncompressed tar / 不壓縮的純 tar

    Read filters (auto-detected by magic, stackable like libarchive):
    讀取端 filter（依 magic 自動偵測，可如 libarchive 疊層）:
      uuencoded files (uu & base64)  / uuencode（uu 與 base64 變體）
      files with RPM wrapper         / RPM 外包裝（payload 通常為 cpio，用 --cat）
      gzip, bzip2, compress/LZW, lzma, lzip, xz, lz4, zstandard,
    """
#if !EXCLUDE_LZFSE
    let lzfseReadFilter = "\n" + "      LZFSE family (bvx2/bvx3 multi-core parallel decode)"
#else
    let lzfseReadFilter = ""
#endif
    let tail = "\n" + """
      lzop: detected, needs liblzo2 (not bundled) / lzop：可偵測，需另裝 liblzo2

    Options:
      -f <path>       : Archive file ("-" = stdin/stdout; default "-")
                        封存檔路徑（"-" 表標準輸入／輸出；預設 "-"）
                        RGB1 modes use -f as the RGB1 input/output path.
                        RGB1 模式以 -f 作為 RGB1 輸入／輸出路徑。
      -O, --to-stdout : (-x) members' contents to stdout, nothing written to
                        disk; the bsdtar / GNU tar spelling
                        （-x）將成員內容輸出至 stdout，不寫入任何檔案；
                        此為 bsdtar／GNU tar 的寫法
      -stream-in      : Read the archive from stdin, same as -f -
                        自 stdin 讀入封存，等同 -f -
      -stream-out     : Write the archive to stdout, same as -f -; with -x it
                        instead writes members' contents to stdout, as -O does.
                        Spelled out because GNU tar's -s is --same-order, so
                        -si / -so would mean something else there.
                        將封存輸出至 stdout，等同 -f -；搭配 -x 時改為輸出成員
                        內容，同 -O。使用完整字樣是因 GNU tar 的 -s 為
                        --same-order，故 -si / -so 在該處另有他意。
      -i              : Ignore the end-of-archive zero blocks and keep reading
                        略過封存結尾的零區塊繼續讀取（同 --ignore-zeros）
      -o              : Do not restore ownership; already the behaviour here,
                        accepted for tar compatibility
                        不還原擁有者；本工具本就如此，接受此旗標僅為相容 tar
      -C <dir>        : Change directory before create, or extract into <dir>
                        建立封存前切換目錄，或解出至 <dir>
      --strip-components <N>
                      : (-x only) strip N leading path components from member
                        names before extraction, matching standard tar
                        （僅 -x）解出前移除成員路徑前 N 層，語意同標準 tar
      -n <N>          : In-flight parallel chunks (default: one per core;
                        capped at 4×cores)
                        平行在途分塊數（預設每個核心一個；上限為 4×核心數）
                        With --zip/--zip64: how many members are compressed at
                        once; the archive is the same bytes whatever N is
                        搭配 --zip／--zip64：同時壓縮的成員數；不論 N 為何，封存的
                        位元組都相同
      --encrypt       : (-c only) encrypt the archive with ChaCha20-Poly1305.
                        The passphrase is read from the terminal without echo;
                        reading auto-detects encryption, so no flag is needed
                        to extract. Encryption wraps the codec, so any codec
                        (or plain tar) can be encrypted.
                        （僅 -c）以 ChaCha20-Poly1305 加密封存。密語自終端機
                        讀取且不回顯；讀取時自動偵測加密，解開無須旗標。加密
                        包在 codec 之外，故任何 codec（或純 tar）皆可加密。
      --keyfile <path>: Use the file's bytes as key material instead of a
                        passphrase (works for both create and read; required
                        when stdin is not a terminal, e.g. in pipelines)
                        以檔案內容作為金鑰材料取代密語（建立與讀取皆適用；
                        stdin 非終端機時（如管線中）必須使用）
      --width <W>     : RGB1 pack width, UInt32 pixels
                        RGB1 pack 的寬度，UInt32 像素
      --height <H>    : RGB1 pack height, UInt32 pixels
                        RGB1 pack 的高度，UInt32 像素
      --lat <deg>     : RGB1 latitude in WGS84 degrees (-90...90)
                        RGB1 WGS84 緯度，單位度（-90...90）
      --lng <deg>     : RGB1 longitude in WGS84 degrees (-180...180)
                        RGB1 WGS84 經度，單位度（-180...180）
      --height-m <m>  : RGB1 WGS84 ellipsoid height, meters stored as millimeters
                        RGB1 WGS84 ellipsoid height，輸入公尺、header 儲存毫米
      --title <text>  : RGB1 ASCII title, less than 64 bytes
                        RGB1 ASCII 標題，小於 64 bytes
      --country <text>: RGB1 ASCII country, less than 512 bytes
                        RGB1 ASCII 國家，小於 512 bytes
      --creator-email <email>:
                        RGB1 creator email, ASCII, at most 254 bytes
                        RGB1 建立者 email，ASCII，最多 254 bytes
      --right <text>  : RGB1 rights code, 1 to 4 English letters
                        RGB1 權利代碼，1 到 4 個英文字母
      --created-ms <unix_ms>:
                        RGB1 created timestamp, Int64 UTC Unix milliseconds
                        RGB1 建立時間戳，Int64 UTC Unix milliseconds
      --tz-offset-min <minutes>:
                        RGB1 timezone offset minutes, Int16; default 480 (TW)
                        RGB1 時區 offset 分鐘，Int16；預設 480（台灣）
      -v              : Verbose; on read also prints the detected compression
                        format ("none" if uncompressed)
                        詳細輸出；讀取時另印出偵測到的壓縮格式（未壓縮則印 none）
      -m, --touch     : (-x only) do not restore archive mtimes; extracted
                        entries keep the current time (GNU tar semantics)
                        （僅 -x）不還原封存的 mtime，解出項目維持目前時間
                        （GNU tar 語意）
      -p, --same-permissions
                      : (-x only) restore the archive's permission bits exactly.
                        This is the default here, unlike GNU tar, where it is
                        the default only for root.
                        （僅 -x）原樣還原封存中的權限位元。此處為預設值，與 GNU tar
                        不同——在該處這只有 root 才是預設。
      --no-same-permissions
                      : (-x only) apply the process umask to extracted modes,
                        which is GNU tar's default for a non-root user. Given
                        with -p, -p wins, as in GNU tar.
                        （僅 -x）對解出的 mode 套用行程 umask，那是 GNU tar 以非 root
                        身分解壓時的預設。與 -p 同時給定時由 -p 勝出，與 GNU tar 相同。
      --help          : Show this help / 顯示說明
      -h, --dereference : Follow symlinks when creating; store what they point to
                          rather than the links / 建立時跟隨符號連結，存入其指向的
                          內容而非連結本身
      --version       : Show build date version / 顯示建置日期版本
      -write_foundation / -write_ucrt :
                        (Windows -x only) extraction write backend: Foundation
                        Data.write + setAttributes, or CRT single-open
                        (_wsopen_s + _futime64). Default: ucrt.
                        （僅 Windows -x）解壓寫檔後端：Foundation 或 CRT 單次
                        開檔。預設 ucrt。
      -test           : Self test: round-trip tar, .tar.gz, ZIP and ZIP64 against the
                        platform's standard tar (create with one, extract with
                        the other, both directions), then exit
                        自我測試：與平台標準 tar 做雙向 round-trip（純 tar、
                        .tar.gz、ZIP 與 ZIP64），完成後結束
      -debug          : With -test, print which standard-tar candidates were
                        found/skipped while searching / 搭配 -test 使用，印出
                        搜尋標準 tar 過程中找到／略過的候選項目

    On by default, and how to turn each off / 預設開啟的行為與關閉方式:
      - -c with zstd/lz4/xz writes content checksums      -> --no-checksum
        -c 搭配 zstd/lz4/xz 時寫入內容校驗碼                 -> --no-checksum
      - -x exits non-zero after skipping a member         -> --no-strict
        (--exclude matches are not skips)
        -x 略過成員時以非 0 結束（--exclude 命中者不算略過）  -> --no-strict
      - -x restores archived modification times           -> -m / --touch
        -x 還原封存中的修改時間                              -> -m / --touch
      - -x restores permission bits exactly, no umask     -> --no-same-permissions
        -x 原樣還原權限位元、不套用 umask                    -> --no-same-permissions
      - zstd compresses at level 9                        -> --zstd-level <N>
        zstd 以等級 9 壓縮                                   -> --zstd-level <N>
      - ZIP64 records are written when an entry needs them; cannot be turned
        off (--zip64 writes them always)
        需要時寫入 ZIP64 記錄；無法關閉（--zip64 則一律寫入）
      - ZIP members are written in sorted order            -> --zip-unsorted
        ZIP 成員依排序後的順序寫出                           -> --zip-unsorted
      - -x strips a leading "/" (extracts under -C) and refuses ".." and paths
        through a symlink; cannot be turned off
        -x 去掉開頭的 "/"（解在 -C 之下），拒絕 ".." 與穿過 symlink 的路徑；無法關閉
    Off by default / 預設關閉: --skip-compressed, -h/--dereference,
      --zstd-parallel, --force, -i/--ignore-zeros, --strip-components

    Notes / 注意:
      - Tar-filter model: 4MiB chunks compressed concurrently, written in order.
        Those codecs emit concatenatable streams, so stock tools decode them.
        tar filter 模式：4MiB 分塊併發壓縮、按序寫出；這些引擎輸出皆可串接，
        原生工具可直接解開。
      - ZIP/ZIP64 container handling uses the bundled libarchive backend.
        Other C libraries provide tar-filter compression primitives; framing
        is assembled here. compress/LZW, uu and RPM are pure-Swift ports.
        ZIP/ZIP64 容器由內附 libarchive 後端處理；其他 C 庫提供 tar filter
        壓縮原語、框架由本工具自組；LZW/uu/RPM 為純 Swift 移植。
    """
    print(head + lzfseCodecs + externalCodecs + lzfseReadFilter + tail)
}

// =================================================================
// MARK: - Self test (-test): round-trip vs. the platform's standard tar
// MARK: - 自我測試（-test）：與平台標準 tar 的 round-trip
// =================================================================
// Goal: prove swift_tar's tar and ZIP-family output is
// interchangeable with the platform's real tar (bsdtar on macOS/Windows 10+,
// GNU tar on Linux) -- not swift_tar tested against itself.
// 目標：證明 swift_tar 的 tar 與 ZIP 家族輸出跟平台的真實 tar（macOS/
// Windows 10+ 為 bsdtar，Linux 為 GNU tar）位元組級互通——不是拿 swift_tar
// 跟自己比。

/// Search PATH for the platform's standard tar ("tar" / "tar.exe"), skipping
/// any candidate whose file size matches this running swift_tar binary --
/// guards against comparing against a PATH shim that points back at
/// swift_tar itself (e.g. run_round.bat's -swift_tar shim, which is a real
/// file copy named tar.exe, not a symlink a naive "which tar" could see
/// through).
/// 在 PATH 中搜尋平台的標準 tar（"tar" / "tar.exe"），跳過檔案大小與目前執行
/// 中的 swift_tar 本身相符的候選——防止比對到指回 swift_tar 自己的 PATH shim
/// （例如 run_round.bat 的 -swift_tar shim，是真正的檔案複本、檔名 tar.exe，
/// 不是符號連結，單純的 "which tar" 看不穿）。
func findStandardTar(debug: Bool = false) -> String? {
    // -debug prints go to stdout, not stderr: stderr writes via
    // FileHandle.standardError were observed to go missing when this binary
    // is spawned through Bash/MSYS or piped through PowerShell's `2>&1` in
    // this environment (print() to stdout was reliable in both).
    // -debug 訊息走 stdout、不走 stderr：實測發現這個環境下，透過 Bash/MSYS
    // 執行或用 PowerShell 的 `2>&1` 時，FileHandle.standardError 寫入的內容
    // 會遺失；print() 走 stdout 在兩種呼叫方式下都可靠。
    func dprint(_ msg: String) { if debug { print("[debug] \(msg)") } }

    dprint("findStandardTar: argv0=\(CommandLine.arguments[0])")
    let ownSize = (try? FileManager.default.attributesOfItem(atPath: CommandLine.arguments[0])[.size] as? Int) ?? nil
    dprint("findStandardTar: ownSize=\(String(describing: ownSize))")
#if os(Windows)
    // Windows 10 1803+ ships a genuine bsdtar at System32\tar.exe -- prefer
    // it explicitly over whatever a dev-tool PATH turns up first (e.g. Git's
    // bundled MSYS tar.exe, which has its own POSIX-path-translation
    // semantics for "/..."-style paths and isn't representative of "the
    // standard tar on Windows" for a typical user).
    // Windows 10 1803+ 內建 System32\tar.exe 是貨真價實的 bsdtar——明確優先
    // 用它，而非開發工具 PATH 上先找到的其他版本（例如 Git 內附的 MSYS
    // tar.exe，對 "/..."-style 路徑有自己的一套 POSIX 路徑轉換語意，不能代表
    // 一般使用者認知的「Windows 標準 tar」）。
    let systemRoot = ProcessInfo.processInfo.environment["SystemRoot"] ?? "C:\\Windows"
    let system32Tar = "\(systemRoot)\\System32\\tar.exe"
    dprint("findStandardTar: system32Tar=\(system32Tar) isExec=\(FileManager.default.isExecutableFile(atPath: system32Tar))")
    if FileManager.default.isExecutableFile(atPath: system32Tar) {
        let candSize = (try? FileManager.default.attributesOfItem(atPath: system32Tar)[.size] as? Int) ?? nil
        dprint("findStandardTar: candSize=\(String(describing: candSize)) ownSize=\(String(describing: ownSize))")
        if !(ownSize != nil && candSize == ownSize) {
            dprint("findStandardTar: returning system32Tar")
            return system32Tar
        }
        dprint("findStandardTar: NOT returning system32Tar (size matched own)")
    }
#endif
    dprint("findStandardTar: fell through to PATH search")
    let env = ProcessInfo.processInfo.environment
    let pathVar = env["Path"] ?? env["PATH"] ?? env["path"] ?? ""
    let sep: Character = pathVar.contains(";") ? ";" : ":"
    // A candidate of another size can still be swift_tar: an older build installed as
    // `tar`. The Buildroot guest's /usr/bin/tar is one, and with it as the "standard" tar
    // the round trips compared swift_tar against swift_tar while the ZIP checks, which it
    // cannot serve, failed for want of a peer (2026-10-12). So ask the candidate what it
    // is, and look for bsdtar once every `tar` on PATH has been turned down.
    // 大小不同的候選仍可能是 swift_tar：被安裝成 `tar` 的舊版。Buildroot guest 的
    // /usr/bin/tar 就是，拿它當「標準」tar 時，往返測試其實是 swift_tar 對 swift_tar，而它
    // 做不到的 ZIP 檢查則因沒有對象而失敗（2026-10-12）。因此直接問候選它是什麼，並在 PATH
    // 上每一個 `tar` 都被排除之後才找 bsdtar。
    //
    // BusyBox's tar is turned down the same way, and so is one that cannot answer
    // --version at all. It is a real tar, but the one on that guest has no gzip, bzip2
    // or xz, and once the old swift_tar was skipped it was next on PATH (/bin/tar): the
    // .tar.gz round trips failed against it while bsdtar sat in /usr/bin unused.
    // BusyBox 的 tar 以同樣方式排除，連 --version 都答不出來的也是。它是真正的 tar，但該
    // guest 上的那一份沒有 gzip、bzip2、xz，而舊版 swift_tar 被略過之後，PATH 上的下一個
    // 就是它（/bin/tar）：.tar.gz 往返對它失敗，/usr/bin 裡的 bsdtar 卻沒被用到。
    func unfitAsStandardTar(_ candidate: String) -> Bool {
        // The answer is written inside a directory made here and for this user only. A file
        // straight in the temp directory, named after the pid, could be put there first by
        // someone else as a link, and the write would then go through it (on Linux the
        // directory is the shared /tmp). Creating the directory fails if the name is taken.
        // 答案寫在此處建立、僅限本使用者的目錄裡。直接放在暫存目錄、以 pid 命名的檔案，別人可以
        // 搶先放一個連結在那裡，寫入就會穿過它（Linux 上那是共用的 /tmp）。名稱已被佔用時，建立
        // 目錄會失敗。
        let probeDir = NSTemporaryDirectory() + "swift_tar_idprobe_\(UUID().uuidString)"
        guard (try? FileManager.default.createDirectory(atPath: probeDir, withIntermediateDirectories: false,
                                                        attributes: [.posixPermissions: 0o700])) != nil else { return true }
        defer { try? FileManager.default.removeItem(atPath: probeDir) }
        let probe = probeDir + "/version"
        guard runTarProcessCapturingStdout(candidate, ["--version"], toFile: probe),
              let text = try? String(contentsOfFile: probe, encoding: .utf8) else { return true }
        let lower = text.lowercased()
        return lower.contains("swift_tar") || lower.contains("busybox")
    }
    for names in [["tar.exe", "tar"], ["bsdtar.exe", "bsdtar"]] {
        for dir in pathVar.split(separator: sep) {
            for name in names {
                let candidate = "\(dir)/\(name)"
                guard FileManager.default.isExecutableFile(atPath: candidate) else { continue }
                let candSize = (try? FileManager.default.attributesOfItem(atPath: candidate)[.size] as? Int) ?? nil
                dprint("findStandardTar: candidate=\(candidate) size=\(String(describing: candSize))")
                if let ownSize, let candSize, candSize == ownSize { continue }   // looks like a copy of ourselves
                if unfitAsStandardTar(candidate) {
                    dprint("findStandardTar: \(candidate) is swift_tar, BusyBox, or silent on --version; skipped")
                    continue
                }
                return candidate
            }
        }
    }
    return nil
}

/// Recursively compare two directory trees for identical relative paths and
/// file contents (symlinks compared by target, not followed).
/// 遞迴比較兩個目錄樹的相對路徑與檔案內容是否一致（symlink 比對目標本身，不
/// 追隨）。
func compareTrees(_ a: String, _ b: String) -> Bool {
    let fm = FileManager.default
    guard let aItems = try? fm.subpathsOfDirectory(atPath: a) else { return false }
    guard let bItems = try? fm.subpathsOfDirectory(atPath: b) else { return false }
    guard Set(aItems) == Set(bItems) else { return false }
    for rel in aItems {
        let pa = "\(a)/\(rel)", pb = "\(b)/\(rel)"
        let ta = (try? fm.attributesOfItem(atPath: pa)[.type] as? FileAttributeType) ?? nil
        let tb = (try? fm.attributesOfItem(atPath: pb)[.type] as? FileAttributeType) ?? nil
        guard ta == tb else { return false }
        switch ta {
        case .typeDirectory:
            continue
        case .typeSymbolicLink:
            guard let da = try? fm.destinationOfSymbolicLink(atPath: pa),
                  let db = try? fm.destinationOfSymbolicLink(atPath: pb), da == db else { return false }
        default:
            guard let da = fm.contents(atPath: pa), let db = fm.contents(atPath: pb), da == db else { return false }
        }
    }
    return true
}

/// Whether starting a subprocess here would come back.
///
/// On Linux, Foundation's `Process` needs a working loopback interface: with `lo` down it
/// prints "Could not create wakeup socket pair for CFSocket!!!" and `waitUntilExit()`
/// never returns. That is the state of a machine booted with `init=/bin/sh`, where
/// nothing configures `lo` -- on 2026-10-12 `swift_tar -test` sat there at 0.4% CPU for
/// 18 minutes, and took a whole test run with it. A hang says nothing about its cause, so
/// the condition is tested for: a TCP connection to a listener of our own on 127.0.0.1
/// either completes at once or, with the interface down, never does. Measured on the
/// Buildroot guest in both states; a UDP connect and an AF_UNIX socketpair both succeed
/// with `lo` down and so tell nothing. Checked once, and the half second is only spent
/// when the answer is no.
///
/// 在此啟動子行程是否回得來。
///
/// Linux 上 Foundation 的 `Process` 需要可用的 loopback 介面：`lo` 沒啟用時它會印出
/// 「Could not create wakeup socket pair for CFSocket!!!」，而 `waitUntilExit()` 永不返回。
/// 以 `init=/bin/sh` 開機的機器正是這種狀態，沒有任何東西會設定 `lo`——2026-10-12
/// `swift_tar -test` 以 0.4% CPU 在那裡停了 18 分鐘，連帶拖住整輪測試。卡住本身不會說明
/// 成因，所以直接測這個條件：對自己在 127.0.0.1 上的 listener 建立 TCP 連線，不是立刻完成，
/// 就是（介面未啟用時）永遠不會。已在 Buildroot guest 的兩種狀態下實測；UDP connect 與
/// AF_UNIX socketpair 在 `lo` 未啟用時都會成功，分辨不出來。只檢查一次，而且只有答案是
/// 「不行」時才會花掉那半秒。
///
/// Only a connection that does not complete, or 127.0.0.1 not being bindable as an
/// address, is a "no". A probe that could not be set up for another reason (no socket,
/// bind refused: a sandbox that denies them, or no descriptors left) has learned nothing
/// about `lo`, and answering "no" there refused every subprocess while telling the user
/// to bring up an interface that was up.
/// 只有「連線沒有完成」或「127.0.0.1 不是可 bind 的位址」才算「不行」。探測因其他原因架不
/// 起來（拿不到 socket、bind 被拒：沙箱不准，或 descriptor 用完）時，對 `lo` 一無所知；在那裡
/// 回答「不行」會拒絕所有子行程，還叫使用者去啟用一個本來就啟用的介面。
///
/// A sandbox that denies these calls (EACCES or EPERM from socket, bind or connect) is its own
/// answer, though: Foundation's Process makes the same calls for its CFSocket wakeup pair, and
/// letting the subprocess through there killed swift_tar with SIGSEGV (rc 139, measured under
/// seccomp on 2026-12-21). That is refused too, with its own message, since lo is not the cause.
/// Any other failure (no descriptors left, ...) still says nothing and lets the subprocess run.
/// 不過，拒絕這些呼叫的沙箱（socket、bind 或 connect 回 EACCES 或 EPERM）本身就是答案：Foundation 的
/// Process 為 CFSocket 的 wakeup pair 做的正是同樣的呼叫，在那裡放行子行程會讓 swift_tar 以 SIGSEGV
/// 結束（rc 139，2026-12-21 以 seccomp 實測）。所以這種情況也拒絕，但用它自己的訊息，因為成因不是
/// lo。其他失敗（descriptor 用完等）依舊說明不了什麼，照樣讓子行程執行。
#if os(Linux)
private enum LoopbackProbe {
    case usable
    case loopbackDown
    /// The call the sandbox refused. / 沙箱拒絕的那個呼叫。
    case deniedBySandbox(String)
}
private func sandboxDenied(_ code: Int32) -> Bool { code == EACCES || code == EPERM }
// glibc's headers make SOCK_STREAM and SOCK_NONBLOCK an enum, which Swift imports with a
// rawValue; musl's (the static release, compile_tar-musl.zsh) make them plain Int32 macros,
// where `.rawValue` does not exist and the build stopped.
// glibc 的標頭把 SOCK_STREAM 與 SOCK_NONBLOCK 定義成 enum，Swift 匯入後帶有 rawValue；musl 的（靜態
// 正式版，compile_tar-musl.zsh）則是單純的 Int32 巨集，沒有 `.rawValue`，建置因此停下。
#if canImport(Glibc)
private let sockStream = Int32(SOCK_STREAM.rawValue)
private let sockNonblock = Int32(SOCK_NONBLOCK.rawValue)
#else
private let sockStream = SOCK_STREAM
private let sockNonblock = SOCK_NONBLOCK
#endif
private let loopbackProbe: LoopbackProbe = {
    let listener = socket(AF_INET, sockStream, 0)
    guard listener >= 0 else { return sandboxDenied(errno) ? .deniedBySandbox("socket") : .usable }
    defer { close(listener) }
    var addr = sockaddr_in()
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_addr.s_addr = UInt32(0x7f00_0001).bigEndian
    var len = socklen_t(MemoryLayout<sockaddr_in>.size)
    var bindErrno: Int32 = 0
    let bound = withUnsafeMutablePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa -> Bool in
            if bind(listener, sa, len) != 0 { bindErrno = errno; return false }
            return listen(listener, 1) == 0 && getsockname(listener, sa, &len) == 0
        }
    }
    // 127.0.0.1 not being an address here is the interface being down, so that one is a "no".
    // 127.0.0.1 在這裡不是一個位址，就是介面未啟用，所以這一種算「不行」。
    guard bound else {
        if bindErrno == EADDRNOTAVAIL { return .loopbackDown }
        return sandboxDenied(bindErrno) ? .deniedBySandbox("bind") : .usable
    }
    let client = socket(AF_INET, sockStream | sockNonblock, 0)
    guard client >= 0 else { return sandboxDenied(errno) ? .deniedBySandbox("socket") : .usable }
    defer { close(client) }
    let started = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(client, $0, len) }
    }
    if started == 0 { return .usable }
    let connectErrno = errno
    if sandboxDenied(connectErrno) { return .deniedBySandbox("connect") }
    guard connectErrno == EINPROGRESS else { return .loopbackDown }
    var waiting = pollfd(fd: client, events: Int16(POLLOUT), revents: 0)
    guard poll(&waiting, 1, 500) == 1 else { return .loopbackDown }
    var pending: Int32 = 0
    var pendingLen = socklen_t(MemoryLayout<Int32>.size)
    let connected = getsockopt(client, SOL_SOCKET, SO_ERROR, &pending, &pendingLen) == 0 && pending == 0
    return connected ? .usable : .loopbackDown
}()
#endif

/// False, with the reason on stderr, where a subprocess would never be waited for.
/// 子行程會等不回來時回傳 false，並在 stderr 說明原因。
func subprocessesUsable() -> Bool {
#if os(Linux)
    switch loopbackProbe {
    case .usable:
        break
    case .loopbackDown:
        eprint("swift_tar: cannot run a subprocess: no TCP connection to 127.0.0.1 can be made, and Foundation would wait forever. Bring the loopback interface up (ip link set lo up). / 無法執行子行程：連不上 127.0.0.1，Foundation 會永久等待。請啟用 loopback 介面（ip link set lo up）。")
        return false
    case .deniedBySandbox(let call):
        eprint("swift_tar: cannot run a subprocess: this sandbox denies \(call)() on AF_INET sockets, which Foundation needs to start and wait for one. Allow AF_INET sockets on 127.0.0.1, or run where they are allowed. / 無法執行子行程：這個沙箱不允許對 AF_INET socket 呼叫 \(call)()，而 Foundation 啟動並等待子行程需要它。請允許 127.0.0.1 上的 AF_INET socket，或改在允許的環境執行。")
        return false
    }
#endif
    return true
}

/// Run a tar binary (self or the standard tar) as a subprocess and wait for
/// exit; returns true on exit code 0. `cwd`, when given, matches "-C dir"
/// for create so both sides always archive the same relative "src/..."
/// entry names -- an absolute Windows path (with a drive letter and
/// backslashes) is not a portable tar member name, so the create side never
/// passes one.
/// 以子行程執行一個 tar 執行檔（自己或標準 tar），等待結束；exit code 0 回傳
/// true。給了 `cwd` 時等同 "-C dir"，讓兩邊建檔時都用同樣的相對路徑
/// "src/..." 當項目名稱——Windows 絕對路徑（含磁碟機代號與反斜線）不是可攜的
/// tar 項目名稱，所以建檔這一側絕不傳絕對路徑進去。
@discardableResult
func runTarProcess(_ exePath: String, _ args: [String], cwd: String? = nil) -> Bool {
    guard subprocessesUsable() else { return false }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: exePath)
    process.arguments = args
    if let cwd { process.currentDirectoryURL = URL(fileURLWithPath: cwd) }
    var env = ProcessInfo.processInfo.environment
    // macOS /usr/bin/tar can emit AppleDouble "._*" metadata entries unless
    // COPYFILE_DISABLE is set, which makes self-test compare tar semantics
    // instead of platform metadata side effects.
    // macOS /usr/bin/tar 未設定 COPYFILE_DISABLE 時可能輸出 AppleDouble
    // "._*" metadata 項目；self-test 應比較 tar 語意，而非平台 metadata 副作用。
    env["COPYFILE_DISABLE"] = "1"
    process.environment = env
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return false }
    process.waitUntilExit()
    return process.terminationStatus == 0
}

/// Same as `runTarProcess`, but sends the child's stdout to `toFile`. Needed to
/// check the flags whose whole purpose is what lands on stdout.
/// 同 `runTarProcess`，但將子行程的 stdout 導向 `toFile`。用於檢查那些「重點就在
/// stdout 輸出什麼」的旗標。
func runTarProcessCapturingStdout(_ exePath: String, _ args: [String],
                                  toFile: String, cwd: String? = nil,
                                  emptyStdin: Bool = false) -> Bool {
    // The result is used, not discarded. Linux says so and macOS does not: Darwin's
    // Foundation marks createFile @discardableResult, swift-corelibs-foundation does
    // not, so this line warned only on Linux. Using the value is both what silences
    // it honestly and the better code -- the failure is now named here rather than
    // surfacing one line later as a nil FileHandle.
    // 回傳值有被使用，不是丟棄。這一點只有 Linux 說得出來：Darwin 的 Foundation 對
    // createFile 標了 @discardableResult，swift-corelibs-foundation 沒有，故此行僅在
    // Linux 產生警告。把回傳值用掉既是誠實地消掉它，也是比較好的程式碼——失敗在此處
    // 就被指名，而不是延到下一行變成一個 nil 的 FileHandle。
    guard subprocessesUsable() else { return false }
    guard FileManager.default.createFile(atPath: toFile, contents: nil) else { return false }
    guard let out = FileHandle(forWritingAtPath: toFile) else { return false }
    defer { try? out.close() }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: exePath)
    process.arguments = args
    if let cwd { process.currentDirectoryURL = URL(fileURLWithPath: cwd) }
    var env = ProcessInfo.processInfo.environment
    env["COPYFILE_DISABLE"] = "1"
    process.environment = env
    process.standardOutput = out
    process.standardError = FileHandle.nullDevice
    var closedInput: Pipe?
    if emptyStdin {
        let input = Pipe()
        try? input.fileHandleForWriting.close()
        process.standardInput = input.fileHandleForReading
        closedInput = input
    }
    guard (try? process.run()) != nil else { return false }
    process.waitUntilExit()
    _ = closedInput
    return process.terminationStatus == 0
}

func runSelfTest(debug: Bool = false) {
    // CommandLine.arguments[0] can be relative (e.g. invoked as `..\swift_tar\
    // release\swift_tar.exe`) or a bare name with no path component at all
    // (e.g. plain "tar" -- cmd.exe resolves it via PATH before exec but can
    // still hand the child just the bare name as argv[0]; reproduced via
    // run_round.bat's actual `tar -test > file 2>&1`, which is exactly how
    // the -swift_tar PATH shim gets invoked). Combined with setting
    // currentDirectoryURL on the nested Process() calls below, an
    // unqualified executable path resolves against the wrong directory (or
    // doesn't exist at all) and subprocess launch fails ("cannot find drive
    // specified" / garbled output / silent failure). Resolve to a real
    // absolute path up front: try standardizing CommandLine.arguments[0]
    // first, and if that file doesn't actually exist (the bare-name case),
    // fall back to a PATH search for the same name.
    // CommandLine.arguments[0] 可能是相對路徑（例如以 `..\swift_tar\release\
    // swift_tar.exe` 呼叫），也可能完全沒有路徑成分、只是個裸名稱（例如單純
    // "tar"——cmd.exe 執行前會用 PATH 解析，但傳給子行程的 argv[0] 仍可能只
    // 是裸名稱；已用 run_round.bat 實際的 `tar -test > file 2>&1` 重現，這正
    // 是 -swift_tar PATH shim 被呼叫的方式）。搭配下面 Process() 有設定
    // currentDirectoryURL，沒有完整路徑的執行檔會解析到錯誤目錄（或根本不存
    // 在），導致子行程啟動失敗（"cannot find drive specified" ／輸出亂碼／
    // 靜默失敗）。改成一開始就解析成真正存在的絕對路徑：先嘗試把
    // CommandLine.arguments[0] 正規化，若那個檔案其實不存在（裸名稱的情
    // 況），再退回用 PATH 搜尋同一個名稱。
    var selfExe = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.path
    if !FileManager.default.isExecutableFile(atPath: selfExe) {
        let bareName = (CommandLine.arguments[0] as NSString).lastPathComponent
            .replacingOccurrences(of: ".exe", with: "")
#if os(Windows)
        if let resolved = resolveExecutable(bareName) { selfExe = resolved }
#else
        // POSIX 也一樣：經 PATH 以 `swift_tar -test` 執行時 argv[0] 是裸名稱，0.1.4 把它解析成
        // 工作目錄下不存在的檔案，於是每個子行程都啟動失敗。（2026-10-31 審查 M16）
        // The same on POSIX: run through PATH as `swift_tar -test`, argv[0] is a bare
        // name, which 0.1.4 resolved to a missing file in the working directory, so
        // every child process failed to start. (2026-10-31 review M16)
        if !CommandLine.arguments[0].contains("/") {
            let pathVar = ProcessInfo.processInfo.environment["PATH"] ?? ""
            for dir in pathVar.split(separator: ":")
            where FileManager.default.isExecutableFile(atPath: "\(dir)/\(bareName)") {
                // 絕對路徑：PATH 裡可能有相對目錄，而子行程會改變工作目錄。
                // Absolute: PATH may hold a relative dir, and the children change directory.
                selfExe = URL(fileURLWithPath: "\(dir)/\(bareName)").standardizedFileURL.path
                break
            }
        }
#endif
    }
    var allOK = true
    func check(_ label: String, _ ok: Bool) {
        print("       \(label): \(ok ? "✓" : "✗ 失敗 / FAILED")")
        if !ok { allOK = false }
    }
    // Deliberately no skip() helper. Every case runs on every platform: where
    // the platform tar cannot do ZIP, the suite falls back to Info-ZIP's unzip
    // and zip, and fails if those are absent too. A skipped case reads like a
    // passing one at a glance, and this suite gates whole benchmark rounds.
    // 刻意不提供 skip() 輔助函式。每個項目在每個平台都會執行：平台 tar 無法處理
    // ZIP 時，改用 Info-ZIP 的 unzip 與 zip 備援，兩者亦不存在才判定失敗。
    // 被跳過的項目乍看與通過無異，而本套測試正是整輪 benchmark 的守門條件。

    // Before anything else starts a subprocess, and a failure: findStandardTar would
    // otherwise turn every candidate down for not answering, and the "not found, skipping"
    // branch below would end this run with 0.
    // 在任何東西啟動子行程之前先檢查，並且算失敗：否則 findStandardTar 會因為得不到回答而
    // 排除每一個候選，而下方「找不到，略過」的分支會讓這次執行以 0 結束。
    guard subprocessesUsable() else { exit(1) }
    // A failure too, for the reason given above for skip(): with no reference tar nothing
    // below runs, and since BusyBox and swift_tar itself stopped counting as one, a host
    // can reach this line with a `tar` on PATH. It used to print "skipping" and exit 0.
    // 這也算失敗，理由同上面不提供 skip() 的那一段：沒有參考 tar，下面什麼都不會跑；而自從
    // BusyBox 與 swift_tar 自己不再算數之後，PATH 上有 `tar` 的主機也可能走到這一行。這裡
    // 原本印出「略過」並以 0 結束。
    guard let stdTar = findStandardTar(debug: debug) else {
        print("[swift_tar -test] FAIL: no standard tar on PATH (GNU tar or bsdtar; BusyBox and swift_tar do not count), so nothing was tested / 失敗：PATH 中沒有標準 tar（GNU tar 或 bsdtar；BusyBox 與 swift_tar 不算），因此什麼都沒有測")
        exit(1)
    }
    print("[swift_tar -test] standard tar (which tar): \(stdTar)")

    let fm = FileManager.default
#if os(Windows)
    let tmp = NSTemporaryDirectory() + "swift_tar_selftest_\(ProcessInfo.processInfo.processIdentifier)"
    try? fm.removeItem(atPath: tmp)
#else
    // mkdtemp：名稱無法預測、權限 0700、建立是原子的。0.1.4 以 PID 命名並先刪後建，在共用的
    // /tmp 上留下讓別人搶先放東西的空間。（2026-10-31 審查低風險項）
    // mkdtemp: an unpredictable name, mode 0700, created atomically. 0.1.4 named it by
    // PID and removed it before creating it, leaving room in a shared /tmp for someone
    // else to get there first. (2026-10-31 review, low)
    var template = Array((NSTemporaryDirectory() + "swift_tar_selftest_XXXXXX").utf8CString)
    guard let tmp = template.withUnsafeMutableBufferPointer({ buf -> String? in
        mkdtemp(buf.baseAddress!).map { String(cString: $0) }
    }) else {
        print("[swift_tar -test] FAIL: cannot create a temporary directory (errno \(errno)) / 失敗：無法建立暫存目錄")
        exit(1)
    }
#endif
    // Printed so a test can check this exact path afterwards. The directory is removed
    // just before the exit() at the end of this function: exit() never returns, so a
    // `defer` here does not run -- one stood here until 2026-10-13 and every run left
    // its directory behind.
    // 印出來是為了讓測試事後能檢查這個確切的路徑。目錄在本函式結尾的 exit() 之前移除：
    // exit() 不會返回，所以寫在這裡的 `defer` 不會執行——2026-10-13 之前這裡就是一個
    // `defer`，每次執行都把目錄留了下來。
    print("[swift_tar -test] working directory: \(tmp)")

    let srcDir = "\(tmp)/src"
    try? fm.createDirectory(atPath: "\(srcDir)/sub", withIntermediateDirectories: true)
    _ = fm.createFile(atPath: "\(srcDir)/root.txt", contents: Data("swift_tar self-test root file\n".utf8))
    _ = fm.createFile(atPath: "\(srcDir)/sub/nested.txt",
                  contents: Data(String(repeating: "nested content line\n", count: 200).utf8))

    // Both create sides run with cwd=tmp and archive the relative name
    // "src", so extraction on either side always lands at "<out>/src".
    // 兩邊建檔都以 cwd=tmp、封存相對名稱 "src"，解壓後統一落在 "<out>/src"。

    // ---- plain tar ----
    let plainA = "\(tmp)/plain_by_swift_tar.tar"
    let plainB = "\(tmp)/plain_by_std_tar.tar"
    if runTarProcess(selfExe, ["-c", "-f", plainA, "-C", tmp, "src"]) {
        let out = "\(tmp)/plain_out_std"
        try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
        let extracted = runTarProcess(stdTar, ["-x", "-f", plainA, "-C", out])
        check("plain tar: swift_tar create → std tar extract", extracted && compareTrees(srcDir, "\(out)/src"))
    } else {
        check("plain tar: swift_tar create → std tar extract", false)
    }
    if runTarProcess(stdTar, ["-c", "-f", plainB, "-C", tmp, "src"]) {
        let out = "\(tmp)/plain_out_swift"
        try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
        let extracted = runTarProcess(selfExe, ["-x", "-f", plainB, "-C", out])
        check("plain tar: std tar create → swift_tar extract", extracted && compareTrees(srcDir, "\(out)/src"))
    } else {
        check("plain tar: std tar create → swift_tar extract", false)
    }

    // ---- .tar.gz ----
    let gzA = "\(tmp)/gz_by_swift_tar.tar.gz"
    let gzB = "\(tmp)/gz_by_std_tar.tar.gz"
    if runTarProcess(selfExe, ["-c", "--gzip", "-f", gzA, "-C", tmp, "src"]) {
        let out = "\(tmp)/gz_out_std"
        try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
        let extracted = runTarProcess(stdTar, ["-x", "-z", "-f", gzA, "-C", out])
        check(".tar.gz: swift_tar create → std tar extract", extracted && compareTrees(srcDir, "\(out)/src"))
    } else {
        check(".tar.gz: swift_tar create → std tar extract", false)
    }
    if runTarProcess(stdTar, ["-c", "-z", "-f", gzB, "-C", tmp, "src"]) {
        let out = "\(tmp)/gz_out_swift"
        try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
        let extracted = runTarProcess(selfExe, ["-x", "-f", gzB, "-C", out])
        check(".tar.gz: std tar create → swift_tar extract", extracted && compareTrees(srcDir, "\(out)/src"))
    } else {
        check(".tar.gz: std tar create → swift_tar extract", false)
    }

    // ---- true ZIP / ZIP64 via bundled libarchive ----
    // The platform bsdtar is the independent compatibility peer. ZIP reads do
    // not need an explicit flag because swift_tar dispatches on PK magic.
    // ---- 透過內附 libarchive 建立真實 ZIP / ZIP64 ----
    // 以平台 bsdtar 作為獨立互通對象；swift_tar 讀取時依 PK magic 自動分派，
    // 不需明確指定旗標。
    let zipA = "\(tmp)/zip_by_swift_tar.zip"
    let zipB = "\(tmp)/zip_by_std_tar.zip"

    // The compatibility peer for ZIP differs by platform. bsdtar reads and
    // writes ZIP through libarchive, so on Windows and macOS the platform tar
    // is the peer. GNU tar, which is what Linux ships, has no ZIP support at
    // all -- `tar -tf x.zip` answers "This does not look like a tar archive".
    // Reporting that as a swift_tar failure is wrong twice over: it blames the
    // wrong component, and it makes -test fail on Linux for every run, which
    // matters because run_round.command gates on -test passing. Probe for the
    // capability and fall back to unzip / zip, which Linux does have.
    // ZIP 的互通對象因平台而異。bsdtar 透過 libarchive 可讀寫 ZIP，故 Windows 與
    // macOS 以平台 tar 為對象。Linux 隨附的 GNU tar 則完全不支援 ZIP——
    // `tar -tf x.zip` 會回答「This does not look like a tar archive」。把這回報成
    // swift_tar 失敗有雙重錯誤：歸咎於錯誤的元件，且會使 Linux 上每次 -test 都失敗，
    // 而 run_round.command 正是以 -test 通過與否作為守門條件。因此改為偵測能力，
    // 不足時退回 Linux 本就具備的 unzip / zip。
    func toolPath(_ name: String) -> String? {
#if os(Windows)
        let pathSep: Character = ";"
#else
        let pathSep: Character = ":"
#endif
        for dir in (ProcessInfo.processInfo.environment["PATH"] ?? "")
            .split(separator: pathSep).map(String.init) {
            let p = dir + "/" + name
            if fm.isExecutableFile(atPath: p) { return p }
#if os(Windows)
            let exe = p + ".exe"
            if fm.isExecutableFile(atPath: exe) { return exe }
#endif
        }
        return nil
    }
    // Probed rather than assumed from the platform: a Linux box may well have
    // bsdtar installed as `tar`, and a probe is right in both cases.
    // 以實測而非平台推定：Linux 機器也可能將 bsdtar 安裝為 `tar`，實測在兩種情況
    // 下都正確。
    let stdTarReadsZip: Bool = {
        guard runTarProcess(selfExe, ["-c", "--zip", "-f", "\(tmp)/zip_probe.zip", "-C", tmp, "src"])
        else { return false }
        return runTarProcess(stdTar, ["-t", "-f", "\(tmp)/zip_probe.zip"])
    }()
    let unzipTool = toolPath("unzip")
    let zipTool = toolPath("zip")

    if runTarProcess(selfExe, ["-c", "--zip", "-f", zipA, "-C", tmp, "src"]) {
        let out = "\(tmp)/zip_out_std"
        try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
        if stdTarReadsZip {
            let extracted = runTarProcess(stdTar, ["-x", "-f", zipA, "-C", out])
            check("ZIP: swift_tar create → std tar extract",
                  extracted && compareTrees(srcDir, "\(out)/src"))
        } else if let unzipTool {
            let extracted = runTarProcess(unzipTool, ["-q", zipA, "-d", out])
            check("ZIP: swift_tar create → unzip extract",
                  extracted && compareTrees(srcDir, "\(out)/src"))
        } else {
            // Not skipped: without a ZIP-capable peer the environment cannot
            // verify interoperability at all, which is worth failing over
            // rather than passing over in silence. Install unzip.
            // 不跳過：缺少可處理 ZIP 的對象時，此環境根本無法驗證互通性，那應當
            // 失敗而非默默放行。請安裝 unzip。
            check("ZIP: swift_tar create → external extract (install unzip)", false)
        }
    } else {
        check("ZIP: swift_tar create → external extract", false)
    }

    if stdTarReadsZip, runTarProcess(stdTar, ["-c", "--format", "zip", "-f", zipB, "-C", tmp, "src"]) {
        let out = "\(tmp)/zip_out_swift"
        try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
        let extracted = runTarProcess(selfExe, ["-x", "-f", zipB, "-C", out])
        check("ZIP: std tar create → swift_tar extract",
              extracted && compareTrees(srcDir, "\(out)/src"))
    } else if let zipTool, runTarProcess(zipTool, ["-qr", zipB, "src"], cwd: tmp) {
        let out = "\(tmp)/zip_out_swift"
        try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
        let extracted = runTarProcess(selfExe, ["-x", "-f", zipB, "-C", out])
        check("ZIP: zip create → swift_tar extract",
              extracted && compareTrees(srcDir, "\(out)/src"))
    } else {
        // Not skipped: reading a ZIP that swift_tar did not write is the whole
        // point of this check, so without a peer that can write one the
        // environment cannot verify interoperability at all. Fail rather than
        // pass in silence. Install zip.
        // 不跳過：讀取非 swift_tar 所寫的 ZIP 正是本檢查的意義，因此缺少能寫 ZIP
        // 的對象時，此環境根本無法驗證互通性。應當失敗而非默默放行。請安裝 zip。
        check("ZIP: external create → swift_tar extract (install zip)", false)
    }

    let zip64 = "\(tmp)/zip64_by_swift_tar.zip"
    if runTarProcess(selfExe, ["-c", "--zip64", "-f", zip64, "-C", tmp, "src"]),
       let zip64Data = fm.contents(atPath: zip64) {
        // The ZIP64 end-of-central-directory record is checked regardless of
        // which peer reads the archive back; only the read side varies.
        // 不論由哪個對象讀回，ZIP64 的 end-of-central-directory 記錄都會被檢查；
        // 僅讀取端會因平台而異。
        let signature = Data([0x50, 0x4b, 0x06, 0x06])
        let hasZip64Record = zip64Data.range(of: signature) != nil
        let out = "\(tmp)/zip64_out_std"
        try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
        if stdTarReadsZip {
            let extracted = runTarProcess(stdTar, ["-x", "-f", zip64, "-C", out])
            check("ZIP64: record + std tar extract",
                  hasZip64Record && extracted && compareTrees(srcDir, "\(out)/src"))
        } else if let unzipTool {
            let extracted = runTarProcess(unzipTool, ["-q", zip64, "-d", out])
            check("ZIP64: record + unzip extract",
                  hasZip64Record && extracted && compareTrees(srcDir, "\(out)/src"))
        } else {
            check("ZIP64: record + external extract (install unzip)", false)
        }
    } else {
        check("ZIP64: record + external extract", false)
    }

    // ---- create-side -C plus native ZSTD ----
    // Use a relative archive path from a separate invocation directory. This
    // verifies that -f remains relative to the caller while leaf inputs are
    // resolved after -C, and that archive entries contain no parent or '..'.
    // ---- 建立端 -C 與原生 ZSTD ----
    // 從另一個呼叫目錄使用相對封存路徑，驗證 -f 仍相對於呼叫端，而 leaf
    // 輸入在 -C 後解析，且封存項目不含 parent 或 '..'。
    let invokeDir = "\(tmp)/invoke"
    try? fm.createDirectory(atPath: invokeDir, withIntermediateDirectories: true)
    let zstdC = "\(invokeDir)/zstd_create_c.tar.zst"
    if runTarProcess(selfExe, ["-c", "--zstd", "-f", "zstd_create_c.tar.zst",
                               "-C", tmp, "src"], cwd: invokeDir) {
        let out = "\(tmp)/zstd_create_c_out"
        try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
        let extracted = runTarProcess(selfExe, ["-x", "-f", zstdC, "-C", out])
        check("create-side -C: native ZSTD round-trip",
              fm.fileExists(atPath: zstdC) && extracted && compareTrees(srcDir, "\(out)/src"))
    } else {
        check("create-side -C: native ZSTD round-trip", false)
    }

    // ---- stdout extraction and tar-compatibility flags ----
    // The point of these is that they write nothing. An option this tool does
    // not know used to be skipped in silence, so `-x --to-stdout` extracted the
    // whole archive to the current directory while reading as a stream to
    // nowhere; the Windows benchmark recorded those disk writes as decode
    // timings. Each case below therefore asserts on the directory being empty,
    // not merely on the exit status.
    // ---- 輸出至 stdout 與 tar 相容旗標 ----
    // 這些旗標的重點在於「不寫入任何東西」。本工具過去會靜默略過不認識的選項，
    // 使 `-x --to-stdout` 看似串流至空裝置，實則把整個封存解到當前目錄；Windows
    // benchmark 曾把那些磁碟寫入記為解壓計時。因此以下每項都檢查目錄是否為空，
    // 而不只看結束碼。
    let soDir = "\(tmp)/stdout_flags"
    try? fm.createDirectory(atPath: soDir, withIntermediateDirectories: true)
    let soArchive = "\(soDir)/a.tar.zst"
    if runTarProcess(selfExe, ["-c", "--zstd", "-f", soArchive, "-C", tmp, "src"]) {
        let probeDir = "\(soDir)/probe"
        // Captured to a real file rather than discarded: this asserts both that
        // nothing lands on disk and that the members' bytes actually reach
        // stdout. Discarding via Foundation's nullDevice is not usable here --
        // a FileHandle write to it fails on Windows, which `print()` swallows
        // but `write(contentsOf:)` reports, so the child would exit non-zero
        // for a reason unrelated to what is being tested.
        // 擷取到真實檔案而非丟棄：如此可同時驗證「磁碟上沒有東西」與「成員位元組
        // 確實抵達 stdout」。此處不能用 Foundation 的 nullDevice 丟棄——在 Windows
        // 上對它進行 FileHandle 寫入會失敗，`print()` 會吞掉此錯誤而
        // `write(contentsOf:)` 會回報，使子行程因與待測項無關的原因回傳非零。
        let expected = "swift_tar self-test root file\n"
        for spelling in ["-O", "--to-stdout", "-stream-out"] {
            try? fm.removeItem(atPath: probeDir)
            try? fm.createDirectory(atPath: probeDir, withIntermediateDirectories: true)
            let captured = "\(soDir)/captured\(spelling).bin"
            let ok = runTarProcessCapturingStdout(selfExe, [spelling, "-x", "-f", soArchive],
                                                  toFile: captured, cwd: probeDir)
            let left = (try? fm.contentsOfDirectory(atPath: probeDir))?.count ?? -1
            let body = (try? String(contentsOfFile: captured, encoding: .utf8)) ?? ""
            check("\(spelling) with -x: streams to stdout, writes nothing",
                  ok && left == 0 && body.contains(expected))
        }
        // ZIP uses a separate libarchive backend, so tar's stdout test above
        // cannot cover it. Assert both halves of -O's contract here: regular
        // member bytes reach stdout and no archive entry reaches the filesystem.
        // ZIP 走獨立的 libarchive 後端，故上方 tar 的 stdout 測試涵蓋不到它。在此同時
        // 驗證 -O 的兩半契約：一般成員位元組抵達 stdout，且沒有封存項目落到檔案系統。
        try? fm.removeItem(atPath: probeDir)
        try? fm.createDirectory(atPath: probeDir, withIntermediateDirectories: true)
        let zipCaptured = "\(soDir)/captured-zip.bin"
        let zipDestination = "\(probeDir)/must-not-exist"
        let zipStdoutOK = runTarProcessCapturingStdout(
            selfExe, ["-O", "-x", "-f", zipA, "-C", zipDestination],
            toFile: zipCaptured, cwd: probeDir)
        let zipLeft = (try? fm.contentsOfDirectory(atPath: probeDir))?.count ?? -1
        let zipBody = (try? String(contentsOfFile: zipCaptured, encoding: .utf8)) ?? ""
        check("ZIP -O: streams members to stdout, writes nothing",
              zipStdoutOK && zipLeft == 0 && zipBody.contains(expected)
              && zipBody.contains("nested content line\n"))

        // -stream-out changes the archive destination only for create. Commands
        // whose output already is stdout, such as --cat, must still read -f.
        // -stream-out 只有建立時才改變封存目的地。--cat 這類輸出本就走 stdout 的命令，
        // 仍必須從 -f 讀取。
        let catBaseline = "\(soDir)/cat-baseline.tar"
        let catStreamOut = "\(soDir)/cat-stream-out.tar"
        let catBaselineOK = runTarProcessCapturingStdout(
            selfExe, ["--cat", "-f", soArchive], toFile: catBaseline, emptyStdin: true)
        let catStreamOK = runTarProcessCapturingStdout(
            selfExe, ["--cat", "-stream-out", "-f", soArchive],
            toFile: catStreamOut, emptyStdin: true)
        check("--cat -stream-out keeps -f as input",
              catBaselineOK && catStreamOK
              && fm.contents(atPath: catBaseline) == fm.contents(atPath: catStreamOut)
              && ((try? fm.attributesOfItem(atPath: catStreamOut)[.size] as? Int) ?? 0) > 0)
        // An unknown option must stop the command rather than be skipped.
        // 未知選項必須中止指令，而非被略過。
        try? fm.removeItem(atPath: probeDir)
        try? fm.createDirectory(atPath: probeDir, withIntermediateDirectories: true)
        let bogusRan = runTarProcess(selfExe, ["--no-such-option", "-x", "-f", soArchive], cwd: probeDir)
        let bogusLeft = (try? fm.contentsOfDirectory(atPath: probeDir))?.count ?? -1
        check("unknown option: rejected, nothing extracted", !bogusRan && bogusLeft == 0)
        // -i and -o exist for tar compatibility and must not break a normal read.
        // -i 與 -o 為相容 tar 而存在，且不得影響正常讀取。
        check("-i / -o accepted on a normal list",
              runTarProcess(selfExe, ["-t", "-i", "-o", "-f", soArchive]))
        // -stream-in feeds the archive through stdin; -stream-out emits it there.
        // -stream-in 以 stdin 餵入封存；-stream-out 由該處輸出。
        let piped = "\(soDir)/piped.tar.zst"
        check("-stream-out with -c: archive on stdout",
              runTarProcessCapturingStdout(selfExe, ["-c", "--zstd", "-stream-out", "-C", tmp, "src"],
                                           toFile: piped)
              && ((try? fm.attributesOfItem(atPath: piped)[.size] as? Int) ?? 0) > 0)
    } else {
        check("stdout flags: create archive", false)
    }

#if os(Windows)
    // ---- extraction write backends: -write_foundation vs -write_ucrt ----
    // Correctness on both backends plus a timing comparison on a many-small-
    // files tree, to guide the choice of the default backend.
    // 兩種解壓寫檔後端的正確性驗證＋多小檔樹計時對比，供選定預設後端參考。
    let manySrc = "\(tmp)/many/src"
    for i in 0..<40 {
        try? fm.createDirectory(atPath: "\(manySrc)/d\(i)", withIntermediateDirectories: true)
        for j in 0..<10 {
            _ = fm.createFile(atPath: "\(manySrc)/d\(i)/f\(j).txt",
                              contents: Data("backend test payload \(i)/\(j)\n".utf8))
        }
    }
    let manyTar = "\(tmp)/many.tar"
    if runTarProcess(selfExe, ["-c", "-f", manyTar, "src"], cwd: "\(tmp)/many") {
        var elapsed: [String: Double] = [:]
        for backend in ["-write_foundation", "-write_ucrt"] {
            let out = "\(tmp)/many_out_\(backend.dropFirst())"
            try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
            let t0 = Date()
            let ok = runTarProcess(selfExe, ["-x", backend, "-f", manyTar, "-C", out])
            elapsed[backend] = Date().timeIntervalSince(t0)
            check("write backend \(backend): extract → compare", ok && compareTrees(manySrc, "\(out)/src"))
        }
        if let tf = elapsed["-write_foundation"], let tu = elapsed["-write_ucrt"] {
            print(String(format: "       timing, 400 small files / 計時（400 小檔）: foundation %.2fs / ucrt %.2fs", tf, tu))
        }
    } else {
        check("write backend comparison: create archive", false)
    }
#endif

    try? fm.removeItem(atPath: tmp)
    exit(allOK ? 0 : 1)
}

@main
struct SwiftTarMain {
    static func main() {
#if !os(Windows)
        signal(SIGPIPE, SIG_IGN)   // no SIGPIPE on Windows / Windows 無 SIGPIPE
#else
        // Windows opens the CRT's stdout in text mode, so every "\n" that
        // print() emits leaves as "\r\n". That silently made -t and --identify
        // disagree with system tar on Windows by one invisible byte per line:
        // the names matched, `diff` against a bsdtar listing still failed
        // everywhere, and CR is exactly the byte grep/sed cannot show you.
        // Archive bytes were never affected -- those go through FileHandle,
        // which bypasses the CRT -- so this switch only touches the textual
        // reports, and it fixes them for every print() rather than one by one.
        // Windows 的 CRT stdout 預設為文字模式，故 print() 送出的每個 "\n" 都會
        // 變成 "\r\n"。這使得 -t 與 --identify 在 Windows 上與系統 tar 相差每行
        // 一個看不見的位元組：名稱明明相同，與 bsdtar 列表做 diff 卻全行不符，
        // 而 CR 正是 grep/sed 無法顯示給你看的那個位元組。封存位元組從未受影響
        // ——它們走 FileHandle，不經 CRT——故此設定只影響文字報告，且是一次修好
        // 所有 print()，而非逐一修補。
        _ = _setmode(_fileno(stdout), _O_BINARY)
#endif
        // -test 要在 combined short flag 展開之前攔截：展開邏輯會把它拆成
        // -t -e -s -t（長度 5、以 "-" 開頭、非 "--"）。
        // -test must be caught before combined-short-flag expansion below,
        // which would otherwise split it into -t -e -s -t (length 5, starts
        // with "-", not "--").
        // Only the part before a bare "--" can hold options; see `args` below.
        // 只有裸 "--" 之前的部分可能是選項；見下方的 `args`。
        let rawOptions = CommandLine.arguments.prefix(while: { $0 != "--" })
        if rawOptions.contains("-test") {
            runSelfTest(debug: rawOptions.contains("-debug"))
        }
        if rawOptions.contains("--version") {
            // The release number and build id first, the provenance stamp last: release.zsh
            // reads the number from the second word and the id from the parentheses.
            // 版本號與 build id 在前、來源戳記在後：release.zsh 從第二個字讀版本號、從括號讀 id。
            print("\(swiftTarIdentity) \(swiftTarBuildVersion)")
            exit(0)
        }
        // Hand-rolled crypto must be checkable against the specs' own vectors.
        // 自行實作的密碼學必須能對規範自帶向量驗證。
        if rawOptions.contains("--crypto-selftest") {
            exit(cryptoSelfTest() ? 0 : 1)
        }
        // 展開 combined short flags，相容標準 tar 用法的兩種形式：
        //   帶 dash：-czf → -c -z -f
        //   傳統形式（第一個位置參數全是字母，無 dash）：czf → -c -z -f
        // Expand combined short flags for standard tar compatibility:
        //   dash form: -czf → -c -z -f
        //   traditional POSIX form (first operand, all letters, no dash): czf → -c -z -f
        let allArgs: [String] = {
            var out: [String] = [CommandLine.arguments[0]]
            // Everything after a bare "--" is an operand, so cluster expansion has
            // to stop there too, not just the option check further down. A file
            // named "-report.csv" would otherwise be shredded into -r -e -p -o -r
            // -t ... before the "--" was ever honoured, and the user would be told
            // "unknown option -e" about a flag that does not exist in this tool.
            // 裸 "--" 之後的一切皆為運算元，故叢集展開也必須在此停止，而不只是下方的
            // 選項檢查。否則名為 "-report.csv" 的檔案會在 "--" 生效之前就被拆成
            // -r -e -p -o -r -t …，而使用者收到的是關於一個本工具根本沒有的旗標
            // 「unknown option -e」。
            var pastEndOfOptions = false
            // In the traditional form each value letter takes the next words in order:
            // `cfv out.tar dir` is -c -v -f out.tar dir. Expanding it in place gave
            // -c -f -v out.tar, and the archive was written to a file named "-v" with
            // out.tar taken as an input (2026-10-31 review M5). bsdtar and GNU tar both
            // read it this way. Only the traditional form: in `-cfv` GNU tar takes "v"
            // as the archive name, which is a different rule.
            // 傳統寫法裡每個帶值的字母依序取後面的字：`cfv out.tar dir` 是 -c -v -f out.tar dir。
            // 原地展開會得到 -c -f -v out.tar，封存被寫進名為 "-v" 的檔案，out.tar 反成輸入
            // （2026-10-31 審查 M5）。bsdtar 與 GNU tar 都這樣讀。只限傳統寫法：`-cfv` 在 GNU tar
            // 裡把 "v" 當成封存名稱，那是另一條規則。
            let valueLetters: Set<Character> = ["f", "C", "n"]
            var deferredValueFlags: [String] = []
            for (idx, a) in CommandLine.arguments.dropFirst().enumerated() {
                if !deferredValueFlags.isEmpty && a != "--" {
                    out.append(deferredValueFlags.removeFirst()); out.append(a); continue
                }
                if pastEndOfOptions { out.append(a); continue }
                if a == "--" { pastEndOfOptions = true; out.append(a); continue }
                // Single-dash flags that are words, not clusters of short
                // options, must survive intact: -write_ucrt and -write_foundation
                // carry "_", while -stream-in and -stream-out carry "-", which
                // the rule below does not exempt, so they are named here.
                // 屬於「單字」而非短旗標叢集的單槓旗標必須保持完整：-write_ucrt 與
                // -write_foundation 含底線，-stream-in 與 -stream-out 含連字號，
                // 下方規則並未豁免，故在此列名。
                let singleDashWords: Set<String> = ["-stream-in", "-stream-out", "-no-checksum"]
                // A negative number is a value, never a cluster of short options.
                // Without this, --lat -33.8688 expanded to -3 -3 -. -8 -6 -8 -8
                // and optValue("--lat") read back "-3": the container was written
                // with latitude -3.0000000 and exited 0. Every negative-valued
                // field was affected -- southern latitudes, western longitudes,
                // below-sea-level heights, pre-1970 timestamps, and the whole of
                // the Americas' timezone offsets -- silently, in a format meant
                // to be archived.
                // 負數是「值」，絕不會是短旗標叢集。若無此判斷，--lat -33.8688 會被展開為
                // -3 -3 -. -8 -6 -8 -8，而 optValue("--lat") 讀回 "-3"：容器就以緯度
                // -3.0000000 寫出並以 0 結束。所有可為負值的欄位皆受影響——南半球緯度、
                // 西經、海平面以下高度、1970 年前的時間戳，以及整個美洲的時區偏移
                // ——而且是靜默發生在一個用於長期保存的格式上。
                //
                // isFinite matters: Double("-inf") and Double("-nan") both parse,
                // and -inf is a legitimate cluster here (-i -n -f). No option
                // value is legitimately infinite, so only finite numbers are
                // treated as values.
                // isFinite 是必要的：Double("-inf") 與 Double("-nan") 都能解析，而 -inf
                // 在此確實是合法叢集（-i -n -f）。沒有任何選項的值會是無限大，故僅有限數
                // 才視為值。
                let isNegativeNumber: Bool = { if let d = Double(a) { return d.isFinite }; return false }()
                if a.hasPrefix("-") && !a.hasPrefix("--") && a.count > 2
                    && !a.contains("_") && !singleDashWords.contains(a)
                    && !isNegativeNumber {
                    for ch in a.dropFirst() { out.append("-\(ch)") }
                } else if idx == 0 && !a.hasPrefix("-") && a.count > 1 && a.allSatisfy({ $0.isLetter }) {
                    for ch in a {
                        if valueLetters.contains(ch) { deferredValueFlags.append("-\(ch)") }
                        else { out.append("-\(ch)") }
                    }
                } else {
                    out.append(a)
                }
            }
            // A value letter left without a word stays a bare flag; the option check reports it.
            // 沒有字可取的帶值字母保持為單獨的旗標，由選項檢查回報缺值。
            out += deferredValueFlags
            return out
        }()
        // Options are read from the part before a bare "--" only. The cluster expansion
        // above and the operand loop below already stopped at "--", but every flag test in
        // between was `args.contains(...)` over the whole list, so an operand after it still
        // counted: `-cf y.tar -- -u` failed with "specify exactly one of -c, -x ...", and
        // `-cf v.tar -- -v n.txt` silently turned on verbose (2026-09-27 review). Truncating
        // `args` here fixes all ~45 tests at once instead of editing each. `allArgs` keeps the
        // operands after "--" for the two places that collect operands.
        //
        // 選項只從裸 "--" 之前的部分讀取。上方的叢集展開與下方的運算元迴圈原本就停在 "--"，
        // 但兩者之間的每一個旗標判斷都是對整個清單做 `args.contains(...)`，於是 "--" 之後的
        // 運算元仍被計入：`-cf y.tar -- -u` 以「specify exactly one of -c, -x ...」失敗，而
        // `-cf v.tar -- -v n.txt` 靜默開啟了 verbose（2026-09-27 審查）。在此截斷 `args`，一次
        // 修好約 45 處判斷，而不是逐一改寫。`allArgs` 保留 "--" 之後的運算元，供兩個收集
        // 運算元的地方使用。
        let args: [String] = allArgs.firstIndex(of: "--").map { Array(allArgs[..<$0]) } ?? allArgs
        if args.contains("--help") || allArgs.count < 2 {
            printTarUsage()
            exit(allArgs.count < 2 ? 1 : 0)
        }

        // Validated here, before any command branch, not after them. The RGB1
        // modes below return without reaching the tar path, so while this lived
        // further down they were the one family of commands that never saw it:
        // `--titel WRONG --title ok` wrote a container and exited 0, and so did
        // a wholly invented `--totally-bogus X`. That is the same silent
        // acceptance the check was added to remove, surviving in the corner the
        // check could not reach.
        // 於此驗證——在任何命令分支之前，而非之後。下方的 RGB1 模式會在抵達 tar 路徑前
        // 就返回，故當本檢查位於更下方時，它們正是唯一從未經過檢查的一族命令：
        // `--titel WRONG --title ok` 會寫出容器並以 0 結束，完全虛構的 `--totally-bogus X`
        // 亦然。那正是本檢查所要消除的靜默接受，只是存活在檢查搆不到的角落。

        // Every option this tool accepts. An unrecognised one is an error rather
        // than something to skip past: silently ignoring it means the command
        // does something other than what was asked and says nothing about it.
        // `swift_tar --to-stdout -x -f a.tar.zst > /dev/null` read as a
        // stream-to-nowhere and in fact extracted the whole archive to the
        // current directory, because --to-stdout is bsdtar's spelling and this
        // tool has no such option; the benchmark measured disk writes for
        // months believing it measured decompression. Use --cat for that.
        // 本工具接受的所有選項。無法辨識者視為錯誤而非略過：靜默忽略會使指令做出
        // 與要求不同的事，且毫無提示。`swift_tar --to-stdout -x -f a.tar.zst
        // > /dev/null` 看起來像是串流到空裝置，實際卻把整個封存解到當前目錄——
        // 因為 --to-stdout 是 bsdtar 的寫法，本工具並無此選項；benchmark 因此
        // 長期把磁碟寫入當成解壓縮在量測。該用途請改用 --cat。
        let knownOptions: Set<String> = [
            // commands / 命令
            "-c", "-x", "-t", "-r", "-u", "--delete", "--identify", "--cat",
            "--encrypt-only", "--decrypt-only",
            "--rgb1-pack", "--rgb1-info", "--rgb1-raw",
            // options / 選項
            "-f", "-C", "-n", "-v", "-h", "--touch", "-m", "--keyfile", "--encrypt",
            "-stream-in", "-stream-out", "-O", "--to-stdout", "-i", "--ignore-zeros",
            "-o", "--no-same-owner", "--force",
            "-p", "--same-permissions", "--no-same-permissions",
            "--dereference", "--help", "--exclude", "--no-checksum", "-no-checksum",
            "--skip-compressed", "--strict", "--no-strict", "--no-links",
            "--strip-components", "--zstd-level", "--exclude",
            "-write_ucrt", "-write_foundation", "--write_ucrt", "--write_foundation",
            // codecs / 壓縮引擎
            "--gzip", "-z", "--bzip2", "-j", "--xz", "-J", "--lzip", "--zstd", "--zstd-parallel",
            "--lz4", "--zip", "--zip64", "--zip-unsorted",
            // RGB1 fields / RGB1 欄位
            "--width", "--height", "--lat", "--lng", "--height-m", "--title",
            "--country", "--creator-email", "--right", "--created-ms",
            "--tz-offset-min",
            // handled before this point, listed so they never trip the check
            // 於此之前已處理，列出以免誤判
            "-test", "-debug", "--version", "--crypto-selftest",
        ]
        // The LZFSE flag names are compiled in only when the engine is. Listing
        // them unconditionally put the literal "other3" into the --no-lzfse
        // binary, which test/test_no_lzfse.zsh checks for with `strings`: the public
        // build is meant to carry no trace of the private engine, and the option
        // table is a trace. Rejecting them there is also the right behaviour --
        // that build genuinely cannot do it, so accepting the flag and ignoring
        // it would be the silent-mismatch this whole check exists to stop.
        // LZFSE 的旗標名稱僅在該引擎被編入時才一併編入。先前無條件列出，會使字串
        // 「other3」出現在 --no-lzfse 的執行檔中，而 test/test_no_lzfse.zsh 正是以 `strings`
        // 檢查此事：公開版本不應留下私有引擎的任何痕跡，而選項表就是一種痕跡。在該版本
        // 拒絕這些旗標也是正確行為——它確實做不到，接受後忽略正是本檢查要杜絕的靜默不符。
        #if !EXCLUDE_LZFSE
        let lzfseOptions: Set<String> = [
            "--other3-fast", "--other3-optimal", "--bvx3-fast", "--bvx3-optimal",
        ]
        #else
        let lzfseOptions: Set<String> = []
        #endif

        // positional file args (skip flags and their values) / 位置參數（略過旗標與其值）
        // Every option that consumes the argument after it. One list, because the
        // check below inspects anything starting with "-" and a value that is
        // missing from here is examined as if it were an option: with the RGB1
        // fields absent, `--lat -33.8688` reported "unknown option -33.8688".
        // Positive values hid it -- 25.033 does not start with a dash -- so the
        // gap only surfaced for southern latitudes, western longitudes and the
        // other negative-valued fields.
        // 所有會消耗其後一個參數的選項，集中為單一清單。因為下方的檢查會檢視任何以 "-"
        // 開頭的詞元，而未列於此的值就會被當成選項檢查：先前缺少 RGB1 各欄位時，
        // `--lat -33.8688` 會回報「unknown option -33.8688」。正值掩蓋了這個缺口——
        // 25.033 並不以減號開頭——故它只在南半球緯度、西經等負值欄位上現形。
        let valueOptions: Set<String> = [
            "-f", "-C", "-n", "--keyfile", "--strip-components", "--zstd-level", "--exclude",
            "--width", "--height", "--lat", "--lng", "--height-m",
            "--title", "--country", "--creator-email", "--right",
            "--created-ms", "--tz-offset-min",
        ]

        var files: [String] = []
        var skipNext = true   // args[0] is the binary path / args[0] 是執行檔路徑
        // POSIX end-of-options. Without it there is no way to name a file whose
        // name begins with "-" other than by spelling it "./-name", which works
        // but which nobody thinks of first: the conventional escape is "--", every
        // other tar has it, and swift_tar answered "unknown option --". A leading
        // dash is not an exotic filename -- browsers, extractors and report
        // generators all produce them.
        // POSIX 的選項結束標記。若無此支援，要指名以 "-" 開頭的檔案就只剩 "./-name"
        // 這種寫法；它確實可行，但沒有人會先想到：慣用的逃生口是 "--"，其他 tar 都
        // 有，而 swift_tar 回答的是「unknown option --」。開頭是減號並非罕見檔名——
        // 瀏覽器、解壓工具與報表產生器都會產出這種名稱。
        var endOfOptions = false
        var pendingOption = ""
        for a in allArgs {
            if skipNext { skipNext = false; pendingOption = ""; continue }
            if endOfOptions { files.append(a); continue }
            if a == "--" { endOfOptions = true; continue }
            if valueOptions.contains(a) { skipNext = true; pendingOption = a; continue }
            if a.hasPrefix("-") {
                // "-" alone is the stdin/stdout archive path, not an option.
                // 單獨的 "-" 是代表 stdin/stdout 的封存路徑，並非選項。
                if a == "-" { files.append(a); continue }
                // A long option may carry its value inline as --opt=value, so
                // validate the name alone -- otherwise --strip-components=1 is
                // rejected while --strip-components 1 is accepted.
                // 長選項可用 --opt=value 夾帶其值，故僅驗證名稱部分——否則
                // --strip-components=1 會被拒絕，而 --strip-components 1 卻可通過。
                let name = a.hasPrefix("--") ? String(a.prefix(while: { $0 != "=" })) : a
                guard knownOptions.contains(name) || lzfseOptions.contains(name) else {
                    eprint("swift_tar: unknown option \(a) / 無法辨識的選項 \(a)")
                    eprint("  run swift_tar --help for the full list / 執行 swift_tar --help 可列出完整選項")
                    exit(1)
                }
                continue
            }
            files.append(a)
        }
        // A value option as the last word has no value. It used to be dropped silently, so
        // `-c ... --keyfile $KEY` with KEY unset wrote a PLAINTEXT archive, exit 0, and an
        // empty `-C $DEST` extracted into the working directory (2026-10-31 review H5). bsdtar
        // and GNU tar both stop with "option requires an argument".
        // 位於最後一個字的值選項沒有值。過去它被無聲丟棄，於是 KEY 未設定時
        // `-c ... --keyfile $KEY` 寫出**明文**封存並以 0 結束，空的 `-C $DEST` 則解到工作目錄
        // （2026-10-31 審查 H5）。bsdtar 與 GNU tar 都以「option requires an argument」停止。
        if !pendingOption.isEmpty {
            eprint("swift_tar: option \(pendingOption) requires an argument / 選項 \(pendingOption) 需要一個值")
            exit(1)
        }

        // RGB1 raw-image container modes (self-contained, see rgb1.swift). Handled
        // before the tar mode guard because they use neither -c/-x/-t nor a codec.
        // RGB1 原始影像容器模式（自足，見 rgb1.swift）。在 tar 模式守衛前處理，
        // 因為它們不使用 -c/-x/-t 也不使用 codec。
        let rgb1Pack = args.contains("--rgb1-pack")
        let rgb1Info = args.contains("--rgb1-info")
        let rgb1Raw = args.contains("--rgb1-raw")
        if [rgb1Pack, rgb1Info, rgb1Raw].filter({ $0 }).count > 0 {
            guard [rgb1Pack, rgb1Info, rgb1Raw].filter({ $0 }).count == 1 else {
                eprint("Error: specify exactly one RGB1 command. / 錯誤：RGB1 命令只能指定一個。")
                exit(1)
            }
            do {
                let rgb1Path = optValue("-f") ?? "-"
                if rgb1Pack {
                    guard let widthRaw = optValue("--width"),
                          let width = UInt32(widthRaw),
                          let heightRaw = optValue("--height"),
                          let height = UInt32(heightRaw),
                          let latitudeRaw = optValue("--lat"),
                          let latitude = Double(latitudeRaw),
                          let longitudeRaw = optValue("--lng"),
                          let longitude = Double(longitudeRaw),
                          let heightMetersRaw = optValue("--height-m"),
                          let heightMeters = Double(heightMetersRaw),
                          let title = optValue("--title"),
                          let country = optValue("--country"),
                          let creatorEmail = optValue("--creator-email"),
                          let right = optValue("--right"),
                          let createdRaw = optValue("--created-ms"),
                          let createdUnixMilliseconds = Int64(createdRaw)
                    else {
                        throw RGB1Error.missingArgument("--width/--height/--lat/--lng/--height-m/--title/--country/--creator-email/--right/--created-ms")
                    }
                    let timezoneOffsetMinutes: Int16
                    if let timezoneRaw = optValue("--tz-offset-min") {
                        guard let parsed = Int16(timezoneRaw) else {
                            throw RGB1Error.badText("tz_offset_min",
                                "must be a whole number of minutes between "
                                + "\(Int16.min) and \(Int16.max), and '\(timezoneRaw)' is not",
                                "必須是介於 \(Int16.min) 與 \(Int16.max) 之間的整數分鐘數，"
                                + "而 '\(timezoneRaw)' 不是")
                        }
                        timezoneOffsetMinutes = parsed
                    } else {
                        timezoneOffsetMinutes = RGB1Image.taiwanTimezoneOffsetMinutes
                    }

                    // allArgs, not args: the input file is an operand and may follow "--".
                    // 用 allArgs 而非 args：輸入檔是運算元，可能位於 "--" 之後。
                    let inputPath = allArgs.last { candidate in
                        !candidate.hasPrefix("-")
                        && candidate != allArgs[0]
                        && candidate != rgb1Path
                        && candidate != widthRaw
                        && candidate != heightRaw
                        && candidate != latitudeRaw
                        && candidate != longitudeRaw
                        && candidate != heightMetersRaw
                        && candidate != title
                        && candidate != country
                        && candidate != creatorEmail
                        && candidate != right
                        && candidate != createdRaw
                        && candidate != optValue("--tz-offset-min")
                    } ?? "-"
                    try runRGB1Pack(
                        inputPath: inputPath,
                        outputPath: rgb1Path,
                        width: width,
                        height: height,
                        latitude: latitude,
                        longitude: longitude,
                        heightMeters: heightMeters,
                        title: title,
                        country: country,
                        creatorEmail: creatorEmail,
                        right: right,
                        createdUnixMilliseconds: createdUnixMilliseconds,
                        timezoneOffsetMinutes: timezoneOffsetMinutes
                    )
                } else if rgb1Info {
                    if rgb1Path == "-" { throw RGB1Error.missingArgument("-f <image.rgb1>") }
                    try runRGB1Info(inputPath: rgb1Path)
                } else {
                    if rgb1Path == "-" { throw RGB1Error.missingArgument("-f <image.rgb1>") }
                    try runRGB1Raw(inputPath: rgb1Path)
                }
                exit(0)
            } catch {
                eprint("swift_tar RGB1 error: \(error.localizedDescription)")
                exit(1)
            }
        }

        let doCreate = args.contains("-c")
        let doExtract = args.contains("-x")
        let doList = args.contains("-t")
        let doCat = args.contains("--cat")
        let doAppend = args.contains("-r")
        let doUpdate = args.contains("-u")
        let doDelete = args.contains("--delete")
        let doIdentify = args.contains("--identify")
        // Raw crypto filters: -f is the input and the result goes to stdout,
        // the same shape as --cat. They touch only the encryption layer, so a
        // compressed payload stays compressed.
        // 純加解密 filter：-f 為輸入、結果寫到 stdout，形狀與 --cat 相同。兩者只
        // 處理加密層，壓縮過的內容仍維持壓縮。
        let doEncryptOnly = args.contains("--encrypt-only")
        let doDecryptOnly = args.contains("--decrypt-only")
        guard [doCreate, doExtract, doList, doCat, doAppend, doUpdate, doDelete, doIdentify,
               doEncryptOnly, doDecryptOnly].filter({ $0 }).count == 1 else {
            eprint("Error: specify exactly one of -c, -x, -t, --cat, -r, -u, --delete, --identify, --encrypt-only, --decrypt-only. / 錯誤：請指定 -c、-x、-t、--cat、-r、-u、--delete、--identify、--encrypt-only、--decrypt-only 其中之一。")
            exit(1)
        }

        // Read a flag's value in either spelling: `--flag value` or
        // `--flag=value`. Validation accepts the inline form by comparing only
        // the name before "=", so every reader has to understand it too --
        // when they did not, `--zstd-level=19` was silently ignored (the
        // archive came out byte-identical to the default) and `--keyfile=PATH`
        // fell through to the interactive prompt and hung an unattended run
        // with no archive to show for it. Declared here rather than further
        // down because the codec block below needs it.
        // 以兩種寫法讀取旗標的值：`--flag value` 或 `--flag=value`。驗證層只比對
        // "=" 之前的名稱，因而接受內聯形式，故每個讀值端都必須同樣認得它——
        // 當它們不認得時，`--zstd-level=19` 會被靜默忽略（產出的封存與預設完全
        // 相同），而 `--keyfile=PATH` 會落到互動式提示並讓無人值守的執行卡死，
        // 且毫無產出。宣告於此而非更下方，因為下方的 codec 區塊需要它。
        func optValue(_ flag: String) -> String? {
            if let i = args.firstIndex(of: flag), i + 1 < args.count { return args[i + 1] }
            let prefix = flag + "="
            return args.first(where: { $0.hasPrefix(prefix) }).map { String($0.dropFirst(prefix.count)) }
        }

        // codec flags / 壓縮引擎旗標
        var codec: TarCodec = .none
        var codecCount = 0
#if !EXCLUDE_LZFSE
        if args.contains("--other3-fast")    { codec = .other3(optimal: false); codecCount += 1 }
        if args.contains("--other3-optimal") { codec = .other3(optimal: true);  codecCount += 1 }
        if args.contains("--bvx3-fast")      { codec = .bvx3(optimal: false);   codecCount += 1 }
        if args.contains("--bvx3-optimal")   { codec = .bvx3(optimal: true);    codecCount += 1 }
#endif
        if args.contains("--gzip") || args.contains("-z")  { codec = .gzip;  codecCount += 1 }
        if args.contains("--bzip2") || args.contains("-j") { codec = .bzip2; codecCount += 1 }
        if args.contains("--xz") || args.contains("-J")    { codec = .xz;    codecCount += 1 }
        if args.contains("--lzip")           { codec = .lzip;                  codecCount += 1 }
        // --zstd-parallel selects the same codec as --zstd, and writes the same archive: the
        // create side already compresses one frame per chunk in parallel. It differs only on
        // reading, where it turns on the multi-core decoder. Both together count once.
        // --zstd-parallel 選擇與 --zstd 相同的 codec，寫出的封存也相同：建立端本來就逐塊平行
        // 壓縮成各自的 frame。差別只在讀取時會啟用多核心解碼。兩者同時給定只算一次。
        if args.contains("--zstd") || args.contains("--zstd-parallel") {
            codec = .zstd; codecCount += 1
        }
        tarZstdParallel = args.contains("--zstd-parallel")
        tarWriteChecksum = !(args.contains("--no-checksum") || args.contains("-no-checksum"))
        // --strict is the default and accepted for callers that want to say so (multissh
        // passes it explicitly); --no-strict wins if both are given.
        // --strict 是預設值，接受它是為了讓想明說的呼叫端可以帶上（multissh 會明確傳入）；
        // 兩者同時給定時以 --no-strict 為準。
        tarStrict = !args.contains("--no-strict")
        tarNoLinks = args.contains("--no-links")
        if args.contains(where: { $0 == "--zstd-level" || $0.hasPrefix("--zstd-level=") }) {
            guard let raw = optValue("--zstd-level"), let lv = Int32(raw) else {
                try? FileHandle.standardError.write(contentsOf: Data("swift_tar: --zstd-level needs a number / --zstd-level 需要一個數字\n".utf8))
                exit(1)
            }
            let maxLv = ZSTD_maxCLevel()
            guard lv >= 1 && lv <= maxLv else {
                try? FileHandle.standardError.write(contentsOf: Data("swift_tar: --zstd-level must be 1...\(maxLv) / --zstd-level 必須介於 1 至 \(maxLv)\n".utf8))
                exit(1)
            }
            zstdCompressionLevel = lv
        }
        if args.contains("--lz4")            { codec = .lz4;                   codecCount += 1 }
        let explicitZip = args.contains("--zip")
        let forceZip64 = args.contains("--zip64")
        let zipFlagCount = (explicitZip ? 1 : 0) + (forceZip64 ? 1 : 0)
        guard codecCount + zipFlagCount <= 1 else {
            eprint("Error: at most one codec flag. / 錯誤：壓縮引擎旗標至多一個。")
            exit(1)
        }
        if codecCount + zipFlagCount > 0 && (doAppend || doUpdate || doDelete) {
            eprint("Error: -r/-u work on uncompressed tar only; drop the codec flag. / 錯誤：-r/-u 僅支援未壓縮 tar，請移除引擎旗標。")
            exit(1)
        }
        // A codec flag on -x/-t is accepted without a word, as GNU tar and bsdtar accept it:
        // reading auto-detects, so the flag has nothing to do. Until 2026-11-24 this printed
        // "Note: codec flags only affect -c" on every such run, and on the LinuxCS VM, where
        // /usr/bin/tar is a wrapper that execs swift_tar, multiscp extracts with GNU's
        // `-x --zstd` and the note came with every transfer (test_read_codec_flags.zsh).
        // -x／-t 帶壓縮旗標時不發一語地接受，與 GNU tar、bsdtar 相同：讀取時自動判斷格式，旗標
        // 沒有事可做。到 2026-11-24 為止，這類執行每次都印出「提示：引擎旗標僅影響 -c」；在
        // /usr/bin/tar 為轉手執行 swift_tar 之包裝程式的 LinuxCS 虛擬機上，multiscp 以 GNU 的
        // `-x --zstd` 解開，每次傳輸都帶著這行提示（test_read_codec_flags.zsh）。
        // --zstd-level 只對以 zstd 建立有意義；0.1.4 對 `-cz --zstd-level 19` 默默忽略。
        // （2026-10-31 審查低風險項）
        // --zstd-level only means something when creating with zstd; 0.1.4 silently
        // ignored it in `-cz --zstd-level 19`. (2026-10-31 review, low)
        if doCreate && args.contains(where: { $0 == "--zstd-level" || $0.hasPrefix("--zstd-level=") }) {
            if case .zstd = codec {} else {
                eprint("Error: --zstd-level needs --zstd. / 錯誤：--zstd-level 需搭配 --zstd。")
                exit(1)
            }
        }
        // --skip-compressed: one regular file whose name says it is already compressed is
        // written without the codec. Opt-in, so an archive written to disk as out.tar.zst
        // is never a plain tar unless asked for; the reader auto-detects either way, so the
        // receiving side needs no change. Only a single file: a tree mixes content, and
        // deciding per member would mean a different archive format.
        // --skip-compressed：只有一個一般檔案、且檔名顯示它已壓縮時，不套用 codec 直接寫出。
        // 需明確指定，所以寫到磁碟的 out.tar.zst 不會在沒被要求時變成純 tar；讀取端兩種都
        // 自動偵測，接收端不必改。只處理單一檔案：一棵樹內容混雜，逐成員決定就等於另一種
        // 封存格式。
        if args.contains("--skip-compressed") && doCreate && codecCount > 0 && files.count == 1 {
            let name = files[0]
            let base = optValue("-C") ?? ""
            let path = base.isEmpty || (name as NSString).isAbsolutePath ? name : base + "/" + name
            var isDir: ObjCBool = false
            if hasAlreadyCompressedSuffix(name),
               FileManager.default.fileExists(atPath: path, isDirectory: &isDir), !isDir.boolValue {
                eprint("swift_tar: '\(name)' is already compressed; writing it without a codec (--skip-compressed) / '\(name)' 已是壓縮過的內容，不套用壓縮引擎直接寫出（--skip-compressed）")
                codec = .none
            }
        }
        if forceZip64 && !doCreate {
            eprint("Error: --zip64 is a create-only option. / 錯誤：--zip64 僅能用於建立封存。")
            exit(1)
        }
        // --zip-unsorted changes how the ZIP backend orders members and nothing else, so
        // anywhere it could not take effect it is refused rather than ignored.
        // --zip-unsorted 只改變 ZIP 後端排列成員的方式；凡是它起不了作用的地方，一律拒絕而非忽略。
        let zipUnsorted = args.contains("--zip-unsorted")
        if zipUnsorted && !(doCreate && (explicitZip || forceZip64)) {
            eprint("Error: --zip-unsorted applies only to -c with --zip or --zip64. / 錯誤：--zip-unsorted 只適用於 -c 搭配 --zip 或 --zip64。")
            exit(1)
        }

        let verbose = args.contains("-v")

        // -stream-in / -stream-out name the archive's stream ends. They are
        // spelled out rather than -si / -so because GNU tar has a real -s
        // (--same-order), so `-so` there parses as -s -o and `-si` as -s -i:
        // a GNU tar command using either would silently mean something else
        // here. bsdtar has no -s, so only the Linux side collides -- which is
        // reason enough, that being tar's main implementation there.
        // 使用完整字樣而非 -si / -so，因為 GNU tar 有真正的 -s（--same-order），
        // 在該處 `-so` 會被解析為 -s -o、`-si` 為 -s -i：使用其一的 GNU tar 指令
        // 在此會靜默地表示另一件事。bsdtar 無 -s，故只有 Linux 側衝突——而那正是
        // 該平台的主流 tar 實作，已足以構成理由。
        let wantStdin  = args.contains("-stream-in")
        // -O and --to-stdout are how bsdtar and GNU tar spell this; accepting
        // them means a command written for either tool does here what it says.
        // -O 與 --to-stdout 是 bsdtar 與 GNU tar 的寫法；接受它們，為那兩個工具
        // 所寫的指令在此才會如其字面所述地運作。
        let stdoutAlias = args.contains("-O") || args.contains("--to-stdout")
        let wantStdout = args.contains("-stream-out") || stdoutAlias
        let toStdout   = wantStdout && args.contains("-x")
        // -i keeps reading past the end-of-archive marker; -o is accepted for
        // tar compatibility and is already this tool's behaviour, since extract
        // never restores ownership on any platform.
        // -i 會越過封存結尾標記繼續讀取；-o 為相容 tar 而接受，且本工具本就如此，
        // 因為解出時在任何平台都不還原擁有者。
        let ignoreZeros = args.contains("-i") || args.contains("--ignore-zeros")
        // -O / --to-stdout say where the *output* goes, not where the archive
        // comes from, so unlike -so they leave -f alone.
        // -O / --to-stdout 指的是「輸出」去向，而非封存來源，故不像 -so 那樣影響 -f。
        // -so names where the *output* goes, and what that is depends on the
        // operation: creating, the output is the archive, so -so means -f -;
        // extracting, the output is the members' contents, so the archive still
        // comes from -f. Treating -so as -f - in both cases made `-x -so -f a`
        // read an empty stdin and emit nothing.
        // -so 指的是「輸出」去向，而輸出是什麼取決於操作：建立時輸出是封存，故
        // -so 等同 -f -；解出時輸出是成員內容，封存仍來自 -f。若兩種情況都把 -so
        // 當成 -f -，`-x -so -f a` 會去讀空的 stdin 而毫無輸出。
        let archiveFromStream = wantStdin || (args.contains("-stream-out") && doCreate)
        let archivePath = archiveFromStream ? "-" : (optValue("-f") ?? "-")
        // 只支援一個 -C。GNU tar 與 bsdtar 的 -C 依位置生效（`-C a f1 -C b f2`），本程式不是；
        // 0.1.4 默默只用第一個，第二個 -C 的值反而被當成要收入的運算元。明說，而不是做錯。
        // （2026-10-31 審查 M15）
        // Only one -C is supported. In GNU tar and bsdtar -C is positional
        // (`-C a f1 -C b f2`); here it is not, and 0.1.4 silently used the first
        // while the second's value became an operand. Say so rather than do the
        // wrong thing. (2026-10-31 review M15)
        if args.filter({ $0 == "-C" || $0.hasPrefix("-C=") }).count > 1 {
            eprint("swift_tar: only one -C is supported; GNU tar's positional -C is not / 只支援一個 -C；不支援 GNU tar 依位置生效的 -C")
            exit(1)
        }
        let destDir = optValue("-C") ?? ""

        // ---- encryption wiring / 加密接線 ----
        // --encrypt turns on encryption for -c; --keyfile supplies key material
        // for either direction. Reading auto-detects the magic and asks for a
        // passphrase only when no --keyfile was given.
        // --encrypt 讓 -c 加密；--keyfile 於讀寫兩端提供金鑰材料。讀取時自動偵測
        // magic，僅在未給 --keyfile 時才詢問密語。
        let keyfilePath = optValue("--keyfile")
        let wantEncrypt = args.contains("--encrypt")
        if wantEncrypt && !doCreate {
            eprint("Error: --encrypt applies to -c; use --encrypt-only to encrypt an existing file, and reading auto-detects encryption. / 錯誤：--encrypt 僅用於 -c；加密既有檔案請用 --encrypt-only，讀取時則自動偵測。")
            exit(1)
        }
        if (wantEncrypt || keyfilePath != nil) && (doAppend || doUpdate || doDelete) {
            eprint("Error: -r/-u/--delete work on plain uncompressed tar only. / 錯誤：-r/-u/--delete 僅支援未加密的純 tar。")
            exit(1)
        }
        if wantEncrypt || doEncryptOnly || (keyfilePath != nil && doCreate) {
            do {
                if let path = keyfilePath {
                    tarEncryptionSecret = .keyfile(try KeyInput.keyfileMaterial(path: path))
                } else {
                    tarEncryptionSecret = .passphrase(
                        try KeyInput.promptPassphrase("Passphrase / 密語: ", confirm: true))
                }
            } catch {
                eprint("Error: \(error.localizedDescription)")
                exit(1)
            }
        }
        // Reader-side provider; only consulted when an encrypted magic is found.
        // 讀取端金鑰提供者；僅在偵測到加密 magic 時才會被呼叫。
        tarDecryptionSecretProvider = {
            if let path = keyfilePath { return .keyfile(try KeyInput.keyfileMaterial(path: path)) }
            return .passphrase(try KeyInput.promptPassphrase("Passphrase / 密語: "))
        }

        // In-flight chunk budget. One per core, not two: measured on a 4P+6E M4,
        // -n 20 beat -n 10 by 2.7% on the RGB1 bench, which is inside the noise,
        // while doubling the peak memory held by in-flight chunks. The gain from
        // oversubscription flattens once every core has work.
        // 在途分塊數。每核一個而非兩個：於 4P+6E 的 M4 上實測，-n 20 相對 -n 10
        // 僅快 2.7%（在雜訊範圍內），卻使在途分塊佔用的峰值記憶體加倍。核心都有
        // 工作之後，過度訂閱帶來的收益即趨於平坦。
        let inflightN: Int = {
            let cores = max(1, ProcessInfo.processInfo.activeProcessorCount)
            var n = cores
            if let raw = optValue("-n") {          // reject non-integer, same as lzfse2 CLI / 非整數報錯，同 lzfse2 CLI
                guard let v = Int(raw) else {
                    eprint("Error: -n expects an integer. / 錯誤：-n 需要整數。")
                    exit(1)
                }
                n = v
            }
            return min(max(1, n), cores * 4)
        }()

        // extraction write backend (Windows-only effect) / 解壓寫檔後端（僅影響 Windows）
        let writeBackend: WriteBackend = {
            let wantUcrt = args.contains("-write_ucrt") || args.contains("--write_ucrt")
            let wantFoundation = args.contains("-write_foundation") || args.contains("--write_foundation")
            if wantUcrt && wantFoundation {
                eprint("Error: -write_ucrt and -write_foundation are mutually exclusive. / 錯誤：-write_ucrt 與 -write_foundation 互斥。")
                exit(1)
            }
            // Default: ucrt — measured 25–35% faster than foundation across
            // the R45-Win matrix (one open per file vs two).
            // 預設 ucrt——R45-Win 矩陣實測比 foundation 快 25–35%（每檔 1 次
            // 開檔 vs 2 次）。
            return wantFoundation ? .foundation : .ucrt
        }()

        // --touch: leave extracted entries at the current time (GNU tar
        // semantics). `-m` is the same option; every other tar spells it that
        // way, and a caller reaching for the short form got "unknown option -m"
        // from a tool that already did exactly what they were asking for.
        // --touch：解出項目維持目前時間（GNU tar 語意）。`-m` 是同一個選項；其他 tar
        // 都是這麼寫，而使用短寫的呼叫端得到的是「unknown option -m」——來自一個本來
        // 就會照做的工具。
        let restoreMtime = !(args.contains("--touch") || args.contains("-m"))

        // --no-same-permissions: apply the umask to extracted modes, which is
        // GNU tar's default for a non-root user. `-p` / `--same-permissions`
        // name the existing behaviour explicitly, so a caller can state what it
        // wants instead of relying on which default this build happens to have.
        //
        // The default stays "restore", because that is what every extraction
        // here has always done; flipping it would change working callers
        // silently. `--no-same-permissions` losing to `-p` when both appear
        // matches GNU tar, where the restoring form wins.
        //
        // --no-same-permissions：對解出的 mode 套用 umask，那是 GNU tar 以非 root
        // 身分解壓時的預設。`-p`／`--same-permissions` 則明確指出既有行為，讓呼叫端得以
        // 表明自己要什麼，而不必仰賴這個建置恰好採用哪個預設。
        //
        // 預設維持「還原」，因為此處每一次解壓一直都是這樣做的；翻轉它會無聲改變現有
        // 呼叫端的行為。兩者同時出現時 `--no-same-permissions` 讓位給 `-p`，與 GNU tar
        // 一致——還原的那一方勝出。
        tarRestorePermissions = !args.contains("--no-same-permissions")
            || args.contains("-p") || args.contains("--same-permissions")

        // -h 與 --dereference 為同義，比照 GNU tar 與 bsdtar。此前 -h 是「顯示說明」，
        // 說明已改由 --help 提供——那也是 GNU 的寫法，而 bsdtar 根本沒有 -h 表示說明。
        // -h and --dereference are synonyms, as in GNU tar and bsdtar. -h previously meant
        // "show help"; help is now --help, which is GNU's spelling, and bsdtar never spelled
        // help as -h at all.
        tarDereference = args.contains("-h") || args.contains("--dereference")

        // --exclude <pattern>，可重複。GNU tar 另有 --exclude=PATTERN 的等號寫法，
        // 兩者皆接受；bsdtar 只有分開的形式。
        // --exclude <pattern>, repeatable. GNU tar also spells it --exclude=PATTERN and
        // both are accepted here; bsdtar has only the separated form.
        var excludes: [String] = []
        var ai = 0
        while ai < args.count {
            let a = args[ai]
            if a == "--exclude", ai + 1 < args.count {
                excludes.append(args[ai + 1]); ai += 2; continue
            }
            if a.hasPrefix("--exclude=") {
                excludes.append(String(a.dropFirst("--exclude=".count))); ai += 1; continue
            }
            ai += 1
        }
        tarExcludePatterns = excludes

        let hasStripComponents = args.contains("--strip-components")
            || args.contains(where: { $0.hasPrefix("--strip-components=") })
        let stripComponents: Int = {
            guard hasStripComponents else { return 0 }
            guard let raw = optValue("--strip-components") else {
                eprint("Error: --strip-components expects a non-negative integer. / 錯誤：--strip-components 需要非負整數。")
                exit(1)
            }
            guard doExtract else {
                eprint("Error: --strip-components applies to -x only. / 錯誤：--strip-components 僅能用於 -x。")
                exit(1)
            }
            guard let v = Int(raw), v >= 0 else {
                eprint("Error: --strip-components expects a non-negative integer. / 錯誤：--strip-components 需要非負整數。")
                exit(1)
            }
            return v
        }()

        do {
            if doCreate {
                if explicitZip || forceZip64 {
                    // The ZIP backend writes through libarchive straight to the
                    // archive file; it never passes through the sink that the
                    // encryption layer wraps. So --encrypt and --keyfile were
                    // accepted here and had no effect whatsoever: the command
                    // exited 0 and produced an ordinary ZIP that any unzip reads
                    // without a key. That is precisely the outcome the design
                    // exists to prevent -- "refuse to write an archive it cannot
                    // key rather than silently leave it unencrypted" -- so the
                    // combination has to fail loudly until the ZIP writer can be
                    // routed through the encrypting sink. Refusing is safe;
                    // accepting silently is not.
                    // ZIP 後端經由 libarchive 直接寫入封存檔，完全不會通過加密層所
                    // 包覆的 sink。因此 --encrypt 與 --keyfile 在此被接受卻毫無作用：
                    // 指令以 0 結束，產出的是任何 unzip 都能無金鑰讀取的普通 ZIP。
                    // 這正是本設計要防止的結果——「寧可拒絕，也不默默寫出未加密的
                    // 封存」——故在 ZIP writer 能夠改走加密 sink 之前，此組合必須大聲
                    // 失敗。拒絕是安全的，默默接受不是。
                    if tarEncryptionSecret != nil || args.contains("--encrypt") {
                        eprint("Error: --encrypt is not supported for ZIP output; the ZIP backend cannot be encrypted. Use a tar codec (e.g. --zstd) instead. / 錯誤：ZIP 輸出不支援 --encrypt，ZIP 後端無法加密。請改用 tar 壓縮引擎（例如 --zstd）。")
                        exit(1)
                    }
                    try runZipCreate(archivePath: archivePath, files: files,
                                     changeDir: destDir, forceZip64: forceZip64,
                                     verbose: verbose, dereference: tarDereference,
                                     sortMembers: !zipUnsorted, threads: inflightN)
                } else {
                    try runCreate(archivePath: archivePath, files: files, codec: codec,
                                  changeDir: destDir, inflight: inflightN, verbose: verbose)
                }
            } else if doAppend || doUpdate {
                try runAppend(archivePath: archivePath, files: files, update: doUpdate,
                              changeDir: destDir, inflight: inflightN, verbose: verbose)
            } else if doDelete {
                try runDelete(archivePath: archivePath, names: files, verbose: verbose)
            } else if doIdentify {
                // 只看檔案本身：0.1.4 遇到 --zip 就不開檔直接回答 "zip"，連不存在的檔案也是。
                // （2026-10-31 審查低風險項）
                // Only the file itself decides: with --zip, 0.1.4 answered "zip" without opening
                // it, even for a file that did not exist. (2026-10-31 review, low)
                if isZipMagic(archivePath) {
                    let label = archivePath == "-" ? "<stdin>" : archivePath
                    print("\(label): zip")
                } else {
                    try runIdentify(archivePath: archivePath, inflight: inflightN)
                }
            } else if doEncryptOnly {
                try runEncryptOnly(inputPath: archivePath, secret: tarEncryptionSecret!,
                                   inflight: inflightN)
            } else if doDecryptOnly {
                try runDecryptOnly(inputPath: archivePath, inflight: inflightN)
            } else if doCat {
                if explicitZip || isZipMagic(archivePath) {
                    throw TarError.io("--cat does not apply to ZIP containers / --cat 不適用於 ZIP 容器")
                }
                try runCat(archivePath: archivePath, inflight: inflightN, verbose: verbose)
            } else {
                if explicitZip || isZipMagic(archivePath) {
                    if stripComponents != 0 {
                        throw TarError.io("--strip-components is not supported for ZIP extraction / ZIP 解出不支援 --strip-components")
                    }
                    // 成員名稱與 tar 路徑同樣選取成員（N2）；0.2.2 在此直接拒絕。
                    // Member operands select members as on the tar path (N2); 0.2.2 refused them here.
                    try runZipRead(archivePath: archivePath, extract: doExtract,
                                   destDir: destDir, toStdout: toStdout, verbose: verbose,
                                   restoreMtime: restoreMtime, members: files)
                } else {
                    try runRead(archivePath: archivePath, extract: doExtract,
                                destDir: destDir, inflight: inflightN, verbose: verbose,
                                writeBackend: writeBackend, restoreMtime: restoreMtime,
                                stripComponents: stripComponents,
                                toStdout: toStdout, ignoreZeros: ignoreZeros,
                                force: args.contains("--force"),
                                members: files)
                }
            }
        } catch {
            eprint("swift_tar: \(error.localizedDescription)")
            exit(1)
        }
    }

    // ---- create / 建立 ----

    static func runCreate(archivePath: String, files: [String], codec: TarCodec,
                          changeDir: String, inflight: Int, verbose: Bool) throws {
        guard !files.isEmpty else {
            throw TarError.io("no files to archive / 未指定要打包的檔案")
        }
        let output: FileHandle
        if archivePath == "-" {
            output = .standardOutput
        } else {
            _ = FileManager.default.createFile(atPath: archivePath, contents: nil)
            guard let fh = FileHandle(forWritingAtPath: archivePath) else {
                throw TarError.io("cannot create '\(archivePath)' / 無法建立 '\(archivePath)'")
            }
            output = fh
        }
        defer { if archivePath != "-" { try? output.close() } }

        // Open the archive before applying create-side -C, matching system
        // tar: a relative -f path stays relative to the invocation directory,
        // while input paths are resolved from the requested directory.
        // 先開啟封存輸出再套用建立端 -C，與系統 tar 一致：相對 -f 路徑仍以
        // 呼叫時目錄為基準，輸入路徑則改由指定目錄解析。
        let originalDir = FileManager.default.currentDirectoryPath
        // Resolve the archive's own path here, before the chdir: TarWriter looks
        // it up to keep the archive out of itself, and per the note above a
        // relative -f stays relative to the invocation directory, so resolving
        // it after -C would name a different file or nothing at all.
        // 在 chdir 之前於此解析封存自身的路徑：TarWriter 會查詢它以將封存排除在自己
        // 之外，而依上方註記，相對的 -f 仍以呼叫時目錄為基準，因此在 -C 之後才解析
        // 會指到另一個檔案、或根本不存在的東西。
        let archiveAbsolute: String? = archivePath == "-" ? nil
            : ((archivePath as NSString).isAbsolutePath
               ? archivePath : originalDir + "/" + archivePath)
        if !changeDir.isEmpty && !FileManager.default.changeCurrentDirectoryPath(changeDir) {
            throw TarError.io("cannot chdir to '\(changeDir)' / 無法切換至 '\(changeDir)'")
        }
        defer {
            if !changeDir.isEmpty {
                _ = FileManager.default.changeCurrentDirectoryPath(originalDir)
            }
        }

        // Encryption wraps the codec: the sink compresses into a pipe and this
        // thread encrypts the compressed bytes on the way to the archive.
        // 加密包在 codec 之外：sink 將壓縮結果寫入 pipe，本執行緒再將壓縮後的
        // 位元組加密寫入封存。
        var sinkOutput = output
        var encryptPipe: Pipe? = nil
        let encryptGroup = DispatchGroup()
        let encryptError = ChainResult()
        if let secret = tarEncryptionSecret {
            let pipe = Pipe()
            encryptPipe = pipe
            sinkOutput = pipe.fileHandleForWriting
            encryptGroup.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                defer { encryptGroup.leave() }
                do {
                    try TarCrypto.encryptStream(input: pipe.fileHandleForReading,
                                                output: output, secret: secret,
                                                inflight: inflight)
                } catch {
                    encryptError.fail(error.localizedDescription)
                }
            }
        }

        let sink = ParallelChunkSink(codec: codec, output: sinkOutput, inflight: inflight)
        let writer = TarWriter(sink: sink, verbose: verbose,
                               archivePath: archiveAbsolute,
                               dereference: tarDereference)
        try writer.add(paths: files)
        try writer.finish()

        if encryptPipe != nil {
            try? sinkOutput.close()          // EOF for the encrypting thread / 讓加密執行緒讀到 EOF
            encryptGroup.wait()
            if let message = encryptError.message { throw TarError.io(message) }
        }
        try failIfUnreadable(writer)
    }

    /// Exit 1 after a complete archive that left members out, as bsdtar ("Error exit delayed
    /// from previous errors") and GNU tar do. Each one was reported when it was met.
    /// 封存已完整寫出、但有成員被略過時以 1 結束，與 bsdtar（"Error exit delayed from previous
    /// errors"）及 GNU tar 相同。每一項在遇到時都已回報。
    static func failIfUnreadable(_ writer: TarWriter) throws {
        let n = writer.unreadableCount
        guard n > 0 else { return }
        throw TarError.io("\(n) unreadable item(s) left out; the archive holds the rest / 有 \(n) 項讀不到而未收入；封存含其餘內容")
    }

    // ---- append / update (-r / -u) / 追加、更新 ----

    /// Report the codec name if `head` starts with a known compression magic,
    /// else nil. Used to reject -r/-u on compressed archives (matching GNU/BSD
    /// tar, which only append to uncompressed tar).
    /// 若 `head` 以已知壓縮 magic 開頭則回傳 codec 名稱，否則 nil。用於拒絕對
    /// 壓縮封存做 -r/-u（與 GNU/BSD tar 一致，僅未壓縮 tar 可追加）。
    static func compressedMagicName(_ head: Data) -> String? {
        let b = [UInt8](head)
        func has(_ magic: [UInt8]) -> Bool { b.count >= magic.count && Array(b.prefix(magic.count)) == magic }
        if has([0x1f, 0x8b]) { return "gzip" }
        if has([0x28, 0xb5, 0x2f, 0xfd]) { return "zstd" }
        if has([0xfd, 0x37, 0x7a, 0x58, 0x5a, 0x00]) { return "xz" }
        if has([0x42, 0x5a, 0x68]) { return "bzip2" }          // "BZh"
        if has([0x04, 0x22, 0x4d, 0x18]) { return "lz4" }
        if has([0x4c, 0x5a, 0x49, 0x50]) { return "lzip" }     // "LZIP"
        if has([0x1f, 0x9d]) { return "compress" }             // .Z
        if has([0x62, 0x76, 0x78]) { return "lzfse" }          // "bvx" (bvx2/bvx3/...)
        return nil
    }

    /// Scan an uncompressed tar to find (a) the logical EOF offset — the start
    /// of the first zero-block terminator — and (b) an archived name → mtime
    /// baseline for -u. Ordinary entry data is skipped by seeking, so this stays
    /// cheap on large archives; pax `x` and GNU `L` headers are read, because the
    /// name and mtime they carry are the archived truth and the 512-byte header
    /// beside them is not.
    ///
    /// Until 2026-09-19 they were skipped by size like any entry, and -u then
    /// compared against whatever the ustar field happened to hold. For an mtime past
    /// the field's 2242 ceiling that is the clamp, 8589934591, so a file dated 2286
    /// read as "newer than the archive" every time: measured on an unchanged tree,
    /// two `-u` runs left three copies of it, 4608 -> 7168 -> 9728 bytes, while the
    /// file beside it stayed at one. GNU tar keeps one copy and a constant size, in
    /// both its gnu and pax formats. A long name was wrong the same way -- the key
    /// came from the truncated field -- which the old comment here recorded as
    /// acceptable, and repeated re-adding is what it costs.
    ///
    /// 掃描未壓縮 tar，取得 (a) 邏輯 EOF 位移——第一個零塊結尾的起點——與 (b) 供 -u 用的
    /// 「檔內名稱 → mtime」基準。一般項目的資料仍以 seek 跳過，故對大型封存很省；pax 的
    /// `x` 與 GNU 的 `L` 標頭則會讀入，因為它們攜帶的名稱與 mtime 才是封存中的真值，
    /// 旁邊那個 512-byte 標頭不是。
    ///
    /// 在 2026-09-19 之前，它們與一般項目一樣依 size 跳過，於是 -u 拿 ustar 欄位裡碰巧存在
    /// 的值來比較。對超過該欄位 2242 年上限的 mtime，那個值是上限 8589934591，因此日期為
    /// 2286 年的檔案每次都被判定為「比封存新」：在未改動的樹上實測，兩次 `-u` 之後該檔有
    /// 三份，封存 4608 → 7168 → 9728 bytes，而它旁邊的檔案維持一份。GNU tar 在 gnu 與 pax
    /// 兩種格式下都維持一份且大小不變。長檔名也錯在同一處——鍵取自被截斷的欄位——此處舊註解
    /// 曾記載那是可接受的，而其代價就是反覆重新追加。
    static func scanTarEntries(path: String) throws -> (eofOffset: UInt64, baseline: [String: TarUpdateStamp]) {
        guard let fh = FileHandle(forReadingAtPath: path) else {
            throw TarError.io("cannot open '\(path)' / 無法開啟 '\(path)'")
        }
        defer { try? fh.close() }

        let head = (try? fh.read(upToCount: 8)) ?? Data()
        if let codecName = compressedMagicName(head) {
            throw TarError.io("cannot append to a \(codecName)-compressed archive; -r/-u work on uncompressed tar only / 無法對 \(codecName) 壓縮封存做 -r/-u；僅支援未壓縮 tar")
        }

        var offset: UInt64 = 0
        var baseline: [String: TarUpdateStamp] = [:]
        // Overrides from the extended header in front of the next entry.
        // 來自下一個項目前方擴充標頭的覆寫值。
        var pendingName: String? = nil
        var pendingMtime: UInt64? = nil
        var pendingNanos: UInt32 = 0
        // An extended header holds a few records; anything larger is not one this scan
        // needs, and reading it on the strength of a size field in the file itself is how
        // an archive gets to choose an allocation. Past the cap it is skipped as before.
        // 擴充標頭只裝少量記錄；更大的東西不是本掃描需要的，而僅憑檔案自身的 size 欄位就去
        // 讀取它，正是讓封存決定配置多少記憶體的途徑。超過上限者一如既往跳過。
        let extendedHeaderMax: UInt64 = 1 << 20
        while true {
            try fh.seek(toOffset: offset)
            guard let block = try fh.read(upToCount: TAR_BLOCK), !block.isEmpty else {
                break   // no zero-block terminator; append at current end / 無零塊結尾，於目前末端接續
            }
            // A partial block is not a tar: a 100-byte text file ended the scan here at offset 0,
            // and runAppend truncated it to nothing. / 不滿一個區塊就不是 tar：100 位元組的文字檔
            // 會在位移 0 結束掃描，runAppend 隨即把它截成空檔。
            guard block.count == TAR_BLOCK else {
                throw TarError.io("'\(path)' is not a tar archive (it ends in a partial block at byte \(offset)); nothing was appended / '\(path)' 不是 tar 封存（位元組 \(offset) 處以不滿一個區塊結束）；未附加任何內容")
            }
            if block.allSatisfy({ $0 == 0 }) { break }   // logical EOF / 邏輯 EOF
            let h = [UInt8](block)
            // Verify the checksum, as the reader does. Without it any file "scanned": text parsed
            // as headers of size 0, the scan stopped at the last partial block, and runAppend
            // truncated the file there and appended a tar -- `-rf notes.txt x` cut the end off
            // notes.txt, exit 0 (2026-10-31 review H6). A ZIP or an encrypted archive fails here
            // too. Thrown before runAppend truncates, so the file is left as it was.
            // 與讀取端一樣驗證校驗和。少了它，任何檔案都「掃得過」：文字被當成 size 0 的標頭，掃描
            // 停在最後一個不滿的區塊，runAppend 就在那裡截斷再接上 tar——`-rf notes.txt x` 截掉了
            // notes.txt 的結尾並以 0 結束（2026-10-31 審查 H6）。ZIP 與加密封存也會在此失敗。此錯誤
            // 在 runAppend 截斷之前丟出，所以檔案保持原狀。
            var sum: UInt64 = 0
            for i in 0..<TAR_BLOCK { sum += UInt64(i >= 148 && i < 156 ? UInt8(ascii: " ") : h[i]) }
            guard sum == parseTarNumber(h[148..<156]) else {
                throw TarError.io("'\(path)' is not a tar archive (header checksum mismatch at byte \(offset)); nothing was appended / '\(path)' 不是 tar 封存（位元組 \(offset) 處標頭校驗和不符）；未附加任何內容")
            }
            func str(_ range: Range<Int>) -> String {
                let slice = h[range]
                let end = slice.firstIndex(of: 0) ?? range.upperBound
                return String(decoding: slice[range.lowerBound..<end], as: UTF8.self)
            }
            var name = str(0..<100)
            let prefix = str(345..<500)
            if !prefix.isEmpty { name = prefix + "/" + name }
            let size = parseTarNumber(h[124..<136])
            let mtime = parseTarNumber(h[136..<148])
            let typeflag = h[156]
            // Same overflow as skipData's, in the -u/-r scanner. / 與 skipData 同一個溢位，位於
            // -u/-r 的掃描器內。
            guard let paddedData = tarPaddedLength(size) else {
                throw TarError.format("member size out of range / 成員長度超出範圍")
            }
            let dataBlocks = UInt64(paddedData)

            switch typeflag {
            case UInt8(ascii: "x"), UInt8(ascii: "L"):
                // The handle sits just past the header, so the records read directly.
                // 讀取位置正好在標頭之後，故記錄可直接讀出。
                if size > 0, size <= extendedHeaderMax,
                   let data = try fh.read(upToCount: Int(size)), data.count == Int(size) {
                    if typeflag == UInt8(ascii: "L") {
                        let end = data.firstIndex(of: 0) ?? data.endIndex
                        pendingName = String(decoding: data[data.startIndex..<end], as: UTF8.self)
                    } else {
                        var pos = data.startIndex
                        while pos < data.endIndex {
                            guard let sp = data[pos...].firstIndex(of: UInt8(ascii: " ")),
                                  let len = Int(String(decoding: data[pos..<sp], as: UTF8.self)),
                                  len > 0, len <= data.endIndex - pos, pos + len >= sp + 2 else { break }
                            let rec = data[sp + 1..<pos + len - 1]   // strip trailing "\n"
                            if let eq = rec.firstIndex(of: UInt8(ascii: "=")) {
                                let key = String(decoding: rec[rec.startIndex..<eq], as: UTF8.self)
                                let val = String(decoding: rec[rec.index(after: eq)...], as: UTF8.self)
                                if key == "path" { pendingName = val }
                                if key == "mtime" {
                                    let parts = val.split(separator: ".", maxSplits: 1,
                                                          omittingEmptySubsequences: false)
                                    if let whole = parts.first, let v = UInt64(whole) { pendingMtime = v }
                                    // 小數取前 9 位補成奈秒，供 -u 比較（見 skipForUpdate）。
                                    // The fraction's first 9 digits, scaled to ns, for -u (see skipForUpdate).
                                    if parts.count == 2 {
                                        let digits = parts[1].prefix(9)
                                        if !digits.isEmpty, digits.allSatisfy({ ("0"..."9").contains($0) }),
                                           let n = UInt32(digits) {
                                            var scale: UInt32 = 1
                                            for _ in digits.count..<9 { scale *= 10 }
                                            pendingNanos = n * scale
                                        }
                                    }
                                }
                            }
                            pos += len
                        }
                    }
                }
                offset += UInt64(TAR_BLOCK) + dataBlocks
                continue
            case UInt8(ascii: "g"), UInt8(ascii: "K"):
                // A global header applies to every following entry and a long linkname
                // says nothing about this entry's name or mtime; both are skipped, and
                // neither clears a pending override.
                // 全域標頭作用於其後所有項目，長連結名則與本項目的名稱與 mtime 無關；
                // 兩者皆跳過，也都不清除待套用的覆寫值。
                offset += UInt64(TAR_BLOCK) + dataBlocks
                continue
            default:
                break
            }

            // Directory names are stored with a trailing "/"; strip it so the
            // key matches TarWriter.archiveName for dirs (though dirs are not
            // gated by -u). / 目錄名以 "/" 結尾，去除以對齊 archiveName。
            var key = pendingName ?? name
            if key.hasSuffix("/") { key.removeLast() }
            baseline[key] = (pendingMtime ?? mtime, pendingMtime != nil ? pendingNanos : 0)
            pendingName = nil
            pendingMtime = nil
            pendingNanos = 0
            offset += UInt64(TAR_BLOCK) + dataBlocks
        }
        return (offset, baseline)
    }

    static func runAppend(archivePath: String, files: [String], update: Bool,
                          changeDir: String, inflight: Int, verbose: Bool) throws {
        guard !files.isEmpty else {
            throw TarError.io("no files to append / 未指定要追加的檔案")
        }
        guard archivePath != "-" else {
            throw TarError.io("-r/-u need a seekable -f archive (not stdin/stdout) / -r/-u 需可定位的 -f 封存檔（不可用 stdin/stdout）")
        }
        let fm = FileManager.default
        // Missing archive: create it, matching GNU tar's -r/-u semantics.
        // 封存檔不存在：直接建立，與 GNU tar 的 -r/-u 語意一致。
        if !fm.fileExists(atPath: archivePath) {
            try runCreate(archivePath: archivePath, files: files, codec: .none,
                          changeDir: changeDir, inflight: inflight, verbose: verbose)
            return
        }

        let (eofOffset, baseline) = try scanTarEntries(path: archivePath)

        guard let output = FileHandle(forWritingAtPath: archivePath) else {
            throw TarError.io("cannot open '\(archivePath)' for append / 無法開啟 '\(archivePath)' 以追加")
        }
        defer { try? output.close() }
        try output.truncate(atOffset: eofOffset)   // drop the old zero-block terminator / 移除舊的零塊結尾
        try output.seek(toOffset: eofOffset)

        // Resolve the archive's own path before the chdir below. TarWriter looks
        // it up to keep the archive out of itself, and a relative path resolved
        // after -C would name a different file -- or nothing.
        // 在下方 chdir 之前解析封存自身的路徑。TarWriter 會查詢它以將封存排除在自己
        // 之外，而在 -C 之後才解析的相對路徑，指到的會是另一個檔案——或什麼都不是。
        let archiveAbsolute = (archivePath as NSString).isAbsolutePath
            ? archivePath : fm.currentDirectoryPath + "/" + archivePath

        // Apply create-side -C after opening the archive, same as runCreate.
        // 開啟封存後再套用建立端 -C，與 runCreate 一致。
        let originalDir = fm.currentDirectoryPath
        if !changeDir.isEmpty && !fm.changeCurrentDirectoryPath(changeDir) {
            throw TarError.io("cannot chdir to '\(changeDir)' / 無法切換至 '\(changeDir)'")
        }
        defer {
            if !changeDir.isEmpty { _ = fm.changeCurrentDirectoryPath(originalDir) }
        }

        let sink = ParallelChunkSink(codec: .none, output: output, inflight: inflight)
        // dereference passed here too: -r and -u used to ignore -h, since only the create
        // path handed it to TarWriter (2026-09-27 review).
        // 這裡也要傳 dereference：原本只有建立路徑把它交給 TarWriter，於是 -r 與 -u 會忽略
        // -h（2026-09-27 審查）。
        let writer = TarWriter(sink: sink, verbose: verbose,
                               updateBaseline: update ? baseline : nil,
                               archivePath: archiveAbsolute,
                               dereference: tarDereference)
        try writer.add(paths: files)
        try writer.finish()
        try failIfUnreadable(writer)
    }

    // ---- delete (swift_tar-only; BSD tar has no --delete) / 刪除（swift_tar 獨有，BSD tar 無此功能）----

    /// Remove named members from an uncompressed tar in place (≈ GNU tar
    /// --delete, which BSD tar lacks). Entries are streamed to a temp file:
    /// kept ones (with any preceding pax/GNU extended headers) are copied
    /// byte-for-byte, deleted ones — and their extended headers — are dropped.
    /// Large entry data is skipped by seeking, never buffered. The temp file
    /// then atomically replaces the original.
    /// 就地從未壓縮 tar 移除指定項目（≈ GNU tar --delete，BSD tar 沒有）。項目
    /// 串流至暫存檔：保留者（含其前置 pax/GNU 擴充標頭）逐位元組複製，刪除者
    /// （連同其擴充標頭）丟棄。大型項目資料以 seek 略過、不進記憶體。最後以暫存檔
    /// 原子替換原檔。
    static func runDelete(archivePath: String, names: [String], verbose: Bool) throws {
        guard !names.isEmpty else {
            throw TarError.io("no members to delete / 未指定要刪除的項目")
        }
        guard archivePath != "-" else {
            throw TarError.io("--delete needs a seekable -f archive (not stdin/stdout) / --delete 需可定位的 -f 封存檔（不可用 stdin/stdout）")
        }
        let fm = FileManager.default
        guard fm.fileExists(atPath: archivePath) else {
            throw TarError.io("cannot open '\(archivePath)' / 無法開啟 '\(archivePath)'")
        }
        guard let input = FileHandle(forReadingAtPath: archivePath) else {
            throw TarError.io("cannot open '\(archivePath)' / 無法開啟 '\(archivePath)'")
        }
        defer { try? input.close() }

        let head = (try? input.read(upToCount: 8)) ?? Data()
        if let codecName = compressedMagicName(head) {
            throw TarError.io("cannot delete from a \(codecName)-compressed archive; --delete works on uncompressed tar only / 無法從 \(codecName) 壓縮封存刪除；--delete 僅支援未壓縮 tar")
        }
        try input.seek(toOffset: 0)

        func norm(_ s: String) -> String {
            var t = s
            while t.hasSuffix("/") { t.removeLast() }
            return t
        }
        let wanted = Set(names.map { norm($0) })
        var matched = Set<String>()

        let tmpPath = archivePath + ".swifttar-del.tmp"
        // 暫存檔先以 0600 建立，替換前再改成原檔的權限：0.1.4 以預設 0644 建立，於是 0600 的
        // 封存在 --delete 之後變成人人可讀。（2026-10-31 審查 M14）
        // The temp file starts at 0600 and takes the original's mode before the
        // replace: 0.1.4 created it at the default 0644, so a 0600 archive became
        // world-readable after --delete. (2026-10-31 review M14)
        let originalMode = (try? fm.attributesOfItem(atPath: archivePath))?[.posixPermissions] as? NSNumber
        _ = fm.createFile(atPath: tmpPath, contents: nil, attributes: [.posixPermissions: 0o600])
        guard let output = FileHandle(forWritingAtPath: tmpPath) else {
            throw TarError.io("cannot create temp '\(tmpPath)' / 無法建立暫存 '\(tmpPath)'")
        }
        var outputClosed = false
        func closeOutput() { if !outputClosed { try? output.close(); outputClosed = true } }
        // On any thrown error, drop the half-written temp file.
        // 若中途拋錯，清掉寫到一半的暫存檔。
        defer { closeOutput(); try? fm.removeItem(atPath: tmpPath) }

        func readFull(_ n: Int) throws -> Data? {
            var buf = Data(); buf.reserveCapacity(n)
            while buf.count < n {
                guard let part = try input.read(upToCount: n - buf.count), !part.isEmpty else {
                    return buf.isEmpty ? nil : buf
                }
                buf.append(part)
            }
            return buf
        }
        func str(_ h: [UInt8], _ range: Range<Int>) -> String {
            let slice = h[range]
            let end = slice.firstIndex(of: 0) ?? range.upperBound
            return String(decoding: slice[range.lowerBound..<end], as: UTF8.self)
        }

        var pending = Data()          // buffered pre-headers (pax x, GNU L/K) for the next entry
        var pendingName: String? = nil // effective name override from those pre-headers
        var removed = 0

        entries: while true {
            guard let block = try readFull(TAR_BLOCK), block.count == TAR_BLOCK else { break }
            if block.allSatisfy({ $0 == 0 }) { break }   // logical EOF / 邏輯 EOF
            let h = [UInt8](block)
            let size = parseTarNumber(h[124..<136])
            let typeflag = h[156]
            // Same overflow as skipData's, in --delete's scanner. Here the `* TAR_BLOCK` after
            // the Int conversion could overflow too, which tarPaddedLength's single Int result
            // removes along with the addition.
            // 與 skipData 同一個溢位，位於 --delete 的掃描器內。此處在 Int 轉換之後的
            // `* TAR_BLOCK` 同樣可能溢位，tarPaddedLength 回傳單一 Int 結果即一併消除。
            guard let dataLen = tarPaddedLength(size) else {
                throw TarError.format("member size out of range / 成員長度超出範圍")
            }

            switch typeflag {
            case UInt8(ascii: "x"), UInt8(ascii: "L"), UInt8(ascii: "K"):
                // Per-entry extended header: buffer header + data, decode name.
                // 逐項目擴充標頭：緩衝標頭＋資料，並解出名稱。
                guard size <= tarExtendedHeaderMax else {
                    throw TarError.format("extended header too large (\(size) bytes) / 擴充標頭過大（\(size) 位元組）")
                }
                guard let data = try readFull(dataLen), data.count == dataLen else {
                    throw TarError.format("truncated extended header / 擴充標頭不完整")
                }
                if typeflag == UInt8(ascii: "x") {
                    let records = data.prefix(Int(size))
                    var pos = records.startIndex
                    while pos < records.endIndex {
                        guard let sp = records[pos...].firstIndex(of: UInt8(ascii: " ")),
                              let len = Int(String(decoding: records[pos..<sp], as: UTF8.self)),
                              len > 0, len <= records.endIndex - pos, pos + len >= sp + 2 else { break }
                        let kv = records[(sp + 1)..<(pos + len)]
                        if let eq = kv.firstIndex(of: UInt8(ascii: "=")) {
                            let key = String(decoding: kv[kv.startIndex..<eq], as: UTF8.self)
                            if key == "path" {
                                var v = kv[(eq + 1)...]
                                if v.last == UInt8(ascii: "\n") { v = v.dropLast() }
                                pendingName = String(decoding: v, as: UTF8.self)
                            }
                        }
                        pos += len
                    }
                } else if typeflag == UInt8(ascii: "L") {   // GNU long name
                    let raw = data.prefix(Int(size))
                    let end = raw.firstIndex(of: 0) ?? raw.endIndex
                    pendingName = String(decoding: raw[raw.startIndex..<end], as: UTF8.self)
                }
                pending.append(block)
                pending.append(data)
                continue

            case UInt8(ascii: "g"):
                // Global pax header: applies to all following entries, always keep.
                // 全域 pax 標頭：作用於後續所有項目，一律保留。
                guard size <= tarExtendedHeaderMax else {
                    throw TarError.format("global header too large (\(size) bytes) / 全域標頭過大（\(size) 位元組）")
                }
                guard let data = try readFull(dataLen), data.count == dataLen else {
                    throw TarError.format("truncated global header / 全域標頭不完整")
                }
                try output.write(contentsOf: block)
                try output.write(contentsOf: data)
                continue

            default:
                var name = str(h, 0..<100)
                let prefix = str(h, 345..<500)
                if !prefix.isEmpty { name = prefix + "/" + name }
                let effName = pendingName ?? name
                // 名稱相符，或位在某個指定目錄之下，與 GNU tar 相同：0.1.4 的 `--delete sub` 只刪
                // `sub/` 項目，`sub/c.txt` 留在封存裡。（2026-10-31，比較文件發現，N4）
                // A match, or anything under a named directory, as GNU tar does: in 0.1.4
                // `--delete sub` removed the `sub/` entry and left `sub/c.txt`. (2026-10-31,
                // found by the comparison document, N4)
                let key = norm(effName)
                var hit: String? = wanted.contains(key) ? key : nil
                if hit == nil {
                    var parent = key
                    while hit == nil, let slash = parent.lastIndex(of: "/") {
                        parent = String(parent[..<slash])
                        if wanted.contains(parent) { hit = parent }
                    }
                }
                if let hit {
                    matched.insert(hit)
                    removed += 1
                    if verbose { eprint("d \(effName)") }
                    // drop pending pre-headers + this entry's data / 丟棄前置標頭與本項目資料
                    pending.removeAll(keepingCapacity: true)
                    pendingName = nil
                    try input.seek(toOffset: try input.offset() + UInt64(dataLen))
                } else {
                    // keep: write pre-headers + header, then stream the data
                    // 保留：寫出前置標頭與標頭，再串流資料
                    if !pending.isEmpty { try output.write(contentsOf: pending) }
                    pending.removeAll(keepingCapacity: true)
                    pendingName = nil
                    try output.write(contentsOf: block)
                    var remaining = dataLen
                    while remaining > 0 {
                        let want = min(remaining, DECODE_CHUNK)
                        guard let part = try readFull(want), part.count == want else {
                            throw TarError.format("truncated file data / 檔案資料不完整")
                        }
                        try output.write(contentsOf: part)
                        remaining -= want
                    }
                }
            }
        }
        // Terminate with two zero blocks (standard tar EOF).
        // 以兩個全零區塊作結尾（標準 tar EOF）。
        try output.write(contentsOf: Data(count: TAR_BLOCK * 2))
        closeOutput()
        try? input.close()

        for miss in wanted.subtracting(matched).sorted() {
            eprint("swift_tar: '\(miss)': not found in archive / 封存中找不到 '\(miss)'")
        }
        guard removed > 0 else {
            // Nothing removed: leave the original untouched, discard temp.
            // 未刪除任何項目：原檔不動，丟棄暫存。
            try? fm.removeItem(atPath: tmpPath)
            throw TarError.io("no matching members deleted / 未刪除任何符合的項目")
        }
        if let originalMode {
            try? fm.setAttributes([.posixPermissions: originalMode], ofItemAtPath: tmpPath)
        }
        // Replace the original with the rewritten archive. On POSIX rename(2) does it in one
        // step; 0.1.4 removed the original first, so a failure between the two calls left no
        // archive at all (2026-10-31 review M14). Windows keeps remove-then-move.
        // 以重寫後的封存替換原檔。POSIX 上 rename(2) 一步完成；0.1.4 先刪原檔，兩個呼叫之間
        // 若失敗就什麼都沒留下（2026-10-31 審查 M14）。Windows 維持先刪再移。
#if os(Windows)
        _ = try? fm.removeItem(atPath: archivePath)
        try fm.moveItem(atPath: tmpPath, toPath: archivePath)
#else
        guard rename(tmpPath, archivePath) == 0 else {
            throw TarError.io("cannot replace '\(archivePath)': \(String(cString: strerror(errno))) / 無法替換 '\(archivePath)'")
        }
#endif
        if verbose { eprint("swift_tar: deleted \(removed) member(s) / 已刪除 \(removed) 個項目") }
    }

    // ---- shared input opening / 共用輸入開啟 ----

    static func openInput(_ archivePath: String) throws -> FileHandle {
        if archivePath == "-" { return .standardInput }
        guard let fh = FileHandle(forReadingAtPath: archivePath) else {
            throw TarError.io("cannot open '\(archivePath)' / 無法開啟 '\(archivePath)'")
        }
        return fh
    }

    // ---- list / extract / 列出、解出 ----

    static func runRead(archivePath: String, extract: Bool, destDir: String,
                        inflight: Int, verbose: Bool,
                        writeBackend: WriteBackend = .ucrt,
                        restoreMtime: Bool = true,
                        stripComponents: Int = 0,
                        toStdout: Bool = false,
                        ignoreZeros: Bool = false,
                        force: Bool = false,
                        members: [String] = []) throws {
        // `-C` must name a directory, or nothing at all. It may not name an
        // existing file. Both reference tars refuse outright -- bsdtar with
        // "could not chdir to '<path>'", GNU tar with "Cannot open: Not a
        // directory" -- and both leave the file untouched.
        //
        // This has to be checked here, before extraction, because the tar path
        // folds -C into each member's path rather than chdir()ing: the -C target
        // then arrives at the parent-directory step as an ordinary parent to be
        // created, and `ensureDirectory` clears a non-directory that blocks a
        // directory. That is right for a name the archive claims and wrong for
        // the destination root the user typed. Without this guard, `-C notes.txt`
        // instead of `-C notes/` deleted the file and exited 0.
        //
        // `-C` 必須指向目錄，或指向不存在的路徑，不得指向既有的檔案。兩個參照實作都
        // 直接拒絕——bsdtar 回 "could not chdir to '<path>'"，GNU tar 回
        // "Cannot open: Not a directory"——且都不動該檔案。
        //
        // 必須在解出之前於此檢查，因為 tar 路徑是把 -C 併入每個成員的路徑而非
        // chdir()：該 -C 目標於是以「一個待建立的普通父目錄」的身分抵達父目錄建立那一
        // 步，而 `ensureDirectory` 會清掉擋住目錄的非目錄。那對「封存所聲稱的名稱」是
        // 對的，對「使用者鍵入的目的地根目錄」則是錯的。少了這道守門，把 `-C notes/`
        // 打成 `-C notes.txt` 會刪掉該檔案並以 0 結束。
        if extract && !destDir.isEmpty {
            var destIsDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: destDir, isDirectory: &destIsDir),
               !destIsDir.boolValue {
                throw TarError.io(
                    "-C '\(destDir)' is not a directory; nothing was extracted / "
                    + "-C '\(destDir)' 不是目錄；未解出任何內容")
            }
            // Its parents too: `-C thesis.docx/restore` does not exist, so the check above
            // passed, and the file was later cleared out of the way (2026-10-31 review H3).
            // 上層也要查：`-C thesis.docx/restore` 不存在，所以上面那道檢查放行，而該檔案稍後
            // 被當成阻擋物清掉（2026-10-31 審查 H3）。
            var prefix: String? = nil
            for comp in destDir.split(separator: "/", omittingEmptySubsequences: false).dropLast() {
                let next = prefix.map { $0 + "/" + comp } ?? String(comp)
                prefix = next
                if next.isEmpty { continue }
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: next, isDirectory: &isDir), !isDir.boolValue {
                    throw TarError.io(
                        "-C '\(destDir)': '\(next)' is not a directory; nothing was extracted / "
                        + "-C '\(destDir)'：'\(next)' 不是目錄；未解出任何內容")
                }
            }
        }
        let input = try openInput(archivePath)
        defer { if archivePath != "-" { try? input.close() } }

        let group = DispatchGroup()
        let result = ChainResult()
        let stream = resolveFilterChain(input: input, prefix: Data(),
                                        filePath: archivePath, inflight: inflight,
                                        group: group, result: result)
        if verbose {
            let fmt = stream.names.isEmpty ? "none" : stream.names.joined(separator: " → ")
            eprint("swift_tar: compression format / 壓縮格式：\(fmt)")
        }
        guard result.ok else {
            throw TarError.io(result.message ?? "filter chain failed / filter 鏈失敗")
        }
        let options = TarReader.Options(extract: extract, destDir: destDir, verbose: verbose,
                                        inflight: inflight, writeBackend: writeBackend,
                                        stripComponents: stripComponents,
                                        restoreMtime: restoreMtime,
                                        toStdout: toStdout,
                                        ignoreZeros: ignoreZeros,
                                        force: force,
                                        members: members)
        try TarReader(input: stream.handle, prefix: stream.prefix).run(options: options)
        group.wait()
        guard result.ok else {
            throw TarError.io(result.message ?? "decompression failed / 解壓失敗")
        }
    }

    // ---- cat (bsdcat equivalent) / cat 模式（等同 bsdcat）----

    /// Encrypt a file as-is, without tar or a codec: `-f` is the input, the
    /// encrypted result goes to stdout. Useful for encrypting an archive that
    /// already exists. / 原樣加密一個檔案，不做 tar 也不壓縮：`-f` 為輸入，加密
    /// 結果寫到 stdout。適合加密既有的封存。
    static func runEncryptOnly(inputPath: String, secret: TarCrypto.KeySecret,
                               inflight: Int) throws {
        let input = try openInput(inputPath)
        defer { if inputPath != "-" { try? input.close() } }
        try TarCrypto.encryptStream(input: input, output: .standardOutput, secret: secret,
                                    inflight: inflight)
    }

    /// Strip only the encryption layer: `-f` is the encrypted input and the
    /// still-compressed payload goes to stdout, so an encrypted .tar.gz comes
    /// back as a plain .tar.gz. Unlike --cat, the codec is left untouched.
    /// 只剝除加密層：`-f` 為加密輸入，仍為壓縮狀態的內容寫到 stdout，因此加密的
    /// .tar.gz 會還原成一般 .tar.gz。與 --cat 不同，壓縮層不會被拆掉。
    static func runDecryptOnly(inputPath: String, inflight: Int) throws {
        let input = try openInput(inputPath)
        defer { if inputPath != "-" { try? input.close() } }

        var head = Data()
        while head.count < TarCrypto.magic.count,
              let part = try input.read(upToCount: TarCrypto.magic.count - head.count),
              !part.isEmpty {
            head.append(part)
        }
        guard [UInt8](head) == TarCrypto.magic else {
            throw TarError.io("not an encrypted archive (no swift_tar encryption header)"
                              + " / 不是加密封存（沒有 swift_tar 加密標頭）")
        }
        guard let provider = tarDecryptionSecretProvider else {
            throw TarError.io("no key available / 無可用金鑰")
        }
        try TarCrypto.decryptStream(input: input, prefix: head, output: .standardOutput,
                                    secret: try provider(), inflight: inflight)
    }

    static func runCat(archivePath: String, inflight: Int, verbose: Bool) throws {
        let input = try openInput(archivePath)
        defer { if archivePath != "-" { try? input.close() } }

        let group = DispatchGroup()
        let result = ChainResult()
        let stream = resolveFilterChain(input: input, prefix: Data(),
                                        filePath: archivePath, inflight: inflight,
                                        group: group, result: result)
        if verbose {
            let fmt = stream.names.isEmpty ? "none" : stream.names.joined(separator: " → ")
            eprint("swift_tar: compression format / 壓縮格式：\(fmt)")
        }
        guard result.ok else {
            throw TarError.io(result.message ?? "filter chain failed / filter 鏈失敗")
        }
        let out = FileHandle.standardOutput
        if !stream.prefix.isEmpty { try out.write(contentsOf: stream.prefix) }
        // One reused buffer, as in the decoders (see readInto). This loop used to take a fresh
        // Data per read with no pool to drain it, so `--cat` held the whole output in memory
        // -- 1.1 GB resident for 1 GiB -- and faulted in every page of it, codec or not.
        // 與解碼器相同，使用一個重複使用的緩衝區（見 readInto）。這個迴圈原本每次讀取都拿到新的
        // Data，又沒有 pool 排空，所以 `--cat` 把整個輸出留在記憶體裡——1 GiB 常駐 1.1 GB——
        // 且每一頁都要 fault 一次，有沒有 codec 都一樣。
        let buf = UnsafeMutableRawPointer.allocate(byteCount: DECODE_CHUNK, alignment: 64)
        defer { buf.deallocate() }
        while let n = readInto(stream.handle, buf, DECODE_CHUNK), n > 0 {
            guard writeFrom(out, buf, n) else {
                throw TarError.io("cannot write the output / 無法寫出輸出")
            }
        }
        group.wait()
        guard result.ok else {
            throw TarError.io(result.message ?? "decompression failed / 解壓失敗")
        }
    }

    // ---- identify (magic detection only, like `file`) / 辨識（只做 magic 偵測，類似 file）----

    /// Detect the compression/filter chain of `archivePath` by magic bytes,
    /// classify the decoded payload as tar or raw, print the result and stop —
    /// no extraction, nothing written to disk. Reuses the same libarchive-style
    /// bidder chain the read path uses, so detection is identical. Only enough
    /// bytes are read to identify (one tar block past the last filter); the
    /// decoder threads unwind on process exit.
    /// 依 magic 位元組偵測 `archivePath` 的壓縮／filter 鏈，判定解出的 payload 是 tar
    /// 或原始內容，印出後即停——不解壓、不落地。重用讀取端相同的 libarchive bidder
    /// 鏈，偵測結果一致。只讀到足以辨識（最後一層 filter 後一個 tar 區塊）；解碼
    /// 執行緒在行程結束時收束。
    static func runIdentify(archivePath: String, inflight: Int) throws {
        // Deliberately do not close `input`: the decoder threads may still be
        // reading it, and this is a one-shot command — the OS reclaims the fd
        // on exit. / 刻意不關閉 `input`：解碼執行緒可能仍在讀，且這是一次性指令，
        // fd 由行程結束時回收。
        let input = try openInput(archivePath)
        let group = DispatchGroup()
        let result = ChainResult()
        let stream = resolveFilterChain(input: input, prefix: Data(),
                                        filePath: archivePath, inflight: inflight,
                                        group: group, result: result)
        let label = archivePath == "-" ? "<stdin>" : archivePath

        // A bidder claimed the stream but it could not be decoded (e.g. lzop
        // without liblzo2): report the detected filter without probing further.
        // 有 bidder 認領但無法解碼（例如缺 liblzo2 的 lzop）：只回報偵測到的 filter。
        guard result.ok else {
            // The identification goes to stdout; why it could not be taken
            // further goes to stderr. They used to be joined by an em dash on
            // one stdout line, so `--identify` on an encrypted archive with no
            // key printed
            //
            //   file: encrypted (ChaCha20-Poly1305) — stdin is not a terminal —
            //   pass the key with --keyfile <path>
            //
            // at exit 0: half answer, half error, in the field a script reads.
            // The README tells scripts to match the printed text, so gluing an
            // advisory onto it breaks the one contract this command has. What it
            // did identify is still true and still worth printing -- the file IS
            // encrypted -- so the exit code stays 0, as it does for
            // "unrecognized".
            //
            // 辨識結果送 stdout；無法再往下的原因送 stderr。兩者原本以破折號併在同一行
            // stdout 上，因此對加密封存且未提供金鑰執行 `--identify` 時，會在離開碼 0 之下
            // 印出「一半是答案、一半是錯誤」的內容，而那正是腳本要讀的欄位。README 要求
            // 腳本比對印出的文字，把建議句黏上去便破壞了這個命令唯一的約定。它確實辨識到
            // 的部分仍然為真、仍值得印出——該檔案的確是加密的——故離開碼維持 0，與
            // 「unrecognized」的情形一致。
            let chain = stream.names.isEmpty ? "unknown" : stream.names.joined(separator: " → ")
            print("\(label): \(chain)")
            if let why = result.message {
                eprint("swift_tar: cannot look inside '\(label)': \(why)")
            }
            return
        }

        // Peek the decoded payload's first tar block to classify tar vs raw.
        // 探解出 payload 的第一個 tar 區塊，判定 tar 或原始內容。
        var head = Data(stream.prefix)
        while head.count < TAR_BLOCK,
              let part = try? stream.handle.read(upToCount: TAR_BLOCK - head.count), !part.isEmpty {
            head.append(part)
        }
        let h = [UInt8](head)
        let isTar = h.count >= 262 && Array(h[257..<262]) == Array("ustar".utf8)

        var chain = stream.names
        if isTar {
            chain.append("tar")
        } else if stream.names.isEmpty {
            chain.append("unrecognized (not tar) / 無法辨識（非 tar）")
        } else {
            chain.append("raw payload / 原始內容")
        }
        print("\(label): \(chain.joined(separator: " → "))")
    }
}
