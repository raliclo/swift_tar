# swift_tar

A multi-core `tar` archiver written in Swift, built on the `lzfse2`
compression engine and modeled on **libarchive**'s filter architecture.

- **繁體中文說明： [README.zh-TW.md](./README.zh-TW.md)**
- **[FAQ.md](./FAQ.md)** — measured answers on VM cores, emulation cost, and
  whether to pack with swift_tar or bsdtar when transferring

## Highlights

- **ustar + pax** container: long paths, files > 8 GiB, symlinks, hardlink
  dedup, FIFOs (POSIX) — interoperable with `bsdtar` / GNU `tar`.
- **Multi-core compression**: the archive byte stream is split into 4 MiB
  chunks compressed concurrently and written back in order — the same
  concurrency skeleton as `lzfse2`'s `runParallelEncode`.
- **libarchive-style read filters**: the codec is auto-detected by magic
  bytes and filters stack (e.g. `payload.tar.gz.uu`).
- **True ZIP/ZIP64 backend**: the bundled libarchive creates and reads standard
  ZIP containers on macOS and Windows; ZIP64 is automatic or can be forced.
- **Authenticated encryption**: ChaCha20-Poly1305 over 4 MiB chunks, sealed
  concurrently across `-n` like the codecs, layered outside the codec so any
  archive can be encrypted. Reading detects and decrypts it automatically —
  no flag needed. Tampering, reordering and truncation are all detected.
  Pure Swift — no CryptoKit or OpenSSL.
- **C libraries used the libarchive way**: `zlib` / `libbz2` / `liblzma` /
  `libzstd` / `liblz4` supply the compression primitive; the container
  framing is assembled by swift_tar. `compress`/LZW, uudecode and the RPM
  wrapper are pure-Swift ports of libarchive's built-in filters.

## Build

Requires the Xcode toolchain (`swiftc`) and `cmake`:

```sh
git submodule update --init   # lzfse2 + libarchive + zlib + xz + lz4 + zstd
./build.zsh                    # → release/swift_tar
```

No Homebrew packages are needed. `liblzma`, `liblz4` and `libzstd` are built
from the pinned submodules by `build_codecs.zsh` and linked statically, so the
version in a binary is a committed fact rather than whatever `brew upgrade` last
installed. `zlib` and `libbz2` come from the SDK, dynamically, and
`compile_tar.zsh` records the linked dylib in `version-mac.txt`. macOS uses the
system zlib because it inflates about 1.9× faster than the pinned 1.3.2 on
Apple silicon (1.6–1.7× on gzip and ZIP extraction), with byte-identical
compressed output. The other platforms keep the pinned zlib.

`build.zsh` detects the platform with `uname` and runs that platform's build —
`compile_tar.zsh` on macOS, `compile_tar-linux.zsh` on Linux,
`compile_tar-win.bat` on Windows — so the same command works on all three.
`./build.zsh --platform` prints the detected name without building. Calling the
platform script directly still works.

On macOS, **`compile_tar.zsh` on its own only builds**: the result stays in
`release/swift_tar`, and the build ends by printing the command that installs it.
Pass `--install` (or `-install`) to also copy it to `/opt/homebrew/bin/swift_tar`.
`build.zsh` and `compile_no_lzfse.zsh` pass `--install` themselves, so they install.

### Linux

`compile_tar-linux.zsh` makes one of two builds. Both write
**`release/swift_tar`** and `version-linux.txt`, and both honour `EXCLUDE_LZFSE=1`.

- `./compile_tar-linux.zsh`, the default: glibc, with the Swift runtime linked
  dynamically. It needs no Static Linux SDK. It is for local builds and is never
  released.
- `./compile_tar-linux.zsh --musl` (or `-musl`): a fully static musl executable for the
  host's architecture, built by `./compile_tar-musl.zsh native`. It is the same kind
  as the `linux-<arch>-musl` release.

Linux releases are musl only: a glibc build needs a glibc at
least as new as its build machine's (2.38 for one built on Ubuntu 24.04), so it
would not run on older systems, and glibc cannot be shipped beside it.
`release.zsh` refuses a glibc build.

Switching modes in one
checkout rebuilds the codec and libarchive build directories, whose cmake caches
remember the other mode's compiler.

#### glibc (default)

It needs a Swift toolchain and the codec headers and shared libraries. Both are
probed rather than assumed: it uses `/workspace/opt/swift` and
`/workspace/sysroot` when they exist, otherwise `swiftc` from `PATH` and `/usr`.
Override with `SWIFT_PREFIX` and `SYSROOT`.

libarchive is always built statically from the `libarchive/` submodule with this
tree's patches, as on macOS; the script stops when cmake or the sources are
missing. Two differences from the macOS build remain. The four submodule codecs
(zlib, liblzma, liblz4, libzstd) are built statically from this tree only where
cmake and their sources are present; without them the script links the
sysroot's shared libraries and says so, and such a build does not contain the
submodule pins. bzip2 is always the sysroot's. Set `CODECS_STATIC` to `1` or `0`
to decide outright. And `-DEXCLUDE_LZFSE` is applied automatically when `lzfse2/` is not
checked out, so the same script serves a full clone and a source drop without a
flag.

The link uses the toolchain's `ld.lld` when it can start. `ld.lld` needs
`libxml2.so.2` at load time; where that is the only thing missing, the script
builds it with clang from the `libxml2/` submodule and puts it on the linker's
library path only. Otherwise it links with the system `ld` and says so.
swift_tar itself never links libxml2. Compile and link are separate steps:
Swift on aarch64 marks `.rodata` writable, and the script removes that flag
from the objects in between, then refuses a binary whose `.rodata` is writable.

Verified on aarch64 Linux (buildroot, glibc, Swift 6.4.0) under QEMU: builds
clean, records its RPATH, and reports its linked libraries in
`version-linux.txt`. Verified again on x86_64 in the `swift:6.4.2-noble`
container with `EXCLUDE_LZFSE=1`: no warnings, and the binary
round-trips a `.tar.zst`, passes `--crypto-selftest` and refuses LZFSE.

The build reuses `lzfse2/lzfse-cli.swift` as a library (its top-level
`runCLI()` entry point is stripped, then both files are compiled together)
and links `-lz -lbz2 -llz4 -llzma -lzstd` plus the bundled static libarchive
ZIP backend.

The `version-linux.txt` it writes records `libc=glibc`, which is how `release.zsh`
tells it from a `--musl` build and refuses it, and `glibc_min`, the newest
`GLIBC_` symbol version the binary asks for, i.e. the oldest glibc it runs on.

#### musl (`--musl`)

It needs a Swift 6.4.x toolchain, the **matching** Static Linux SDK installed with
`swift sdk install` (the SDK name is taken from `swiftc --version`, so 6.4.1
needs `swift-6.4.1-RELEASE_static-linux`), and cmake. The toolchain is
`/workspace/opt/swift/usr` when it exists, otherwise
`swiftc` from `PATH`; override with `SWIFT_PREFIX`. The SDK is looked for in
`$SWIFT_SDKS_PATH`, `/workspace/opt/swift-sdks`, `~/.swiftpm/swift-sdks`
and `~/Library/org.swift.swiftpm/swift-sdks`, in that order; `SWIFT_STATIC_SDK`
names one outright.

libarchive and the four submodule codecs (zlib, liblzma, liblz4, libzstd) are
built statically from this tree, against the SDK's musl sysroot; bzip2 is the
SDK's static libbz2. `LIBARCHIVE_STATIC=0` and `CODECS_STATIC=0` are refused. The
LZFSE engine is included when `lzfse2/` is checked out
(`lzfse2/lzfse-cli.swift` is compiled in with its `runCLI()` entry point
stripped), and left out with `-DEXCLUDE_LZFSE` when it is not or when
`EXCLUDE_LZFSE=1`.

The link uses the toolchain's `ld.lld`. Where it cannot start only because
`libxml2.so.2` is missing, the script builds that library
from the `libxml2/` submodule and puts it on the library path; swift_tar itself
never links libxml2. Swift marks `.rodata` writable, so the objects and the SDK's
archives have that flag removed before the link, and a binary with `.rodata` in a
writable segment, a program interpreter or a `NEEDED` entry is refused. The
binary goes to **`release/swift_tar`** and its provenance to `version-linux.txt`
(not committed).

