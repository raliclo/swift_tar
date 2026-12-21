# patch/git_checkout.zsh -- sourced: is a directory a git checkout that git can actually read?
# patch/git_checkout.zsh -- 供 source：某個目錄是否為 git 真的讀得了的 git checkout？
#
# Beside apply_patches.zsh, as tool.zsh is, because the tests copy patch/ on its own.
# 與 tool.zsh 一樣放在 apply_patches.zsh 旁邊，因為測試會單獨複製 patch/。
#
# Sourced by build_codecs.zsh, build_libarchive.zsh and patch/apply_patches.zsh, which each
# asked `[ -e .git ]` until 2026-12-21. A tree copied with only the .git/ directories excluded
# keeps the .git *files* of swift_tar (itself a submodule of lzfse2) and of its submodules, and
# they point at .git/modules/... directories that are not there. Taken for checkouts, the
# builds stopped on "fatal: not a git repository", and apply_patches.zsh reported every patch
# "neither applies nor reverses" (reported 2026-10-14 by LinuxCS-M4, reproduced 2026-12-21).
# 由 build_codecs.zsh、build_libarchive.zsh 與 patch/apply_patches.zsh source；到 2026-12-21 為止它們
# 各自以 `[ -e .git ]` 判斷。只排除 .git/ 目錄複製出來的樹，會留著 swift_tar（本身是 lzfse2 的
# submodule）與其各 submodule 的 .git **檔案**，它們指向不存在的 .git/modules/... 目錄。被當成
# checkout 時，建置以「fatal: not a git repository」中止，apply_patches.zsh 則把每個 patch 都回報為
# 「既套不上也反套不上」（2026-10-14 LinuxCS-M4 回報，2026-12-21 重現）。

# swift_tar_git_checkout <dir> [<label>]
#   0: <dir>/.git exists, git is installed, and git can read it.
#   1: not a checkout git can use. Silent when there is no .git or no git; when a .git is there
#      but git cannot read it, the reason git gives is printed on stderr, so a build that goes on
#      as a source drop says why.
#   <label> names the directory in that message (default: <dir>).
#   0：<dir>/.git 存在、有安裝 git，而且 git 讀得了它。
#   1：不是 git 能用的 checkout。沒有 .git 或沒有 git 時不出聲；有 .git 但 git 讀不了時，把 git 給的
#      原因印在 stderr，讓以原始碼包繼續的建置說得出為什麼。
#   <label> 是該訊息裡用的目錄名稱（預設為 <dir>）。
swift_tar_git_checkout() {
  local dir=$1 label=${2:-$1} err
  [[ -e $dir/.git ]] && command -v git >/dev/null 2>&1 || return 1
  # git's own message is the reason, so it is captured and shown, not discarded.
  # git 自己的訊息就是原因，所以把它存下來印出，而不是丟掉。
  err=$(git -C "$dir" rev-parse --git-dir 2>&1 >/dev/null) && return 0
  print -ru2 -- "[NOTICE] $label/.git is here but git cannot read it (${err//$'\n'/ }); treating $label as a source drop"
  print -ru2 -- "[注意] $label/.git 存在但 git 讀不了它（${err//$'\n'/ }）；把 $label 當成原始碼包處理"
  return 1
}
