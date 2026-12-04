-- Generate a keymap reference (HTML + PDF) from the live configuration.
--
-- Run from the config root:
--   docs/update-keymaps.sh   (or: nvim --headless -V1 -c "luafile scripts/keymaps.lua")
--
-- -V1 makes Neovim record which file/line defined each Lua mapping.
-- Output: docs/keymaps.html and, if LibreOffice is installed, docs/keymaps.pdf
-- (override the directory with KEYMAPS_OUT=/some/dir).

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local out_dir = vim.env.KEYMAPS_OUT or (root .. "/docs")
local data_dir = vim.fn.stdpath("data")
local runtime_dir = vim.env.VIMRUNTIME

local MODES = { "n", "x", "s", "o", "i", "c", "t" }
local MODE_NAMES = {
	n = "Normal",
	x = "Visual",
	s = "Select",
	o = "Operator-pending",
	i = "Insert",
	c = "Command-line",
	t = "Terminal",
}

local function norm(lhs)
	return vim.fn.keytrans(vim.keycode(lhs))
end

---------------------------------------------------------------------------
-- lazy.nvim `keys` specs: lhs+mode -> { plugin, desc, rhs }
---------------------------------------------------------------------------
local lazy_keys = {}
local ok_lazy, lazy = pcall(require, "lazy")
if ok_lazy then
	for _, p in ipairs(lazy.plugins()) do
		local keys = p.keys
		if type(keys) == "function" then
			keys = {}
		end
		for _, k in ipairs(keys or {}) do
			if type(k) == "string" then
				k = { k }
			end
			if type(k[1]) == "string" then
				local spec_modes = k.mode or "n"
				spec_modes = type(spec_modes) == "table" and spec_modes or { spec_modes }
				local modes = {}
				for _, m in ipairs(spec_modes) do
					if m == "v" then -- "v" covers Visual and Select
						vim.list_extend(modes, { "x", "s" })
					else
						table.insert(modes, m)
					end
				end
				for _, m in ipairs(modes) do
					lazy_keys[m .. " " .. norm(k[1])] = { plugin = p.name, desc = k.desc, rhs = k[2], ft = k.ft }
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- Function name lookup: function -> "module.name"
---------------------------------------------------------------------------
local fn_names = {}
local function index_module(name, mod)
	if type(mod) ~= "table" then
		return
	end
	for k, v in pairs(mod) do
		if type(v) == "function" and not fn_names[v] then
			fn_names[v] = name .. "." .. k
		end
	end
end
index_module("vim.lsp.buf", vim.lsp.buf)
index_module("vim.diagnostic", vim.diagnostic)
for _, m in ipairs({ "dap", "dapui", "telescope.builtin", "gitsigns", "trouble", "nvim-tree.api" }) do
	local ok, mod = pcall(require, m)
	if ok then
		index_module(m, mod)
	end
end

---------------------------------------------------------------------------
-- Describe a mapping
---------------------------------------------------------------------------
local line_cache = {}
local function source_line(path, lnum)
	if not path or not lnum or lnum < 1 then
		return nil
	end
	if not line_cache[path] then
		local ok, lines = pcall(vim.fn.readfile, path)
		line_cache[path] = ok and lines or {}
	end
	return line_cache[path][lnum]
end

local function script_path(sid)
	if not sid or sid <= 0 then
		return nil
	end
	local info = vim.fn.getscriptinfo({ sid = sid })[1]
	local name = info and info.name
	-- Lua defaults built into the nvim binary (e.g. vim/_defaults.lua) report a
	-- path that doesn't exist on disk.
	if name and runtime_dir and not vim.uv.fs_stat(name) then
		local rel = name:match("(vim/.*)$")
		return rel and (runtime_dir .. "/lua/" .. rel) or name
	end
	return name
end

