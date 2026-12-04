-- Define common options
local opts = {
	noremap = true, -- non-recursive
	silent = true, -- do not show message
}

-----------------
-- Normal mode --
-----------------

-- remove highlight and redraw screen
vim.keymap.set("n", "<leader>nh", ":nohlsearch<cr>")
-- Capitalize the word under the cursor
vim.keymap.set("n", "<M-u>", "vawU",opts )
-- Hint: see `:h vim.map.set()`
-- Window navigation <C-h/j/k/l>: vim-tmux-navigator (lua/plugins.lua), which
-- moves between Neovim windows and tmux panes alike.

-- Resize with arrows
-- delta: 2 lines
vim.keymap.set("n", "<C-Up>", ":resize -2<CR>", opts)
vim.keymap.set("n", "<C-Down>", ":resize +2<CR>", opts)
vim.keymap.set("n", "<C-Left>", ":vertical resize -2<CR>", opts)
vim.keymap.set("n", "<C-Right>", ":vertical resize +2<CR>", opts)

-- For nvim-tree.lua
-- leader key: \ (set in init.lua)
vim.keymap.set("n", "<leader>e", ":NvimTreeToggle<CR>", opts)

-- H and L to move to the beginning and end of the lines
vim.keymap.set("n", "H", "0", opts)
vim.keymap.set("n", "L", "$", opts)

-- Add single and double quotes
vim.keymap.set('n', '<leader>"', 'viw<esc>a"<esc>bi"<esc>lel', opts)
vim.keymap.set('n', '<leader>\'', 'viw<esc>a\'<esc>bi\'<esc>lel', opts)
--
--Map <esc> to jk
vim.keymap.set('i', 'jk', '<esc>', opts)
-- Visual mode --
-----------------

-- Hint: start visual mode with the same area as the previous area and the same mode
vim.keymap.set("v", "<", "<gv", opts)
vim.keymap.set("v", ">", ">gv", opts)

-- Copilot keymaps live with its (disabled) spec in lua/plugins.lua.
