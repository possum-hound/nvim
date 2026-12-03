--- In your init.lua or separate config file
local dap_python = require('dap-python')

-- Configure Python debugger
-- Replace path with your debugpy installation
dap_python.setup('~/.virtualenvs/debugpy/bin/python')

-- Optional: Test mappings
dap_python.test_runner = 'pytest'
vim.keymap.set('n', '<leader>dn', function() dap_python.test_method() end)
vim.keymap.set('n', '<leader>df', function() dap_python.test_class() end)
vim.keymap.set('n', '<leader>ds', function() dap_python.debug_selection() end) -- In your init.lua or a separate debug.lua file
local dap = require('dap')
