--!strict
--[[
	Config.Camera
	Top-down camera. The zoom is expressed as "view height": the studs visible from the
	top to the bottom of the screen on the arena floor.
]]

return {
	FieldOfView = 50, -- vertical, degrees

	-- viewHeight = BaseViewHeight * (sum of the radii of the cells / startRadius) ^ ZoomExponent
	BaseViewHeight = 96,
	ZoomExponent = 0.45,
	MaxViewHeight = 620,

	-- Nobody sees more than a screen of this shape would, whatever the device.
	ReferenceAspect = 16 / 9,

	-- Smoothing rates (1 / seconds). Higher follows more tightly.
	FollowRate = 14,
	ZoomRate = 3,

	-- A new cell starts zoomed out by this factor and eases in.
	SpawnZoomOut = 1.7,

	-- Behind the menu, the camera watches the biggest player from farther than they do. When
	-- there is nobody it drifts slowly over the arena.
	Menu = {
		ViewHeight = 380, -- at least
		Distance = 1.15, -- compared with what the watched player sees
		FollowRate = 1.5,
		OrbitRadius = 170,
		OrbitSeconds = 80,
	},
}
