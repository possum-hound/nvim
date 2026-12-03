-- Copy to lua/private/sqls_connections.lua (gitignored) and fill in real values.
-- Each entry is passed to sqls as-is: https://github.com/sqls-server/sqls#configuration
return {
	-- PostgreSQL
	{
		driver = "postgresql",
		dataSourceName = "host=localhost port=5432 user=USER password=PASSWORD dbname=postgres sslmode=disable",
	},
	-- MySQL
	{
		driver = "mysql",
		dataSourceName = "USER:PASSWORD@tcp(HOST:3306)/DBNAME",
	},
}
