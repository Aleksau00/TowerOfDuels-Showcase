--!strict
-- Runs every tests/*.spec.luau. A spec returns a table of named test functions.
local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local failures: { string } = {}
local passed = 0

local files = fs.readDir("tests")
table.sort(files)

for _, file in files do
	local name = string.match(file, "^(.+%.spec)%.luau$")
	if not name then
		continue
	end

	local loaded, spec = pcall(require, `../tests/{name}`)
	if not loaded then
		table.insert(failures, `tests/{file}: {spec}`)
		continue
	end

	for testName, test in spec :: { [string]: () -> () } do
		local ok, message = pcall(test)
		if ok then
			passed += 1
		else
			table.insert(failures, `tests/{file} "{testName}": {message}`)
		end
	end
end

if #failures > 0 then
	stdio.write(table.concat(failures, "\n") .. `\n{#failures} failed, {passed} passed\n`)
	process.exit(1)
end
