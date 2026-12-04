#!/usr/bin/env bash
# Update this Neovim config from GitHub and finish the setup that git doesn't carry.
#
# Safe to run on any machine, any number of times:
#   - already on the current history  -> fast-forward pull
#   - on the pre-December-2026 history (rewritten to remove a password)
#                                     -> back up local work, then reset to GitHub
# then: private database connections file, Neovim 0.12+, plugins from lazy-lock.json,
# treesitter parsers, Mason packages (LSPs, formatters, debug adapters),
# keymap reference (docs/keymaps.html, .pdf), :Doctor.
#
# First run on a machine that still has the OLD history (the script isn't there yet):
#   cd ~/.config/nvim && git fetch origin \
#     && git show origin/master:scripts/update-config.sh > /tmp/update-config.sh \
#     && bash /tmp/update-config.sh
# Afterwards:
#   ~/.config/nvim/scripts/update-config.sh
#
# Options:
#   -y, --yes       don't ask before resetting / updating Julia
#   --no-nvim       only update the git checkout (skip plugins, parsers, checks)
#   --update-plugins  update all plugins to their latest versions (:Lazy sync);
#                   default restores the versions in lazy-lock.json (:Lazy restore)
#   --tests         also run tests/config_test.lua
#   --dap-tests     also run tests/dap_test.lua (needs compilers + debug adapters)
#   -d, --dir DIR   config directory (default: ~/.config/nvim)

set -euo pipefail

# Remember how we were started: if the pull below brings a newer copy of this
# script, the rest of the run restarts with it (bash keeps reading the old one).
ORIG_ARGS=("$@")
SELF_SUM="$(sha256sum <"$0" | cut -d' ' -f1)"

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
ASSUME_YES=0
RUN_NVIM=1
UPDATE_PLUGINS=0
RUN_TESTS=0
RUN_DAP_TESTS=0
BRANCH=master
REPO_MATCH="possum-hound/nvim"

while [[ $# -gt 0 ]]; do
	case "$1" in
	-y | --yes) ASSUME_YES=1 ;;
	--no-nvim) RUN_NVIM=0 ;;
	--update-plugins) UPDATE_PLUGINS=1 ;;
	--tests) RUN_TESTS=1 ;;
	--dap-tests) RUN_DAP_TESTS=1 ;;
	-d | --dir)
		CONFIG_DIR="$2"
		shift
		;;
	-h | --help)
		sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'
		exit 0
		;;
	*)
		echo "unknown option: $1 (see --help)" >&2
		exit 2
		;;
	esac
	shift
done

bold() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
info() { printf '   %s\n' "$*"; }
warn() { printf '\033[33m   ! %s\033[0m\n' "$*"; }
die() {
	printf '\033[31m   x %s\033[0m\n' "$*" >&2
	exit 1
}
confirm() {
	[[ $ASSUME_YES -eq 1 ]] && return 0
	[[ -t 0 ]] || return 1 # non-interactive without --yes: don't
	local reply
	read -r -p "   $1 [y/N] " reply
	[[ $reply =~ ^[Yy] ]]
}

###############################################################################
bold "Git: $CONFIG_DIR"
cd "$CONFIG_DIR" 2>/dev/null || die "no config directory at $CONFIG_DIR"
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "$CONFIG_DIR is not a git repository"

# The GitHub remote may be called origin, orgin, ... : pick the one pointing at the repo.
REMOTE=""
for r in $(git remote); do
	if git remote get-url "$r" | grep -q "$REPO_MATCH"; then
		REMOTE="$r"
		break
	fi
done
[[ -n $REMOTE ]] || REMOTE="$(git remote | head -1)"
[[ -n $REMOTE ]] || die "no git remote configured"
info "remote: $REMOTE ($(git remote get-url "$REMOTE"))"

git fetch --quiet "$REMOTE" || die "git fetch failed (network / GitHub access?)"
UPSTREAM="$REMOTE/$BRANCH"
git rev-parse --verify --quiet "$UPSTREAM" >/dev/null || die "$UPSTREAM not found"

