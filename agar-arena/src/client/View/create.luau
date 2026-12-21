--!strict
--[[
	create
	Builds an interface instance in one expression:

		create("Frame", { Size = UDim2.fromScale(1, 1) }, {
			create("UICorner", { CornerRadius = UDim.new(0, 8) }),
		})
]]

return function(className: string, properties: { [string]: any }, children: { any }?): any
	local instance = Instance.new(className) :: any
	for name, value in properties do
		instance[name] = value
	end
	if children then
		for _, child in children do
			child.Parent = instance
		end
	end
	return instance
end
