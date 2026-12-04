-- leader keys; set before any mappings or plugins load
vim.g.mapleader = "\\"
vim.g.maplocalleader = "\\"

-- debugging helpers (:Doctor, :DoctorLog); first, so they work even if plugins fail
require("doctor").setup()

-- load options
require("options")

-- load keymappings
require("keymaps")

-- load Packervim
require("plugins")

-- Set colorscheme
require("colorscheme")

-- Set LSP
require("lsp")