CURRENT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
if [[ $CURRENT_BRANCH != "$BRANCH" ]]; then
	# Don't switch branches behind your back: that would swap the config (and
	# lazy-lock.json) under the plugin steps below.
	if git rev-parse --verify --quiet "$BRANCH" >/dev/null; then
		die "on branch '$CURRENT_BRANCH'; run 'git switch $BRANCH' (or merge your branch) first"
	fi
	# fresh clone with an unusual default branch: create master tracking GitHub
	git switch --quiet -c "$BRANCH" --track "$UPSTREAM"
	info "created local $BRANCH tracking $UPSTREAM"
fi

if git merge-base --is-ancestor HEAD "$UPSTREAM"; then
	# HEAD is part of GitHub's history: a normal fast-forward.
	if [[ $(git rev-parse HEAD) == $(git rev-parse "$UPSTREAM") ]]; then
		info "already up to date ($(git log -1 --format='%h %s'))"
	else
		if [[ -n $(git status --porcelain --untracked-files=no) ]]; then
			die "uncommitted changes to tracked files; commit or stash them, then re-run"
		fi
		git merge --ff-only --quiet "$UPSTREAM"
		info "updated to $(git log -1 --format='%h %s')"
	fi
elif git merge-base --is-ancestor "$UPSTREAM" HEAD; then
	warn "you have local commits that are not on GitHub; leaving them alone"
	git log --oneline "$UPSTREAM"..HEAD | sed 's/^/     /'
else
	# Diverged: almost certainly the old (pre-rewrite) history.
	warn "local history differs from GitHub (it was rewritten to remove a password)"
	info "local HEAD:  $(git log -1 --format='%h %s')"
	info "GitHub:      $(git log -1 --format='%h %s' "$UPSTREAM")"
	# Commits made here that GitHub doesn't have, matched by message
	# (hashes changed in the rewrite, so compare subjects).
	LOCAL_ONLY="$(LC_ALL=C comm -23 <(git log --format=%s HEAD | LC_ALL=C sort -u) <(git log --format=%s "$UPSTREAM" | LC_ALL=C sort -u) || true)"
	if [[ -n $LOCAL_ONLY ]]; then
		warn "commits on this machine that are not on GitHub (they will be kept on a backup branch):"
		printf '%s\n' "$LOCAL_ONLY" | sed 's/^/     /'
	fi
	confirm "Back up local state and reset $BRANCH to $UPSTREAM?" || die "aborted; nothing changed"

	STAMP="$(date +%Y%m%d-%H%M%S)"
	BACKUP="backup/pre-sync-$STAMP"
	git branch "$BACKUP" HEAD
	info "old history kept on local branch $BACKUP"
	if [[ -n $(git status --porcelain) ]]; then
		git stash push --include-untracked --quiet -m "update-config.sh $STAMP"
		info "uncommitted changes stashed: git stash list / git stash show -p stash@{0}"
	fi
	git reset --hard --quiet "$UPSTREAM"
	git branch --quiet --set-upstream-to="$UPSTREAM" "$BRANCH"
	info "reset to $(git log -1 --format='%h %s')"
	warn "$BACKUP contains the old password; never push it. Delete it when done:"
	info "  git branch -D $BACKUP && git reflog expire --expire=now --all && git gc --prune=now"
fi

# Restart with the new script if the pull changed it (once).
NEW_SELF="$CONFIG_DIR/scripts/update-config.sh"
if [[ -z ${UPDATE_CONFIG_RESTARTED:-} && -f $NEW_SELF ]] &&
	[[ $(sha256sum <"$NEW_SELF" | cut -d' ' -f1) != "$SELF_SUM" ]]; then
	info "this script changed; restarting with the new version"
	export UPDATE_CONFIG_RESTARTED=1
	exec bash "$NEW_SELF" "${ORIG_ARGS[@]}"
fi

