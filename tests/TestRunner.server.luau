--[[
	TestRunner
	Runs every *.spec module under ServerScriptService.Tests with TestEZ when the test
	place (test.project.json) starts. Results go to the Studio output; a failing run
	ends with an error so it is impossible to miss.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local TestEZ = require(ReplicatedStorage.DevPackages.TestEZ)

local results = TestEZ.TestBootstrap:run({ ServerScriptService.Tests })

if results.failureCount > 0 or #results.errors > 0 then
	error(`[BLOOD//RUSH][Tests] {results.failureCount} test(s) failed, {#results.errors} error(s)`)
end

print(`[BLOOD//RUSH][Tests] all {results.successCount} test(s) passed`)
