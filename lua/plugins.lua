-- Install Lazy.nvim automatically if it's not installed(Bootstraping)
-- Hint: string concatenation is done by `..`
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.loop.fs_stat(lazypath) then
	vim.fn.system({
		"git",
		"clone",
		"--filter=blob:none",
		"https://github.com/folke/lazy.nvim.git",
		"--branch=stable", -- latest stable release
		lazypath,
	})
end
vim.opt.rtp:prepend(lazypath)

-- After installation, run `checkhealth lazy` to see if everything goes right
-- Hints:
--     build: It will be executed when a plugin is installed or updated
--     config: It will be executed when the plugin loads
--     event: Lazy-load on event
--     dependencies: table
--                   A list of plugin names or plugin specs that should be loaded when the plugin loads.
--                   Dependencies are always lazy-loaded unless specified otherwise.
--     ft: Lazy-load on filetype
--     cmd: Lazy-load on command
--     init: Functions are always executed during startup
--     branch: string?
--             Branch of the repository
--     main: string?
--           Specify the main module to use for config() or opts()
--           , in case it can not be determined automatically.
--     keys: string? | string[] | LazyKeysSpec table
--           Lazy-load on key mapping
--     opts: The table will be passed to the require(...).setup(opts)
require("lazy").setup({
	-- LSP manager
	"williamboman/mason.nvim",
	"williamboman/mason-lspconfig.nvim",
	"neovim/nvim-lspconfig",
	-- Add hooks to LSP to support Linter && Formatter
	{
		"nvimtools/none-ls.nvim",
		event = { "BufReadPre", "BufNewFile" },
		dependencies = { "nvim-lua/plenary.nvim" },
		config = function()
			-- Note:
			--     the default search path for `require` is ~/.config/nvim/lua
			--     use a `.` as a path separator
			--     the suffix `.lua` is not needed
			require("config.none-ls")
		end,
	},
	-- Vscode-like pictograms
	{
		"onsails/lspkind.nvim",
		event = { "VimEnter" },
	},
	-- Auto-completion engine
	{
    		"hrsh7th/nvim-cmp",
		-- load when completion is first needed instead of at startup (~45ms)
		event = { "InsertEnter", "CmdlineEnter" },
		dependencies = {
			"lspkind.nvim",
			"hrsh7th/cmp-nvim-lsp", -- lsp auto-completion
			"hrsh7th/cmp-buffer", -- buffer auto-completion
			"hrsh7th/cmp-path", -- path auto-completion
			"hrsh7th/cmp-cmdline", -- cmdline auto-completion
		},
        config = function()
            require("config.nvim-cmp")
        end,
    },


    -- potion language support
    -- "possum-hound/potion",
    --notifications manager
    "rcarriga/nvim-notify",
    -- only loaded if something requires it (lua/config/nvim-dap-python.lua is unused)
    { "mfussenegger/nvim-dap-python", lazy = true },
    --Debug adapter protocol (adapters + configurations for python, sh, asm, c/cpp/rust, perl)
    -- Loaded on first use of these keys or a :Dap* command, not at startup (~55ms with dap-ui).
    {
        "mfussenegger/nvim-dap",
        cmd = { "DapContinue", "DapToggleBreakpoint", "DapNew", "DapShowLog", "DapEval" },
        keys = {
            { "<F5>", function() require("dap").continue() end, desc = "Debug: start / continue" },
            { "<F10>", function() require("dap").step_over() end, desc = "Debug: step over" },
            { "<F11>", function() require("dap").step_into() end, desc = "Debug: step into" },
            { "<F12>", function() require("dap").step_out() end, desc = "Debug: step out" },
            { "<leader>b", function() require("dap").toggle_breakpoint() end, desc = "Debug: toggle breakpoint" },
        },
        config = function()
            require("config.nvim-dap")
        end,
    },
    --Debug adapter ui (also loaded by config.nvim-dap)
    { "rcarriga/nvim-dap-ui",
        dependencies = {
            "mfussenegger/nvim-dap",
            "nvim-neotest/nvim-nio",
        },
        keys = {
            { "<leader>ui", function() require("dapui").toggle() end, desc = "Debug: toggle UI" },
        },
        config = function()
            require("lazydev").setup({
                library = {"nvim-dap-ui"},
            })
            require("config.nvim-dap-ui")
        end,
    },

	-- Code snippet engine
	{
		"L3MON4D3/LuaSnip",
		version = "v2.*",
        build = "make install_jsregexp",
	},
	-- Colorscheme
	"tanvirtin/monokai.nvim",
    -- Mypy
    'integralist/vim-mypy',
	-- Better UI
	-- Run `:checkhealth noice` to check for common issues
	{
		"folke/noice.nvim",
		event = "VeryLazy",
		opts = {
			lsp = {
                override = {
                  ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
                  ["vim.lsp.util.stylize_markdown"] = true,
                  ["cmp.entry.get_documentation"] = true,
                },
            }
		},
		dependencies = {
			-- If you lazy-load any plugin below, make sure to add proper `module="..."` entries
			"MunifTanjim/nui.nvim",
			-- OPTIONAL:
			--   `nvim-notify` is only needed, if you want to use the notification view.
			--   If not available, we use `mini` as the fallback
			"rcarriga/nvim-notify",
            },
		
        },


    --CoPilot (disabled). Uncomment the whole spec to re-enable it with its keymaps.
    -- {
    --     "github/copilot.vim",
    --     init = function()
    --         vim.g.copilot_no_tab_map = true
    --     end,
    --     config = function()
    --         vim.keymap.set('i', '<C-J>', 'copilot#Accept("\\<CR>")', { expr = true, replace_keycodes = false })
    --         vim.keymap.set('i', '<C-L>', '<Plug>(copilot-accept-word)')
    --     end,
    -- },
	-- Git integration
	"tpope/vim-fugitive",
	-- Git decorations
    --Debug adapter protocol
    --sqls.nvim
-- PostgreSQL Host Switcher - add this to your lazy.nvim plugin config

	{
		"lewis6991/gitsigns.nvim",
		config = function()
			require("config.gitsigns")
		end,
	},
	-- Autopairs: [], (), "", '', etc
	{
		"windwp/nvim-autopairs",
		event = "InsertEnter",
		config = function()
			require("config.nvim-autopairs")
		end,
	},
	-- Treesitter-integration
	{
		"nvim-treesitter/nvim-treesitter",
		-- Last commit supporting Nvim 0.11 (c82bf96f dropped it). Remove this pin after upgrading to Nvim 0.12+.
		-- Known false positive at this commit: :checkhealth "install dir is not in runtimepath"
		-- (compares ".../site/" with ".../site"; fixed upstream in 4916d659, after the pin).
		commit = "90cd6580e720caedacb91fdd587b747a6e77d61f",
		build = ":TSUpdate",
		config = function()
			require("config.nvim-treesitter")
		end,
	},
	-- Nvim-treesitter text objects
	{
		"nvim-treesitter/nvim-treesitter-textobjects",
		dependencies = "nvim-treesitter/nvim-treesitter",
		config = function()
			require("config.nvim-treesitter-textobjects")
		end,
	},
	-- Show indentation and blankline
	{
		"lukas-reineke/indent-blankline.nvim",
		main = "ibl",
		config = function()
			require("config.indent-blankline")
		end,
	},
	-- Status line
	{
		"nvim-lualine/lualine.nvim",
		dependencies = { "nvim-tree/nvim-web-devicons" },
		config = function()
			require("config.lualine")
		end,
	},
	-- Markdown support
	{ "preservim/vim-markdown", ft = { "markdown" } },
	-- Markdown previewer
	{
		"iamcco/markdown-preview.nvim",
		cmd = { "MarkdownPreviewToggle", "MarkdownPreview", "MarkdownPreviewStop" },
		ft = { "markdown" },
		build = function()
			vim.fn["mkdp#util#install"]()
		end,
	},
	-- Paste image from system clipboard by :PasteImage
	-- As suggested by the official README.md, the pngpaste shoule be ins
	-- Requirements (MacOS): pngpaste (optional, but recommended)
	-- Requirements (Linux): xclip (x11) or wl-clipboard (wayland)
	{
		"HakonHarnes/img-clip.nvim",
		event = "VeryLazy",
		opts = {
			default = {
				dir_path = "assets", -- save dir
				extension = "png",
				file_name = "%Y-%m-%d-%H-%M-%S",
				prompt_for_file_name = false,
			},
		},
		keys = {
			-- suggested keymap
			{ "<leader>p", "<cmd>PasteImage<cr>", desc = "Paste image from system clipboard" },
		},
	},
	-- File explorer
	{
		"nvim-tree/nvim-tree.lua",
		dependencies = {
			"nvim-tree/nvim-web-devicons", -- optional, for file icons
		},
		config = function()
			require("config.nvim-tree")
		end,
	},
	-- Smart motion
	-- Usage: Enter a 2-character search pattern then press a label character to
	--        pick your target.
	--        Initiate the sesarch with `s`(forward) or `S`(backward)
--	{
--		"ggandor/leap.nvim",
--		config = function()
--			-- See `:h leap-custom-mappings` for more details
--			require("leap").create_default_mappings()
--		end,
--	},
	
	-- Better terminal integration
	{
		"akinsho/toggleterm.nvim",
		version = "*",
		config = function()
			require("config.toggleterm")
		end,
	},
	-- Fuzzy finder
	{
		"nvim-telescope/telescope.nvim",
		branch = "0.1.x",
		dependencies = { "nvim-lua/plenary.nvim" },
		config = function()
			require("config.telescope")
		end,
	},
    {
        "christoomey/vim-tmux-navigator",
        cmd = {
        "TmuxNavigateLeft",
        "TmuxNavigateDown",
        "TmuxNavigateUp",
        "TmuxNavigateRight",
        "TmuxNavigatePrevious",
    },
  keys = {
    { "<c-h>", "<cmd><C-U>TmuxNavigateLeft<cr>" },
    { "<c-j>", "<cmd><C-U>TmuxNavigateDown<cr>" },
    { "<c-k>", "<cmd><C-U>TmuxNavigateUp<cr>" },
    { "<c-l>", "<cmd><C-U>TmuxNavigateRight<cr>" },
    { "<c-\\>", "<cmd><C-U>TmuxNavigatePrevious<cr>" },
  },
  };

	-- Improve the performance of big file
	{
		"pteroctopus/faster.nvim",
	},
	{
		"folke/trouble.nvim",
		dependencies = { "nvim-tree/nvim-web-devicons" },
		keys = {
			{
				"<leader>xx",
			"<cmd>Trouble diagnostics toggle<cr>",
				desc = "Diagnostics (Trouble)",
			},
			{
				"<leader>xX",
				"<cmd>Trouble diagnostics toggle filter.buf=0<cr>",
				desc = "Buffer Diagnostics (Trouble)",
			},
			{
				"<leader>cs",
				"<cmd>Trouble symbols toggle focus=false<cr>",
				desc = "Symbols (Trouble)",
			},
			{
				"<leader>cl",
				"<cmd>Trouble lsp toggle focus=false win.position=right<cr>",
				desc = "LSP Definitions / references / ... (Trouble)",
			},
			{
				"<leader>xL",
				"<cmd>Trouble loclist toggle<cr>",
				desc = "Location List (Trouble)",
			},
			{
				"<leader>xQ",
				"<cmd>Trouble qflist toggle<cr>",
				desc = "Quickfix List (Trouble)",
			},
		},
		opts = function()
			require("config.trouble")
		end,
	},
    {
        "OXY2DEV/markview.nvim",
        lazy = false,      -- Recommended
        -- ft = "markdown" -- If you decide to lazy-load anyway
config = function()
			-- Note:
			--     the default search path for `require` is ~/.config/nvim/lua
			--     use a `.` as a path separator
			--     the suffix `.lua` is not needed
			require("config.markview")
		end,
        dependencies = {
            "nvim-treesitter/nvim-treesitter",
            "nvim-tree/nvim-web-devicons"
        },
    },
  {
    "folke/lazydev.nvim",
    ft = "lua", -- only load on lua files
    opts = {
      library = {
        -- See the configuration section for more details
        -- Load luvit types when the `vim.uv` word is found
        { path = "${3rd}/luv/library", words = { "vim%.uv" } },
            },
        },
    },
    -- Claude Code IDE integration (same protocol as the VS Code/JetBrains extensions):
    -- Claude sees the current file/selection, and proposed edits open as diffs
    -- (accept with :w or <leader>aa, reject with :q or <leader>ad).
    {
        "coder/claudecode.nvim",
        version = "*", -- tagged releases only
        opts = {
            terminal = {
                provider = "native", -- Neovim's built-in terminal; no snacks.nvim needed
                split_side = "right",
                split_width_percentage = 0.35,
            },
        },
        -- Command stubs so :ClaudeCode* work before any key is pressed
        cmd = {
            "ClaudeCode",
            "ClaudeCodeFocus",
            "ClaudeCodeSelectModel",
            "ClaudeCodeAdd",
            "ClaudeCodeSend",
            "ClaudeCodeTreeAdd",
            "ClaudeCodeStatus",
            "ClaudeCodeStart",
            "ClaudeCodeStop",
            "ClaudeCodeOpen",
            "ClaudeCodeClose",
            "ClaudeCodeDiffAccept",
            "ClaudeCodeDiffDeny",
            "ClaudeCodeCloseAllDiffs",
        },
        keys = {
            { "<leader>ac", "<cmd>ClaudeCode<cr>", desc = "Toggle Claude" },
            { "<leader>af", "<cmd>ClaudeCodeFocus<cr>", desc = "Focus Claude" },
            { "<leader>ar", "<cmd>ClaudeCode --resume<cr>", desc = "Resume Claude" },
            { "<leader>aC", "<cmd>ClaudeCode --continue<cr>", desc = "Continue Claude" },
            { "<leader>am", "<cmd>ClaudeCodeSelectModel<cr>", desc = "Select Claude model" },
            { "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>", desc = "Add current buffer to Claude" },
            { "<leader>as", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Send selection to Claude" },
            { "<leader>as", "<cmd>ClaudeCodeTreeAdd<cr>", desc = "Add file to Claude", ft = { "NvimTree" } },
            { "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Accept Claude diff" },
            { "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Deny Claude diff" },
        },
    },

    -- PostgreSQL Host Switcher - add this to your lazy.nvim plugin config

{
  "nanotee/sqls.nvim",
  ft = { "sql" }, -- Load only for SQL files
  config = function()
    -- sqls.nvim ships lsp/sqls.lua (Nvim 0.11 vim.lsp.config); its own on_attach
    -- creates the :Sqls* commands, so don't override on_attach here. Keymaps are
    -- added from LspAttach instead.
    vim.api.nvim_create_autocmd("LspAttach", {
      group = vim.api.nvim_create_augroup("UserSqls", { clear = true }),
      callback = function(args)
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        if not client or client.name ~= "sqls" then
          return
        end
        local opts = { noremap = true, silent = true, buffer = args.buf }
        vim.keymap.set('n', '<leader>se', '<cmd>SqlsExecuteQuery<CR>', opts)
        vim.keymap.set('v', '<leader>se', ':SqlsExecuteQuery<CR>', opts) -- ':' passes the visual range
        vim.keymap.set('n', '<leader>sv', '<cmd>SqlsExecuteQueryVertical<CR>', opts)
        vim.keymap.set('n', '<leader>sd', '<cmd>SqlsShowDatabases<CR>', opts)
        vim.keymap.set('n', '<leader>st', '<cmd>SqlsShowTables<CR>', opts)
        vim.keymap.set('n', '<leader>sc', '<cmd>SqlsShowConnections<CR>', opts)
        vim.keymap.set('n', '<leader>ss', '<cmd>SqlsShowSchemas<CR>', opts)
        vim.keymap.set('n', '<leader>sw', '<cmd>SqlsSwitchConnection<CR>', opts)
        vim.keymap.set('n', '<C-M>',  'vip:SqlsExecuteQuery<CR>',opts)
      end,
    })

    vim.lsp.config('sqls', {
      settings = {
        sqls = {
          -- Connection strings (with passwords) live in the gitignored
          -- lua/private/sqls_connections.lua; copy sqls_connections_example.lua to create it.
          connections = (function()
            local ok, conns = pcall(require, "private.sqls_connections")
            if not ok then
              vim.notify("sqls: no lua/private/sqls_connections.lua, no connections configured", vim.log.levels.WARN)
              return {}
            end
            return conns
          end)(),
        },
      },
    })
    vim.lsp.enable('sqls')
  end,
}
}, {
	defaults = {
		-- NVIM_DISABLE=a,b / NVIM_ONLY=a,b to start with fewer plugins (see lua/doctor.lua)
		cond = require("doctor").plugin_cond,
	},
})