###############################################################################
bold "Private files"
PRIVATE="lua/private/db_connections.lua"
EXAMPLE="lua/private/db_connections_example.lua"
if [[ -f $PRIVATE ]]; then
	info "$PRIVATE exists"
elif [[ -f lua/private/sqls_connections.lua ]]; then
	warn "$PRIVATE missing: SQL moved from sqls.nvim to dadbod; copy $EXAMPLE and move your connections from lua/private/sqls_connections.lua into it as URLs"
elif [[ -f $EXAMPLE ]]; then
	cp "$EXAMPLE" "$PRIVATE"
	chmod 600 "$PRIVATE"
	warn "created $PRIVATE from the template: edit it with your real database connections"
else
	warn "$EXAMPLE not found; skipping"
fi

if [[ $RUN_NVIM -eq 0 ]]; then
	bold "Done (git only, --no-nvim)"
	exit 0
fi

###############################################################################
bold "Neovim"
command -v nvim >/dev/null || die "nvim not found on PATH"
NVIM_VERSION="$(nvim --version | head -1)"
info "$NVIM_VERSION ($(command -v nvim))"

# nvim-treesitter's main branch (and so this config) needs Neovim 0.12+.
# Ubuntu's apt package is older: offer the official release tarball, installed
# into ~/.local/opt with a ~/.local/bin/nvim symlink (no sudo; apt's nvim stays).
nvim_is_012() { nvim --headless -c 'lua io.stdout:write(vim.fn.has("nvim-0.12"))' +qa 2>/dev/null | grep -q 1; }
if ! nvim_is_012; then
	warn "this config needs Neovim 0.12+ (nvim-treesitter main branch)"
	# release metadata from GitHub's public API (no login needed); JSON via python3 or jq
	json_get() {
		if command -v python3 >/dev/null; then
			python3 -c "import json,sys; d=json.load(sys.stdin); a=sys.argv[1]
print(d['tag_name'] if a=='tag' else next((x.get('digest') or '' for x in d['assets'] if x['name']==a), ''))" "$1"
		elif command -v jq >/dev/null; then
			if [[ $1 == tag ]]; then jq -r .tag_name; else jq -r --arg n "$1" '.assets[] | select(.name==$n) | .digest // ""'; fi
		else
			return 1
		fi
	}
	if command -v curl >/dev/null && { command -v python3 >/dev/null || command -v jq >/dev/null; } &&
		confirm "Install the latest Neovim release into ~/.local?"; then
		RELEASE_JSON="$(curl -fsSL https://api.github.com/repos/neovim/neovim/releases/latest)" || die "could not reach the GitHub API"
		TAG="$(json_get tag <<<"$RELEASE_JSON")"
		ASSET="nvim-linux-$(uname -m | sed 's/aarch64/arm64/').tar.gz"
		EXPECTED="$(json_get "$ASSET" <<<"$RELEASE_JSON")"
		[[ -n $TAG && -n $EXPECTED ]] || die "no $ASSET (with checksum) in the latest Neovim release"
		TMP="$(mktemp -d)"
		trap 'rm -rf "$TMP"' EXIT
		curl -fsSL -o "$TMP/$ASSET" "https://github.com/neovim/neovim/releases/download/$TAG/$ASSET" || die "download failed"
		ACTUAL="sha256:$(sha256sum "$TMP/$ASSET" | cut -d' ' -f1)"
		[[ $EXPECTED == "$ACTUAL" ]] || die "checksum mismatch for $ASSET ($ACTUAL, expected $EXPECTED)"
		mkdir -p "$HOME/.local/opt" "$HOME/.local/bin"
		tar -xzf "$TMP/$ASSET" -C "$TMP"
		rm -rf "$HOME/.local/opt/nvim-${TAG#v}"
		mv "$TMP/${ASSET%.tar.gz}" "$HOME/.local/opt/nvim-${TAG#v}"
		ln -sfn "$HOME/.local/opt/nvim-${TAG#v}/bin/nvim" "$HOME/.local/bin/nvim"
		hash -r
		info "installed $TAG -> ~/.local/bin/nvim"
		[[ $(command -v nvim) == "$HOME/.local/bin/nvim" ]] || warn "~/.local/bin is not before $(dirname "$(command -v nvim)") in PATH; fix PATH or call ~/.local/bin/nvim"
		nvim_is_012 || die "Neovim 0.12+ still not the 'nvim' on PATH"
	else
		warn "continuing with $NVIM_VERSION: treesitter features will not work"
		info "install manually: https://github.com/neovim/neovim/releases (automatic install needs curl and python3 or jq)"
	fi
