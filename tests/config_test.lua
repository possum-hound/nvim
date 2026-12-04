-- Headless smoke tests for the Lua config in ./lua (and ./ftplugin).
--
-- Run from the config root:
--   nvim --headless -c "luafile tests/config_test.lua"
--
-- init.lua is loaded normally first, so these tests exercise the real config
-- (plugins included). Exits 0 when everything passes, 1 otherwise.

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local passed, failed = 0, {}

local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
		io.stdout:write("  ok    " .. name .. "\n")
	else
		table.insert(failed, name)
		io.stdout:write("  FAIL  " .. name .. "\n        " .. tostring(err) .. "\n")
	end
end

local function eq(actual, expected, what)
	if not vim.deep_equal(actual, expected) then
		error(("%s: expected %s, got %s"):format(what, vim.inspect(expected), vim.inspect(actual)), 2)
	end
end

local function lua_files(dir)
	return vim.fs.find(function(name)
		return name:match("%.lua$")
	end, { path = root .. "/" .. dir, type = "file", limit = math.huge })
end

-- Snapshot of dap state as left by init.lua, taken before section 2 re-requires
-- config.nvim-dap (which would otherwise hide a missing plugin spec).
local dap_ok, dap_at_startup = pcall(require, "dap")
local startup_adapters = dap_ok and vim.deepcopy(dap_at_startup.adapters) or {}
local startup_configs = dap_ok and vim.deepcopy(dap_at_startup.configurations) or {}

