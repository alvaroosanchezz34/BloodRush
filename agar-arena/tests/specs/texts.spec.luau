--[[
	The texts of the interface: that the client asks for the ones that exist and that none
	is left over. It looks at the sources, so it sees every text and not only those of the
	screens that other specs open.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local sandbox = Engine.new():Sandbox()
	local texts = sandbox:Require("Shared/Config").Text.en

	local sources: { [string]: string } = {}
	for _, script in sandbox:Find("Client"):GetDescendants() do
		if script.ClassName == "ModuleScript" then
			sources[script.Name] = script.Source
		end
	end

	-- What goes between the parentheses of each call to say().
	local function calls(source: string): { string }
		local found = {}
		for call in string.gmatch(source, "%f[%w]say(%b())") do
			table.insert(found, string.sub(call, 2, -2))
		end
		return found
	end

	test("every text that the client asks for exists", function()
		local asked = 0
		for name, source in sources do
			for _, call in calls(source) do
				for literal, rest in string.gmatch(call .. "\n", '"(%w+)"(%s*[^\n]?[^\n]?)') do
					asked += 1
					if string.match(rest, "^%s*%.%.") or string.match(rest, "^%s*%)") then
						-- The first half of a name; the other one comes from the configuration.
						local isPrefix = false
						for key in texts do
							isPrefix = isPrefix or string.sub(key, 1, #literal) == literal
						end
						check.that(isPrefix or texts[literal], `{name} asks for "{literal}..."`)
					elseif string.match(call, `^"{literal}"`) then
						check.that(texts[literal], `{name} asks for "{literal}"`)
					end
				end
			end
		end
		check.that(asked > 100, `only {asked} texts were found`)
	end)

	test("every text is used", function()
		local literals: { [string]: boolean } = {}
		local prefixes: { [string]: boolean } = {}
		for _, source in sources do
			for literal in string.gmatch(source, '"(%w+)"') do
				literals[literal] = true
			end
			for literal in string.gmatch(source, '"(%w+)"%s*%.%.') do
				prefixes[literal] = true
			end
			for choice in string.gmatch(source, "(%b())%s*%.%.") do
				for literal in string.gmatch(choice, '"(%w+)"') do
					prefixes[literal] = true
				end
			end
			-- Names of fields that are also names of texts, as in { BestMass = ... }.
			for field in string.gmatch(source, "(%w+)%s*=") do
				literals[field] = true
			end
		end
		for _, list in { sandbox:Require("Shared/Config").Shop.Chests, sandbox:Require("Shared/Config").Shop.Packs } do
			for _, product in list do
				literals[product.Id] = true -- the text of a product has the name of the product
			end
		end
		for key in texts do
			local isUsed = literals[key]
			for prefix in prefixes do
				isUsed = isUsed or string.sub(key, 1, #prefix) == prefix
			end
			check.that(isUsed, `nobody uses the text {key}`)
		end
	end)

	test("every gap of a text is filled by who asks for it", function()
		-- Only where everything is in the same call, which is almost everywhere.
		for name, source in sources do
			for _, call in calls(source) do
				local key = string.match(call, '^"(%w+)"')
				local text = key and not string.match(call, '^"%w+"%s*%.%.') and texts[key]
				if text then
					for gap in string.gmatch(text, "{(%w+)}") do
						check.that(string.find(call, `{gap} =`, 1, true), `{name} does not fill "{gap}" in {key}`)
					end
				end
			end
		end
	end)
end
