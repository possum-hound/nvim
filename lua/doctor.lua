-- Config/plugin debugging helpers.
--
--   :Doctor           report in a scratch buffer (current buffer's LSP/treesitter/DAP)
--   :Doctor health    ... plus a :checkhealth summary (slower)
--   :DoctorLog        open the Neovim, LSP and DAP log files
--
-- From a shell (prints to stdout):
--   nvim --headless -c "Doctor" -c "qa!"
--   nvim --headless some/file.py -c "Doctor health" -c "qa!"
--
-- Find the plugin behind a problem by starting with fewer plugins
-- (names as in :Lazy, e.g. trouble.nvim; handled in lua/plugins.lua):
--   NVIM_DISABLE=trouble.nvim,markview.nvim nvim     all but these
--   NVIM_ONLY=nvim-tree.lua nvim                     only these (+ dependencies)
--   nvim --clean                                     no config at all

local M = {}

---------------------------------------------------------------------------
-- Plugin filtering for lazy.nvim (`defaults.cond` in lua/plugins.lua)
---------------------------------------------------------------------------
local function env_list(name)
	local v = vim.env[name]
	if not v or v == "" then
		return nil
	end
	local set = {}
	for item in v:gmatch("[^,%s]+") do
		set[item] = true
	end
	return set
end

M.disabled = env_list("NVIM_DISABLE")
M.only = env_list("NVIM_ONLY")

-- Plugins this config uses outside any plugin spec (lua/lsp.lua requires mason
-- and mason-lspconfig, lua/colorscheme.lua the colorscheme, the nvim-dap-ui
-- config calls lazydev). NVIM_ONLY always keeps them so startup doesn't fail;
-- NVIM_DISABLE them explicitly if you need to rule them out too.
M.core = {
	["mason.nvim"] = true,
	["mason-lspconfig.nvim"] = true,
	["nvim-lspconfig"] = true,
	["monokai.nvim"] = true,
	["lazydev.nvim"] = true,
}

-- NVIM_ONLY plugins + core plugins + all their (transitive) dependencies.
-- Computed on first use, while lazy.nvim resolves its spec.
local keep
local function keep_set()
	if keep then
		return keep
	end
	keep = {}
	local cfg = package.loaded["lazy.core.config"]
	local spec = cfg and cfg.spec
	local plugins = spec and spec.meta and spec.meta.plugins or {}
	local stack = vim.list_extend(vim.tbl_keys(M.only), vim.tbl_keys(M.core))
	while #stack > 0 do
		local name = table.remove(stack)
		if not keep[name] then
			keep[name] = true
			local p = plugins[name]
			for _, dep in ipairs(p and p.dependencies or {}) do
				table.insert(stack, dep)
			end
		end
	end
	return keep
end

--- lazy.nvim `cond`: false for plugins excluded by NVIM_DISABLE / NVIM_ONLY.
function M.plugin_cond(plugin)
	if plugin.name == "lazy.nvim" then
		return true
	end
	if M.disabled and M.disabled[plugin.name] then
		return false
	end
	if M.only then
		return keep_set()[plugin.name] == true
	end
	return true
end

---------------------------------------------------------------------------
-- Report helpers
---------------------------------------------------------------------------
local OK, WARN, ERR, INFO = "OK", "WARN", "ERROR", "-"

local Report = {}
Report.__index = Report

local function new_report()
	return setmetatable({ lines = {}, counts = { [OK] = 0, [WARN] = 0, [ERR] = 0 } }, Report)
end

function Report:section(title)
	table.insert(self.lines, "")
	table.insert(self.lines, "## " .. title)
end

function Report:item(status, text)
	if self.counts[status] then
		self.counts[status] = self.counts[status] + 1
	end
	table.insert(self.lines, ("  %-5s %s"):format(status, text))
end

function Report:text(text)
	table.insert(self.lines, "        " .. text)
end

local function exe_status(cmd)
	if type(cmd) == "table" then
		cmd = cmd[1]
	end
	if type(cmd) ~= "string" then
		return INFO, "(cmd is a Lua function, not checked)"
	end
	local path = vim.fn.exepath(vim.fn.expand(cmd))
	if path == "" then
		return ERR, cmd .. " (not found)"
	end
	return OK, path
end

local function config_root()
	return vim.fn.stdpath("config")
end

local function rel(path)
	local root = config_root()
	if path and vim.startswith(path, root .. "/") then
		return path:sub(#root + 2)
	end
	return path and vim.fn.fnamemodify(path, ":~") or "?"
end

---------------------------------------------------------------------------
-- Sections
---------------------------------------------------------------------------
local function environment(r)
	r:section("Environment")
	local v = vim.version()
	r:item(INFO, ("Neovim %d.%d.%d%s"):format(v.major, v.minor, v.patch, v.prerelease and "-dev" or ""))
	r:item(INFO, "OS: " .. vim.uv.os_uname().sysname .. " " .. vim.uv.os_uname().release)
	r:item(INFO, "config: " .. config_root())
	r:item(INFO, "VIMRUNTIME: " .. vim.env.VIMRUNTIME)
	local leader = vim.g.mapleader
	r:item(INFO, "leader: " .. (leader == nil and "\\ (default)" or leader == " " and "<Space>" or leader))
	if M.disabled or M.only then
		r:item(WARN, ("plugin filter active: NVIM_DISABLE=%s NVIM_ONLY=%s"):format(vim.env.NVIM_DISABLE or "", vim.env.NVIM_ONLY or ""))
	end
end

local function plugins(r)
	r:section("Plugins (lazy.nvim)")
	local ok, lazy = pcall(require, "lazy")
	if not ok then
		r:item(ERR, "lazy.nvim not loaded")
		return
	end
	local stats = lazy.stats()
	r:item(INFO, ("%d plugins, %d loaded"):format(stats.count, stats.loaded))
	if stats.startuptime and stats.startuptime > 0 then
		r:item(INFO, ("startup: %.1f ms (lazy.nvim's measurement up to UIEnter)"):format(stats.startuptime))
	end

	local Plugin = require("lazy.core.plugin")
	local timed = {}
	local problems = 0
	for _, p in ipairs(lazy.plugins()) do
		local s = p._ or {}
		if not s.installed and s.cond ~= false then
			r:item(ERR, p.name .. ": not installed (run :Lazy install)")
			problems = problems + 1
		end
		if Plugin.has_errors(p) then
			r:item(ERR, p.name .. ": last install/update/build task failed (see :Lazy)")
			problems = problems + 1
		end
		if s.cond == false then
			r:item(INFO, p.name .. ": disabled by cond")
		end
		if s.loaded and s.loaded.time then
			table.insert(timed, { name = p.name, ms = s.loaded.time / 1e6, by = s.loaded.start or s.loaded.event or s.loaded.ft or s.loaded.cmd or s.loaded.keys or "?" })
		end
		if p.commit or (p.version and p.version ~= false) or p.branch then
			r:item(INFO, ("%s pinned: %s"):format(p.name, p.commit and ("commit " .. p.commit:sub(1, 8)) or p.version and ("version " .. tostring(p.version)) or ("branch " .. p.branch)))
		end
	end
	if problems == 0 then
		r:item(OK, "all plugins installed, no failed tasks")
	end
	table.sort(timed, function(a, b)
		return a.ms > b.ms
	end)
	r:item(INFO, "slowest plugin loads (including their config):")
	for i = 1, math.min(8, #timed) do
		r:text(("%7.1f ms  %-32s loaded by %s"):format(timed[i].ms, timed[i].name, tostring(timed[i].by)))
	end
end

local function recent_errors(r)
	r:section("Errors")
	local msgs = vim.split(vim.api.nvim_exec2("messages", { output = true }).output, "\n")
	local found = 0
	for _, line in ipairs(msgs) do
		if line:match("^E%d+:") or line:match("[Ee]rror") or line:match("stack traceback") then
			found = found + 1
			if found <= 15 then
				r:item(ERR, ":messages: " .. line:sub(1, 160))
			end
		end
	end
	if found > 15 then
		r:text(("... %d more in :messages"):format(found - 15))
	elseif found == 0 then
		r:item(OK, "no errors in :messages")
	end

	-- ERROR lines from today's log entries
	local today = os.date("%Y-%m-%d")
	local logs = {
		{ "LSP", vim.lsp.log.get_filename() },
		{ "DAP", vim.fn.stdpath("log") .. "/dap.log" },
		{ "Neovim", vim.fn.stdpath("log") .. "/log" },
	}
	for _, l in ipairs(logs) do
		local name, path = l[1], l[2]
		if vim.uv.fs_stat(path) then
			local count, stderr, last = 0, 0, nil
			-- read only the tail of big logs
			local fd = io.open(path, "r")
			if fd then
				local size = fd:seek("end")
				fd:seek("set", math.max(0, size - 2 * 1024 * 1024))
				for line in fd:lines() do
					if line:match("^%[ERROR%]") and line:find(today, 1, true) then
						-- servers' stderr output is logged as ERROR but is usually just chatter
						if line:find('"stderr"', 1, true) then
							stderr = stderr + 1
						else
							count = count + 1
							last = line
						end
					end
				end
				fd:close()
			end
			local chatter = stderr > 0 and (" (+%d server stderr lines)"):format(stderr) or ""
			if count > 0 then
				r:item(WARN, ("%s log: %d ERROR entries today%s (%s)"):format(name, count, chatter, vim.fn.fnamemodify(path, ":~")))
				r:text("last: " .. last:sub(1, 200))
			else
				r:item(OK, ("%s log: no ERROR entries today%s"):format(name, chatter))
			end
		end
	end
end

local function lsp(r, buf)
	r:section("LSP")
	local configs = {}
	for name in pairs(vim.lsp._enabled_configs or {}) do
		table.insert(configs, name)
	end
	table.sort(configs)
	for _, name in ipairs(configs) do
		local cfg = vim.lsp.config[name]
		local cmd = cfg and cfg.cmd
		local status, where = exe_status(cmd)
		-- a missing server is only a warning: enabled configs need not all be installed
		r:item(status == ERR and WARN or status, ("%s: %s"):format(name, where))
	end
	if #configs == 0 then
		r:item(INFO, "no servers enabled with vim.lsp.enable()")
	end
	local clients = vim.lsp.get_clients({ bufnr = buf })
	local ft = vim.bo[buf].filetype
	if #clients == 0 then
		r:item(ft ~= "" and WARN or INFO, ("no client attached to the current buffer (filetype %q)"):format(ft))
	end
	for _, c in ipairs(clients) do
		r:item(OK, ("attached: %s (id %d, root %s)"):format(c.name, c.id, c.root_dir and vim.fn.fnamemodify(c.root_dir, ":~") or "none"))
	end
end

local function treesitter(r, buf)
	r:section("Treesitter")
	local ft = vim.bo[buf].filetype
	if ft == "" then
		r:item(INFO, "current buffer has no filetype")
	else
		local lang = vim.treesitter.language.get_lang(ft) or ft
		local has_parser = vim.treesitter.language.add(lang)
		r:item(has_parser and OK or WARN, ("parser for %s (%s): %s"):format(ft, lang, has_parser and "available" or "missing"))
		local active = vim.treesitter.highlighter.active[buf] ~= nil
		r:item(INFO, "treesitter highlighting: " .. (active and "on" or "off (regex syntax)"))
	end
	local ok, ts = pcall(require, "nvim-treesitter")
	if ok and ts.get_installed then
		r:item(INFO, ("%d parsers installed by nvim-treesitter"):format(#ts.get_installed()))
	end
end

local function dap(r, buf)
	r:section("DAP")
	local ok, d = pcall(require, "dap")
	if not ok then
		r:item(INFO, "nvim-dap not loaded")
		return
	end
	local names = vim.tbl_keys(d.adapters)
	table.sort(names)
	for _, name in ipairs(names) do
		local a = d.adapters[name]
		if type(a) == "function" then
			r:item(INFO, name .. ": (function adapter)")
		else
			local cmd = a.command or (a.executable and a.executable.command)
			local status, where = exe_status(cmd)
			r:item(status, ("%s (%s): %s"):format(name, a.type, where))
		end
	end
	local ft = vim.bo[buf].filetype
	local confs = d.configurations[ft]
	if ft ~= "" then
		if confs and #confs > 0 then
			for _, c in ipairs(confs) do
				local has = d.adapters[c.type] ~= nil
				r:item(has and OK or ERR, ("%s config %q -> adapter %q%s"):format(ft, c.name, c.type, has and "" or " (missing!)"))
			end
		else
			r:item(INFO, ("no debug configuration for filetype %q"):format(ft))
		end
	end
	if d.session() then
		r:item(INFO, "a debug session is running")
	end
end

-- Which lazy.nvim plugin spec declares this key?
local function lazy_key_owner(lhs, mode)
	local ok, lazy = pcall(require, "lazy")
	if not ok then
		return nil
	end
	local want = vim.fn.keytrans(vim.keycode(lhs))
	for _, p in ipairs(lazy.plugins()) do
		for _, k in ipairs(type(p.keys) == "table" and p.keys or {}) do
			local klhs = type(k) == "table" and k[1] or k
			local kmode = type(k) == "table" and k.mode or "n"
			kmode = type(kmode) == "table" and kmode or { kmode }
			if type(klhs) == "string" and vim.fn.keytrans(vim.keycode(klhs)) == want and vim.tbl_contains(kmode, mode) then
				return p.name
			end
		end
	end
end

-- vim.keymap.set calls in this config whose global mapping is now owned by
-- something else (buffer-local maps are skipped: they only exist in some buffers)
local function keymaps(r)
	r:section("Keymaps")
	local root = config_root()
	local files = vim.fs.find(function(name)
		return name:match("%.lua$")
	end, { path = root .. "/lua", type = "file", limit = math.huge })
	local overridden = 0
	for _, file in ipairs(files) do
		local ok, lines = pcall(vim.fn.readfile, file)
		for i, line in ipairs(ok and lines or {}) do
			-- only top-level calls: indented ones sit inside on_attach/LspAttach
			-- functions and create buffer-local maps that exist only in some buffers
			local mode, q, lhs = line:match('^vim%.keymap%.set%(%s*["\']([nvixoct])["\']%s*,%s*(["\'])(.-)%2%s*,')
			if mode then
				-- evaluate the Lua string literal ("<leader>\'" -> "<leader>'")
				local f = load("return " .. q .. lhs .. q)
				lhs = f and f() or lhs
				local m = vim.fn.maparg(lhs, mode == "v" and "x" or mode, false, true)
				if m.lhs and m.buffer == 0 and m.sid and m.sid > 0 then
					local info = vim.fn.getscriptinfo({ sid = m.sid })[1]
					local owner = info and info.name
					-- with -V1 Neovim records the defining file; otherwise every
					-- Lua mapping is attributed to init.lua and can't be compared
					if owner and owner ~= file and not owner:match("init%.lua$") then
						overridden = overridden + 1
						local by = rel(owner) .. ":" .. (m.lnum or 0)
						if owner:match("lazy/core/handler/keys%.lua$") then
							by = "the `keys` spec of " .. (lazy_key_owner(m.lhs, mode) or "a plugin") .. " (lua/plugins.lua)"
						end
						r:item(WARN, ("%s %s from %s:%d is overridden by %s"):format(mode, lhs, rel(file), i, by))
					end
				end
			end
		end
	end
	if vim.o.verbose == 0 then
		r:item(INFO, "start with `nvim -V1` to detect overridden keymaps (records which file set each mapping)")
	elseif overridden == 0 then
		r:item(OK, "no overridden keymaps")
	end
	r:item(INFO, "full list: nvim --headless -V1 -c 'luafile scripts/keymaps.lua'  (docs/keymaps.pdf)")
end

-- lua/config/*.lua modules that nothing has required (yet)
local function config_files(r)
	r:section("Config files")
	local root = config_root()
	local unused = 0
	for _, file in ipairs(vim.fn.glob(root .. "/lua/config/*.lua", false, true)) do
		local mod = "config." .. vim.fn.fnamemodify(file, ":t:r")
		if not package.loaded[mod] then
			unused = unused + 1
			local referenced = false
			for _, f in ipairs(vim.fn.glob(root .. "/lua/**/*.lua", false, true)) do
				local ok, text = pcall(vim.fn.readfile, f)
				if ok and table.concat(text, "\n"):find(mod, 1, true) and f ~= file then
					referenced = true
					break
				end
			end
			if referenced then
				r:item(INFO, ("%s not loaded yet (its plugin is lazy-loaded)"):format(rel(file)))
			else
				r:item(WARN, ("%s is never required by the config"):format(rel(file)))
			end
		end
	end
	if unused == 0 then
		r:item(OK, "all lua/config/*.lua files are loaded")
	end
end

-- Is nvim-treesitter's install dir in 'runtimepath' (ignoring a trailing slash)?
local function ts_dir_in_rtp()
	local ok, cfg = pcall(require, "nvim-treesitter.config")
	if not ok or not cfg.get_install_dir then
		return false
	end
	local dir = vim.fs.normalize(cfg.get_install_dir(""))
	return vim.list_contains(vim.tbl_map(vim.fs.normalize, vim.api.nvim_list_runtime_paths()), dir)
end

local function health(r)
	r:section("checkhealth summary")
	local before = vim.api.nvim_get_current_tabpage()
	vim.cmd("silent checkhealth")
	local hbuf = vim.api.nvim_get_current_buf()
	-- checkhealth fills its buffer asynchronously in recent versions
	vim.wait(20000, function()
		local lines = vim.api.nvim_buf_get_lines(hbuf, 0, -1, false)
		return lines[#lines] ~= nil and not table.concat(lines, "\n"):match("Running healthchecks")
	end, 200)
	local current, per = nil, {}
	local order = {}
	for _, line in ipairs(vim.api.nvim_buf_get_lines(hbuf, 0, -1, false)) do
		local mod = line:match("^([%w_%.%-]+):%s")
		if mod then
			current = mod
			if not per[mod] then
				per[mod] = { e = {}, w = 0 }
				table.insert(order, mod)
			end
		elseif current then
			if line:match("ERROR") then
				local msg = vim.trim(line:gsub("^%s*%-%s*", ""))
				if current == "nvim-treesitter" and msg:match("is not in runtimepath") and ts_dir_in_rtp() then
					-- pinned nvim-treesitter compares ".../site/" with ".../site" (fixed upstream)
					per[current].known = (per[current].known or 0) + 1
				else
					table.insert(per[current].e, msg)
				end
			elseif line:match("WARNING") then
				per[current].w = per[current].w + 1
			end
		end
	end
	for _, mod in ipairs(order) do
		local p = per[mod]
		if p.known then
			r:item(INFO, ("%s: %d known false positive(s) ignored (install dir is in runtimepath)"):format(mod, p.known))
		end
		if #p.e > 0 then
			r:item(ERR, ("%s: %d error(s), %d warning(s)"):format(mod, #p.e, p.w))
			for i = 1, math.min(3, #p.e) do
				r:text(p.e[i]:sub(1, 160))
			end
		elseif p.w > 0 then
			r:item(WARN, ("%s: %d warning(s)"):format(mod, p.w))
		end
	end
	if #order == 0 then
		r:item(WARN, "could not read :checkhealth output")
	end
	vim.cmd("silent! tabclose")
	if vim.api.nvim_tabpage_is_valid(before) then
		vim.api.nvim_set_current_tabpage(before)
	end
end

---------------------------------------------------------------------------
-- Entry points
---------------------------------------------------------------------------
---@param opts? { health?: boolean }
function M.report(opts)
	opts = opts or {}
	local buf = vim.api.nvim_get_current_buf()
	local r = new_report()
	table.insert(r.lines, "# Doctor report " .. os.date("%Y-%m-%d %H:%M"))
	local name = vim.api.nvim_buf_get_name(buf)
	table.insert(r.lines, "for buffer: " .. (name ~= "" and vim.fn.fnamemodify(name, ":~") or "[No Name]"))

	for _, fn in ipairs({ environment, plugins, recent_errors, lsp, treesitter, dap }) do
		local ok, err = pcall(fn, r, buf)
		if not ok then
			r:item(ERR, "doctor section failed: " .. tostring(err))
		end
	end
	pcall(keymaps, r)
	pcall(config_files, r)
	if opts.health then
		local ok, err = pcall(health, r)
		if not ok then
			r:item(ERR, "checkhealth summary failed: " .. tostring(err))
		end
	end

	table.insert(r.lines, "")
	table.insert(r.lines, ("Summary: %d OK, %d warnings, %d errors"):format(r.counts[OK], r.counts[WARN], r.counts[ERR]))
	table.insert(r.lines, "Isolate a plugin: NVIM_DISABLE=name1,name2 nvim  |  NVIM_ONLY=name nvim  |  nvim --clean")
	return r.lines
end

function M.run(args)
	local lines = M.report({ health = args == "health" })
	if #vim.api.nvim_list_uis() == 0 then
		io.stdout:write(table.concat(lines, "\n") .. "\n")
		return
	end
	vim.cmd("tabnew")
	local buf = vim.api.nvim_get_current_buf()
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].bufhidden = "wipe"
	vim.api.nvim_buf_set_name(buf, "doctor://report")
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].modifiable = false
	vim.bo[buf].filetype = "markdown"
	vim.keymap.set("n", "q", "<cmd>tabclose<cr>", { buffer = buf, desc = "Close doctor report" })
end

function M.open_logs()
	local files = {
		vim.lsp.log.get_filename(),
		vim.fn.stdpath("log") .. "/dap.log",
		vim.fn.stdpath("log") .. "/log",
		vim.fn.stdpath("log") .. "/mason.log",
	}
	vim.cmd("tabnew")
	local first = true
	for _, f in ipairs(files) do
		if vim.uv.fs_stat(f) then
			vim.cmd((first and "edit " or "split ") .. vim.fn.fnameescape(f))
			vim.cmd("normal! G")
			first = false
		end
	end
end

function M.setup()
	vim.api.nvim_create_user_command("Doctor", function(o)
		M.run(o.args)
	end, {
		nargs = "?",
		complete = function()
			return { "health" }
		end,
		desc = "Report on config/plugin health",
	})
	vim.api.nvim_create_user_command("DoctorLog", M.open_logs, { desc = "Open Neovim/LSP/DAP log files" })
end

return M
