-- Note: The order matters: require("mason") -> require("mason-lspconfig")
require("mason").setup({
    ui = {
        icons = {
            package_installed = "✓",
            package_pending = "➜",
            package_uninstalled = "✗",
        },
    },
})

require("mason-lspconfig").setup({
    -- A list of servers to automatically install if they're not already installed.
    ensure_installed = { "pylsp", "lua_ls", "bashls" },
})

-- Customized on_attach function.
-- Runs after the language server attaches to the current buffer.
local on_attach = function(client, bufnr)
    -- Enable completion triggered by <c-x><c-o>
    vim.api.nvim_buf_set_option(bufnr, "omnifunc", "v:lua.vim.lsp.omnifunc")

    if client.name == "rust_analyzer" then
        -- WARNING: This feature requires Neovim 0.10 or later.
        vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
    end

    -- See `:help vim.lsp.*` for documentation on any of the below functions
    local bufopts = { noremap = true, silent = true, buffer = bufnr }
    vim.keymap.set("n", "gD", vim.lsp.buf.declaration, bufopts)
    vim.keymap.set("n", "gd", vim.lsp.buf.definition, bufopts)
    vim.keymap.set("n", "K", vim.lsp.buf.hover, bufopts)
    vim.keymap.set("n", "gi", vim.lsp.buf.implementation, bufopts)
    vim.keymap.set("n", "<C-k>", vim.lsp.buf.signature_help, bufopts)
    vim.keymap.set("n", "<space>wa", vim.lsp.buf.add_workspace_folder, bufopts)
    vim.keymap.set("n", "<space>wr", vim.lsp.buf.remove_workspace_folder, bufopts)
    vim.keymap.set("n", "<space>wl", function()
        print(vim.inspect(vim.lsp.buf.list_workspace_folders()))
    end, bufopts)
    vim.keymap.set("n", "<space>D", vim.lsp.buf.type_definition, bufopts)
    vim.keymap.set("n", "<space>rn", vim.lsp.buf.rename, bufopts)
    vim.keymap.set("n", "<space>ca", vim.lsp.buf.code_action, bufopts)
    vim.keymap.set("n", "gr", vim.lsp.buf.references, bufopts)
    vim.keymap.set("n", "<space>f", function()
        vim.lsp.buf.format({
            async = true,
            filter = function(c)
                -- Only use these formatters; avoid formatting conflicts
                return c.name == "null-ls" or c.name == "hls" or c.name == "rust_analyzer"
            end,
        })
    end, bufopts)
end

-- Global diagnostic keymaps
-- See `:help vim.diagnostic.*` for documentation
local opts = { noremap = true, silent = true }
vim.keymap.set("n", "<space>e", vim.diagnostic.open_float, opts)
vim.keymap.set("n", "[d", vim.diagnostic.goto_prev, opts)
vim.keymap.set("n", "]d", vim.diagnostic.goto_next, opts)
vim.keymap.set("n", "<space>q", vim.diagnostic.setloclist, opts)


-- --- NEVIM 0.11+ LSP ACTIVATIONS ---
-- We configure configs statically via vim.lsp.config() 
-- and auto-activate them on demand using vim.lsp.enable().

-- 1. Standard servers with default options + custom keybind attach handler
local simple_servers = {
    "pylsp",
    "gopls",
    "bashls",
    "clangd",
    "ocamllsp",
    "ruby_lsp",
    "hls",
}

for _, server in ipairs(simple_servers) do
    vim.lsp.config(server, {
        on_attach = on_attach,
    })
    vim.lsp.enable(server)
end

-- 2. Customized servers

-- Lua Config
vim.lsp.config("lua_ls", {
    on_attach = on_attach,
    settings = {
        Lua = {
            runtime = {
                -- Most likely LuaJIT in the case of Neovim.
                version = "LuaJIT",
            },
            diagnostics = {
                -- Recognize the `vim` global.
                globals = { "vim" },
            },
            workspace = {
                -- Make the server aware of Neovim runtime files.
                library = vim.api.nvim_get_runtime_file("", true),
            },
            telemetry = {
                enable = false,
            },
        },
    },
})
vim.lsp.enable("lua_ls")

-- Rust Config
vim.lsp.config("rust_analyzer", {
    on_attach = on_attach,
    settings = {
        ["rust-analyzer"] = {
            checkOnSave = true,
            formatOnSave = true,
        },
    },
})
vim.lsp.enable("rust_analyzer")
