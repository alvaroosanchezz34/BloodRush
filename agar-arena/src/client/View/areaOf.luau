--!strict
--[[
	areaOf
	Where something is on the screen and how big it is, in the pixels of the screen. Nothing
	else asks Roblox about it: the tests, which have no screen, answer in its place.
]]

return function(element: GuiObject): (Vector2, Vector2)
	return element.AbsolutePosition, element.AbsoluteSize
end
