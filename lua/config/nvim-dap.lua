-- In your init.lua or a separate debug.lua file
local dap = require('dap')
local dapui =require('dapui')

-- Configure Python adapter
dap.adapters.python = {
  type = 'executable',
  command = 'python',
  args = { '-m', 'debugpy.adapter' }
}

-- Configure Python configurations
dap.configurations.python = {
  {
    type = 'python',
    request = 'launch',
    name = 'Launch file',
    program = '${file}',
    pythonPath = function()
      -- Detect if we're in a virtual environment
      if vim.env.VIRTUAL_ENV then
        return vim.env.VIRTUAL_ENV .. '/bin/python'
      end
      return 'python'
    end
  }
}


dap.adapters.bashdb = {
  type = 'executable';
  command = vim.fn.stdpath("data") .. '/mason/packages/bash-debug-adapter/bash-debug-adapter';
  name = 'bashdb';
}

dap.configurations.sh = {
  {
    type = 'bashdb';
    request = 'launch';
    name = "Launch file";
    showDebugOutput = true;
    pathBash = 'bash';
    pathBashdb = vim.fn.stdpath("data") .. '/mason/packages/bash-debug-adapter/extension/bashdb_dir/bashdb';
    pathBashdbLib = vim.fn.stdpath("data") .. '/mason/packages/bash-debug-adapter/extension/bashdb_dir';
    pathCat = 'cat';
    pathMkfifo = 'mkfifo';
    pathPkill = 'pkill';
    program = '${file}';
    cwd = '${workspaceFolder}';
    args = {};
    argsString = '';
    env = {}; -- required: the adapter crashes on launch without it
  }
}

dap.configurations.asm = {
  {
    name = 'Debug ASM',
    type = 'codelldb',
    request = 'launch',
    program = function()
      return vim.fn.input('Path to executable: ', vim.fn.getcwd() .. '/', 'file')
    end,
    cwd = '${workspaceFolder}',
    stopOnEntry = true,
    args = {},
  },
}
-- Perl configuration
-- Mason's perl-debug-adapter (Nihilus118); needs the PadWalker Perl module.
dap.adapters.perldb = {
  type = 'executable';
  command = vim.fn.stdpath('data') .. '/mason/bin/perl-debug-adapter';
  args = {};
}

dap.configurations.perl = {
  {
    type = 'perldb';
    request = 'launch';
    name = 'Launch Perl';
    program = '${file}';
    cwd = '${workspaceFolder}';
    stopOnEntry = true;
    args = {};
    env = {};
  }
}

dap.adapters.codelldb = {
    type = 'server',
    port = "${port}",
    executable = {
        command = vim.fn.stdpath('data') .. '/mason/bin/codelldb',
    args = {"--port", "${port}"},
    },
    options = {
        -- codelldb takes ~3-4s to start listening; nvim-dap's default
        -- (14 retries x 250ms) often gives up first with ECONNREFUSED.
        max_retries = 60,
    },
}


dap.configurations.cpp = {
  {
    name = "Launch",
    type = "codelldb",
    request = "launch",
    program = function()
        return vim.fn.input('Path to executable: ', vim.fn.getcwd() .. '/', 'file')
    end,
    cwd = '${workspaceFolder}',
    stopOnEntry = false,
    args = {},

    -- For pretty printing
    setupCommands = {
      {
        text = "-enable-pretty-printing",
        description = "Enable pretty-printing for gdb",
        ignoreFailures = false,
      },
    },
  },
}
-- For C, use the same configuration as C++
dap.configurations.c = dap.configurations.cpp
dap.configurations.rust = dap.configurations.cpp

-- Automatically open/close DAP UI
dap.listeners.after.event_initialized["dapui_config"] = function()
    dapui.open()
end
dap.listeners.before.event_terminated["dapui_config"] = function()
    dapui.close()
end
dap.listeners.before.event_exited["dapui_config"] = function()
    dapui.close()
end

vim.keymap.set('n', '<F5>', function() dap.continue() end)
vim.keymap.set('n', '<F10>', function() dap.step_over() end)
vim.keymap.set('n', '<F11>', function() dap.step_into() end)
vim.keymap.set('n', '<F12>', function() dap.step_out() end)
vim.keymap.set('n', '<Leader>b', function() dap.toggle_breakpoint() end)
-- Optional: Add keymaps for debugging
vim.keymap.set('n', '<F5>', function() require('dap').continue() end)
vim.keymap.set('n', '<F10>', function() require('dap').step_over() end)
vim.keymap.set('n', '<F11>', function() require('dap').step_into() end)
vim.keymap.set('n', '<F12>', function() require('dap').step_out() end)
vim.keymap.set('n', '<Leader>b', function() require('dap').toggle_breakpoint() end)