This is how the published `linux-<arch>-musl` archives are built:
`.github/workflows/release.yml` runs `EXCLUDE_LZFSE=1 ./compile_tar-linux.zsh --musl`
on an x86_64 and an aarch64 runner in the `swift:6.4.3-noble` container, with the
Static Linux SDK of that same Swift version.

### Public build without LZFSE

`compile_no_lzfse.zsh` (a wrapper for `compile_tar.zsh --no-lzfse`) builds a
public/distributable binary that ships **none** of the private LZFSE engine —
`lzfse-cli.swift` is not compiled in, so the binary can neither create nor decode
any LZFSE-family archive (`other3` / `bvx3` / `bvx2`) and contains no LZFSE code
or format strings. The standard external codecs (gzip / bzip2 / xz / zstd / lz4),
plain tar, and ZIP/ZIP64 are unaffected. This build does not need the `lzfse2`
submodule.

```sh
./compile_no_lzfse.zsh         # → release/swift_tar (public, LZFSE-free)
./test/test_no_lzfse.zsh            # verify the exclusion + standard codecs still work
```

### Windows

Windows requires Swift, CMake, and the Visual Studio 2022 C++ workload. The
build compiles the pinned zlib, zstd, and libarchive submodules as static libraries
with the Swift toolchain's clang (MSVC ABI; measured faster than cl.exe, see
`verifications/README.md`), then links gzip, zstd, and ZIP support directly into `swift_tar.exe`; no `zlib.dll`,
external `gzip.exe`, or per-chunk `zstd.exe` is required at runtime.

```bat
build_tool_install-win.bat
git submodule update --init
zsh ./build_zlib-win.zsh
zsh ./build_zstd-win.zsh
compile_tar-win.bat
```

On a clean Windows machine, `build_tool_install-win.bat` bootstraps Scoop and
zsh from PowerShell before handing off to the full zsh installer. It is safe to
run again when zsh is already installed.

`build_zlib-win.zsh` and `build_zstd-win.zsh` are dependency-maintenance steps:
each syncs its pinned gitlink, rebuilds the static library (`zs.lib` /
`zstd_static.lib`), and writes the exact tag/commit/linkage to
`version-win.txt`.
The zstd CMake binary tree lives under `build/zstd-win`, outside the submodule,
so generated files cannot be hidden by a broad submodule ignore rule.
Run them after cloning or changing either submodule. Normal
`compile_tar-win.bat` rebuilds the incremental libarchive backend and reuses the
existing zlib/zstd libraries. Build-version generation preserves the `zlib_*`, `zstd_*`, and `libarchive_*`
provenance fields in `version-win.txt`, and the packaging step copies that file
into the Windows ZIP as `version.txt` for release verification.

The stamp file is suffixed by platform — `version-mac.txt`, `version-win.txt`,
`version-musl-<arch>.txt`, and `version-linux.txt` from a glibc development
build — because it records which libraries *this* build linked
against. With a single shared file, whichever platform built last would overwrite
the other's provenance. None of them is committed: every build
rewrites them, so a committed copy only drifts from the source. A release's record is
the `version.txt` that `release.zsh` puts in each archive, written by the CI build.

The remaining external codecs (bzip2, xz, lz4, lzip) require their corresponding
Scoop CLI tools; `build_tool_install-win.bat` bootstraps and installs the complete
toolchain, then hands off to `build_tool_install-win.zsh`.

The Windows ZIP contains the statically linked executable, Swift runtime DLLs,
`version.txt` (staged from `version-win.txt`), `swift_tar-LICENSE.txt`,
`zlib-LICENSE.txt`, `zstd-LICENSE.txt`, and `libarchive-COPYING.txt`. It intentionally
excludes `zs.lib`, `zstd_static.lib`, headers, and the CMake build trees
because they are development artifacts, not runtime dependencies.

## Install a release

Releases are the public build (no LZFSE), one `.tar.zst` per platform on the
[GitHub Releases](https://github.com/raliclo/swift_tar/releases) page, each with a
`.sha256` beside it. From 0.2.0 there are six: `linux-{x86_64,aarch64}-musl` (fully
static, needs nothing; Linux ships musl only), `macos-{x86_64,arm64}` and
`windows-{x86_64,arm64}` (the Swift runtime DLLs ride along). Releases up to
0.1.5 named the musl build `linux-<arch>`.
From the release after 0.2.2, the files needed to run also come uncompressed, for
a machine with no zstd or tar yet. Each one is a separate asset named
`swift_tar-<version>-<platform>-<file>`: the executable, plus on Windows every DLL.
Each platform also gets a `swift_tar-<version>-<platform>.files.sha256` manifest
that `sha256sum -c` reads. Rename each file back to the part after the platform.
`swift_tar --version` prints the version, the build id (`v0.2.0 / <commit>` for a
binary built at the tag) and the provenance stamp.

Every archive from 0.2.0 on carries a GitHub build-provenance attestation, which
shows that it was built by this repository's workflow from the tagged commit:

```sh
gh attestation verify swift_tar-0.2.2-linux-x86_64-musl.tar.zst -R raliclo/swift_tar
```

```sh
# macOS (Apple silicon) — this repository is its own tap; `brew trust` is required
brew tap raliclo/swift_tar https://github.com/raliclo/swift_tar
brew trust raliclo/swift_tar
brew install raliclo/swift_tar/swift_tar

# Windows (x86-64) — the bucket lives in the parent lzfse2 repository
scoop bucket add lzfse2 https://github.com/raliclo/lzfse2
scoop install lzfse2/swift_tar

# Linux (x86-64 or aarch64) — fully static: extract and put swift_tar on PATH
sha256sum -c swift_tar-0.2.2-linux-x86_64-musl.tar.zst.sha256
zstd -dc swift_tar-0.2.2-linux-x86_64-musl.tar.zst | tar -xf -

# Any platform, without brew or scoop — install.zsh picks this machine's archive,
# checks its .sha256 and puts swift_tar in ~/.local/bin (needs curl, zstd, tar)
zsh install.zsh                    # latest release; on Linux the -musl build
zsh install.zsh 0.2.2 --prefix /opt/swift_tar
```

### Making a release

`.github/workflows/release.yml` builds all six archives on GitHub's runners
with this repository's own scripts (Linux in the `swift:6.4.3-noble` container,
`--musl` with Swift's Static Linux SDK; macOS `compile_tar.zsh --no-lzfse`;
Windows `build_zlib-win.zsh`, `build_zstd-win.zsh` and `compile_tar-win.zsh`),
and packs each with `release.zsh`. `release.zsh` refuses a dirty tree, a binary
whose build id is not this checkout's, the full build, an unstripped binary and
an existing archive; it strips the packaged copy (and signs it again ad hoc on
macOS), then verifies by extracting, running, round-tripping a `.tar.gz` and
checking LZFSE is refused; it refuses a glibc Linux build. Every Linux archive is
then run again by `verify_release.zsh` in a plain `ubuntu:24.04` image with no
Swift installed. Every Windows archive is run again by `verify_release-win.zsh` on a
fresh Windows runner of its architecture that has no Swift, with only the Windows
directories on `PATH`; it also refuses an archive whose exe or DLLs import a DLL that
is neither shipped nor part of Windows, counting the Visual C++ runtime as not part
of Windows.

1. Set `VERSION` to the new number and write `release-notes/<VERSION>.md`, what changed since the last release (the release is refused without it); commit and push to `master`.
2. Run the workflow by hand (Actions › Release › Run workflow) to build and pack
   all six without releasing, until every job is green.
