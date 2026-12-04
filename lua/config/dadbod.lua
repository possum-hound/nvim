-- SQL with vim-dadbod (queries), vim-dadbod-ui (browser) and
-- vim-dadbod-completion (tables/columns in nvim-cmp). Loaded from lua/plugins.lua.
--
-- Connections (with passwords) live in the gitignored lua/private/db_connections.lua;
-- copy db_connections_example.lua to create it. The first one is the default;
-- <leader>sw picks another for the current buffer.
--
-- Keymaps in SQL buffers (same keys as the old sqls.nvim setup):
--   <leader>se  run the buffer (normal) or the selection (visual); results below
--   <leader>sv  run the buffer, results in a vertical split
--   <C-M>       run the paragraph under the cursor (<C-M> is also <CR>)
--   <leader>sd  list databases       <leader>st  list tables
--   <leader>ss  list schemas         <leader>sc  connections browser (DBUI)
--   <leader>sw  switch this buffer's connection, then a database on that server
local M = {}

local function load_connections()
	local ok, conns = pcall(require, "private.db_connections")
	if not ok then
		vim.notify(
			"dadbod: no lua/private/db_connections.lua, no connections configured\n"
				.. "copy lua/private/db_connections_example.lua to create it",
			vim.log.levels.WARN
		)
		return {}
	end
	return conns
end

-- The connection the buffer runs against: the same lookup dadbod does.
local function current_url()
	for _, scope in ipairs({ vim.w, vim.t, vim.b, vim.g }) do
		if scope.db and scope.db ~= "" then
			return scope.db
		end
	end
	return vim.env.DATABASE_URL
end

local function scheme(url)
	return url and url:match("^([%w+.-]+):") or nil
end

-- Per-database queries for listing databases, tables and schemas.
local LIST = {
	postgresql = {
		databases = [[\l]],
		-- every schema's tables, but not the system catalogs (\dt shows only search_path)
		tables = "select table_schema as schema, table_name as table, table_type as type"
			.. " from information_schema.tables"
			.. " where table_schema not in ('pg_catalog', 'information_schema')"
			.. " order by 1, 2",
		schemas = [[\dn]],
	},
	mysql = { databases = "SHOW DATABASES", tables = "SHOW TABLES", schemas = "SHOW DATABASES" },
	sqlite = { databases = ".databases", tables = ".tables", schemas = ".databases" },
}
LIST.postgres = LIST.postgresql
LIST.mariadb = LIST.mysql
LIST.sqlite3 = LIST.sqlite

local function list(what)
	local url = current_url()
	local queries = LIST[scheme(url) or ""]
	if not queries then
		vim.notify("dadbod: no " .. what .. " query for " .. (url and scheme(url) or "no connection") .. "; opening DBUI")
		vim.cmd("DBUIToggle")
		return
	end
	vim.cmd("DB " .. queries[what])
end

-- Listing the databases on a connection's server: extra CLI flags (on top of
-- dadbod's own command for the URL) for bare one-per-line output, and the query.
local DATABASES = {
	postgresql = {
		args = { "-X", "-A", "-t", "-q" }, -- no ~/.psqlrc, unaligned, tuples only
		query = "select datname from pg_database where datallowconn and not datistemplate order by 1;",
	},
	mysql = { args = { "-N", "-B" }, query = "SHOW DATABASES;" },
}
DATABASES.postgres = DATABASES.postgresql
DATABASES.mariadb = DATABASES.mysql

-- A URL without its database, to tell which server a buffer is on.
local function server(url)
	return url and url:gsub("^([^?]*)/[^/?]*", "%1") or nil
end

local function db_name(url)
	local ok, parsed = pcall(vim.fn["db#url#parse"], url)
	return ok and (parsed.path or ""):gsub("^/", "") or nil
end

-- The connection's URL with its database replaced.
local function with_database(url, name)
	local parsed = vim.fn["db#url#parse"](url)
	parsed.path = "/" .. name
	return vim.fn["db#url#format"](parsed)
end

