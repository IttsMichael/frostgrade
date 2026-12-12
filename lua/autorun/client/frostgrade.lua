-- Frost Grade - cold screen filter.
-- F1 opens the settings window (or "frostgrade_menu" in the console).
-- Console: frostgrade_enabled 1 / 0, frostgrade_noise 0..1, frostgrade_frost 0..1,
--          frostgrade_color 0..1, frostgrade_adapt 0..1

local MATERIAL = "effects/shaders/frostgrade"

local cvEnabled = CreateClientConVar("frostgrade_enabled", "0", true, false, "Turn the Frost Grade filter on or off")
local cvNoise   = CreateClientConVar("frostgrade_noise", "0.15", true, false, "Noise overlay opacity (0-1)", 0, 1)
local cvFrost   = CreateClientConVar("frostgrade_frost", "0.75", true, false, "Frosted glass strength (0-1)", 0, 1)
local cvColor   = CreateClientConVar("frostgrade_color", "0.5", true, false, "Strength of the cold colour gradient (0-1)", 0, 1)
local cvAdapt   = CreateClientConVar("frostgrade_adapt", "1", true, false, "How much dark scenes get brightened (0 = off, 1 = full)", 0, 1)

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
-- A few times a second, shrink the game frame (before the filter) to 32x32,
-- read it back and average the brightness. Dark scenes get a higher exposure,
-- but only partly, so a dark map still looks darker than a bright one.

local TARGET      = 0.42  -- average brightness exposure aims for (0-1)
local MIN_EXPOSURE, MAX_EXPOSURE = 0.8, 6
local MEASURE_INTERVAL = 0.25 -- seconds
local ADAPT_SPEED      = 1.5  -- higher = adjusts faster

local measureRT = GetRenderTarget("frostgrade_measure", 32, 32)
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