fi
for tool in git cc; do
	command -v "$tool" >/dev/null || warn "$tool not found (needed for plugins / treesitter parsers)"
done

strip_ansi() { sed 's/\x1b\[[0-9;]*m//g'; }
if [[ $UPDATE_PLUGINS -eq 1 ]]; then
	bold "Plugins (:Lazy sync: install, clean, update all)"
	nvim --headless "+Lazy! sync" +qa 2>&1 | strip_ansi | grep -E "Finished task (install|clean|checkout)|rror" | sed 's/^/   /' || true
	if [[ -n $(git status --porcelain lazy-lock.json) ]]; then
		warn "plugin versions changed: test, then commit lazy-lock.json so other machines get them"
		git --no-pager diff --stat lazy-lock.json | sed 's/^/     /'
	fi
else
	# lazy-lock.json is in git: restore exactly the plugin versions it records
	# (installs missing plugins and checks out the locked commits), then remove
	# plugins that are no longer in the config.
	bold "Plugins (:Lazy restore to lazy-lock.json, then clean)"
	nvim --headless "+Lazy! restore" +qa 2>&1 | strip_ansi | grep -E "Finished task (install|checkout)|rror" | sed 's/^/   /' || true
	nvim --headless "+Lazy! clean" +qa 2>&1 | strip_ansi | grep -E "Finished task clean|rror" | sed 's/^/   /' || true
	# Lazy's output filter above can hide a failed checkout (e.g. "fatal: ..."),
	# so compare every plugin's checked-out commit with the lock file directly.
	LAZY_DIR="$(nvim --headless -c 'lua io.stdout:write(vim.fn.stdpath("data") .. "/lazy")' +qa 2>/dev/null)"
	MISMATCH=0
	while read -r name commit; do
		dir="$LAZY_DIR/$name"
		head="$(git -C "$dir" rev-parse HEAD 2>/dev/null || echo missing)"
		if [[ $head != "$commit" ]]; then
			MISMATCH=1
			warn "$name is at ${head:0:8}, lazy-lock.json wants ${commit:0:8}"
			info "  fix: rm -rf '$dir' && nvim --headless '+Lazy! restore' +qa"
		fi
	done < <(sed -nE 's/^ *"([^"]+)": \{.*"commit": "([0-9a-f]+)".*/\1 \2/p' lazy-lock.json)
	if [[ -n $(git status --porcelain lazy-lock.json) ]]; then
		warn "lazy-lock.json differs from git after restore; see: git diff lazy-lock.json"
	elif [[ $MISMATCH -eq 0 ]]; then
		info "plugins match lazy-lock.json"
	fi
	info "run with --update-plugins (or :Lazy sync in nvim) to update everything"
fi

###############################################################################
bold "Mason packages"
# Tools the config expects from Mason (git doesn't carry them). Only missing
# ones are installed; :Mason updates the rest.
MASON_PACKAGES=(
	# compiles treesitter parsers; nvim-treesitter main needs 0.26.1+, and distro
	# packages are older (Mason's bin dir comes first on PATH inside nvim)
	tree-sitter-cli
	# debug adapters (lua/config/nvim-dap.lua)
	bash-debug-adapter perl-debug-adapter codelldb
	# language servers (lua/lsp.lua)
	python-lsp-server lua-language-server bash-language-server clangd rust-analyzer
	# formatters / linters (lua/config/none-ls.lua)
	black stylua clang-format asmfmt htmlbeautifier mypy
)
MASON_DIR="$(nvim --headless -c 'lua io.stdout:write(vim.fn.stdpath("data") .. "/mason/packages")' +qa 2>/dev/null)"
MISSING=()
for pkg in "${MASON_PACKAGES[@]}"; do
	[[ -d $MASON_DIR/$pkg ]] || MISSING+=("$pkg")
