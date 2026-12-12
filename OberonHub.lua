-- Oberon Hub
-- Built from src/ by build.ps1. Edit src/, not this file.

-- ===== theme.lua =====
-- Oberon Hub / theme + tiny UI helpers
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local H = {}

H.c = {
	bg = Color3.fromRGB(21, 13, 33),
	panel = Color3.fromRGB(26, 17, 40),
	stroke = Color3.fromRGB(183, 161, 255),
	deep = Color3.fromRGB(143, 111, 255),
	text = Color3.fromRGB(240, 236, 250),
	muted = Color3.fromRGB(158, 147, 184),
	field = Color3.fromRGB(18, 12, 28),
	green = Color3.fromRGB(126, 231, 178),
	red = Color3.fromRGB(255, 128, 156),
}
H.c.accent = Color3.fromRGB(183, 161, 255)

local function make(class, props, parent)
	local inst = Instance.new(class)
	for k, v in next, props or {} do
		inst[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end
H.make = make

function H.round(inst, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = inst
	return c
end

function H.outline(inst, color, thickness, alpha)
	local s = Instance.new("UIStroke")
	s.Color = color or H.c.stroke
	s.Thickness = thickness or 1
	s.Transparency = alpha or 0.85
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

function H.label(parent, text, height, color, bold)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
	l.Text = text
	l.TextColor3 = color or H.c.text
	l.TextSize = 14
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.Size = UDim2.new(1, 0, 0, height or 20)
	l.Parent = parent
	return l
end

function H.drag(handle, target)
	local dragging = false
	local start = nil
	local startPos = nil

	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			start = input.Position
			startPos = target.Position
		end
	end)

	H.track(UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local delta = input.Position - start
		target.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + delta.X,
			startPos.Y.Scale,
			startPos.Y.Offset + delta.Y
		)
	end))

	H.track(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end))
end

function H.text_button(parent, text)
	local b = make("TextButton", {
		BackgroundColor3 = H.c.deep,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = Enum.Font.GothamBold,
		Text = text,
		TextColor3 = H.c.text,
		TextSize = 13,
	}, parent)
	H.round(b, 8)
	H.outline(b, H.c.stroke, 1, 0.8)

	b.MouseEnter:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.12), { BackgroundTransparency = 0.75 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.12), { BackgroundTransparency = 1 }):Play()
	end)

	return b
end

function H.parent_gui()
	local players = game:GetService("Players")
	local lp = players.LocalPlayer
	if lp then
		local ok, pg = pcall(function()
			return lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)
		end)
		if ok and pg then
			return pg
		end
	end
	local ok2, hui = pcall(function()
		return gethui and gethui() or nil
	end)
	if ok2 and hui then
		return hui
	end
	return game:GetService("CoreGui")
end

-- Every global connection goes through here so a re-execution can't stack handlers.
H.conns = {}

function H.track(conn)
	table.insert(H.conns, conn)
	return conn
end

function H.cleanup()
	if H.conns then
		for _, conn in next, H.conns do
			pcall(function()
				conn:Disconnect()
			end)
		end
		H.conns = {}
	end
	if H.root then
		pcall(function()
			H.root:Destroy()
		end)
		H.root = nil
	end
	H.render_console = nil
end

-- ===== registry.lua =====
-- Oberon Hub / script registry
-- Add entries here later. Nothing is hard-coded while the hub is empty.
--
-- entry = {
--   name = "Infinite Yield",
--   game = "Universal",
--   url = "https://raw.githubusercontent.com/.../script.lua",
--   verified = true,
--   placeIds = {},              -- empty or nil = universal
-- }

H.scripts = {}

function H.script_matches(entry)
	if not entry.placeIds or #entry.placeIds == 0 then
		return true
	end
	return table.find(entry.placeIds, game.PlaceId) ~= nil
end

-- ===== execute.lua =====
-- Oberon Hub / script execution + console buffer

H.logs = {}
H.log_limit = 40
H.running = false

function H.log(text, color)
	table.insert(H.logs, { text = tostring(text), color = color or H.c.muted })
	if #H.logs > H.log_limit then
		table.remove(H.logs, 1)
	end
	if H.render_console then
		H.render_console()
	end
end