-- Step 2: pick a database on the chosen connection's server.
local function pick_database(conn)
	local spec = DATABASES[scheme(conn.url) or ""]
	if not spec then -- e.g. sqlite: the file is the database
		vim.b.db = conn.url
		vim.notify("dadbod: " .. conn.name)
		return
	end
	local argv = vim.fn["db#adapter#dispatch"](conn.url, "interactive")
	vim.list_extend(argv, spec.args)
	vim.notify("dadbod: listing databases on " .. conn.name .. "...")
	vim.system(argv, { stdin = spec.query, text = true, timeout = 15000 }, function(res)
		vim.schedule(function()
			local names = vim.split(vim.trim(res.stdout or ""), "\n", { trimempty = true })
			if res.code ~= 0 or #names == 0 then
				local err = (res.stderr or ""):gsub("mysql: %[Warning%][^\n]*\n?", "")
				vim.notify(
					"dadbod: couldn't list databases on " .. conn.name .. ": " .. vim.trim(err),
					vim.log.levels.ERROR
				)
				return
			end
			local url = current_url()
			local current = server(url) == server(conn.url) and db_name(url) or nil
			local default = db_name(conn.url)
			vim.ui.select(names, {
				prompt = "Database on " .. conn.name,
				format_item = function(n)
					local mark = n == current and "* " or "  "
					return mark .. n .. (n == default and "  (connection default)" or "")
				end,
			}, function(name)
				if name then
					vim.b.db = with_database(conn.url, name)
					vim.notify(("dadbod: %s on %s"):format(name, conn.name))
				end
			end)
		end)
	end)
end

-- <leader>sw: step 1, pick a connection (server); then a database on it.
local function switch_connection()
	local conns = vim.g.dbs or {}
	if #conns == 0 then
		vim.notify("dadbod: no connections in lua/private/db_connections.lua", vim.log.levels.WARN)
		return
	end
	local current = current_url()
	vim.ui.select(conns, {
		prompt = "Connection for this buffer",
		format_item = function(c)
			return (server(c.url) == server(current) and "* " or "  ") .. c.name
		end,
	}, function(choice)
		if choice then
			pick_database(choice)
		end
	end)
end

-- Per buffer: keymaps, and the default connection (the first in
-- db_connections.lua) unless the buffer already has one, e.g. a DBUI query buffer.
-- Not g:db: dadbod-ui would list it in the sidebar as an extra connection.
local function setup_buffer(buf)
	local conns = vim.g.dbs or {}
	if conns[1] and (vim.b[buf].db or "") == "" then
		vim.b[buf].db = conns[1].url
	end
	local function map(mode, lhs, rhs, desc)
		vim.keymap.set(mode, lhs, rhs, { buffer = buf, silent = true, desc = desc })
	end
	map("n", "<leader>se", "<cmd>%DB<CR>", "SQL: run buffer")
	map("x", "<leader>se", ":DB<CR>", "SQL: run selection") -- ':' passes the visual range
	map("n", "<leader>sv", "<cmd>vertical %DB<CR>", "SQL: run buffer, vertical results")
	map("n", "<C-M>", "vip:DB<CR>", "SQL: run paragraph")
	map("n", "<leader>sd", function() list("databases") end, "SQL: list databases")
	map("n", "<leader>st", function() list("tables") end, "SQL: list tables")
	map("n", "<leader>ss", function() list("schemas") end, "SQL: list schemas")
	map("n", "<leader>sc", "<cmd>DBUIToggle<CR>", "SQL: connections browser")
	map("n", "<leader>sw", switch_connection, "SQL: switch connection and database")
end

-- Runs from lazy's init (before the plugins load), so g:dbs and the
-- FileType autocmd are in place for the first SQL buffer.
function M.init()
	local conns = load_connections()
	vim.g.dbs = conns -- dadbod-ui's connection list: { { name = , url = }, ... }
	vim.g.db_ui_use_nerd_fonts = 1
	vim.g.db_ui_save_location = vim.fn.stdpath("data") .. "/db_ui"

	local group = vim.api.nvim_create_augroup("UserDadbod", { clear = true })
	vim.api.nvim_create_autocmd("FileType", {
		group = group,
		pattern = { "sql", "mysql", "plsql" },
		callback = function(args)
			setup_buffer(args.buf)
		end,
	})
	-- Results: dadbod-ui's dbout ftplugin folds each result under its header and
	-- opens the fold before psql's output arrives, so the rows show up folded away.
	vim.api.nvim_create_autocmd("FileType", {
		group = group,
		pattern = "dbout",
		callback = function()
			vim.opt_local.foldenable = false
		end,
	})
	-- In case lazy loaded us from a SQL buffer's FileType event.
	if vim.tbl_contains({ "sql", "mysql", "plsql" }, vim.bo.filetype) then
		setup_buffer(vim.api.nvim_get_current_buf())
	end
end

return M
