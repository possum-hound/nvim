-- End-to-end nvim-dap tests: for every configured language, build a tiny
-- program, set a breakpoint, launch it with the configuration from
-- lua/config/nvim-dap.lua and check the debugger stops on that line.
--
-- Run from the config root (takes ~30s, needs the compilers/adapters):
--   nvim --headless -c "luafile tests/dap_test.lua"
--
-- Optional: only some languages, e.g.  DAP_TEST=c,python nvim --headless ...

local dap = require("dap")

local TIMEOUT = 30000
-- bash-debug-adapter leaves its FIFOs in /tmp; remove the ones we create.
local fifo_glob = "/tmp/vscode-bash-debug-fifo*"
local fifos_before = {}
for _, f in ipairs(vim.fn.glob(fifo_glob, false, true)) do
	fifos_before[f] = true
end

local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")
vim.cmd.cd(tmp)

-- Each case: file name, source lines, line to break on, optional build
-- command (argv) producing ./prog, and stops_on_entry for adapters that
-- always pause before the first breakpoint.
local cases = {
	{
		ft = "python",
		file = "prog.py",
		src = { "x = 1", "y = x + 1", "print(y)" },
		line = 2,
	},
	{
		ft = "sh",
		file = "prog.sh",
		src = { "#!/usr/bin/env bash", "x=1", "y=$((x + 1))", "echo $y" },
		line = 3,
		-- bashdb has no configurationDone: it always pauses on the first line
		-- while breakpoints are being set, whatever stopOnEntry says.
		stops_on_entry = true,
	},
	{
		ft = "perl",
		file = "prog.pl",
		src = { "my $x = 1;", "my $y = $x + 1;", "print \"$y\\n\";" },
		line = 2,
	},
	{
		ft = "c",
		file = "prog.c",
		src = { "#include <stdio.h>", "int main(void) {", "    int x = 1;", "    int y = x + 1;", '    printf("%d\\n", y);', "    return 0;", "}" },
		line = 4,
		build = { "gcc", "-g", "-O0", "-o", "prog", "prog.c" },
	},
	{
		ft = "cpp",
		file = "prog.cpp",
		src = { "#include <iostream>", "int main() {", "    int x = 1;", "    int y = x + 1;", "    std::cout << y << std::endl;", "    return 0;", "}" },
		line = 4,
		build = { "g++", "-g", "-O0", "-o", "prog", "prog.cpp" },
	},
	{
		ft = "rust",
		file = "prog.rs",
		src = { "fn main() {", "    let x = 1;", "    let y = x + 1;", '    println!("{}", y);', "}" },
		line = 3,
		build = { "rustc", "-g", "-C", "opt-level=0", "-o", "prog", "prog.rs" },
	},
	{
		ft = "asm",
		file = "prog.s",
		src = {
			"    .globl _start",
			"    .text",
			"_start:",
			"    mov $1, %rbx",
			"    add $1, %rbx",
			"    mov $60, %rax",
			"    mov $0, %rdi",
			"    syscall",
		},
		line = 5,
		build = { "sh", "-c", "as -g -o prog.o prog.s && ld -o prog prog.o" },
	},
}

local only = vim.env.DAP_TEST and vim.split(vim.env.DAP_TEST, ",") or nil
-- DAP_LOG=TRACE writes adapter traffic and stderr to stdpath("log")/dap.log
if vim.env.DAP_LOG then
	dap.set_log_level(vim.env.DAP_LOG)
end

-- Answer the "Path to executable: " prompt of the c/cpp/rust/asm configs.
local real_input = vim.fn.input
vim.fn.input = function(prompt, ...)
	if prompt:match("executable") then
		return tmp .. "/prog"
	end
	return real_input(prompt, ...)
end

-- Collect `stopped` events and adapter output for diagnostics.
local stops, output = {}, {}
dap.listeners.after.event_stopped["dap_test"] = function(_, body)
	table.insert(stops, body)
end
dap.listeners.after.event_output["dap_test"] = function(_, body)
	table.insert(output, body.output)
end

local function wait_for_frame(session, n_stops)
	return vim.wait(TIMEOUT, function()
		return #stops >= n_stops and session.current_frame ~= nil
	end, 50)
end

local function stop_session()
	local s = dap.session()
	if s then
		pcall(dap.terminate)
		vim.wait(5000, function()
			return dap.session() == nil
		end, 50)
		if dap.session() then
			pcall(dap.close)
		end
	end
	-- nvim-dap-ui keeps refreshing its variables panel for a moment after a
	-- session ends and can send those requests to the next session. The bash
	-- adapter crashes on a `variables` request before its launch completes.
	vim.wait(1500)
	-- codelldb is a server adapter: starting the next one while the previous
	-- process is still shutting down can make the connection time out.
	vim.wait(10000, function()
		for _, pid in ipairs(vim.api.nvim_get_proc_children(vim.fn.getpid())) do
			local p = vim.api.nvim_get_proc(pid)
			if p and p.name and p.name:match("codelldb") then
				return false
			end
		end
		return true
	end, 100)
end

local function run_case(c)
	vim.fn.writefile(c.src, c.file)
	if c.build then
		local r = vim.system(c.build, { cwd = tmp, text = true }):wait()
		assert(r.code == 0, "build failed: " .. (r.stderr or ""))
	end

	vim.cmd.edit(c.file)
	vim.bo.filetype = c.ft
	local configs = dap.configurations[c.ft]
	assert(configs and configs[1], "no dap configuration for filetype " .. c.ft)
	local config = configs[1]

	dap.clear_breakpoints()
	vim.api.nvim_win_set_cursor(0, { c.line, 0 })
	dap.toggle_breakpoint()
	stops, output = {}, {}

	dap.run(config)
	assert(
		vim.wait(TIMEOUT, function()
			return dap.session() ~= nil
		end, 50),
		"no debug session started"
	)
	local session = dap.session()
	assert(wait_for_frame(session, 1), "debugger never stopped")

	-- Configurations with stopOnEntry stop once before the breakpoint.
	if session.current_frame.line ~= c.line and (config.stopOnEntry or c.stops_on_entry) then
		session.current_frame = nil
		dap.continue()
		assert(wait_for_frame(session, 2), "did not reach the breakpoint after continuing from entry")
	end

	local frame = session.current_frame
	local src = frame.source and frame.source.path or "?"
	assert(
		frame.line == c.line and vim.fs.basename(src) == c.file,
		("stopped at %s:%s, expected %s:%d"):format(src, frame.line, c.file, c.line)
	)
end

local passed, failed = 0, 0
for _, c in ipairs(cases) do
	if not only or vim.tbl_contains(only, c.ft) then
		local ok, err = pcall(run_case, c)
		stop_session()
		if ok then
			passed = passed + 1
			io.stdout:write(("  ok    %s\n"):format(c.ft))
		else
			failed = failed + 1
			io.stdout:write(("  FAIL  %s\n        %s\n"):format(c.ft, tostring(err)))
			local log = table.concat(output, ""):gsub("%s+$", "")
			if log ~= "" then
				io.stdout:write("        adapter output:\n          " .. log:gsub("\n", "\n          ") .. "\n")
			end
		end
		vim.cmd("silent! %bwipeout!")
	end
end

vim.fn.input = real_input
vim.fn.delete(tmp, "rf")
for _, f in ipairs(vim.fn.glob(fifo_glob, false, true)) do
	if not fifos_before[f] then
		vim.fn.delete(f)
	end
end
io.stdout:write(("\n%d passed, %d failed\n"):format(passed, failed))
vim.cmd(failed == 0 and "qall!" or "cquit! 1")