local function short_path(path)
	if not path then
		return "?"
	end
	if vim.startswith(path, root .. "/") then
		return path:sub(#root + 2)
	end
	local plugin = path:match("^" .. vim.pesc(data_dir) .. "/lazy/([^/]+)/")
	if plugin then
		return plugin
	end
	if runtime_dir and vim.startswith(path, runtime_dir) then
		return "$VIMRUNTIME" .. path:sub(#runtime_dir + 1)
	end
	return vim.fn.fnamemodify(path, ":~")
end

-- Returns category, source location, description
local function describe(m, mode)
	local lazy_spec = lazy_keys[mode .. " " .. norm(m.lhs)]
	local path = script_path(m.sid)
	local loc = path and (short_path(path) .. (m.lnum and m.lnum > 0 and (":" .. m.lnum) or "")) or "?"

	local desc = m.desc
	if not desc and m.rhs and m.rhs ~= "" then
		desc = m.rhs
	end
	if not desc and m.callback then
		desc = fn_names[m.callback]
		if not desc then
			local info = debug.getinfo(m.callback, "S")
			local src = info.source:sub(1, 1) == "@" and info.source:sub(2) or nil
			local line = source_line(src, info.linedefined)
			if line then
				-- one-liner: `..., function() dap.continue() end)` -> `dap.continue()`
				desc = line:match("function%s*%(.-%)%s*(.-)%s*end%s*[,)]")
				-- trailing comment: `function() -- fc = find by command` -> that comment
				or line:match("%-%-%s*(.-)%s*$")
				if not desc then
					-- multi-line function: show its body, joined and shortened
					local body = {}
					for l = info.linedefined + 1, info.lastlinedefined - 1 do
						local b = source_line(src, l)
						if b and not b:match("^%s*%-%-") then
							table.insert(body, vim.trim(b))
						end
					end
					desc = table.concat(body, " ")
					if #desc > 80 then
						desc = desc:sub(1, 77) .. "..."
					end
				end
			end
		end
	end

	local category
	if lazy_spec then
		category = "Plugin keys (lazy.nvim spec in lua/plugins.lua)"
		loc = "plugins.lua: " .. lazy_spec.plugin
		if lazy_spec.desc then
			desc = lazy_spec.desc
		elseif type(lazy_spec.rhs) == "string" then
			desc = lazy_spec.rhs
		end
	elseif path and vim.startswith(path, root .. "/") then
		category = "Your config: " .. path:sub(#root + 2)
	elseif path and path:match("^" .. vim.pesc(data_dir) .. "/lazy/") then
		category = "Plugin defaults: " .. short_path(path)
	elseif path and runtime_dir and vim.startswith(path, runtime_dir) then
		category = "Neovim built-in defaults"
	else
		category = "Other"
	end
	return category, loc, desc or ""
end

---------------------------------------------------------------------------
-- Collect
---------------------------------------------------------------------------
local sections = {} -- category -> list of rows
local order = {}
local function add(category, row)
	if not sections[category] then
		sections[category] = {}
		table.insert(order, category)
	end
	-- merge identical mappings defined for several modes
	for _, r in ipairs(sections[category]) do
		if r.lhs == row.lhs and r.desc == row.desc and r.loc == row.loc then
			if not vim.tbl_contains(r.modes, row.modes[1]) then
				table.insert(r.modes, row.modes[1])
			end
			return
		end
	end
	table.insert(sections[category], row)
end

-- only_config: keep only mappings defined in this config (used for buffer-local
-- maps, where ftplugins and Neovim's LSP defaults would otherwise add noise).
local function collect(maps, mode, category_override, only_config)
	for _, m in ipairs(maps) do
		if not m.lhs:match("^<Plug>") and not m.lhs:match("^<SNR>") then
			local category, loc, desc = describe(m, mode)
			if not only_config or category:match("^Your config") then
				add(category_override or category, { lhs = m.lhs, modes = { mode }, desc = desc, loc = loc })
			end
		end
	end
end

for _, mode in ipairs(MODES) do
	collect(vim.api.nvim_get_keymap(mode), mode)
end

-- Buffer-local mappings that only exist in certain buffers
local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")

local function buffer_maps(file, lines, wait_for, category)
	local path = tmp .. "/" .. file
	vim.fn.writefile(lines, path)
	vim.cmd.edit(path)
	local buf = vim.api.nvim_get_current_buf()
	if wait_for then
		vim.wait(15000, function()
			return #vim.lsp.get_clients({ bufnr = buf, name = wait_for }) > 0
		end, 100)
		vim.wait(500)
	end
	for _, mode in ipairs(MODES) do
		collect(vim.api.nvim_buf_get_keymap(buf, mode), mode, category, true)
	end
	vim.cmd("silent! bwipeout!")
end

buffer_maps("example.py", { "x = 1" }, "pylsp", "LSP buffers (lua/lsp.lua, any file with a language server)")
buffer_maps("example.sql", { "select 1;" }, nil, "SQL buffers (dadbod, lua/config/dadbod.lua)")

-- nvim-tree window
if pcall(vim.cmd, "NvimTreeOpen " .. vim.fn.fnameescape(tmp)) then
	vim.wait(500)
	local buf = vim.api.nvim_get_current_buf()
	if vim.bo[buf].filetype == "NvimTree" then
		for _, mode in ipairs(MODES) do
			collect(vim.api.nvim_buf_get_keymap(buf, mode), mode, "NvimTree window (lua/config/nvim-tree.lua)")
		end
	end
	pcall(vim.cmd, "NvimTreeClose")
end

-- Override detection: lazy keys / config maps that replaced one from keymaps.lua
local overridden = {}
do
	local lines = vim.fn.readfile(root .. "/lua/keymaps.lua")
	for i, line in ipairs(lines) do
		local mode, lhs = line:match('^%s*vim%.keymap%.set%(%s*["\']([nvixoct])["\']%s*,%s*["\'](.-)["\']%s*,')
		if mode and not line:match("^%s*%-%-") then
			local modes = mode == "v" and { "x", "s" } or { mode }
			local m = vim.fn.maparg(lhs, modes[1], false, true)
			local path = script_path(m.sid)
			if m.lhs and path and not path:match("keymaps%.lua$") then
				local _, loc = describe(m, modes[1])
				overridden[norm(lhs)] = ("keymaps.lua:%d is overridden by %s"):format(i, loc)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Render HTML
---------------------------------------------------------------------------
local function esc(s)
	return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function category_rank(c)
	if c:match("^Your config") then
		return 1
	elseif c:match("^LSP buffers") or c:match("^SQL buffers") then
		return 2
	elseif c:match("^Plugin keys") then
		return 3
	elseif c:match("^NvimTree") then
		return 5
	elseif c:match("^Plugin defaults") then
		return 4
	elseif c:match("^Neovim") then
		return 7
	end
	return 6
end
table.sort(order, function(a, b)
	local ra, rb = category_rank(a), category_rank(b)
	if ra ~= rb then
		return ra < rb
	end
	return a < b
end)

local leader = vim.g.mapleader or "\\"
local html = {
	"<!DOCTYPE html><html><head><meta charset='utf-8'><title>Neovim keymaps</title>",
	"<style>",
	"body{font-family:'DejaVu Sans',sans-serif;font-size:8.5pt;margin:0}",
	"h1{font-size:16pt;margin:0 0 4pt 0}",
	"h1,h2{font-family:'DejaVu Sans',sans-serif}",
	"td,th{font-size:8.5pt}",
	"h2{font-size:11pt;margin:12pt 0 3pt 0;border-bottom:1px solid #888}",
	"p.meta{color:#444;margin:0 0 6pt 0}",
	"table{border-collapse:collapse;width:100%}",
	"th{background:#ddd;text-align:left;padding:2pt 4pt}",
	"td{border-bottom:1px solid #ccc;padding:2pt 4pt;vertical-align:top}",
	"td.k{font-family:'DejaVu Sans Mono',monospace;white-space:nowrap;width:18%}",
	"td.m{width:8%;white-space:nowrap}",
	"td.s{color:#555;width:24%}",
	"code{font-family:'DejaVu Sans Mono',monospace}",
	".warn{color:#a00}",
	"</style></head><body>",
	"<h1>Neovim keymaps</h1>",
	("<p class='meta'>Generated %s from %s &middot; Neovim %s &middot; leader = <code>%s</code>%s</p>"):format(
		os.date("%Y-%m-%d"),
		esc(vim.fn.fnamemodify(root, ":~")),
		esc(tostring(vim.version())),
		esc(leader == " " and "Space" or leader),
		vim.g.maplocalleader and (" &middot; localleader = <code>" .. esc(vim.g.maplocalleader) .. "</code>") or ""
	),
	"<p class='meta'>Modes: n Normal &middot; v Visual+Select &middot; x Visual &middot; s Select &middot; o Operator-pending &middot; i Insert &middot; c Command-line &middot; t Terminal</p>",
}

-- Readable key notation: literal space -> <Space>, <lt> -> <, leader -> <leader>
local function display_lhs(lhs)
	local k = vim.fn.keytrans(vim.keycode(lhs)):gsub("<lt>", "<"):gsub("<NL>", "<C-J>")
	local l = vim.fn.keytrans(leader)
	if vim.startswith(k, l) and #k > #l then
		k = "<leader>" .. k:sub(#l + 1)
	end
	return k
end

-- "x s" -> "v" (Visual + Select, what `vim.keymap.set("v", ...)` creates)
local function mode_label(modes)
	local set = {}
	for _, m in ipairs(modes) do
		set[m] = true
	end
	local out = {}
	for _, m in ipairs(MODES) do
		if set[m] then
			if m == "x" and set.s then
				table.insert(out, "v")
			elseif not (m == "s" and set.x) then
				table.insert(out, m)
			end
		end
	end
	return table.concat(out, " ")
end

local total = 0
for _, category in ipairs(order) do
	local rows = sections[category]
	table.sort(rows, function(a, b)
		return a.lhs:lower() < b.lhs:lower()
	end)
	table.insert(html, ("<h2>%s (%d)</h2>"):format(esc(category), #rows))
	-- LibreOffice's HTML import honours attributes better than CSS widths
	table.insert(
		html,
		"<table width='100%' cellpadding='3' cellspacing='0'>"
			.. "<col width='17%'><col width='7%'><col width='48%'><col width='28%'>"
			.. "<tr><th>Keys</th><th>Mode</th><th>Action</th><th>Defined in</th></tr>"
	)
	for _, r in ipairs(rows) do
		total = total + 1
		local desc = esc((r.desc:gsub("<lt>", "<")))
		local ov = overridden[norm(r.lhs)]
		if ov and category:match("keymaps%.lua") == nil and category:match("^Plugin keys") then
			desc = desc .. ("<br><span class='warn'>replaces %s</span>"):format(esc(ov:match("^(keymaps%.lua:%d+)")))
		end
		table.insert(
			html,
			("<tr><td class='k'>%s</td><td class='m'>%s</td><td>%s</td><td class='s'>%s</td></tr>"):format(
				esc(display_lhs(r.lhs)),
				mode_label(r.modes),
				desc,
				esc(r.loc)
			)
		)
	end
	table.insert(html, "</table>")
end
table.insert(html, "</body></html>")

vim.fn.mkdir(out_dir, "p")
local html_path = out_dir .. "/keymaps.html"
vim.fn.writefile(vim.split(table.concat(html, "\n"), "\n"), html_path)
io.stdout:write(("%d mappings in %d sections -> %s\n"):format(total, #order, html_path))

if vim.fn.executable("libreoffice") == 1 then
	local r = vim.system({
		"libreoffice",
		"--headless",
		"--convert-to",
		"pdf:writer_web_pdf_Export",
		"--outdir",
		out_dir,
		html_path,
	}, { text = true }):wait(120000)
	if r.code == 0 then
		io.stdout:write("PDF -> " .. out_dir .. "/keymaps.pdf\n")
	else
		io.stdout:write("PDF conversion failed: " .. (r.stderr or "") .. "\n")
	end
else
	io.stdout:write("libreoffice not found; open the HTML in a browser and print to PDF\n")
end

vim.fn.delete(tmp, "rf")
vim.cmd("qall!")
