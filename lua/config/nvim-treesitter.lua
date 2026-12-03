-- nvim-treesitter `main` branch: the plugin only installs parsers and queries.
-- Highlighting, folding and indentation are switched on per buffer below.
local is_ok, ts = pcall(require, "nvim-treesitter")
if not is_ok then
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

		if not vim.treesitter.language.add(lang) then
			if available[lang] and lang ~= "javascript" then -- old ignore_install
				ts.install(lang)
			end
			return
		end

		if not highlight_disable[lang] then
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
