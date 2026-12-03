local dap = require('dap')
local dapui = require('dapui')

-- DAP UI setup
dapui.setup({
  layouts = {
    {
      elements = {
        { id = "scopes", size = 0.25 },
        { id = "breakpoints", size = 0.25 },
        { id = "stacks", size = 0.25 },
        { id = "watches", size = 0.25 },
      },
      position = "left",
      size = 40
    },
    {
      elements = {
        { id = "repl", size = 0.5 },
        { id = "console", size = 0.5 }
      },
      position = "bottom",
      size = 10
    }
  },
})

-- Automatically open UI when debugging starts
dap.listeners.after.event_initialized["dapui_config"] = function()
  dapui.open()
end

-- Automatically close UI when debugging ends
dap.listeners.before.event_terminated["dapui_config"] = function()
  dapui.close()
end

-- Key mappings
-- <leader>ui (toggle) is in the nvim-dap-ui spec in lua/plugins.lua.
