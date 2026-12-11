-- Frost Grade - cold screen filter.
-- Console: frostgrade_enabled 1 / 0, frostgrade_noise 0..1, frostgrade_frost 0..1,
--          frostgrade_color 0..1, frostgrade_adapt 0..1

local MATERIAL = "effects/shaders/frostgrade"

local cvEnabled = CreateClientConVar("frostgrade_enabled", "0", true, false, "Turn the Frost Grade filter on or off")
local cvNoise   = CreateClientConVar("frostgrade_noise", "0.15", true, false, "Noise overlay opacity (0-1)", 0, 1)
local cvFrost   = CreateClientConVar("frostgrade_frost", "0.051", true, false, "Frosted glass strength (0-1)", 0, 1)
local cvColor   = CreateClientConVar("frostgrade_color", "0.55", true, false, "Strength of the cold colour gradient (0-1)", 0, 1)
local cvAdapt   = CreateClientConVar("frostgrade_adapt", "0.8", true, false, "How much dark scenes get brightened (0 = off, 1 = full)", 0, 1)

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

-- Auto exposure ---------------------------------------------------------------
-- A few times a second, sample the unfiltered game frame and average its
-- brightness. Dark scenes get a higher exposure,
-- but only partly, so a dark map still looks darker than a bright one.

local TARGET      = 0.42  -- average brightness exposure aims for (0-1)
local MIN_EXPOSURE, MAX_EXPOSURE = 0.8, 6
local MEASURE_INTERVAL = 0.4  -- seconds
local ADAPT_SPEED      = 1.5  -- higher = adjusts faster

local measured  = TARGET
local exposure  = 1
local nextMeasure = 0

local function TargetExposure()
	local adapt = cvAdapt:GetFloat()
	if adapt <= 0 then return 1 end

	-- Shader does g = 1 - (1 - g)^exposure. Solve for the exposure that brings
	-- the measured average to TARGET, then only apply part of it (adapt).
	local avg = math.Clamp(measured, 0.005, 0.95)
	local full = math.log(1 - TARGET) / math.log(1 - avg)
	return math.Clamp(full ^ adapt, MIN_EXPOSURE, MAX_EXPOSURE)
end

-- Measured right after the world is drawn, so before the screen filter and the
-- viewmodel. Reads a 24x14 grid of pixels straight from the frame; no render
-- target switching (that breaks the engine's own post-processing).
hook.Add("PostDrawTranslucentRenderables", "frostgrade_measure", function(depth, skybox, skybox3d)
	if depth or skybox or skybox3d then return end
	if not cvEnabled:GetBool() or cvAdapt:GetFloat() <= 0 then return end
	if RealTime() < nextMeasure then return end
	nextMeasure = RealTime() + MEASURE_INTERVAL

	local w, h = ScrW(), ScrH()
	render.CapturePixels()
	local sum, n = 0, 0
	for gy = 0, 13 do
		for gx = 0, 23 do
			local r, g, b = render.ReadPixel(math.floor((gx + 0.5) * w / 24), math.floor((gy + 0.5) * h / 14))
			sum = sum + r * 0.299 + g * 0.587 + b * 0.114
			n = n + 1
		end
	end
	measured = sum / (n * 255)
end)

-- Every frame: tell the shader which way the camera faces (colour follows the
-- view) and ease the exposure towards its target so it never jumps.
hook.Add("RenderScene", "frostgrade_view", function(origin, angles, fov)
	if not mat or not cvEnabled:GetBool() then return end

	-- GMod's FOV is defined for 4:3; widen it to the real aspect ratio.
	local aspect = ScrW() / ScrH()
	local hfov = 2 * math.atan(math.tan(math.rad(fov) / 2) * aspect / (4 / 3))

	mat:SetFloat("$c3_x", math.rad(angles.y))
	mat:SetFloat("$c3_y", hfov)

	local t = 1 - math.exp(-FrameTime() * ADAPT_SPEED)
	exposure = Lerp(t, exposure, TargetExposure())
	mat:SetFloat("$c3_w", exposure)
end)

hook.Add("InitPostEntity", "frostgrade_init", function()
	SetEnabled(cvEnabled:GetBool())
end)

-- Also apply right away when this file is (re)loaded during a game.
if IsValid(LocalPlayer()) then SetEnabled(cvEnabled:GetBool()) end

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
		panel:NumSlider("Dark scene boost", "frostgrade_adapt", 0, 1, 2)
	end)
end)