3. `./publish.zsh <VERSION>` says what it would do; `./publish.zsh <VERSION> --publish`
   signs and pushes tag `v<VERSION>`, waits for the workflow's run at the tag (which
   builds the six archives and signs a build-provenance attestation for each),
   downloads and checks them (`.sha256`, stripped, this commit's build id), creates
   the GitHub Release **with your own gh login** and the release notes, downloads
   every asset back from its public URL, and rewrites `Formula/swift_tar.rb` and the
   parent repository's `bucket/swift_tar.json`. The workflow never creates the
   release itself, so GitHub shows you, not github-actions, as the one who released it.
4. Commit and push `Formula/swift_tar.rb` here and `bucket/swift_tar.json` in the
   parent repository.

The older manual flow still works for one machine's archive: build, then
`./release.zsh`; on the Mac, `./compile_tar-musl.zsh <arch>` and
`SWIFT_TAR_PLATFORM=musl-<arch> ./release.zsh` make `linux-<arch>-musl`, which
`./verify_release.zsh <archive>` runs on a Linux machine of that architecture.
On a Linux machine, `EXCLUDE_LZFSE=1 ./compile_tar-linux.zsh --musl` then
`./release.zsh` makes the same archive.

`test/test_release.zsh` covers the build id, every refusal of `release.zsh`, the
package-file rewrite, and `publish.zsh`'s early refusals, without publishing.

## Usage

```
swift_tar -c|-x|-t|-r|-u|--delete|--identify|--cat|--encrypt-only|--decrypt-only
          [-f <archive>] [codec]
          [--encrypt|--keyfile <path>] [-C <dir>] [--strip-components N] [-n N] [-v] [files...]
```

| Command | Meaning |
|---------|---------|
| `-c`    | Create an archive |
| `-x`    | Extract an archive (decrypts automatically if encrypted) |
| `-t`    | List archive contents (decrypts automatically if encrypted) |
| `-r`    | Append files to the end of an archive (uncompressed tar only) |
| `-u`    | Append files newer than the archived copy, or not yet present (uncompressed tar only) |
| `--delete` | Remove named members from an archive in place (uncompressed tar only; swift_tar-only — BSD tar has no `--delete`) |
| `--identify` | Detect the compression format by magic bytes and print the filter chain (e.g. `gzip → tar`), then stop — no extraction. Works on any filename |
| `--cat` | Decrypt and decompress the filter chain only, raw payload to stdout (≈ `bsdcat`) |
| `--encrypt-only` | Encrypt the `-f` file as-is (no tar, no codec) to stdout |
| `--decrypt-only` | Strip only the encryption layer from `-f` to stdout; a compressed payload stays compressed |
| `--rgb1-pack` / `--rgb1-info` / `--rgb1-raw` | RGB1 raw image container: wrap raw RGB bytes with a header, print its fields, or strip it back to the raw payload |

`-f -` (or omitting `-f`) reads stdin / writes stdout, so swift_tar composes
in pipelines.

### Option order

Options can come in any order: a codec flag such as `--zstd` may come before
`-c` or after it, and so may `-f`. These three make the same archive, byte for
byte:

```sh
release/swift_tar --zstd -c -f src.tar.zst -C in a.txt
release/swift_tar -c -f src.tar.zst --zstd -C in a.txt
release/swift_tar -f src.tar.zst -C in --zstd -c a.txt
```

A codec flag only matters for `-c`. Reading detects the format by itself, so
`--zstd -x -f src.tar.zst` works and prints a note that the flag was not
needed. The one form that depends on position is the traditional dashless
cluster, which must be the first argument: `swift_tar czf out.tar.gz dir`. The
dashed `-czf` can go anywhere.

### Create examples

```sh
release/swift_tar -c --bvx3-optimal -f src.tar.bvx3 src/
release/swift_tar -c --gzip         -f src.tar.gz    src/     # standard .tar.gz
release/swift_tar -c --zip          -f src.zip       src/     # standard ZIP
release/swift_tar -c --zip64        -f src.zip       src/     # force ZIP64 records
release/swift_tar -c --zip --zip-unsorted -f src.zip src/     # members in the filesystem's order, not sorted
release/swift_tar -c --zstd -f src.tar.zst -C /path/to parent-leaf
tar -cf - src/ | release/swift_tar -c --xz -f src.tar.xz -    # (or pipe in)
```

For create mode, `-C <dir>` changes the input working directory before the
listed leaf paths are archived, matching system tar. The archive named by a
relative `-f` path is still created relative to the original invocation
directory. Using `-C <parent> <leaf>` keeps parent paths and `..` out of archive
entry names.

The two sides of `-C` treat a missing directory differently:

| mode | `-C` target does not exist | |
|---|---|---|
| extract (`-x`) | **created, including intermediate levels**, then extracted into | exit 0 |
| create (`-c`) | refused: `cannot chdir to '<dir>'` | exit 1 |

Because extraction creates the directory rather than failing, a mistyped `-C`
path produces a new tree at the mistyped location and exits 0. Check the
directory yourself before extracting if your script needs to catch that.

The output format is selected by the codec flag, not by the filename
extension. For example, `--gzip -f archive.zip` still writes a gzip-compressed
tar stream (magic `1f 8b`), not a ZIP container. Use `--zip` for a true ZIP;
libarchive automatically emits ZIP64 when required, while `--zip64` forces
ZIP64 records for compatibility testing or explicit format selection.

### Encryption and decryption

`--encrypt` encrypts the archive with **ChaCha20-Poly1305**. The layer sits
*outside* the compression codec, so any **tar** codec — or plain tar — can be
encrypted, and the codec inside is still auto-detected on the way out.

**`--zip` and `--zip64` cannot be encrypted.** Encryption applies to the tar
codecs only. Combining it with ZIP output is refused:

```sh
release/swift_tar -c --zip --encrypt -f out.zip src/
# -> Error: --encrypt is not supported for ZIP output ...   exit 1, no file written
```

Encrypt with a tar codec instead (`--zstd`, `--gzip`, or plain tar).

```sh
release/swift_tar -c --encrypt        -f secret.tar.enc src/   # prompts for a passphrase
release/swift_tar -c --encrypt --gzip -f secret.tgz.enc src/   # encrypted .tar.gz
release/swift_tar -c --keyfile k.bin  -f secret.tar.enc src/   # key from a file
```

#### Decrypting

**There is no `--decrypt` flag, because none is needed.** Reading detects the
encryption by magic and decrypts automatically, exactly like it auto-detects
gzip or zstd. Supply the key and use whichever read mode you already wanted:

| Command | What you get |
|---------|--------------|
| `-x` | Files extracted (decrypt → decompress → untar) |
| `-t` | Entry listing |
| `--cat` | Raw payload on stdout (decrypt **and** decompress) |
| `--decrypt-only` | The still-compressed archive on stdout (decrypt only) |
| `--identify` | The filter chain and tar/raw type; for encrypted input, decrypts only enough data to identify inner filters and payload type, without extracting files |

```sh
release/swift_tar -x -f secret.tar.enc -C /tmp/out      # prompts for the passphrase
release/swift_tar -t --keyfile k.bin -f secret.tar.enc  # key from a file
release/swift_tar --identify --keyfile k.bin -f secret.tgz.enc
#   secret.tgz.enc: encrypted (ChaCha20-Poly1305) → gzip → tar
```

A wrong key, tampering, or truncation makes the command fail with a non-zero
exit status. Decryption is streaming: plaintext chunks that authenticated
before a later failure may already have reached stdout or the extraction
directory. Treat all output from a failed command as incomplete and discard it.

#### Encrypting or decrypting without repacking

`--decrypt-only` strips **just** the encryption layer, leaving the payload
compressed, and `--encrypt-only` encrypts an existing file as-is. Both take the
input with `-f` and write to stdout, like `--cat`:

```sh
swift_tar --decrypt-only --keyfile k.bin -f secret.tgz.enc > secret.tar.gz
swift_tar --encrypt-only --keyfile k.bin -f archive.tar.gz > archive.tgz.enc
```

Use `--cat` instead when you want the compression undone as well — it returns
the raw tar, whereas `--decrypt-only` hands back a still-valid `.tar.gz`.

#### Keys

A passphrase is read from the terminal without echo (so it never reaches the
shell history) and is confirmed on create; it is stretched with **scrypt**
(N=2¹⁵, r=8, p=1). `--keyfile <path>` uses the file's bytes as key material
instead and is **required when stdin is not a terminal**, such as in a
pipeline — swift_tar refuses to write an archive it cannot key rather than
silently leaving it unencrypted.

A keyfile has **no format requirement**: text or binary, any length, and the
bytes are used exactly as they are. Only an empty file is rejected. Two
consequences are worth knowing:

- **A trailing newline is part of the key.** `printf 'secret' > k` and
  `echo secret > k` produce *different* keys. Generate keyfiles instead of
  typing them: `head -c 64 /dev/urandom > k.bin && chmod 600 k.bin`.
- **`--keyfile` does not run the KDF**, because the material is assumed to be
  high-entropy. Do not put a short human-chosen password in a keyfile — use
  `--encrypt` so it goes through scrypt.

**What the format protects against.** Each 4 MiB chunk is sealed separately,
and every chunk's AAD binds the full header plus the chunk index, with an
authenticated end-of-stream marker:

| Attack | Detected by |
|--------|-------------|
| Modified ciphertext | per-chunk Poly1305 tag |
| Modified header (salt, KDF cost) | whole header is part of every chunk's AAD |
| Reordered or duplicated chunks | chunk index in the AAD and the nonce |
| Truncated archive | authenticated final marker must be present |

A wrong key, any tampering, or a truncated file makes the command fail with a
non-zero exit status; it never returns partial plaintext as if it were valid.

`-r`, `-u` and `--delete` do not apply to encrypted archives.

The primitives are implemented from the specifications and checked against
their published test vectors (RFC 8439, RFC 4231, RFC 7914, FIPS 180-4).
Run them with `--crypto-selftest`, or the full suite with `./test/test_encrypt.zsh`.
On Windows/MSYS, `verifications/encrypt_windows_correctness.zsh` reruns the
self-test and a CLI smoke suite against `release/swift_tar.exe`; use
`verifications/encrypt_mbps_win.zsh` for Windows MB/s throughput.

### Append / update / delete

```sh
release/swift_tar -r -f archive.tar -C src newfile      # append newfile
release/swift_tar -u -f archive.tar -C src src/         # append only newer/absent members
release/swift_tar --delete -f archive.tar old.txt dir/  # remove members in place
```

`-r`, `-u`, and `--delete` operate on **uncompressed** tar only — the codec flag
is rejected and a compressed `-f` archive is refused. No mainstream tar (GNU,
BSD/libarchive, star) supports these on compressed archives either, for the same
reason: the trailing EOF lives inside the final compressed frame, so a cheap
seek-and-append is impossible. All three need a seekable `-f` archive (not
stdin/stdout).

- `-r` (append): a missing archive is created (GNU tar semantics).

**A missing `-f` archive is created by the two appending modes and refused by the
rest**, so which mode you are in decides whether a typo in the archive path is
caught:

| mode | `-f` archive does not exist |
|---|---|
| `-r`, `-u` | created, then the members are appended — exit 0 |
| `--delete`, `-t`, `-x` | refused: `cannot open '<path>'` — exit 1 |

For `-u` this follows from its own rule rather than being a special case: it
appends members that are newer *or absent*, and in an archive that does not exist
yet every member is absent.
- `-u` (update): appends a member only when it is newer than the archived copy
  (or absent), never rewriting or deleting the old entry — extraction takes the
  last copy.
- `--delete`: rewrites the archive without the named members (matching entry by
  name, directory names with or without a trailing `/`). This is a swift_tar
  extension — BSD tar, the `tar` shipped with macOS, has no `--delete`.

Duplicate member names are legal in a tar archive and both `-r` and `-u` can
create them. Two rules follow, and neither depends on how the duplicate arose:

- **Extraction takes the last copy.** `-r` appends unconditionally, so appending
  a name that already exists leaves two entries in the listing and extracts the
  newer one.
- **`--delete` removes every copy of the name, not just one.** Deleting `a.txt`
  from an archive holding two `a.txt` entries leaves neither.

### Extract / list (codec auto-detected)

```sh
release/swift_tar -t -f src.tar.gz
release/swift_tar -t -f src.zip
release/swift_tar -x -f src.tar.bvx3 -C /tmp/out
release/swift_tar --cat -f package.rpm > payload.cpio          # strip RPM wrapper
release/swift_tar -x -f pkg.nupkg -C /tmp/out build/native/x64/WebView2Loader.dll build/native/WebView2.h
```

**Extracting one file.** Name the member after the archive, spelled as `-t`
lists it; GNU tar takes the same form:

```sh
release/swift_tar -t -f p.tar.zst                               # find the name
release/swift_tar -x -f p.tar.zst proj/sub/b.txt                # -> proj/sub/b.txt
release/swift_tar -x -f p.tar.zst -C out proj/sub/b.txt         # -> out/proj/sub/b.txt
release/swift_tar -x -O -f p.tar.zst proj/sub/b.txt             # to stdout, no file
release/swift_tar -x -f p.tar.zst -C out --strip-components 2 proj/sub/b.txt   # -> out/b.txt
release/swift_tar -x -f p.tar.zst proj/sub                      # a directory and all under it
tar -x -f p.tar.zst proj/sub/b.txt                              # GNU tar, same form
```

Where the two differ (swift_tar 0.2.2, GNU tar 1.35):

| case | swift_tar | GNU tar |
|---|---|---|
| a wildcard such as `'proj/*.txt'` | not expanded; reported not found, exit 1 | expanded only with `--wildcards` |
| an archive made with `-C src .`, whose names start with `./` | `proj/a.txt` and `./proj/a.txt` both match | only `./proj/a.txt` matches |
| a name that is not in the archive | named in the error, exit 1 | named in the error, exit 2 |

The same names work on a ZIP, for `-t`, `-x` and `-O` alike, as in the `pkg.nupkg`
line above. A name that matches nothing is reported once the rest is done.
`--strip-components` is still refused on ZIP. 0.2.2 refused member names on a ZIP
altogether, so with that release a ZIP is extracted whole.

**Two members of one archive may not land on the same file.** An archive written
on a case-sensitive filesystem can hold `file.txt` and `File.txt`; on a
destination that does not distinguish case the second would destroy the first.
That is refused:

```sh
release/swift_tar -x -f from-linux.tar
# -> 'File.txt' would overwrite 'file.txt', written earlier in this archive
#    (the destination does not distinguish case); pass --force to allow it
```

`--force` restores the overwrite. A file already on disk from a *previous* run is
overwritten as usual — this covers only collisions inside one extraction. The
same name appearing twice in an archive is legal and unaffected: the last copy
wins, as documented above.

**Extraction stays inside `-C`.** A member name is treated as hostile, because an
archive need not have been written by this tool:

| member name in the archive | what happens |
|---|---|
| `../../x`, `dir/../../x`, `..\..\x` | entry skipped: `skipping unsafe path '<name>'` |
| `/etc/x`, `C:\Windows\x` | leading `/` and any drive letter dropped; written **inside** the destination |
| a member whose path runs through a symlink an earlier entry created | entry skipped: `path passes through a symlink` |
| a member whose path runs through a link **already on disk** under `-C` — on Windows a junction or LX symlink too, not only a symlink | entry skipped and counted, tar and ZIP alike; `--no-links` cannot help here, because the link was never in the archive (`test/test_junction_extract.zsh`) |
| a symlink member whose target points outside, e.g. `portal -> ../..` | **created as stored**, exit `0`; with `--no-links` it is not created: `skipping link 'portal' (symlink -> ../..)` |

The third row is a separate attack from the first: an archive can carry a symlink
`portal -> ../../..` and then a member `portal/pwned.txt`, and neither name
contains `..` once the link is resolved.

**The link itself is still created**, as the last row says: what is refused is
writing *through* it, not the link. So an archive can leave a link in your tree
that points outside it, and anything that later follows that link leaves the
destination. When the input is untrusted, extract with **`--no-links`**: no
symlink or hard link member is created, on the tar and the ZIP path alike, and
each one is named on stderr instead. Those lines are a fixed format meant to be
grepped, so a caller can report exactly what was dropped. A link dropped this way
is not a skip for `--strict`, as with `--exclude`; a link whose own name is unsafe
is still refused as unsafe and still counts.

```sh
release/swift_tar -x --no-links -f upload.tar.zst -C staging
# -> swift_tar: skipping link 'portal' (symlink -> ../..) / 略過連結 'portal'（符號連結 -> ../..）
# -> swift_tar: skipping link 'b.txt' (hardlink -> a.txt) / 略過連結 'b.txt'（硬連結 -> a.txt）
# -> exit 0, every other member extracted
```

Nothing an archive can name will be written above the extraction directory. A
skipped entry **does** change the exit code: `-x` reports the count and exits
non-zero at the end of the run, because `--strict` is the default. Every other
member is still extracted. See [Exit status](#exit-status).

```sh
release/swift_tar -x -f untrusted.tar     # holds ../escape.txt and good.txt
# -> swift_tar: skipping unsafe path '../escape.txt'
# -> swift_tar: I/O error: 1 member(s) skipped; pass --no-strict to exit 0 anyway
# -> exit 1, good.txt extracted
```

stderr is the only place that says *which* member was skipped.

**Which entry types are stored and restored.** Regular files, directories,
symlinks, hardlinks and FIFOs. A FIFO is included because `mkfifo` needs no
privilege on any POSIX system, so the entry can always be restored — and it
costs nothing: it is one `mknod`, marginally cheaper than an empty regular
file. Device nodes and sockets are not: the first needs root, and a socket
cannot be meaningfully recreated from an archive. Either is reported and
skipped:

```sh
release/swift_tar -c -f out.tar /dev/null
# -> swift_tar: skipping special file '/dev/null'
```

On Windows a FIFO member is named on stderr and skipped, because the platform
has no FIFOs. **The exit code does not change** — an archive holding a pipe is
an ordinary archive, and everything else in it extracts normally:

```sh
release/swift_tar -x -f from-linux.tar -C out
# -> swift_tar: skipping FIFO 'pipe': Windows has no FIFOs
# -> exit 0, every other member extracted
```

**Extracting over an existing tree replaces what it finds.** Re-running an
extraction to refresh a directory is a normal thing to do, and the destination is
rarely pristine:

| what is already at the destination | what happens |
|---|---|
| a writable regular file | overwritten |
| a read-only file (`chmod 444`, or the Windows read-only attribute) | overwritten — permission to replace a file comes from its directory, not from the file |
| a FIFO, socket, or device node | removed, then the member is written in its place |
| a symlink | removed, **not** followed — the member is never written through it to the link's target |
| a plain file, where the archive holds a **directory** of that name | removed, and the directory created in its place — a `config` file becoming a `config/` directory is an ordinary event, and GNU tar and bsdtar both do the same |
| a directory, where the archive holds a **file** of that name | that member fails; the rest of the archive still extracts, and the run ends non-zero |

Only the last row stops anything, and it stops only that member. A member that
cannot be written is named on stderr; the others still land. Note that `-v`
lists members as it processes them, so a failing member appears in the `-v`
output too — read stderr and the exit status to tell what was actually written,
not the `-v` list alone.

### Identify an unknown file

Reading never looks at the extension — the codec is auto-detected by magic
bytes. `--identify` exposes that detection as a `file`-like report without
extracting anything, and it also reads from stdin:

```sh
release/swift_tar --identify -f mystery.bin     # e.g. "mystery.bin: gzip → tar"
cat mystery.bin | release/swift_tar --identify  # "<stdin>: gzip → tar"
```

On a normal read, `-v` prints the same detection, on stderr, in the bilingual
form the rest of the tool uses:

```
swift_tar: compression format / 壓縮格式：gzip
swift_tar: compression format / 壓縮格式：none
```

Grep for `compression format`, not for `compression format: gzip` — the value
follows a full-width colon after the Chinese half of the label.

**ZIP is the exception**: `-v` prints no such line for a ZIP archive, because
ZIP is a container rather than a filter over tar. Use `--identify`, which does
report `zip`.

### RGB1 raw image container

`--rgb1-pack` wraps a raw RGB byte stream in a header carrying image dimensions,
a WGS84 location and provenance metadata. `--rgb1-info` prints those fields back;
`--rgb1-raw` strips the header and writes the original payload to stdout.

**`--rgb1-pack` requires ten metadata flags.** There are no defaults for them —
omit any one and the command fails with `Missing RGB1 argument ...` and exit 1.

```sh
release/swift_tar --rgb1-pack \
  --width 4 --height 4 \
  --lat 25.0330 --lng 121.5654 --height-m 12.5 \
  --title "test tile" --country "Taiwan" \
  --creator-email "you@example.com" --right "CC" \
  --created-ms 1755500000000 \
  -f out.rgb1 raw.rgb

release/swift_tar --rgb1-info -f out.rgb1     # prints the fields below
release/swift_tar --rgb1-raw  -f out.rgb1 > back.rgb   # byte-identical to raw.rgb
```

| flag | type / range | notes |
|---|---|---|
| `--width <W>` | UInt32 pixels | required |
| `--height <H>` | UInt32 pixels | required |
| `--lat <deg>` | WGS84 degrees, −90…90 | required; negative values are fine |
| `--lng <deg>` | WGS84 degrees, −180…180 | required; negative values are fine |
| `--height-m <m>` | metres | required; **stored in the header as millimetres** |
| `--title <text>` | ASCII, at most 64 bytes | required |
| `--country <text>` | ASCII, at most 512 bytes | required |
| `--creator-email <email>` | ASCII, at most 254 bytes | required |
| `--right <text>` | 1–4 English letters | required |
| `--created-ms <unix_ms>` | Int64, UTC Unix milliseconds | required |
| `--tz-offset-min <minutes>` | Int16 | **optional**, default `480` (Taiwan) |

The positional argument is the raw input, and `-f` names the output — the reverse
of the roles they play in `-x`. `--rgb1-info` reports `format`, `width`, `height`,
`latitude`, `longitude`, `height_m`, `geo_datum_code`, `title`, `country`,
`creator_email`, `right`, `created_unix_ms`, `timezone_offset_minutes` and
`payload_bytes`. Verified round-trip: a 48-byte payload packed with the command
above produced a 924-byte container, and `--rgb1-raw` returned the payload
`cmp`-identical.

## Codec flags (create only)

Reading files always auto-detects. `--zip` may also be supplied when ZIP input
comes from stdin, where probing without consuming input is not possible.

**At most one flag from this table.** Two different ones are rejected with
`at most one codec flag`, exit 1, and no output file. Repeating the same flag
(`--gzip --gzip`) is accepted. Note that this makes **`--zip64` a codec in its own
right, not a modifier for `--zip`** — `--zip --zip64` is a conflict and is
refused, so pass `--zip64` on its own.

| Flag | Equivalent | Notes |
|------|------------|-------|
| `--zip`             | libarchive ZIP                   | Deflate; ZIP64 automatic when required |
| `--zip64`           | libarchive ZIP64                 | Deflate; forces ZIP64 records |
| `--other3-fast`    | `lzfse -algo other3`             | standard bvx2, Apple-decodable |
| `--other3-optimal` | `lzfse -algo other3 -optimal3`   | price-driven DP, still standard bvx2 |
| `--bvx3-fast`      | `lzfse -algo bvx3`               | private big-alphabet blocks (this tool only) |
| `--bvx3-optimal`   | `lzfse -algo bvx3 -optimal`      | best ratio, slowest |
| `--gzip`, `-z`     | zlib                             | one gzip member per chunk (pigz-style `.tar.gz`; not ZIP) |
| `--bzip2`, `-j`    | libbz2                           | one stream per chunk (pbzip2-style `.tar.bz2`) |
| `--xz`, `-J`       | liblzma                          | one xz stream per chunk (xz multi-stream) |
| `--lzip`           | lzip CLI                         | one lzip stream per chunk |
| `--zstd`           | libzstd                          | one zstd frame per chunk |
| `--lz4`            | liblz4                           | standard LZ4 frames |
| *(none)*           | —                                | plain uncompressed tar |

The tar compression codecs emit concatenatable streams, so `gunzip`, `bunzip2`,
`xz`, `lzip`, `zstd`, and `lz4` decode those outputs directly. ZIP/ZIP64 is a
container backend and interoperates with `unzip`, `bsdtar`, and other ZIP tools.

**A FIFO is stored in a ZIP too**, as a zero-length entry whose Unix mode
says FIFO. swift_tar extracts it as a FIFO. **Other tools may not:** Info-ZIP
`unzip` extracts it as an empty regular file, and stock libarchive (`bsdtar`)
does the same, because it reads every FIFO entry as a regular file — a workaround
for Info-ZIP recording a pipe it was reading from. The bundled libarchive keeps
an entry a FIFO only when it carries no data; see
`patch/libarchive/0002-zip-store-fifo.patch`.

## Already-compressed suffixes (`--skip-compressed`)

`-c --skip-compressed` with a stream codec (`--zstd`, `--gzip`, `--xz`, …) writes
**one regular file whose name ends in a suffix below** as a plain tar instead, and
says so on stderr. Anything else is unchanged: two or more operands, a directory, a
suffix not in the list, or no flag at all keep the codec. `--zip` and `--zip64` are
containers, not stream codecs, and are not affected. The flag is off by default, so
`-c --zstd -f out.tar.zst movie.mp4` still writes zstd unless you ask otherwise.

Why: these files are already compressed, so a codec gains nothing — zstd stores
their blocks raw — while the receiver still pays to decode them. On an M4, 512 MiB of
random data extracts through a pipe at 5076 MB/s from a `--zstd` archive and 2503 MB/s
from a `--zstd-parallel` one; a plain tar is limited only by the pipe. Reading auto-detects, so
`-x --zstd` on the receiving side still extracts the plain tar.

Matching is by name only, compared lowercased (`.MP4` matches `.mp4`); the contents
are not inspected. The list lives in `alreadyCompressedSuffixes` in `swift_tar.swift`
— change both together.

| Group | Suffixes |
|-------|----------|
| Compressed streams and archives | `.zip` `.zipx` `.gz` `.tgz` `.bz2` `.tbz2` `.tbz` `.xz` `.txz` `.7z` `.rar` `.zst` `.tzst` `.lz4` `.lz4a` `.lz` `.tlz` `.lzma` `.z` (`.Z`) `.br` `.cab` |
| LZFSE outputs of this project (the `.bvx3` and `.other3` names in the full build only: the public build carries none of the private engine's names) | `.lzfse` `.lzfse.apple`; full build also `.lzfse.bvx3` `.lzfse.bvx3.lazy2` `.lzfse.bvx3.optimal` `.lzfse.other3` `.lzfse.other3.optimal3` |
| Packages and documents that are ZIP or compressed containers inside | `.jar` `.war` `.apk` `.aab` `.ipa` `.xip` `.whl` `.nupkg` `.epub` `.docx` `.xlsx` `.pptx` `.odt` `.ods` `.odp` `.dmg` `.pkg` |
| Video — MPEG-4 and other high-ratio codecs (H.264, HEVC, VP9, AV1 in their usual containers) | `.mp4` `.m4v` `.mov` `.mkv` `.webm` `.avi` `.wmv` `.flv` `.mpg` `.mpeg` `.m2v` `.m2ts` `.mts` `.3gp` `.hevc` `.h264` `.h265` |
| Audio | `.mp3` `.aac` `.m4a` `.ogg` `.oga` `.opus` `.flac` `.wma` |
| Images | `.jpg` `.jpeg` `.png` `.gif` `.webp` `.heic` `.heif` `.avif` `.jxl` |

Deliberately left out: `.tar` (uncompressed), `.iso` and `.vmdk` (usually raw disk
images), `.ts` (also TypeScript source), `.pdf` (only partly compressed), `.wav` and
`.bmp` (uncompressed).

## Read filters (auto-detected, stackable)

uuencoded files (classic + base64) · files with an RPM wrapper · gzip ·
bzip2 · compress/LZW (`.Z`) · lzma · lzip · xz · lz4 · zstandard · the LZFSE
family (bvx2/bvx3, decoded with the multi-core parallel decoder) ·
swift_tar's own encryption layer (decrypted first, then the codec inside it is
detected as usual).

`lzop` is detected but reports as unavailable unless `liblzo2` is present —
the same behavior as a libarchive built without lzo support.

## Options

**`--` ends the options.** Everything after it is treated as a file name, which
is how you archive a name that begins with a dash:

```sh
swift_tar -c -f out.tar -- -report.csv notes.txt   # archives -report.csv
swift_tar -c -f out.tar ./-report.csv              # also works, without --
swift_tar -c -f out.tar -report.csv                # rejected: read as short flags
```

Without `--`, a leading dash is read as a cluster of short options, so
`-report.csv` reports `unknown option -e` — a flag this tool does not have. Names
beginning with a dash arrive by ordinary means: downloads, extraction from someone
else's archive, generated report names.

**Repeat an option and the first occurrence wins**, not the last. This is the
opposite of the usual convention, and it applies to every option that takes a
value, not just one of them:

```sh
swift_tar -c -f out.tar -C c1 -C c2 f.txt        # archives c1/f.txt
swift_tar -c --zstd --zstd-level 1 --zstd-level 19 ...   # compresses at level 1
swift_tar -c -f first.tar -f second.tar ...      # writes first.tar; second.tar is not created
```

Nothing is reported when a later occurrence is dropped — the command exits 0 and
produces an archive built from the earlier value. A duplicate introduced by
editing a long command line, or by a script that appends a flag to an existing
argument list, therefore takes effect silently and in the direction most people
would not predict.

| Option | Meaning |
|--------|---------|
| `-f <path>` | Archive file (`-` = stdin/stdout; default `-`) |
| `-C <dir>`  | Change input directory before create (must exist); extract into it when reading (created if missing) |
| `--strip-components <N>` | (`-x` tar extraction only) Remove N leading path components before writing entries; also accepts `--strip-components=N` |
| `--zstd-level <N>` | (`--zstd` only) Compression level, `1`…`22`, default `9`. Out of range or non-numeric exits **2**. Silently ignored if `--zstd` is not also given — see below |
| `--no-checksum`, `-no-checksum` | (`-c` with `--zstd`, `--lz4` or `--xz`) Omit content checksums. **They are written by default**: the low 32 bits of XXH64 per zstd frame, XXH32 per lz4 frame, CRC64 per xz stream, so a damaged chunk fails to decode instead of decoding to wrong bytes. gzip, bzip2, lzip and ZIP always carry a CRC, so the flag changes nothing there. |
| `--skip-compressed` | (`-c` with a stream codec) One regular file with an already-compressed suffix is written as a plain tar instead. Off by default; see [Already-compressed suffixes](#already-compressed-suffixes---skip-compressed) for the list and the reasons |
| `--strict`, `--no-strict` | (`-x`) **Strict is the default:** a skipped member makes `-x` exit non-zero after every other member has been extracted; `--exclude` matches do not count. `--no-strict` exits `0` after skips. `--strict` is accepted for callers that want to say so. See [Exit status](#exit-status) |
| `--no-links` | (`-x`, tar and ZIP) Create no symlink or hard link member. Each one is named on stderr instead, one line per member: `swift_tar: skipping link '<name>' (symlink -> <target>)` or `(hardlink -> <target>)`, followed by a Traditional Chinese copy after ` / `. Like `--exclude`, a link dropped this way is not a skip for `--strict`. A link with an unsafe name (`../x`) is still refused as unsafe and still counts. Without it, `-x` creates links, including one pointing outside the destination; it only refuses to write *through* one. `-t` is unaffected |
| `-n <N>`    | In-flight parallel chunks (default: one per core, capped at 4 × cores) |
| `-v`        | Name each member as it is processed, on stderr, and print the detected filter chain. **It does not produce a long listing** — there are no sizes, modes or timestamps, and `-t -v` prints the same names as `-t` plus one filter-chain line. If you arrived from `tar -tvf` expecting a table, this is not it. |
| `-m`, `--touch` | (`-x` only) Do **not** restore the archived mtime; extracted files get the current time. `-m` is the GNU tar spelling and is accepted as an exact alias |
| `-O`, `--to-stdout` | (`-x` only) Write members' contents to stdout and nothing to disk — the bsdtar / GNU tar spelling. Distinct from `--cat`, which emits the tar *stream* rather than the members inside it |
| `-p`, `--same-permissions` | (`-x` only) Restore the archive's permission bits exactly. **This is already the default here, unlike GNU tar, where it is the default only for root** — so `-p` changes nothing and exists for compatibility. The flag that changes behaviour is the one below |
| `--no-same-permissions` | (`-x` only) Apply the process umask to extracted modes, which is GNU tar's default for a non-root user. Given together with `-p`, `-p` wins, as in GNU tar. **If you are porting from GNU tar and relied on umask being applied, you need this flag** — otherwise modes come out of the archive verbatim, group- and world-writable bits included |
| `-i`, `--ignore-zeros` | (`-x`, `-t`) Read past the zero blocks that end an archive, so concatenated archives are read as one |
| `-o`, `--no-same-owner` | Accepted for `tar` compatibility and does nothing: swift_tar never restores ownership, with or without it |
| `--encrypt` | (`-c` only) Encrypt with ChaCha20-Poly1305; prompts for a passphrase |
| `--keyfile <path>` | Use the file's bytes as key material instead of a passphrase (create and read; required when stdin is not a terminal). **On create it turns encryption on by itself** — `-c --keyfile k.bin -f out.enc src/` encrypts; you do not also need `--encrypt`. |
| `--force`   | (`-x` only) Allow a member to overwrite one written earlier in the *same* extraction; without it that case is refused |
| `-h`, `--dereference` | (`-c`, `-r`, `-u`) Follow symlinks: store what each one points to rather than the link itself. **A link `-h` cannot resolve is reported and stored as a link, never dropped** — whether it is broken, has an unstattable target, or points back into a directory already on the current path (a cycle, which is reported and not expanded). Two links reaching the same directory by different routes are **not** a cycle and are both archived. See [What `--dereference` archives](#what---dereference-archives). |
| `--exclude <pattern>` | (`-c`, `-r`, `-u`) Skip members matching the glob, repeatable; `--exclude=PATTERN` is accepted too. Matched as bsdtar does, which was measured rather than assumed: `*` crosses `/`, a pattern holding no `/` is also tried against every path component, and a pattern matching a directory takes its whole subtree. An excluded directory is **never descended into**, so this steps around an unreadable subtree rather than merely omitting it from the listing. |
| `--help`    | Help. **`-h` is not help**: it means `--dereference`, matching GNU tar and bsdtar; help is `--help`, which is the spelling GNU tar and bsdtar use. |
| `--version` | Show the version, build id and build stamp (`swift_tar 0.1.1 (v0.1.1 / d3e2f887) 20261020-102103`) |
| `--crypto-selftest` | Run the crypto unit tests (published vectors, header parsing, chunk framing), then exit |

`--zstd-level` is honoured only when `--zstd` is also given. On its own it is
accepted and writes a plain uncompressed tar, the level discarded. Check with
`--identify`: an archive built by `-c --zstd-level 9 -f out.tar dir` reports
`tar`, not `zstd → tar`. See [Exit status](#exit-status) for what the codes mean.

### `--exclude` follows bsdtar where the two tars disagree

bsdtar 3.5.3 and GNU tar 1.35 do not implement `--exclude` the same way, which is worth
knowing before porting a command line between them. Given `src/` holding `keep.txt`,
`skip.log` and `sub/deep.log`:

| pattern | bsdtar | GNU tar | swift_tar |
| --- | --- | --- | --- |
| `sub`, `*.log`, `deep.log`, `*` | agree | agree | same |
| `src/sub/*` | drops `src/sub` too | keeps `src/sub` | **as bsdtar** |
| `src/*` | drops `src` too, archive is empty | keeps `src` | **as bsdtar** |

bsdtar names directory members with a trailing slash, so a pattern ending in `/*` has its
`*` match the empty string and takes the directory along with its contents. GNU matches
only what is inside.

swift_tar follows bsdtar because bsdtar is what this tool is checked against everywhere
else. `test/test_exclude.zsh` asserts both halves — that swift_tar matches bsdtar *and*
that it still differs from GNU — so a later change on either side is reported rather than
absorbed.

To exclude a directory in a way both tars agree on, name it without a trailing `/*`:
`--exclude sub` or `--exclude src/sub`.

### `-h` means `--dereference`, not help

`-h` means `--dereference`, as it does in GNU tar and bsdtar; help is `--help`.
`swift_tar -c -h -f out.tar src/` writes an archive with every symlink resolved to
its target — larger, and holding the contents rather than the links — and exits 0.

`swift_tar -h` on its own fails loudly, since `-h` alone names no operation.

### What `--dereference` archives

Without it, a symlink is stored as a link: zero bytes plus its target string.
With it, the link is resolved and what it points to is stored instead.

```
src/link -> ../real          # real/ holds inside.txt

-c -f a.tar src              # default
  drwxr-xr-x  src/
  lrwxr-xr-x  src/link -> ../real

-c -h -f b.tar src           # dereference
  drwxr-xr-x  src/
  drwxr-xr-x  src/link/
  -rw-r--r--  src/link/inside.txt
```

Two consequences on extraction, neither of which needs a flag:

- The archive contains **no symlink entries for any link that was followed**, so
  extracting those produces plain files and directories. A link `-h` could **not**
  follow is the exception: it is stored as a link, and reported on stderr when it
  happens. See below.
- The guard that refuses to write through a symlink planted by an earlier entry
  applies as usual, including to a link `-h` stored because it could not follow it.

**A link `-h` cannot follow is stored as a link, not dropped.** A dangling link, or
one whose target cannot be `stat`ed, keeps its entry with its target string, and the
run says so:

```
swift_tar: './mmm': --dereference cannot follow it, storing the link itself
```

The one thing `-h` is allowed to fail at is dereferencing — not keeping the name in
the archive. `bsdtar` falls back the same way (macOS, `bsdtar 3.5.3`) but says
nothing; GNU tar drops the entry and exits non-zero.

**A cycle is the same case.** A link pointing back into a directory already on the
current path is not expanded — that is what cycle detection is for — but the link
entry is kept, for the same reason: the content behind the cycle is already in the
archive under its real path, so the link's name and target are the only things that
were ever at stake.

```
cyc/d/up -> ..

swift_tar -c -h   ./  ./d/  ./d/up -> ..     exit 0, "would loop here, storing the link itself"
bsdtar    -c -h   ./  ./d/  ./d/up          exit 0, silent
GNU tar   -c -h   2,200+ nested members     exit 2 — it does not detect this cycle at all
```

**Still dropped, deliberately, with a measured reason:**

- **A directory reached without a link, whose identity is already on the stack.**
  Measured on Windows with a self-referencing junction (`mklink /J d\up <root>`,
  tag `0xa0000003`): NT traverses it, so the member the cycle check drops is
  `./d/up/d` — a real directory, not a link. There is nothing to store in its
  place, and its content is already archived under `./d/`.
- **A device node or socket** (`skipping special file`): the first needs root to
  recreate, the second cannot be meaningfully restored from an archive. GNU tar and
  bsdtar skip both as well.
- **The contents of a directory that cannot be listed.** The directory's own entry
  is written, then the listing failure is reported, the walk moves on, and the run
  exits 1 at the end, as bsdtar's does:
  `swift_tar: ./mmm/: cannot read directory, contents left out: Permission denied`.
  bsdtar's archive holds the same entries and reports it too.

The cost is duplication: several links pointing at one directory each store its
contents again, and a link out of the tree pulls that content into the archive.

**On Windows this works for WSL/MSYS links too.** `ln -s` under WSL leaves an `IO_REPARSE_TAG_LX_SYMLINK` reparse point,
and **NT will not traverse one at all** — `cmd` lists it as `<JUNCTION> name [...]`
with an empty target and `type` on it fails with "The file cannot be accessed by the
system". `-h` therefore has to resolve such a link itself and read through the
resolved path while still storing the member under the link's own name. For an LX
link `dlink -> realdir` the archive holds `./ ./dlink/ ./dlink/f.txt ./realdir/
./realdir/f.txt` — the same five members GNU tar stores. A genuinely dangling LX link is
reported and stored as the link itself, like any link `-h` cannot follow, and an LX
link pointing back up its own path is caught as a cycle. See [bugs/bsdtar-bug.md](bugs/bsdtar-bug.md) for how the two
reference implementations handle the same links — neither does so safely.

### Which way `-f` points

`-f` names the archive, but whether that archive is being read or written is
decided by the command, not by `-f`:

| Command | `-f` is the |
|---|---|
| `-c`, `--rgb1-pack` | **output** — the file being written |
| `-x`, `-t`, `--cat`, `--identify`, `--encrypt-only`, `--decrypt-only`, `--rgb1-info`, `--rgb1-raw` | **input** — the file being read |
| `-r`, `-u`, `--delete` | **both** — modified in place |

This catches people out on `--rgb1-pack`, which sits next to `--encrypt-only`
and `--decrypt-only` in the table above but points the other way: those two read
`-f` and write to stdout, whereas `--rgb1-pack` *writes* `-f`.

`--version` reports the local date and time at which the build **provenance**
last changed, for example `swift_tar 20260712-143015`. The same value is stored
as `swift_tar_version` in the build's `version-<platform>.txt` (shipped in a release
archive as `version.txt`), alongside the
library versions and linkage that the stamp describes.

**It is not a compile time, and it does not identify a binary.** Rebuilding
after a source change leaves the stamp alone as long as the recorded libraries
and linkage are unchanged, so two binaries built from different source can
report the same version. Outside a git checkout there is nothing to compare
against and a fresh
stamp is minted on every build. If you need to know which binary you have, take
its `sha256`.

## Reproducible output

**Nothing about how swift_tar runs changes the bytes it writes** — not the
parallelism, not the run. What does change them is the metadata tar stores, and
**file mtimes are part of that**:

```sh
# same content, same name, same permissions -- only mtime differs
swift_tar -c -f a.tar -C a f.txt
swift_tar -c -f b.tar -C b f.txt
cmp a.tar b.tar     # -> differ at byte 138
```

Since tar headers carry each file's mtime, that timestamp is part of the input.
**A `git clone`, an extracted tarball or a CI checkout sets mtimes to the time of
the operation**, so two machines archiving byte-identical trees still produce
different archives. There is no `--mtime` flag and `SOURCE_DATE_EPOCH` is not
consulted; normalise the timestamps yourself if you need checksums to match
across machines.

With the timestamps held fixed, the guarantee below holds. Measured on a 12 MB
corpus spanning three 4 MiB chunks:

| what | reproducible? |
|---|---|
| plain tar and every stream codec (`--zstd`, `--gzip`, `--xz`, `--bzip2`, `--lz4`) | **yes**, across runs |
| the same, across `-n 1`, `2`, `4`, `8`, `16` | **yes** — parallelism does not change a byte |
| `--encrypt` | **no, by design** — a fresh nonce each run; the decrypted plaintext is identical |
| `--zip`, `--zip64` | **yes**, across runs — each entry records its mtime only, not atime or ctime, which reading the tree changes |
| `--zip`, `--zip64`, on another filesystem or platform, with one `TZ` | **yes** — byte-identical on macOS and Linux. Members are sorted like the tar path's, one directory at a time. ZIP headers hold local time, so `TZ` has to match |
| the same with `--zip-unsorted` | **no** — members are written in the order the filesystem lists them: one tree gives different ZIPs on macOS (APFS) and Linux (tmpfs), same size, different order. Memory is the same either way: 1,008,901 entries peaked at 177 MB sorted and 176 MB unsorted |
| `--zip`, `--zip64`, across `-n 1`, `2`, `4`, `8`, `10`, `16` | **yes** — members are compressed on `-n` threads and written in order, and each is the deflate stream one thread would have made. On an M4, claw-code (1.3 GB, 5,448 files): 28.6 s with `-n 1`, 8.7 s with `-n 4`, 6.7 s with `-n 10`; peak memory 9 MB, 237 MB and 280 MB (`verifications/zip_parallel_speed.zsh`). Windows builds compress on one thread whatever `-n` is |

The `-n` result is the useful one: chunking is deterministic, not merely
reassembled in the right order, so an archive built with `-n 16` on one machine
matches one built with `-n 1` on another. Encryption is deliberately the
exception — an encrypted archive that did not change between runs would mean a
reused nonce.

## Exit status

**Test for zero versus non-zero. Do not branch on a particular non-zero value** —
which one you get is not a stable interface and may change between builds.

| status | meaning |
|---|---|
| `0` | the requested operation completed |
| non-zero | it did not; the reason goes to stderr |

**A truncated archive is a failure, not an empty one.** An empty file is a legal
empty archive and exits `0`, matching `bsdtar`. Anything else that cannot be read
as an archive exits non-zero — including a `.tar.gz` cut inside its gzip header,
which decodes to zero bytes just as an empty archive does.
So `-t` exiting `0` does mean the archive was readable.

**A non-zero exit does not mean nothing was written.** Work is streamed, not
staged, so whatever completed before the failure stays on disk:

```sh
swift_tar -c -f mixed.tar tree/a.txt tree/typo.txt tree/sub/b.txt
# -> cannot stat 'tree/typo.txt', exit 1
# -> mixed.tar exists, is a valid readable tar, and contains ONLY tree/a.txt.
#    tree/sub/b.txt was never reached and is silently absent.
```

Measured behaviour on failure:

| case | left behind |
|---|---|
| create, bad path among good ones | a valid archive holding the entries processed before it |
| create (`-c`, `-r`, `-u`, `--zip`), an unreadable directory or file (permission denied) | a valid archive holding everything else; each one is reported as it is met and the run exits non-zero at the end, as bsdtar does |
| create, bad path first | the archive file, empty (0 bytes) |
| extract, archive truncated mid-stream | the entries already extracted, complete; the member the cut fell inside is not created at all, so no half-written file is left |
| extract, a member skipped (unsafe path, write or create failure, …) | every other member, complete; the run reports the count and exits non-zero only at the end (see `--strict` below) |
| create or extract rejected before any work (unknown option, missing archive, wrong key) | nothing |

`-f` is opened once the run is under way, so **a failed create destroys whatever
archive was already at that path.** Measured: a 365,568-byte archive re-created
with a mistyped input path became 0 bytes, exit 1. The exception is a failure
caught during option validation, which happens before `-f` is opened — an unknown
flag leaves the previous archive intact.

**Treat a non-zero exit as "the output is undefined": delete it and start over.
Never read it as "the output is untouched".** If the previous archive has to
survive a failed run, write to a temporary path and move it into place only after
a zero exit.

Two cases deserve their own line because a script will otherwise get them wrong:

- **`--identify` exits `0` even when it cannot identify the input.** It prints
  `<file>: unrecognized (not tar)` and succeeds, in the same spirit as `file`.
  Only an unreadable file makes it fail. So `swift_tar --identify -f x && ...`
  does **not** mean "x is an archive" — match the printed text if that is what
  you need to know.
- **`-x` with `-C` pointing at a missing directory exits `0`** and creates the
  directory. See the `-C` table above.
- **`-x` exits non-zero when it skipped a member (`--strict`, the default).** A member refused for an unsafe path (absolute, `..`, through a
  symlink), one that could not be written or created, and one whose type cannot exist
  on this platform all count; a member left out by `--exclude`, or a link left out by
  `--no-links`, does not, since you asked for it. Every other member is still extracted — the count is reported at the
  end. `--no-strict` exits `0` after a skip instead.

## Layout

```
swift_tar.swift    tar writer/reader + codecs + libarchive-style filters
crypto.swift       ChaCha20-Poly1305 / scrypt + the encrypted container
rgb1.swift         RGB1 raw image container
build.zsh           platform-detecting entry point → the build below
compile_tar.zsh     macOS build script → release/swift_tar
compile_tar-linux.zsh  Linux build script → release/swift_tar
platform.zsh        sourced: the one place the platform suffix is decided
VERSION             the number the next release carries
build_id.zsh        sourced: the one place the build id printed by --version is decided
compile_tar-musl.zsh  the static Linux release (musl): cross on the Mac → release/linux-<arch>/swift_tar, or native on Linux (compile_tar-linux.zsh --musl) → release/swift_tar
release.zsh         package this platform's public build into dist/ as .tar.zst
verify_release.zsh  run a linux-<arch>-musl archive on a Linux machine of its architecture
verify_release-win.zsh  run a windows-<arch> archive under MSYS2 on a Windows machine without Swift
publish.zsh         tag, take the six archives from CI, create the release as you, rewrite the brew and scoop files
publish_rewrite.zsh sourced: publish.zsh's package-file rewrite
release-notes/<X.Y.Z>.md  the notes of each release, used by publish.zsh
win_dlls.zsh        sourced: release.zsh's choice of the Windows runtime DLLs to ship
Formula/swift_tar.rb  Homebrew formula (this repository is its own tap)
version-<platform>.txt   per-platform build stamp + linkage provenance, written by each build, not committed (a release ships its own as version.txt)
licenses/           third-party licences shipped in the Linux and Windows archives (see licenses/README.md)
build_libarchive.zsh / build_libarchive-win.zsh  static ZIP backend builds
libarchive_zip_bridge.c  shared macOS/Windows ZIP C ABI
build_zlib-win.zsh  sync/rebuild the pinned Windows static zlib dependency
build_zstd-win.zsh  sync/rebuild the pinned Windows static zstd dependency
release/swift_tar  compiled binary
lzfse2/            submodule — LZFSE engine (other3 / bvx3)
libarchive/        submodule — active static ZIP/ZIP64 backend
zlib/              submodule — pinned static gzip backend on Windows
zstd/              submodule — pinned static zstd backend on Windows
```

## License

swift_tar is licensed under the GNU General Public License v3.0
(`GPL-3.0-only`).

Copyright (C) 2026 Ralic Lo <raliclo@gmail.com>

See [LICENSE](./LICENSE) for the project license statement. Bundled or linked
components keep their own licenses: see [lzfse2](./lzfse2) for the compression
engine's license; zlib, zstd, and libarchive retain their own licenses.
