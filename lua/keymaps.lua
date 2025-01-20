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
-- Better window navigation
vim.keymap.set("n", "<C-h>", "<C-w>h", opts)
vim.keymap.set("n", "<C-j>", "<C-w>j", opts)
vim.keymap.set("n", "<C-k>", "<C-w>k", opts)
vim.keymap.set("n", "<C-l>", "<C-w>l", opts)

-- Resize with arrows
-- delta: 2 lines
vim.keymap.set("n", "<C-Up>", ":resize -2<CR>", opts)
vim.keymap.set("n", "<C-Down>", ":resize +2<CR>", opts)
vim.keymap.set("n", "<C-Left>", ":vertical resize -2<CR>", opts)
vim.keymap.set("n", "<C-Right>", ":vertical resize +2<CR>", opts)

-- For nvim-tree.lua
-- default leader key: \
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

-- For nvim-treesitter
-- 1. Press `gss` to intialize selection. (ss = start selection)
-- 2. Now we are in the visual mode.
-- 3. Press `gsi` to increment selection by AST node. (si = selection incremental)
-- 4. Press `gsc` to increment selection by scope. (sc = scope)
-- 5. Press `gsd` to decrement selection. (sd = selection decrement)

-- Copilot keymaps

vim.keymap.set('i', '<C-J>', 'copilot#Accept("\\<CR>")', {
          expr = true,
          replace_keycodes = false
        })
        vim.g.copilot_no_tab_map = true


vim.keymap.set('i', '<C-L>', '<Plug>(copilot-accept-word)')
