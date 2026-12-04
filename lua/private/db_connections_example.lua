-- Copy to lua/private/db_connections.lua (gitignored) and fill in real values.
-- The first connection is the default; <leader>sw switches per buffer.
-- URL format: https://github.com/tpope/vim-dadbod#adapters
-- (percent-encode special characters in passwords, e.g. @ -> %40)
return {
	{ name = "postgres@localhost", url = "postgresql://USER:PASSWORD@localhost:5432/postgres?sslmode=disable" },
	{ name = "mysql@HOST", url = "mysql://USER:PASSWORD@HOST:3306/DBNAME" },
	{ name = "sqlite", url = "sqlite:/path/to/file.db" },
}
