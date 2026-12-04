-- nvim-treesitter `main` branch: the plugin only installs parsers and queries.
-- Highlighting, folding and indentation are switched on per buffer below.
local is_ok, ts = pcall(require, "nvim-treesitter")
if not is_ok then
	return
end
if not ts.install then
	vim.notify(
		"nvim-treesitter is the old `master` branch; this config needs `main`.\n"
			.. "Run :Lazy restore (or scripts/update-config.sh), then restart Neovim.",
		vim.log.levels.ERROR
	)
	return
end

ts.setup({
	-- Directory to install parsers and queries to (prepended to 'runtimepath')
	install_dir = vim.fn.stdpath("data") .. "/site",
})

-- Parsers to keep installed. install() is asynchronous and a no-op for ones
-- already present.
local parsers = {
	"c",
	"bash",
	"lua",
	"vim",
	"vimdoc",
	"query",
	"yaml",
	"toml",
	"scheme",
	"scala",
	"rust",
	"python",
	"ocaml",
	"make",
	"json",
	"llvm",
	"dockerfile",
	"git_rebase",
	"gitcommit",
	"gitattributes",
	"gitignore",
	"gomod",
	"go",
	"comment", -- for tags like TODO:, FIXME(user)
	"diff", -- git diff
	"markdown",
	"markdown_inline",
}
ts.install(parsers)

-- Parsers to leave on Vim's regex syntax highlighting (names are parser names, not filetypes).
local highlight_disable = { c = true, rust = true }

-- Replacement for the old `auto_install = true`: install a missing parser the
-- first time a buffer of that language is opened, if nvim-treesitter knows it.
local available = {}
for _, lang in ipairs(ts.get_available()) do
	available[lang] = true
end

local group = vim.api.nvim_create_augroup("UserTreesitter", { clear = true })
vim.api.nvim_create_autocmd("FileType", {
	group = group,
	callback = function(args)
		local lang = vim.treesitter.language.get_lang(args.match)
		if not lang then
			return
		end

		-- A parser without highlight queries (e.g. a stale .so left in the plugin
		-- directory by the old `master` branch) counts as missing: starting
		-- treesitter on it would switch off regex syntax and leave no highlighting.
		local has_parser = vim.treesitter.language.add(lang)
		local highlight = not highlight_disable[lang]
		if not (has_parser and vim.treesitter.query.get(lang, "highlights")) then
			if available[lang] and lang ~= "javascript" then -- old ignore_install
				ts.install(lang)
			end
			if not has_parser then
				return
			end
			-- Parser loads but has no queries: keep Vim's regex syntax for now.
			highlight = false
		end

		if highlight then
			pcall(vim.treesitter.start, args.buf, lang)
		end

		-- Treesitter folding; folds start open (foldenable = false), use zM/zR/za as usual.
		--   zo/zc: open/close one fold   za: toggle   zv: reveal cursor line
		--   zM/zR: close/open all folds
		vim.wo[0][0].foldmethod = "expr"
		vim.wo[0][0].foldexpr = "v:lua.vim.treesitter.foldexpr()"
		vim.wo[0][0].foldenable = false
	end,
})
