-- nvim-treesitter-textobjects `main` branch: setup() only takes options;
-- keymaps are defined here with vim.keymap.set.
local is_ok, textobjects = pcall(require, "nvim-treesitter-textobjects")
if not is_ok then
	return
end
if not textobjects.setup then
	vim.notify(
		"nvim-treesitter-textobjects is the old `master` branch; this config needs `main`.\n"
			.. "Run :Lazy restore (or scripts/update-config.sh), then restart Neovim.",
		vim.log.levels.ERROR
	)
	return
end

-- The built-in python and rust ftplugins define buffer-local ]] [[ ]m [m ...
-- maps that would shadow the ones below.
vim.g.no_python_maps = true
vim.g.no_rust_maps = true

textobjects.setup({
	select = {
		-- Automatically jump forward to textobj, similar to targets.vim
		lookahead = true,
		-- Extend a textobject to include preceding or succeeding whitespace,
		-- like the built-in `ap`.
		include_surrounding_whitespace = true,
	},
	move = {
		set_jumps = true, -- whether to set jumps in the jumplist
	},
})

-- Select (visual and operator-pending mode), e.g. `vaf`, `dif`, `yac`
-- outer: outer part   inner: inner part
local select = require("nvim-treesitter-textobjects.select")
for keys, query in pairs({
	af = "@function.outer",
	["if"] = "@function.inner",
	ac = "@class.outer",
	ic = "@class.inner",
	al = "@loop.outer",
	il = "@loop.inner",
}) do
	vim.keymap.set({ "x", "o" }, keys, function()
		select.select_textobject(query, "textobjects")
	end, { desc = "Select " .. query })
end

-- Move
local move = require("nvim-treesitter-textobjects.move")
local function map_move(modes, keys, fn, query, group, desc)
	vim.keymap.set(modes, keys, function()
		move[fn](query, group or "textobjects")
	end, { desc = desc })
end
local nxo = { "n", "x", "o" }

map_move(nxo, "]m", "goto_next_start", "@function.outer", nil, "Next function start")
map_move(nxo, "]]", "goto_next_start", "@class.outer", nil, "Next class start")
map_move(nxo, "]o", "goto_next_start", { "@loop.inner", "@loop.outer" }, nil, "Next loop")
map_move(nxo, "]z", "goto_next_start", "@fold", "folds", "Next fold")

map_move(nxo, "]M", "goto_next_end", "@function.outer", nil, "Next function end")
map_move(nxo, "][", "goto_next_end", "@class.outer", nil, "Next class end")

map_move(nxo, "[m", "goto_previous_start", "@function.outer", nil, "Previous function start")
map_move(nxo, "[[", "goto_previous_start", "@class.outer", nil, "Previous class start")

map_move(nxo, "[M", "goto_previous_end", "@function.outer", nil, "Previous function end")
map_move(nxo, "[]", "goto_previous_end", "@class.outer", nil, "Previous class end")

-- Nearest conditional start or end. Visual/operator-pending only (e.g. `d]d`):
-- in normal mode ]d / [d jump between diagnostics (see lsp.lua).
map_move({ "x", "o" }, "]d", "goto_next", "@conditional.outer", nil, "Next conditional")
map_move({ "x", "o" }, "[d", "goto_previous", "@conditional.outer", nil, "Previous conditional")
