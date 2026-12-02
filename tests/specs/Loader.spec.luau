local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Loader = require(ReplicatedStorage.Shared.Util.Loader)
local Log = require(ReplicatedStorage.Shared.Util.Log)

local log = Log.new("LoaderSpec")

return function()
	describe("Loader.run", function()
		it("runs every Init before any Start", function()
			local events = {}
			local function module(name)
				return {
					Name = name,
					Module = {
						Init = function()
							table.insert(events, "init:" .. name)
						end,
						Start = function()
							table.insert(events, "start:" .. name)
						end,
					},
				}
			end
			local ok = Loader.run({ module("A"), module("B") }, log)
			expect(ok).to.equal(true)
			expect(events[1]).to.equal("init:A")
			expect(events[2]).to.equal("init:B")
			expect(events[3]).to.equal("start:A")
			expect(events[4]).to.equal("start:B")
		end)

		it("skips Start for modules whose Init failed and reports failure", function()
			local started = false
			local ok = Loader.run({
				{
					Name = "Broken",
					Module = {
						Init = function()
							error("intentional test error")
						end,
						Start = function()
							started = true
						end,
					},
				},
			}, log)
			expect(ok).to.equal(false)
			expect(started).to.equal(false)
		end)

		it("starts modules that only define Start", function()
			local started = false
			Loader.run({
				{
					Name = "StartOnly",
					Module = {
						Start = function()
							started = true
						end,
					},
				},
			}, log)
			expect(started).to.equal(true)
		end)

		it("passes the module table as self", function()
			local selfSeen
			local module = {}
			function module.Init(self)
				selfSeen = self
			end
			Loader.run({ { Name = "Self", Module = module } }, log)
			expect(selfSeen).to.equal(module)
		end)
	end)
end
