-- Formatters and linters through none-ls (formerly null-ls).
--
-- Sources are registered directly instead of via mason-null-ls, which cost
-- ~50-140ms on every first file open. A source is only registered when its
-- tool is on PATH (Mason's bin dir is added to PATH by mason.setup() in
-- lua/lsp.lua), so installing a tool with :Mason enables it on next start.
-- Sources: https://github.com/nvimtools/none-ls.nvim/blob/main/doc/BUILTINS.md
local ok, null_ls = pcall(require, "null-ls")
if not ok then
	return
end

local b = null_ls.builtins

local candidates = {
	{ "black", b.formatting.black },
	{ "stylua", b.formatting.stylua },
	{ "clang-format", b.formatting.clang_format },
	{ "asmfmt", b.formatting.asmfmt },
	{ "htmlbeautifier", b.formatting.htmlbeautifier },
	{ "mypy", b.diagnostics.mypy },
	{ "rubyfmt", b.formatting.rubyfmt },
	{
		"ocamlformat",
		b.formatting.ocamlformat.with({
			-- Default: { "--enable-outside-detected-project", "--name", "$FILENAME", "-" }
			-- Type `ocamlformat --help` in your terminal to check more args
			extra_args = {
				"--if-then-else",
				"vertical",
				"--break-cases",
				"fit-or-vertical",
				"--type-decl",
				"sparse",
			},
		}),
	},
}

local sources = {}
for _, c in ipairs(candidates) do
	if vim.fn.executable(c[1]) == 1 then
		table.insert(sources, c[2])
	end
end

null_ls.setup({ sources = sources })