function H.run_script(entry)
	if H.running then
		H.log("Already running a script", H.c.red)
		return
	end
	if not entry or not entry.url then
		H.log("No script online", H.c.red)
		return
	end

	H.running = true
	H.log("Running " .. tostring(entry.name), H.c.accent)

	task.spawn(function()
		local ok, err = pcall(function()
			local code = game:HttpGet(entry.url)
			local chunk = loadstring(code)
			if not chunk then
				error("loadstring returned nil")
			end
			chunk()
		end)
		H.running = false
		if ok then
			H.log(tostring(entry.name) .. " loaded", H.c.green)
		else
			H.log("Error: " .. tostring(err), H.c.red)
		end
	end)
end

-- ===== keys.lua =====
-- Oberon Hub / key gate
-- One permanent free key. Get Key opens work.ink, the key is shown there.

local TweenService = game:GetService("TweenService")

local KEY_URL = "https://work.ink/3cWf/oberon-hub-key"
local KEY_TEXT = "FREE-OBERON"
local VALID_KEYS = {
	[KEY_TEXT] = true,
}

local function trim(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function H.normalize_key(s)
	return trim(s):upper()
end

function H.key_valid(k)
	return k ~= nil and VALID_KEYS[k] == true
end

local function can_fs()
	return typeof(writefile) == "function"
		and typeof(isfile) == "function"
		and typeof(readfile) == "function"
end

function H.save_key(k)
	if not can_fs() then
		return
	end
	pcall(function()
		if typeof(isfolder) == "function" and not isfolder("OberonHub") then
			makefolder("OberonHub")
		end
		writefile("OberonHub/key.txt", k)
	end)
end

function H.load_saved_key()
	if not can_fs() then
		return nil
	end
	local ok, data = pcall(function()
		if isfile("OberonHub/key.txt") then
			return readfile("OberonHub/key.txt")
		end
	end)
	if ok and type(data) == "string" then
		return H.normalize_key(data)
	end
	return nil
end

function H.clear_key()
	if not can_fs() then
		return
	end
	pcall(function()
		if isfile("OberonHub/key.txt") then
			delfile("OberonHub/key.txt")
		end
	end)
end

function H.open_url(url)
	local opener = request or http_request or (syn and syn.request)
	if opener then
		local ok = pcall(opener, { Url = url, Method = "GET" })
		if ok then
			return "opened"
		end
	end
	return "none"
end

function H.copy(text)
	local candidates = {
		setclipboard,
		toclipboard,
		writeclipboard,
		set_clipboard,
		syn and syn.setclipboard,
	}
	local genv = (typeof(getgenv) == "function") and getgenv() or nil
	if genv then
		table.insert(candidates, genv.setclipboard)
		table.insert(candidates, genv.toclipboard)
		table.insert(candidates, genv.writeclipboard)
	end
	for _, fn in next, candidates do
		if typeof(fn) == "function" then
			local ok = pcall(fn, text)
			if ok then
				return true
			end
		end
	end
	return false
end

function H.build_key_gate(on_success)
	local card = make("Frame", {
		Name = "KeyCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(380, 288),
		BackgroundColor3 = H.c.panel,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
	}, H.root)
	H.round(card, 18)
	H.outline(card, H.c.stroke, 1, 0.82)

	local diamond = make("Frame", {
		Position = UDim2.fromOffset(26, 28),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = H.c.accent,
		BorderSizePixel = 0,
		Rotation = 45,
	}, card)
	H.round(diamond, 2)

	local title = H.label(card, "OBERON HUB", 18, H.c.text, true)
	title.Position = UDim2.fromOffset(48, 26)
	title.Size = UDim2.new(1, -140, 0, 18)
	title.TextSize = 15
	title.TextXAlignment = Enum.TextXAlignment.Left

	local close = make("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 22),
		Size = UDim2.fromOffset(24, 24),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = "\u{00D7}",
		TextSize = 18,
		TextColor3 = H.c.muted,
		AutoButtonColor = false,
	}, card)
	close.MouseEnter:Connect(function()
		close.TextColor3 = H.c.text
	end)
	close.MouseLeave:Connect(function()
		close.TextColor3 = H.c.muted
	end)
	close.MouseButton1Click:Connect(function()
		H.cleanup()
	end)

	local sub = H.label(card, "Enter your key to open the hub", 16, H.c.muted)
	sub.Position = UDim2.fromOffset(26, 58)
	sub.Size = UDim2.new(1, -52, 0, 16)
	sub.TextSize = 12

	local field = make("Frame", {
		Position = UDim2.fromOffset(26, 94),
		Size = UDim2.new(1, -52, 0, 40),
		BackgroundColor3 = H.c.field,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, card)
	H.round(field, 9)
	H.outline(field, H.c.stroke, 1, 0.9)

	local box = make("TextBox", {
		Size = UDim2.new(1, -24, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		PlaceholderText = "Enter your key",
		PlaceholderColor3 = H.c.muted,
		Text = "",
		TextColor3 = H.c.text,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	}, field)

	local hint = H.label(card, "Key is saved after first use.", 16, H.c.muted)
	hint.Position = UDim2.fromOffset(26, 142)
	hint.Size = UDim2.new(1, -52, 0, 16)
	hint.TextSize = 12

	local url_frame = make("Frame", {
		Position = UDim2.fromOffset(26, 222),
		Size = UDim2.new(1, -52, 0, 30),
		BackgroundColor3 = H.c.field,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, card)
	H.round(url_frame, 8)
	H.outline(url_frame, H.c.stroke, 1, 0.92)

	local url_box = make("TextBox", {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.Code,
		Text = KEY_URL,
		TextColor3 = H.c.muted,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextEditable = false,
		ClearTextOnFocus = false,
	}, url_frame)

	local get = H.text_button(card, "Get Key")
	get.Position = UDim2.fromOffset(26, 174)
	get.Size = UDim2.fromOffset(150, 38)
	get.TextColor3 = H.c.accent

	local go = make("TextButton", {
		Position = UDim2.fromOffset(184, 174),
		Size = UDim2.new(1, -210, 0, 38),
		BackgroundColor3 = H.c.deep,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = Enum.Font.GothamBold,
		Text = "Continue",
		TextColor3 = H.c.text,
		TextSize = 13,
	}, card)
	H.round(go, 9)
	H.outline(go, H.c.stroke, 1, 0.6)
	go.MouseEnter:Connect(function()
		TweenService:Create(go, TweenInfo.new(0.12), { BackgroundColor3 = H.c.accent }):Play()
		go.TextColor3 = Color3.fromRGB(25, 16, 38)
	end)
	go.MouseLeave:Connect(function()
		TweenService:Create(go, TweenInfo.new(0.12), { BackgroundColor3 = H.c.deep }):Play()
		go.TextColor3 = H.c.text
	end)

	local function shake()
		local base = card.Position
		local info = TweenInfo.new(0.05, Enum.EasingStyle.Linear)
		for _, dx in next, { -10, 10, -7, 7, 0 } do
			TweenService:Create(card, info, {
				Position = UDim2.new(base.X.Scale, base.X.Offset + dx, base.Y.Scale, base.Y.Offset),
			}):Play()
			task.wait(0.05)
		end
	end

	local function submit()
		if H.attempts and tick() - H.attempts < 0.4 then
			return
		end
		H.attempts = tick()

		local key = H.normalize_key(box.Text)
		if H.key_valid(key) then
			H.save_key(key)
			H.active_key = key
			card:Destroy()
			on_success()
			return
		end

		hint.TextColor3 = H.c.red
		if key == "" then
			hint.Text = "Enter the key you got from work.ink"
		else
			hint.Text = "Invalid key. Get one with the button above."
		end
		shake()
	end

	get.MouseButton1Click:Connect(function()
		local copied = H.copy(KEY_URL)
		local state = H.open_url(KEY_URL)
		hint.TextColor3 = copied and H.c.green or H.c.muted

		url_box.CursorPosition = #KEY_URL + 1
		url_box.SelectionStart = 1
		url_box:CaptureFocus()

		if copied and state == "opened" then
			hint.Text = "Copied to clipboard. Work.ink opened in your browser."
		elseif copied then
			hint.Text = "Copied to clipboard. Open work.ink in your browser."
		elseif state == "opened" then
			hint.Text = "Work.ink opened. Link is selected below â€” Ctrl+C to copy it."
		else
			hint.Text = "Link is selected below â€” press Ctrl+C to copy it."
		end
	end)

	url_box.Focused:Connect(function()
		url_box.CursorPosition = #KEY_URL + 1
		url_box.SelectionStart = 1
	end)

	go.MouseButton1Click:Connect(submit)
	box.FocusLost:Connect(function(enter)
		if enter then
			submit()
		end
	end)

	box:CaptureFocus()
end

-- ===== hub.lua =====
-- Oberon Hub / window shell, tabs, pages, console

function H.build_root()
	H.cleanup()
	local parent = H.parent_gui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "OberonHub"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 999
	gui.Parent = parent
	H.root = gui
	_G.OberonHub = H
end

local function empty_state(parent, title_text, sub_text)
	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.44)
	box.Size = UDim2.fromOffset(340, 150)
	box.BackgroundTransparency = 1
	box.Parent = parent

	local gem = Instance.new("Frame")
	gem.AnchorPoint = Vector2.new(0.5, 0)
	gem.Position = UDim2.new(0.5, 0, 0, 8)
	gem.Size = UDim2.fromOffset(20, 20)
	gem.Rotation = 45
	gem.BackgroundColor3 = H.c.deep
	gem.BackgroundTransparency = 0.35
	gem.BorderSizePixel = 0
	gem.Parent = box
	H.round(gem, 4)
	H.outline(gem, H.c.stroke, 1, 0.7)

	local t = H.label(box, title_text, 22, H.c.text, true)
	t.Position = UDim2.fromOffset(0, 52)
	t.Size = UDim2.new(1, 0, 0, 22)
	t.TextSize = 16
	t.TextXAlignment = Enum.TextXAlignment.Center

	local s = H.label(box, sub_text, 18, H.c.muted)
	s.Position = UDim2.fromOffset(0, 78)
	s.Size = UDim2.new(1, 0, 0, 18)
	s.TextSize = 12
	s.TextXAlignment = Enum.TextXAlignment.Center

	return box, t, s
end

local function page_frame(parent)
	local p = Instance.new("Frame")
	p.Size = UDim2.fromScale(1, 1)
	p.BackgroundTransparency = 1
	p.Parent = parent
	return p
end

function H.build_hub()
	local card = H.make("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(560, 452),
		BackgroundColor3 = H.c.panel,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
	}, H.root)
	H.round(card, 20)
	H.outline(card, H.c.stroke, 1, 0.84)

	-- header
	local header = H.make("Frame", {
		Size = UDim2.new(1, 0, 0, 54),
		BackgroundTransparency = 1,
	}, card)

	local diamond = H.make("Frame", {
		Position = UDim2.fromOffset(24, 21),
		Size = UDim2.fromOffset(13, 13),
		BackgroundColor3 = H.c.accent,
		BorderSizePixel = 0,
		Rotation = 45,
	}, header)
	H.round(diamond, 2)

	local title = H.label(header, "OBERON HUB", 18, H.c.text, true)
	title.Position = UDim2.fromOffset(46, 19)
	title.Size = UDim2.fromOffset(200, 18)
	title.TextSize = 15

	local licensed = H.label(header, "LICENSED", 16, H.c.green)
	licensed.AnchorPoint = Vector2.new(1, 0)
	licensed.Position = UDim2.new(1, -58, 0, 20)
	licensed.Size = UDim2.fromOffset(80, 16)
	licensed.TextSize = 11
	licensed.TextXAlignment = Enum.TextXAlignment.Right

	local close = H.make("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 17),
		Size = UDim2.fromOffset(24, 24),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = "\u{00D7}",
		TextSize = 18,
		TextColor3 = H.c.muted,
		AutoButtonColor = false,
	}, header)
	close.MouseEnter:Connect(function()
		close.TextColor3 = H.c.text
	end)
	close.MouseLeave:Connect(function()
		close.TextColor3 = H.c.muted
	end)
	close.MouseButton1Click:Connect(function()
		H.cleanup()
	end)

	H.drag(header, card)
	H.drag(title, card)

	-- tabs
	local tab_names = { "Scripts", "Favourites", "Settings" }
	H.tab_buttons = {}
	local tabbar = H.make("Frame", {
		Position = UDim2.fromOffset(20, 58),
		Size = UDim2.new(1, -40, 0, 34),
		BackgroundTransparency = 1,
	}, card)

	for i, name in next, tab_names do
		local b = H.make("TextButton", {
			Position = UDim2.fromOffset((i - 1) * 104, 0),
			Size = UDim2.fromOffset(96, 34),
			BackgroundColor3 = H.c.deep,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Font = Enum.Font.GothamBold,
			Text = name,
			TextSize = 13,
			TextColor3 = H.c.muted,
		}, tabbar)
		H.round(b, 9)
		H.tab_buttons[i] = b
		b.MouseButton1Click:Connect(function()
			H.show_page(i)
		end)
	end

	-- page area
	local pageHost = H.make("Frame", {
		Position = UDim2.fromOffset(20, 100),
		Size = UDim2.new(1, -40, 1, -112),
		BackgroundTransparency = 1,
	}, card)
	H.page_host = pageHost
	H.pages = {}

	-- scripts page -----------------------------------------------------------
	local scripts = page_frame(pageHost)
	H.pages[1] = scripts

	local search = H.make("Frame", {
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = H.c.field,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, scripts)
	H.round(search, 9)
	H.outline(search, H.c.stroke, 1, 0.9)

	local search_box = H.make("TextBox", {
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -28, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		PlaceholderText = "Search scripts...",
		PlaceholderColor3 = H.c.muted,
		Text = "",
		TextColor3 = H.c.text,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	}, search)

	local list = H.make("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 1, -48 - 120),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = H.c.stroke,
		ScrollBarImageTransparency = 0.6,
	}, scripts)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	H.script_list = list

	local list_pad = Instance.new("UIPadding")
	list_pad.PaddingTop = UDim.new(0, 2)
	list_pad.Parent = list

	-- empty state lives outside the scrolling list so UIListLayout can't move it
	local empty_wrap = H.make("Frame", {
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 1, -48 - 120),
		BackgroundTransparency = 1,
		Visible = false,
	}, scripts)
	H.empty_wrap = empty_wrap

	local _, empty_title, empty_sub = empty_state(empty_wrap, "No scripts online", "New scripts drop soon. Hit refresh in a minute.")
	H.empty_title = empty_title
	H.empty_sub = empty_sub

	local refresh = H.text_button(empty_wrap, "Refresh")
	refresh.AnchorPoint = Vector2.new(0.5, 0.5)
	refresh.Position = UDim2.new(0.5, 0, 0.44, 84)
	refresh.Size = UDim2.fromOffset(96, 30)
	refresh.TextSize = 12
	refresh.MouseButton1Click:Connect(function()
		H.render_scripts()
	end)

	-- console
	local console = H.make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 108),
		BackgroundColor3 = H.c.field,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
	}, scripts)
	H.round(console, 10)
	H.outline(console, H.c.stroke, 1, 0.9)

	local console_head = H.label(console, "CONSOLE", 14, H.c.muted, true)
	console_head.Position = UDim2.fromOffset(12, 8)
	console_head.Size = UDim2.new(1, -24, 0, 14)
	console_head.TextSize = 10

	local lines = H.make("ScrollingFrame", {
		Position = UDim2.fromOffset(12, 26),
		Size = UDim2.new(1, -24, 1, -34),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = H.c.stroke,
	}, console)
	local lines_layout = Instance.new("UIListLayout")
	lines_layout.Padding = UDim.new(0, 2)
	lines_layout.Parent = lines
	H.console_lines = lines

	H.render_console = function()
		for _, child in next, lines:GetChildren() do
			if child:IsA("TextLabel") then
				child:Destroy()
			end
		end
		for i, entry in next, H.logs do
			local l = H.label(lines, entry.text, 14, entry.color)
			l.Size = UDim2.new(1, 0, 0, 14)
			l.TextSize = 11
			l.TextTruncate = Enum.TextTruncate.AtEnd
			l.LayoutOrder = i
		end
		lines.CanvasSize = UDim2.new(0, 0, 0, #H.logs * 16)
		lines.CanvasPosition = Vector2.new(0, math.max(0, #H.logs * 16 - lines.AbsoluteSize.Y))
	end

	-- script cards -----------------------------------------------------------
	H.render_scripts = function()
		for _, child in next, list:GetChildren() do
			if child:IsA("Frame") or child:IsA("TextButton") then
				child:Destroy()
			end
		end

		local query = search_box.Text:lower()
		local shown = 0

		for _, entry in next, H.scripts do
			if H.script_matches(entry) and (query == "" or entry.name:lower():find(query, 1, true)) then
				shown += 1
				local row = H.make("Frame", {
					Size = UDim2.new(1, -6, 0, 58),
					BackgroundColor3 = H.c.field,
					BackgroundTransparency = 0.05,
					BorderSizePixel = 0,
					LayoutOrder = shown,
				}, list)
				H.round(row, 10)
				H.outline(row, H.c.stroke, 1, 0.9)

				local gem = H.make("Frame", {
					Position = UDim2.fromOffset(14, 20),
					Size = UDim2.fromOffset(18, 18),
					BackgroundColor3 = H.c.accent,
					BackgroundTransparency = 0.25,
					BorderSizePixel = 0,
					Rotation = 45,
				}, row)
				H.round(gem, 4)

				local name = H.label(row, entry.name, 18, H.c.text, true)
				name.Position = UDim2.fromOffset(46, 10)
				name.Size = UDim2.new(1, -190, 0, 18)
				name.TextSize = 13

				local meta = H.label(row, (entry.game or "Universal") .. (entry.verified and "  \u{2713}" or ""), 14, H.c.muted)
				meta.Position = UDim2.fromOffset(46, 30)
				meta.Size = UDim2.new(1, -190, 0, 14)
				meta.TextSize = 11

				local run = H.make("TextButton", {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -12, 0.5, 0),
					Size = UDim2.fromOffset(84, 30),
					BackgroundColor3 = H.c.deep,
					BackgroundTransparency = 0.05,
					BorderSizePixel = 0,
					AutoButtonColor = false,
					Font = Enum.Font.GothamBold,
					Text = "Execute",
					TextColor3 = H.c.text,
					TextSize = 12,
				}, row)
				H.round(run, 8)
				H.outline(run, H.c.stroke, 1, 0.65)
				run.MouseButton1Click:Connect(function()
					H.run_script(entry)
				end)
			end
		end

		list.CanvasSize = UDim2.new(0, 0, 0, math.max(0, shown * 66))

		H.empty_wrap.Visible = (shown == 0)
		if shown == 0 then
			if query == "" then
				H.empty_title.Text = "No scripts online"
				H.empty_sub.Text = "New scripts drop soon. Hit refresh in a minute."
			else
				H.empty_title.Text = "No scripts match"
				H.empty_sub.Text = "Try a different search."
			end
		end
	end

	search_box:GetPropertyChangedSignal("Text"):Connect(function()
		H.render_scripts()
	end)

	-- favourites page --------------------------------------------------------
	local favs = page_frame(pageHost)
	H.pages[2] = favs
	empty_state(favs, "Nothing starred yet", "Star a script and it lands here.")

	-- settings page ----------------------------------------------------------
	local settings = page_frame(pageHost)
	H.pages[3] = settings

	local key_row = H.make("Frame", {
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundColor3 = H.c.field,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
	}, settings)
	H.round(key_row, 10)
	H.outline(key_row, H.c.stroke, 1, 0.9)

	local key_title = H.label(key_row, "License key", 16, H.c.text, true)
	key_title.Position = UDim2.fromOffset(14, 10)
	key_title.Size = UDim2.new(1, -150, 0, 16)
	key_title.TextSize = 12

	local masked = H.label(key_row, "", 14, H.c.muted)
	masked.Position = UDim2.fromOffset(14, 30)
	masked.Size = UDim2.new(1, -150, 0, 14)
	masked.TextSize = 11

	local reset = H.text_button(key_row, "Reset key")
	reset.AnchorPoint = Vector2.new(1, 0.5)
	reset.Position = UDim2.new(1, -12, 0.5, 0)
	reset.Size = UDim2.fromOffset(96, 30)
	reset.TextSize = 12

	local stored = H.load_saved_key() or H.active_key or ""
	if #stored > 2 then
		masked.Text = stored:sub(1, 2) .. string.rep("\u{2022}", math.min(10, #stored - 2))
	else
		masked.Text = stored
	end

	reset.MouseButton1Click:Connect(function()
		H.clear_key()
		H.active_key = nil
		H.cleanup()
		H.build_root()
		H.build_key_gate(H.build_hub)
	end)

	local note = H.label(settings, "Oberon Hub 0.1  \u{00B7}  github.com/your-name/oberon-hub", 16, H.c.muted)
	note.Position = UDim2.fromOffset(0, 68)
	note.Size = UDim2.new(1, 0, 0, 16)
	note.TextSize = 11

	-- boot page
	H.show_page = function(index)
		for i, page in next, H.pages do
			page.Visible = (i == index)
		end
		for i, b in next, H.tab_buttons do
			local active = (i == index)
			b.TextColor3 = active and H.c.text or H.c.muted
			b.BackgroundTransparency = active and 0.75 or 1
		end
	end

	H.render_scripts()
	H.show_page(1)
	H.log("Oberon Hub ready", H.c.green)
end

-- ===== main.lua =====
-- Oberon Hub / entry point
-- Boots the GUI, then either opens the hub (saved key) or the key gate.

local previous = _G.OberonHub
if previous and typeof(previous.cleanup) == "function" then
	pcall(previous.cleanup)
end

local parent = H.parent_gui()
for _, child in next, parent:GetChildren() do
	if child:IsA("ScreenGui") and child.Name == "OberonHub" then
		child:Destroy()
	end
end

H.build_root()

local saved = H.load_saved_key()
if saved and H.key_valid(saved) then
	H.active_key = saved
	H.build_hub()
else
	H.build_key_gate(H.build_hub)
end