hook.Add("RenderScreenspaceEffects", "frostgrade_measure", function()
	if not cvEnabled:GetBool() or cvAdapt:GetFloat() <= 0 then return end
	if RealTime() < nextMeasure then return end
	nextMeasure = RealTime() + MEASURE_INTERVAL

	render.UpdateScreenEffectTexture()
	render.PushRenderTarget(measureRT)
		render.DrawTextureToScreen(render.GetScreenEffectTexture())
		render.CapturePixels()
		local sum = 0
		for y = 0, 31 do
			for x = 0, 31 do
				local r, g, b = render.ReadPixel(x, y)
				sum = sum + r * 0.299 + g * 0.587 + b * 0.114
			end
		end
	render.PopRenderTarget()

	measured = sum / (1024 * 255)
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

-- F1 settings window + top-right hint ----------------------------------------
-- A gamemode or addon with its own settings menu can turn the F1 key and the
-- hint off by returning false from the "FrostGradeMenuKey" hook (or GM:FrostGradeMenuKey).

local function MenuKeyAllowed()
	return hook.Run("FrostGradeMenuKey") ~= false
end

local function MakeFonts()
	local h = ScrH()
	surface.CreateFont("FG_MenuTitle", { font = "Courier New", size = math.max(22, math.floor(h / 34)), weight = 700, antialias = true })
	surface.CreateFont("FG_MenuText",  { font = "Courier New", size = math.max(15, math.floor(h / 60)), weight = 600, antialias = true })
	surface.CreateFont("FG_KeyCap",    { font = "Courier New", size = math.max(12, math.floor(h / 78)), weight = 700, antialias = true })
	surface.CreateFont("FG_KeyLabel",  { font = "Courier New", size = math.max(13, math.floor(h / 70)), weight = 500, italic = true, antialias = true })
end
MakeFonts()
hook.Add("OnScreenSizeChanged", "frostgrade_fonts", MakeFonts)

local TEXT = Color(222, 225, 242)
local DIM  = Color(160, 165, 195)
local LINE = Color(205, 210, 235)

local SLIDERS = {
	{ "frostgrade_frost", "Frosted glass",    3 },
	{ "frostgrade_noise", "Noise",            2 },
	{ "frostgrade_color", "Colour",           2 },
	{ "frostgrade_adapt", "Dark scene boost", 2 },
}

local frame

local function CloseMenu()
	if IsValid(frame) then frame:Remove() end
	frame = nil
end

local function OpenMenu()
	CloseMenu()

	local w, pad = math.floor(ScrW() * 0.34), 22
	frame = vgui.Create("DFrame")
	frame:SetTitle("")
	frame:ShowCloseButton(false)
	frame:SetDraggable(false)
	frame.Paint = function(self, pw, ph)
		surface.SetDrawColor(8, 10, 20, 235)
		surface.DrawRect(0, 0, pw, ph)
		surface.SetDrawColor(205, 210, 235, 200)
		surface.DrawOutlinedRect(0, 0, pw, ph, 1)
		surface.DrawOutlinedRect(5, 5, pw - 10, ph - 10, 1)
		draw.SimpleText("FILTER", "FG_MenuTitle", pad, pad, Color(225, 228, 245))
		draw.SimpleText("F1 / Esc to close", "FG_MenuText", pw - pad, pad + 6, Color(150, 155, 185), TEXT_ALIGN_RIGHT)
	end

	local y = pad + 50

	local enable = vgui.Create("DCheckBoxLabel", frame)
	enable:SetPos(pad, y)
	enable:SetText("Filter on")
	enable:SetFont("FG_MenuText")
	enable:SetTextColor(Color(215, 218, 238))
	enable:SetConVar("frostgrade_enabled")
	enable:SizeToContents()
	y = y + 40

	local sliders = {}
	for _, s in ipairs(SLIDERS) do
		local cv = GetConVar(s[1])
		local sl = vgui.Create("DNumSlider", frame)
		sl:SetPos(pad, y)
		sl:SetSize(w - pad * 2, 34)
		sl:SetText(s[2])
		sl:SetMin(0)
		sl:SetMax(1)
		sl:SetDecimals(s[3])
		sl:SetConVar(s[1])
		sl.Label:SetFont("FG_MenuText")
		sl.Label:SetTextColor(Color(215, 218, 238))
		sl:GetTextArea():SetFont("FG_MenuText")
		sl:GetTextArea():SetTextColor(Color(215, 218, 238))
		sliders[#sliders + 1] = { sl, cv }
		y = y + 44
	end

	y = y + 10
	local reset = vgui.Create("DButton", frame)
	reset:SetPos(pad, y)
	reset:SetSize(w - pad * 2, 36)
	reset:SetText("Reset to defaults")
	reset:SetFont("FG_MenuText")
	reset:SetTextColor(Color(225, 228, 245))
	reset.Paint = function(self, pw, ph)
		surface.SetDrawColor(self:IsHovered() and Color(60, 64, 100, 230) or Color(30, 32, 55, 230))
		surface.DrawRect(0, 0, pw, ph)
		surface.SetDrawColor(205, 210, 235, 160)
		surface.DrawOutlinedRect(0, 0, pw, ph, 1)
	end
	reset.DoClick = function()
		for _, pair in ipairs(sliders) do
			local def = tonumber(pair[2]:GetDefault()) or 0
			RunConsoleCommand(pair[2]:GetName(), tostring(def))
			pair[1]:SetValue(def)
		end
	end
	y = y + 36 + pad

	frame:SetSize(w, y)
	frame:Center()
	frame:MakePopup()
	frame:SetKeyboardInputEnabled(true)
end

local function ToggleMenu()
	if IsValid(frame) then CloseMenu() else OpenMenu() end
end

concommand.Add("frostgrade_menu", ToggleMenu)

-- F1 opens and closes the window, Esc closes it. The keys are watched directly
-- (not through binds or the window's focus), so it works whatever F1 is bound
-- to and whichever control in the window was clicked last.
local f1WasDown = false

hook.Add("Think", "frostgrade_menu_key", function()
	local down = input.IsKeyDown(KEY_F1)
	local pressed = down and not f1WasDown
	f1WasDown = down

	if IsValid(frame) then
		if gui.IsGameUIVisible() then        -- Esc opens the pause menu: close the window instead
			CloseMenu()
			gui.HideGameUI()
		elseif pressed then
			CloseMenu()
		end
		return
	end

	if not pressed or not MenuKeyAllowed() then return end
	if gui.IsGameUIVisible() or gui.IsConsoleVisible() then return end
	if IsValid(vgui.GetKeyboardFocus()) then return end   -- typing in chat or another window
	OpenMenu()
end)

-- F1 is normally bound to "gm_showhelp": swallow it so nothing else opens too.
hook.Add("PlayerBindPress", "frostgrade_menu_bind", function(ply, bind, pressed)
	if string.find(bind, "gm_showhelp", 1, true) and MenuKeyAllowed() then
		return true
	end
end)

-- Top-right reminder: [F1] filter settings. Drawn after the filter so it stays crisp.
local hintStart = RealTime()

hook.Add("DrawOverlay", "frostgrade_hint", function()
	if not MenuKeyAllowed() or IsValid(frame) or gui.IsGameUIVisible() then return end
	if not IsValid(LocalPlayer()) then return end

	local a = math.Clamp((RealTime() - hintStart - 1.5) / 1.5, 0, 1)   -- fade in after loading
	if a <= 0 then return end

	local key, label = "F1", "filter settings"
	surface.SetFont("FG_KeyCap")
	local capW, capH = surface.GetTextSize(key)
	capW, capH = capW + 14, capH + 8
	surface.SetFont("FG_KeyLabel")
	local labW = surface.GetTextSize(label)

	local pad = 10
	local w, h = pad * 2 + capW + 12 + labW, pad * 2 + capH
	local margin = math.floor(ScrH() * 0.03)
	local x, y = ScrW() - w - margin, margin

	surface.SetDrawColor(6, 8, 16, 190 * a)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(LINE.r, LINE.g, LINE.b, 150 * a)
	surface.DrawOutlinedRect(x, y, w, h, 1)
	surface.SetDrawColor(LINE.r, LINE.g, LINE.b, 60 * a)
	surface.DrawOutlinedRect(x + 3, y + 3, w - 6, h - 6, 1)

	local cx, cy = x + pad, y + pad
	surface.SetDrawColor(LINE.r, LINE.g, LINE.b, 200 * a)
	surface.DrawOutlinedRect(cx, cy, capW, capH, 1)
	surface.SetDrawColor(LINE.r, LINE.g, LINE.b, 90 * a)
	surface.DrawLine(cx + 2, cy + capH, cx + capW, cy + capH)
	draw.SimpleText(key, "FG_KeyCap", cx + capW / 2, cy + capH / 2, ColorAlpha(TEXT, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(label, "FG_KeyLabel", cx + capW + 12, cy + capH / 2, ColorAlpha(DIM, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end)