-- 1. Every Lua file compiles ------------------------------------------------
io.stdout:write("syntax\n")
for _, dir in ipairs({ "lua", "ftplugin" }) do
	for _, file in ipairs(lua_files(dir)) do
		test("compiles: " .. file:sub(#root + 2), function()
			local _, err = loadfile(file)
			assert(not err, err)
		end)
	end
end

-- 2. Every module under lua/ can be required without error -------------------
io.stdout:write("require\n")
for _, file in ipairs(lua_files("lua")) do
	local mod = file:sub(#root + 6, -5):gsub("/", ".") -- strip "<root>/lua/" and ".lua"
	-- lazy.nvim refuses to be re-sourced; init.lua already loaded it.
	if mod == "plugins" then
		test("loaded: plugins (lazy.nvim)", function()
			assert(package.loaded["lazy"], "lazy.nvim was not loaded by init.lua")
		end)
		goto continue
	end
	test("require: " .. mod, function()
		package.loaded[mod] = nil
		local ok, err = pcall(require, mod)
		assert(ok, err)
	end)
	::continue::
end

-- 3. options.lua ---------------------------------------------------------------
io.stdout:write("options\n")
test("tabs are 4 expanded spaces", function()
	eq(vim.o.tabstop, 4, "tabstop")
	eq(vim.o.softtabstop, 4, "softtabstop")
	eq(vim.o.shiftwidth, 4, "shiftwidth")
	eq(vim.o.expandtab, true, "expandtab")
end)
test("ui options", function()
	eq(vim.o.number, true, "number")
	eq(vim.o.relativenumber, true, "relativenumber")
	eq(vim.o.scrolloff, 10, "scrolloff")
	eq(vim.o.termguicolors, true, "termguicolors")
	eq(vim.o.splitbelow, true, "splitbelow")
	eq(vim.o.splitright, true, "splitright")
end)
test("search options", function()
	eq(vim.o.ignorecase, true, "ignorecase")
	eq(vim.o.smartcase, true, "smartcase")
	eq(vim.o.hlsearch, true, "hlsearch")
end)
test("netrw disabled for nvim-tree", function()
	eq(vim.g.loaded_netrw, 1, "loaded_netrw")
	eq(vim.g.loaded_netrwPlugin, 1, "loaded_netrwPlugin")
end)

-- 4. keymaps.lua ---------------------------------------------------------------
io.stdout:write("keymaps\n")
-- maparg keeps the rhs as written, so normalise key notation before comparing.
local function norm(keys)
	return keys and vim.fn.keytrans(vim.keycode(keys))
end
local function map_eq(mode, lhs, expected)
	local actual = vim.fn.maparg(lhs, mode, false, true).rhs
	if norm(actual) ~= norm(expected) then
		error(("%s-mode %s: expected %s, got %s"):format(mode, lhs, vim.inspect(expected), vim.inspect(actual)), 2)
	end
end
test("<C-h/j/k/l> navigate windows via vim-tmux-navigator", function()
	local dirs = { h = "Left", j = "Down", k = "Up", l = "Right" }
	for d, name in pairs(dirs) do
		-- lazy.nvim key stub until the plugin loads; its rhs is a callback
		local m = vim.fn.maparg("<C-" .. d .. ">", "n", false, true)
		assert(m.lhs, "<C-" .. d .. "> not mapped")
		local spec_ok = false
		for _, k in ipairs(require("lazy.core.config").plugins["vim-tmux-navigator"].keys or {}) do
			if type(k) == "table" and k[1]:lower() == "<c-" .. d .. ">" and k[2]:find("TmuxNavigate" .. name, 1, true) then
				spec_ok = true
			end
		end
		assert(spec_ok, "<C-" .. d .. "> is not TmuxNavigate" .. name)
	end
end)
test("no Copilot keymaps while Copilot is disabled", function()
	for _, lhs in ipairs({ "<C-J>", "<C-L>" }) do
		local rhs = vim.fn.maparg(lhs, "i")
		assert(not rhs:lower():find("copilot"), "insert " .. lhs .. " still maps to " .. rhs)
	end
end)
test("H / L jump to line start / end", function()
	map_eq("n", "H", "0")
	map_eq("n", "L", "$")
end)
test("jk exits insert mode", function()
	map_eq("i", "jk", "<Esc>")
end)
test("<leader>e toggles NvimTree", function()
	map_eq("n", "<leader>e", ":NvimTreeToggle<CR>")
end)
test("visual indent keeps selection", function()
	map_eq("v", "<", "<gv")
	map_eq("v", ">", ">gv")
end)

-- 5. colorscheme.lua -----------------------------------------------------------
io.stdout:write("colorscheme\n")
test("monokai_pro is active", function()
	eq(vim.g.colors_name, "monokai_pro", "colors_name")
end)

-- 6. ftplugin/make.lua -----------------------------------------------------------
io.stdout:write("ftplugin\n")
test("Makefiles use real tabs", function()
	vim.cmd("enew")
	vim.bo.filetype = "make"
	eq(vim.bo.expandtab, false, "expandtab")
	eq(vim.bo.tabstop, 4, "tabstop")
	vim.cmd("bwipeout!")
end)

-- 7. nvim-dap ----------------------------------------------------------------------
io.stdout:write("dap\n")
test("every dap configuration has an adapter at startup", function()
	assert(dap_ok, "nvim-dap is not installed")
	for _, ft in ipairs({ "c", "cpp", "rust", "asm", "python", "sh", "perl" }) do
		local configs = startup_configs[ft]
		assert(configs and #configs > 0, "no dap configuration for " .. ft .. " (is config.nvim-dap loaded?)")
		for _, c in ipairs(configs) do
			assert(startup_adapters[c.type], ("%s / %s: missing adapter '%s'"):format(ft, c.name, c.type))
		end
	end
end)
test("codelldb executable exists", function()
	assert(startup_adapters.codelldb, "codelldb adapter not defined")
	local cmd = startup_adapters.codelldb.executable.command
	assert(vim.fn.executable(cmd) == 1, "not executable: " .. cmd)
end)

-- 8. nvim-treesitter ---------------------------------------------------------------
io.stdout:write("treesitter\n")
-- Opens a scratch buffer with the given filetype and reports what got enabled.
local function open_ft(ft)
	vim.cmd("enew")
	vim.bo.buftype = "nofile"
	vim.wo.foldexpr = "0" -- :enew inherits window options from the previous buffer
	vim.bo.filetype = ft
	local buf = vim.api.nvim_get_current_buf()
	local state = {
		highlight = vim.treesitter.highlighter.active[buf] ~= nil,
		foldexpr = vim.wo.foldexpr,
	}
	vim.cmd("bwipeout!")
	return state
end
test("parsers from the config are installed", function()
	local installed = {}
	for _, lang in ipairs(require("nvim-treesitter").get_installed()) do
		installed[lang] = true
	end
	for _, lang in ipairs({ "c", "bash", "lua", "python", "rust", "markdown", "make", "vim" }) do
		assert(installed[lang], "parser not installed: " .. lang)
	end
end)
test("treesitter highlighting starts for lua, python, markdown, sh", function()
	for _, ft in ipairs({ "lua", "python", "markdown", "sh" }) do
		assert(open_ft(ft).highlight, "no treesitter highlighting for " .. ft)
	end
end)
test("c and rust stay on regex syntax highlighting", function()
	for _, ft in ipairs({ "c", "rust" }) do
		assert(not open_ft(ft).highlight, "treesitter highlighting should be off for " .. ft)
	end
end)
test("treesitter folding is set up", function()
	eq(open_ft("python").foldexpr, "v:lua.vim.treesitter.foldexpr()", "foldexpr")
end)

-- 9. nvim-treesitter-textobjects ----------------------------------------------------
io.stdout:write("textobjects\n")
local function with_python(lines, fn)
	vim.cmd("enew")
	vim.bo.buftype = "nofile"
	vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
	vim.bo.filetype = "python"
	vim.treesitter.get_parser(0):parse()
	local ok, err = pcall(fn)
	vim.cmd("bwipeout!")
	assert(ok, err)
end
local py = {
	"def first():", --  1
	"    x = 1", --       2
	"    return x", --    3
	"", --                4
	"", --                5
	"def second():", --   6
	"    if True:", --    7
	"        pass", --    8
}
test("daf deletes the function under the cursor", function()
	with_python(py, function()
		vim.api.nvim_win_set_cursor(0, { 2, 4 })
		vim.cmd("silent normal daf")
		local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
		eq(lines[1], "def second():", "first line after daf")
	end)
end)
test("]m / [m move between functions", function()
	with_python(py, function()
		vim.api.nvim_win_set_cursor(0, { 2, 4 })
		vim.cmd("normal ]m")
		eq(vim.api.nvim_win_get_cursor(0)[1], 6, "line after ]m")
		vim.cmd("normal [m")
		eq(vim.api.nvim_win_get_cursor(0)[1], 1, "line after [m")
	end)
end)
test("normal-mode ]d / [d still jump to diagnostics", function()
	local function desc(lhs)
		local m = vim.fn.maparg(lhs, "n", false, true)
		return m.callback and debug.getinfo(m.callback, "S").short_src or m.rhs
	end
	for _, lhs in ipairs({ "]d", "[d" }) do
		assert(not tostring(desc(lhs)):match("textobjects"), lhs .. " was taken over by textobjects")
	end
	assert(vim.fn.maparg("]d", "o") ~= "", "operator-pending ]d (conditional) not mapped")
end)

-- Summary ----------------------------------------------------------------------
io.stdout:write(("\n%d passed, %d failed\n"):format(passed, #failed))
vim.cmd(#failed == 0 and "qall!" or "cquit! 1")