done
if [[ ${#MISSING[@]} -eq 0 ]]; then
	info "all ${#MASON_PACKAGES[@]} packages installed"
else
	info "installing: ${MISSING[*]}"
	# headless :MasonInstall blocks until done; install one at a time so one
	# failure (e.g. a missing npm or unzip) doesn't hide the others
	for pkg in "${MISSING[@]}"; do
		if nvim --headless "+MasonInstall $pkg" +qa >/dev/null 2>&1 && [[ -d $MASON_DIR/$pkg ]]; then
			info "  $pkg installed"
		else
			warn "$pkg failed to install; try :MasonInstall $pkg in nvim, then :MasonLog"
		fi
	done
fi
# perl-debug-adapter needs the PadWalker module in the perl on PATH
if command -v perl >/dev/null && ! perl -MPadWalker -e 1 2>/dev/null; then
	warn "PadWalker missing for $(command -v perl) (Perl debugging won't start)"
	if [[ $(command -v perl) == /usr/bin/perl ]]; then
		info "  sudo apt install libpadwalker-perl"
	else
		info "  conda install -c conda-forge perl-padwalker   (or: cpanm PadWalker)"
	fi
fi

###############################################################################
bold "Treesitter parsers"
nvim --headless -c 'lua
	local ok, ts = pcall(require, "nvim-treesitter")
	if not ok or not ts.update then
		io.stdout:write("   nvim-treesitter (main branch) not available\n")
		return
	end
	local before = #ts.get_installed()
	-- config.nvim-treesitter starts installing its parser list on startup;
	-- update() waits for installs/updates to finish
	ts.update():wait(600000)
	io.stdout:write(("   %d parsers installed (was %d)\n"):format(#ts.get_installed(), before))
' +qa 2>&1 | grep -E "parsers installed|not available|rror" || true

###############################################################################
bold "Keymap reference"
# docs/keymaps.html (+ .pdf with LibreOffice), generated from this machine's
# config and plugins; not in git, so every machine builds its own.
if [[ -x docs/update-keymaps.sh ]]; then
	docs/update-keymaps.sh 2>&1 | grep -E "mappings in|PDF|libreoffice|rror" | sed 's/^/   /' || true
else
	warn "docs/update-keymaps.sh not found"
fi

###############################################################################
bold "External tools"
if command -v juliaup >/dev/null && command -v julia >/dev/null; then
	if ! julia --version >/dev/null 2>&1; then
		warn "julia is installed but does not start (Julia 1.11.1 breaks on newer glibc)"
		if confirm "Run 'juliaup update'?"; then
			juliaup update
			julia --version
		fi
	else
		info "$(julia --version)"
	fi
fi

bold ":Doctor report"
nvim --headless -c "Doctor" -c "qa!" 2>/dev/null | grep -E "^  (WARN|ERROR)|^Summary" || true
info "full report: nvim -V1, then :Doctor (or :Doctor health)"

if [[ $RUN_TESTS -eq 1 ]]; then
	bold "Config tests"
	nvim --headless -c "luafile tests/config_test.lua" 2>&1 | grep -E "FAIL|^        |passed" || true
fi
if [[ $RUN_DAP_TESTS -eq 1 ]]; then
	bold "DAP tests"
	nvim --headless -c "luafile tests/dap_test.lua" 2>&1 | grep -oE "(ok|FAIL) +[a-z]+$|^        .*|[0-9]+ passed.*" || true
fi

bold "Done"
info "open nvim; if anything looks off: :Doctor, :Lazy, :checkhealth"
