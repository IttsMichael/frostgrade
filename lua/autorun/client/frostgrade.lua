-- Frost Grade - cold screen filter.
-- Console: frostgrade_enabled 1 / 0, frostgrade_noise 0..1, frostgrade_frost 0..1, frostgrade_color 0..1

local MATERIAL = "effects/shaders/frostgrade"

local cvEnabled = CreateClientConVar("frostgrade_enabled", "0", true, false, "Turn the Frost Grade filter on or off")
local cvNoise   = CreateClientConVar("frostgrade_noise", "0.15", true, false, "Noise overlay opacity (0-1)", 0, 1)
local cvFrost   = CreateClientConVar("frostgrade_frost", "0.051", true, false, "Frosted glass strength (0-1)", 0, 1)
local cvColor   = CreateClientConVar("frostgrade_color", "0.55", true, false, "Strength of the cold colour gradient (0-1)", 0, 1)

local mat

local function ApplySettings()
	mat = mat or Material(MATERIAL)
	mat:SetFloat("$c0_x", 1 / ScrW())
	mat:SetFloat("$c0_y", 1 / ScrH())
	mat:SetFloat("$c1_y", cvFrost:GetFloat())
	mat:SetFloat("$c1_z", cvNoise:GetFloat())
	mat:SetFloat("$c3_z", cvColor:GetFloat())
end

local function SetEnabled(enabled)
	if enabled then
		ApplySettings()
		RunConsoleCommand("r_screenoverlay", MATERIAL)
	else
		RunConsoleCommand("r_screenoverlay", "off")
	end
end

-- Every frame: tell the shader which way the camera faces, so the colour follows the view.
hook.Add("RenderScene", "frostgrade_view", function(origin, angles, fov)
	if not mat or not cvEnabled:GetBool() then return end

	-- GMod's FOV is defined for 4:3; widen it to the real aspect ratio.
	local aspect = ScrW() / ScrH()
	local hfov = 2 * math.atan(math.tan(math.rad(fov) / 2) * aspect / (4 / 3))

	mat:SetFloat("$c3_x", math.rad(angles.y))
	mat:SetFloat("$c3_y", hfov)
end)

hook.Add("InitPostEntity", "frostgrade_init", function()
	SetEnabled(cvEnabled:GetBool())
end)

hook.Add("OnScreenSizeChanged", "frostgrade_resize", function()
	if cvEnabled:GetBool() then ApplySettings() end
end)

cvars.AddChangeCallback("frostgrade_enabled", function(_, _, new) SetEnabled(tobool(new)) end, "frostgrade")
cvars.AddChangeCallback("frostgrade_noise", function() ApplySettings() end, "frostgrade")
cvars.AddChangeCallback("frostgrade_frost", function() ApplySettings() end, "frostgrade")
cvars.AddChangeCallback("frostgrade_color", function() ApplySettings() end, "frostgrade")

hook.Add("AddToolMenuCategories", "frostgrade_category", function()
	spawnmenu.AddToolCategory("Options", "Frost Grade", "Frost Grade")
end)

hook.Add("PopulateToolMenu", "frostgrade_options", function()
	spawnmenu.AddToolMenuOption("Options", "Frost Grade", "frostgrade_settings", "Settings", "", "", function(panel)
		panel:ClearControls()
		panel:CheckBox("Enable filter", "frostgrade_enabled")
		panel:NumSlider("Frosted glass", "frostgrade_frost", 0, 1, 3)
		panel:NumSlider("Noise", "frostgrade_noise", 0, 1, 2)
		panel:NumSlider("Colour", "frostgrade_color", 0, 1, 2)
	end)
end)
