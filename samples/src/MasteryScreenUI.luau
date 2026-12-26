--!strict
-- The mastery screen (Design/Mastery.md "UI and feedback"): the equipped weapon with its rank bar and
-- three perks, its family's perks on one path, and titles. Tap a perk for one line and its on/off
-- switch, the bar or the path for what a rank gives, the totals for every stat. MasteryController
-- owns the state and the requests; this only draws. Words, icons and layout: Data/MasteryScreen.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Armory = require(ReplicatedStorage.Shared.Logic.Armory)
local Data = require(ReplicatedStorage.Shared.Data.MasteryScreen)
local Feedback = require(ReplicatedStorage.Shared.Data.Feedback)
local HudLayout = require(ReplicatedStorage.Shared.Data.HudLayout)
local Logic = require(ReplicatedStorage.Shared.Logic.MasteryScreen)
local Mastery = require(ReplicatedStorage.Shared.Logic.Mastery)
local MasteryData = require(ReplicatedStorage.Shared.Data.Mastery)
local MasteryPerks = require(ReplicatedStorage.Shared.Logic.MasteryPerks)
local Titles = require(ReplicatedStorage.Shared.Logic.Titles)
local TitlesData = require(ReplicatedStorage.Shared.Data.Titles)
local TouchHud = require(script.Parent.TouchHud)
local WeaponMeshes = require(ReplicatedStorage.Shared.Data.WeaponMeshes)
local Weapons = require(ReplicatedStorage.Shared.Data.Weapons)

local MasteryScreen = {}

-- Ranks with progress to the next (0 to 1), and the family passive in use ("" for none).
export type State = {
	weapon: string,
	familyRank: number,
	familyProgress: number,
	weaponRank: number,
	weaponProgress: number,
	passive: string,
}
export type Callbacks = {
	switch: (id: string) -> (),
	passive: (id: string) -> (),
	title: (id: string) -> (),
	close: () -> (),
}
type Page = "weapon" | "family" | "titles"
type Pick = { perk: MasteryPerks.Perk?, rank: number?, stats: boolean? }
type Look = "on" | "off" | "locked"

local cfg: MasteryPerks.Config = MasteryData
local ANIM = Data.ANIM
local WIDTH = Data.WIDTH
local FAMILY_CAP = math.min(MasteryData.TRACKS.family.cap, MasteryData.TRACKS.family.max)
local WEAPON_CAP = math.min(MasteryData.TRACKS.weapon.cap, MasteryData.TRACKS.weapon.max)

local player = Players.LocalPlayer
local callbacks: Callbacks
local menu: ScreenGui
local backdrop: ScreenGui
local panel: Frame
local tabs: Frame
local body: Frame
local state: State? = nil
local page: Page = "weapon"
local pick: Pick? = nil
-- The perk whose switch was just pressed: its medal flashes on the next draw.
local flashing: string? = nil
local swaying: { part: BasePart, home: CFrame }? = nil

local function rgb(value: { number }): Color3
	return Color3.fromRGB(value[1], value[2], value[3])
end

local C: { [string]: Color3 } = {}
for name, value in Data.COLORS :: { [string]: { number } } do
	C[name] = rgb(value)
end

local function scaleOf(): number
	local scale = panel:FindFirstChildOfClass("UIScale")
	return if scale then scale.Scale else 1
end

local function box(parent: Instance, x: number, y: number, w: number, h: number, color: Color3?, radius: number?): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	if color then
		f.BackgroundColor3 = color
	else
		f.BackgroundTransparency = 1
	end
	if radius then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, radius)
		c.Parent = f
	end
	f.Parent = parent
	return f
end

-- A UIStroke's thickness ignores UIScale, so it is scaled here.
local function stroke(parent: Instance, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color
	s.Thickness = math.max(thickness * scaleOf(), 1)
	s.Parent = parent
	return s
end

local function golden(parent: Instance)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(C.fillTop, C.fillBottom)
	g.Parent = parent
end

-- Text whose middle line is at `y`; `x` is its left, middle or right by `align`.
local function text(
	parent: Instance,
	x: number,
	y: number,
	size: number,
	value: string,
	color: Color3,
	align: Enum.TextXAlignment?,
	width: number?
): TextLabel
	local l = Instance.new("TextLabel")
	local side = align or Enum.TextXAlignment.Center
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = size
	l.TextColor3 = color
	l.Text = value
	l.TextXAlignment = side
	l.AnchorPoint = Vector2.new(
		if side == Enum.TextXAlignment.Left then 0 elseif side == Enum.TextXAlignment.Right then 1 else 0.5,
		0.5
	)
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(width or 300, size + 6)
	l.Parent = parent
	return l
end

local function icon(parent: Instance, id: string, x: number, y: number, size: number, color: Color3): ImageLabel
	local i = Instance.new("ImageLabel")
	local index = (table.find(Data.ICONS, id) or table.find(Data.ICONS, "info") or 1) - 1
	i.BackgroundTransparency = 1
	i.Image = Data.IMAGES.icons
	i.ImageColor3 = color
	i.ImageRectSize = Vector2.new(Data.ICON_SIZE, Data.ICON_SIZE)
	i.ImageRectOffset = Vector2.new(index % Data.ICON_COLUMNS, index // Data.ICON_COLUMNS) * Data.ICON_SIZE
	i.AnchorPoint = Vector2.new(0.5, 0.5)
	i.Position = UDim2.fromOffset(x, y)
	i.Size = UDim2.fromOffset(size, size)
	i.Parent = parent
	return i
end

-- One cell of the parts sheet (0 gold, 1 iron, 2 glow, 3 ring), centred, on `image`.
local function part(image: ImageLabel | ImageButton, cell: number, x: number, y: number, w: number, h: number)
	image.BackgroundTransparency = 1
	image.Image = Data.IMAGES.parts
	image.ImageRectSize = Vector2.new(Data.PART_SIZE, Data.PART_SIZE)
	image.ImageRectOffset = Vector2.new(cell % 2, cell // 2) * Data.PART_SIZE
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromOffset(x, y)
	image.Size = UDim2.fromOffset(w, h)
end

local function glow(parent: Instance, x: number, y: number, w: number, h: number, transparency: number): ImageLabel
	local g = Instance.new("ImageLabel")
	part(g, 2, x, y, w, h)
	g.ImageTransparency = transparency
	g.Parent = parent
	return g
end

local function button(parent: Instance, x: number, y: number, w: number, h: number, onPress: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.Text = ""
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.Activated:Connect(function()
		onPress()
	end)
	b.Parent = parent
	return b
end

local function lookOf(now: State, perk: MasteryPerks.Perk, rank: number): Look
	if rank < perk.rank or perk.built == false then
		return "locked"
	elseif perk.passive then
		return if now.passive == perk.passive then "on" else "off"
	end
	local switched = MasteryPerks.parseVariants(player:GetAttribute("MasteryVariants"))
	return if MasteryPerks.isOn(perk, switched) then "on" else "off"
end

local function nameOf(perk: MasteryPerks.Perk): string
	return if perk.passive then cfg.PASSIVES[perk.passive].name else perk.name or "?"
end

local function wordsOf(perk: MasteryPerks.Perk, weapon: string): string
	local id = perk.id or perk.passive or ""
	local on = Data.WORDS_ON[weapon]
	return on and on[id] or Data.WORDS[id] or MasteryPerks.text(cfg, perk, weapon)
end

local function percent(value: number): string
	return `{math.round(value * 1000) / 10}%`
end

-- What reaching `rank` on this page's track gives, in a few words.
local function rankGives(track: Page, rank: number, resource: string): string
	local a = if track == "weapon" then Mastery.statsAt(cfg, 0, rank - 1) else Mastery.statsAt(cfg, rank - 1, 0)
	local b = if track == "weapon" then Mastery.statsAt(cfg, 0, rank) else Mastery.statsAt(cfg, rank, 0)
	local parts = {}
	local function add(delta: number, label: string)
		if delta > 1e-6 then
			table.insert(parts, `+{percent(delta)} {label}`)
		end
	end
	add(b.damage - a.damage + b.weapon - a.weapon, "damage")
	add(b.health - a.health, "health")
	add(b.critChance - a.critChance, "crit chance")
	add(b.critDamage - a.critDamage, "crit damage")
	add(b.cooldowns - a.cooldowns, "faster moves")
	if b.resourceHold > a.resourceHold then
		table.insert(parts, `{resource} lasts {b.resourceHold - a.resourceHold} s longer`)
	end
	return table.concat(parts, ", ")
end

local redraw: (animate: boolean) -> ()

local function choose(new: Pick)
	pick = new
	redraw(false)
end

-- A round perk badge with its check or lock. `order` staggers the pop as a page opens.
local function medal(
	parent: Instance,
	x: number,
	y: number,
	radius: number,
	id: string,
	look: Look,
	chosen: boolean,
	order: number?,
	onPress: (() -> ())?
)
	local size = radius * Data.PART_SIZE / Data.PART_RADIUS
	local holder = box(parent, x, y, 0, 0)
	if look == "on" or chosen then
		local wide = radius * (if chosen then 4.4 else 3.4)
		glow(holder, 0, 0, wide, wide, if chosen then 0.1 else 0.5)
	end
	if chosen then
		local ring = Instance.new("ImageLabel")
		part(ring, 3, 0, 0, radius * 2.9, radius * 2.9)
		ring.Parent = holder
	end
	local face = Instance.new("ImageButton")
	part(face, if look == "on" then 0 else 1, 0, 0, size, size)
	face.AutoButtonColor = onPress ~= nil
	face.Active = onPress ~= nil
	face.Parent = holder
	local tint = if look == "on" then C.iconOn elseif look == "off" then C.iconOff else C.iconLocked
	icon(holder, id, 0, 0, radius * 1.3, tint)
	if look ~= "off" then
		local r = radius * 0.34
		local badge =
			box(holder, radius * 0.78 - r, radius * 0.78 - r, r * 2, r * 2, if look == "on" then C.on else C.button, r)
		stroke(badge, if look == "on" then C.trackEdge else C.faded, 2)
		icon(badge, if look == "on" then "check" else "lock", r, r, r * 1.5, C.ink)
	end
	if onPress then
		face.Activated:Connect(function()
			onPress()
		end)
	end
	if order then
		local pop = Instance.new("UIScale")
		pop.Scale = 0
		pop.Parent = holder
		local info =
			TweenInfo.new(ANIM.pop, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, order * ANIM.popEvery)
		TweenService:Create(pop, info, { Scale = 1 }):Play()
	elseif flashing == id then
		local burst = glow(holder, 0, 0, radius * 3, radius * 3, 0)
		TweenService:Create(burst, TweenInfo.new(ANIM.flash), {
			Size = UDim2.fromOffset(radius * 8, radius * 8),
			ImageTransparency = 1,
		}):Play()
	end
end

-- The box at the bottom: the picked perk with its switch, a rank, or every stat.
local function drawInfo(now: State, height: number, rank: number, key: string)
	local chosen = pick
	if not chosen then
		return
	end
	local tall = 116
	local holder = box(body, 36, height - 24 - tall, WIDTH - 72, tall, C.panel, 10)
	stroke(holder, C.outline, 3)
	local left, resource = 140, Data.RESOURCES[key] or "Energy"
	local function lines(title: string, words: string, width: number)
		text(holder, left, 42, 30, title, C.gold, Enum.TextXAlignment.Left, width)
		local line = text(holder, left, 80, 23, words, C.ink, Enum.TextXAlignment.Left, width)
		line.Font = Enum.Font.GothamMedium
		line.TextScaled = true
		local most = Instance.new("UITextSizeConstraint")
		most.MaxTextSize = 23
		most.Parent = line
	end
	local perk = chosen.perk
	if chosen.stats then
		local stats = Mastery.statsAt(cfg, now.familyRank, now.weaponRank)
		icon(holder, "info", 72, 58, 64, C.gold)
		lines(
			"All your bonuses",
			`+{percent(stats.critChance)} crit chance,  +{percent(stats.critDamage)} crit damage,  {percent(
				stats.cooldowns
			)} faster moves,  {resource} lasts {stats.resourceHold} s longer`,
			1060
		)
		return
	elseif chosen.rank then
		icon(holder, if chosen.rank <= rank then "check" else "lock", 72, 58, 58, C.gold)
		lines(
			`Rank {chosen.rank}`,
			`{rankGives(page, chosen.rank, resource)}{if chosen.rank <= rank then "" else "  (not reached yet)"}`,
			1060
		)
		return
	elseif not perk then
		return
	end

	local look = lookOf(now, perk, rank)
	medal(holder, 72, 58, 34, perk.id or perk.passive or "", look, false)
	local fighting = player:GetAttribute("InCombat") == true
	lines(
		nameOf(perk),
		if look ~= "locked" and fighting then "You can switch this after the fight." else wordsOf(perk, now.weapon),
		850
	)
	if look == "locked" then
		text(holder, WIDTH - 104, 58, 24, `Rank {perk.rank}`, C.faded, Enum.TextXAlignment.Right, 200)
		return
	end
	local on = look == "on"
	local w, h = 172, 76
	local switch = button(holder, WIDTH - 72 - w - 24, (tall - h) / 2, w, h, function()
		if player:GetAttribute("InCombat") == true then
			return
		end
		flashing = perk.id or perk.passive
		if perk.passive then
			callbacks.passive(if on then MasteryPerks.NO_PASSIVE else perk.passive)
		elseif perk.id then
			callbacks.switch(perk.id)
		end
	end)
	switch.BackgroundTransparency = if fighting then 0.5 else 0
	switch.BackgroundColor3 = if on then C.on else C.off
	switch.AutoButtonColor = not fighting
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = switch
	stroke(switch, if on then C.on:Lerp(Color3.new(1, 1, 1), 0.45) else C.faded, 3)
	local knob = h - 16
	box(switch, if on then w - knob - 8 else 8, 8, knob, knob, Color3.new(1, 1, 1), knob / 2)
	text(switch, if on then 58 else w - 58, h / 2, 28, if on then "ON" else "OFF", C.ink, nil, 80)
end

-- The weapon's rank, and what the next one gives.
local function drawRank(rank: number, cap: number, key: string)
	text(body, 60, 118, 52, `Rank {rank}`, C.ink, Enum.TextXAlignment.Left, 420)
	local nextLine = if rank < cap
		then `Next rank: {rankGives(page, rank + 1, Data.RESOURCES[key] or "Energy")}`
		else "Highest rank for now"
	local label = text(body, 62, 163, 21, nextLine, C.soft, Enum.TextXAlignment.Left, 440)
	label.TextTruncate = Enum.TextTruncate.AtEnd
end

local function templateOf(id: string): BasePart?
	local weapon = Weapons.WEAPONS[id]
	local mesh = if weapon and weapon.mesh then WeaponMeshes[weapon.mesh] else nil
	local name = if mesh then mesh.template elseif id == Weapons.STARTER then Feedback.BLADE.template else nil
	local found = if name then ReplicatedStorage:FindFirstChild(name) else nil
	return if found and found:IsA("BasePart") then found else nil
end

-- The weapon lying across the page, seen from far off so it stays flat, as `view` places it.
local function drawWeapon(id: string, view: Data.View, middle: number, transparency: number)
	local template = templateOf(id)
	if not template then
		return
	end
	local tall = 520
	local window = Instance.new("ViewportFrame")
	window.BackgroundTransparency = 1
	window.Position = UDim2.fromOffset(0, middle - tall / 2)
	window.Size = UDim2.fromOffset(WIDTH, tall)
	window.Ambient = Color3.fromRGB(168, 160, 150)
	window.LightColor = Color3.fromRGB(255, 244, 226)
	window.LightDirection = Vector3.new(-0.4, -1, -0.9)
	window.ImageTransparency = transparency
	local model = template:Clone()
	model.Anchored = true
	local perStud = view.length / model.Size.Y
	local turn = if view.flip then math.rad(90) else math.rad(-90)
	local home = CFrame.new((view.left + view.length / 2 - WIDTH / 2) / perStud, 0, 0) * CFrame.Angles(0, 0, turn)
	model.CFrame = home
	model.Parent = window
	local camera = Instance.new("Camera")
	camera.FieldOfView = 6
	camera.CFrame = CFrame.new(0, 0, tall / perStud / 2 / math.tan(math.rad(3)))
	camera.Parent = window
	window.CurrentCamera = camera
	window.Parent = body
	swaying = { part = model, home = home }
end

local function isPicked(perk: MasteryPerks.Perk): boolean
	local current = pick
	return current ~= nil and current.perk == perk
end

local function perkPick(perk: MasteryPerks.Perk): () -> ()
	return function()
		choose({ perk = perk })
	end
end

local function drawWeaponPage(now: State, height: number, animate: boolean)
	local view = Data.VIEWS[now.weapon] or Data.DEFAULT_VIEW
	local entry = Weapons.WEAPONS[now.weapon]
	local middle = height - 328
	local medalY = 206 - (Data.HEIGHT - height) * 0.35
	glow(body, WIDTH / 2, middle, 1280, 380, 0.55)
	drawWeapon(now.weapon, view, middle, 0)
	drawRank(now.weaponRank, WEAPON_CAP, Armory.familyKey(entry.family))

	local from, to = view.bar[1], view.bar[2]
	local long = to - from
	local track = box(body, from - 4, middle - 14, long + 8, 28, C.track, 14)
	stroke(track, C.trackEdge, 3)
	local share = Logic.barShare(now.weaponRank, now.weaponProgress, WEAPON_CAP)
	local fill = box(track, 4, 4, math.max(long * share, 20), 20, Color3.new(1, 1, 1), 10)
	golden(fill)
	local shine = box(fill, 8, 3, 0, 5, Color3.new(1, 1, 1), 3)
	shine.Size = UDim2.new(1, -16, 0, 5)
	shine.BackgroundTransparency = 0.55
	if animate then
		local full = fill.Size
		fill.Size = UDim2.fromOffset(20, 20)
		TweenService
			:Create(fill, TweenInfo.new(ANIM.fill, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = full })
			:Play()
	end
	local tap: TextButton
	tap = button(body, from, middle - 34, long, 68, function() end)
	tap.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			local at = (input.Position.X - tap.AbsolutePosition.X) / tap.AbsoluteSize.X
			choose({ rank = Logic.barRank(at, WEAPON_CAP) })
		end
	end)

	for index, perk in cfg.WEAPON_PERKS[now.weapon] or {} do
		local x = from + long * perk.rank / WEAPON_CAP
		local look = lookOf(now, perk, now.weaponRank)
		local reached = look ~= "locked"
		box(body, x - 3.5, medalY + 50, 7, middle - medalY - 60, if reached then C.pathFill else C.off)
		local dot = box(body, x - 13, middle - 13, 26, 26, if reached then C.pathFill else C.button, 13)
		stroke(dot, if reached then C.iconOn else C.faded, 3)
		local chosen = isPicked(perk)
		medal(body, x, medalY, 50, perk.id or "", look, chosen, if animate then index else nil, perkPick(perk))
		text(body, x, medalY - 80, 24, nameOf(perk), if reached then C.gold else C.faded, nil, 210)
		if not reached then
			text(body, x + 70, medalY, 20, `Rank {perk.rank}`, C.faded, Enum.TextXAlignment.Left, 110)
		elseif look == "off" then
			text(body, x + 70, medalY, 20, "Off", C.faded, Enum.TextXAlignment.Left, 60)
		end
	end
end

local function drawFamilyPage(now: State, height: number, animate: boolean)
	local entry = Weapons.WEAPONS[now.weapon]
	local key = Armory.familyKey(entry.family)
	local perks = cfg.FAMILY_PERKS[key] or {}
	local view = Data.VIEWS[now.weapon] or Data.DEFAULT_VIEW
	local roomy = math.clamp((height - 630) / 100, 0, 1)
	local radius = 40 + 8 * roomy
	local top, bottom = 160 + 26 * roomy, 345 + 79 * roomy
	drawWeapon(now.weapon, view, (top + bottom) / 2 + 40, 0.86)
	drawRank(now.familyRank, FAMILY_CAP, key)

	-- Four perks on the top row, then round the bend and back along the bottom.
	local TOP, firstX, turnX, stepTop, stepBottom = 4, 560, 1160, 200, 250
	local ranks = {}
	for _, perk in perks do
		table.insert(ranks, perk.rank)
	end
	if #ranks <= TOP then
		return
	end
	local done = Logic.pathAt(ranks, now.familyRank + now.familyProgress)
	local thick, bend = 18, (bottom - top) / 2
	local lastX = turnX - (#ranks - TOP - 1) * stepBottom
	local clip = box(body, turnX, top - 14, WIDTH - turnX, bottom - top + 28)
	clip.ClipsDescendants = true
	local hoop = box(clip, -bend + thick / 2, 14 + thick / 2, bend * 2 - thick, bend * 2 - thick, nil, bend)
	local round = stroke(hoop, Color3.new(1, 1, 1), thick)
	local turned = math.clamp(done - (TOP - 1), 0, 1)
	local cut = math.clamp((1 - math.cos(math.pi * turned)) / 2, 0.001, 0.998)
	local paint = Instance.new("UIGradient")
	paint.Rotation = 90
	paint.Color = if turned >= 1
		then ColorSequence.new(C.pathFill)
		elseif turned <= 0 then ColorSequence.new(C.pathTrack)
		else ColorSequence.new({
			ColorSequenceKeypoint.new(0, C.pathFill),
			ColorSequenceKeypoint.new(cut, C.pathFill),
			ColorSequenceKeypoint.new(cut + 0.001, C.pathTrack),
			ColorSequenceKeypoint.new(1, C.pathTrack),
		})
	paint.Parent = round
	box(body, firstX, top - thick / 2, turnX - firstX, thick, C.pathTrack)
	box(body, lastX, bottom - thick / 2, turnX - lastX, thick, C.pathTrack)
	local topLong = math.clamp(done, 0, TOP - 1) * stepTop
	local topFill = box(body, firstX, top - thick / 2, topLong, thick, C.pathFill)
	local back = math.clamp(done - TOP, 0, #ranks - TOP - 1) * stepBottom
	box(body, turnX - back, bottom - thick / 2, back, thick, C.pathFill)
	if animate then
		local full = topFill.Size
		topFill.Size = UDim2.fromOffset(0, thick)
		TweenService
			:Create(topFill, TweenInfo.new(ANIM.fill, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = full })
			:Play()
	end

	-- Taps on the rows between the medals: `at` turns the tap's share into a place on the path.
	local function tapRow(x: number, y: number, w: number, h: number, at: (Vector2) -> number)
		local tap: TextButton
		tap = button(body, x, y, w, h, function() end)
		tap.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				local share = Vector2.new(input.Position.X, input.Position.Y) - tap.AbsolutePosition
				choose({ rank = Logic.pathRank(ranks, at(share / tap.AbsoluteSize)) })
			end
		end)
	end
	tapRow(firstX, top - 26, turnX - firstX, 52, function(share)
		return share.X * (TOP - 1)
	end)
	tapRow(turnX + 60, top, WIDTH - turnX - 60, bottom - top, function(share)
		return TOP - 1 + math.acos(math.clamp(1 - 2 * share.Y, -1, 1)) / math.pi
	end)
	tapRow(lastX, bottom - 26, turnX - lastX, 52, function(share)
		return TOP + (1 - share.X) * (#ranks - TOP - 1)
	end)

	for index, perk in perks do
		local x = if index <= TOP then firstX + (index - 1) * stepTop else turnX - (index - TOP - 1) * stepBottom
		local y = if index <= TOP then top else bottom
		local look = lookOf(now, perk, now.familyRank)
		local chosen = isPicked(perk)
		local id = perk.id or perk.passive or ""
		medal(body, x, y, radius, id, look, chosen, if animate then index else nil, perkPick(perk))
		text(body, x, y + radius + 32, 20, nameOf(perk), if look == "locked" then C.faded else C.gold, nil, 210)
		if look ~= "on" then
			local under = if look == "locked" then `Rank {perk.rank}` else "Off"
			text(body, x, y + radius + 56, 18, under, C.faded, nil, 120)
		end
	end
end

local function drawTitlesPage()
	local owned = Titles.parse(player:GetAttribute("TitlesOwned"))
	local worn = player:GetAttribute("Title")
	text(body, 60, 122, 34, "Pick a title to wear under your name", C.ink, Enum.TextXAlignment.Left, 900)
	for index, title in TitlesData.TITLES do
		local column, row = (index - 1) % 2, (index - 1) // 2
		local has = owned[title.id] == true
		local on = has and worn == title.id
		local card = button(body, 60 + column * 600, 168 + row * 116, 580, 100, function()
			if has then
				callbacks.title(if on then "" else title.id)
			end
		end)
		card.BackgroundTransparency = 0
		card.BackgroundColor3 = C.panel
		card.AutoButtonColor = has
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = card
		stroke(card, if on then C.fillTop elseif has then C.outline else C.off, if on then 4 else 2)
		icon(card, "title", 56, 50, 56, if has then C.gold else C.iconLocked)
		text(card, 104, 36, 26, title.name, if has then C.gold else C.faded, Enum.TextXAlignment.Left, 300)
		local weapon = if title.weapon then Weapons.WEAPONS[title.weapon] else nil
		local family = title.family or ""
		local source = if weapon then weapon.name else `{string.upper(string.sub(family, 1, 1))}{string.sub(family, 2)}`
		text(card, 104, 68, 20, `{source} rank {title.rank}`, C.soft, Enum.TextXAlignment.Left, 300)
		if has then
			text(card, 556, 50, 24, if on then "Wearing" else "Wear", C.ink, Enum.TextXAlignment.Right, 140)
		else
			icon(card, "lock", 530, 50, 36, C.faded)
		end
	end
end

local function drawTop(now: State)
	tabs:ClearAllChildren()
	local entry = Weapons.WEAPONS[now.weapon]
	local names: { { page: Page, name: string } } = {
		{ page = "weapon", name = entry.name },
		{ page = "family", name = entry.family },
		{ page = "titles", name = "Titles" },
	}
	for index, item in names do
		local on = page == item.page
		local tab = button(tabs, (index - 1) * 196, 0, 184, 56, function()
			page = item.page
			pick = nil
			redraw(true)
		end)
		tab.BackgroundTransparency = 0
		tab.BackgroundColor3 = if on then Color3.new(1, 1, 1) else C.button
		tab.AutoButtonColor = not on
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = tab
		if on then
			golden(tab)
		end
		stroke(tab, if on then C.fillTop else C.outline, 2)
		text(tab, 92, 28, 22, item.name, if on then C.dark else C.soft, nil, 176)
	end

	local stats = Mastery.statsAt(cfg, now.familyRank, now.weaponRank)
	icon(body, "damage", 902, 50, 38, C.damage)
	local damage = (1 + stats.damage) * stats.weapon - 1
	text(body, 928, 50, 26, `+{math.round(damage * 100)}%`, C.ink, Enum.TextXAlignment.Left, 100)
	icon(body, "health", 1046, 50, 38, C.health)
	text(body, 1072, 50, 26, `+{math.round((stats.health - 1) * 100)}%`, C.ink, Enum.TextXAlignment.Left, 100)
	if page ~= "titles" then
		button(body, 880, 20, 290, 60, function()
			choose({ stats = true })
		end)
	end
	local close = button(body, 1206, 14, 72, 72, callbacks.close)
	close.Font = Enum.Font.GothamBold
	close.TextSize = 56
	close.TextColor3 = C.soft
	close.Text = "×"
end

redraw = function(animate: boolean)
	local now = state
	body:ClearAllChildren()
	swaying = nil
	if not now or not Weapons.WEAPONS[now.weapon] then
		return
	end
	local height = panel.Size.Y.Offset
	local key = Armory.familyKey(Weapons.WEAPONS[now.weapon].family)
	local perks: { MasteryPerks.Perk } = (
		if page == "weapon" then cfg.WEAPON_PERKS[now.weapon] else cfg.FAMILY_PERKS[key]
	) or {}
	local rank = if page == "weapon" then now.weaponRank else now.familyRank
	if not pick then
		-- The newest perk you have, or the first one coming.
		for _, perk in perks do
			if not pick or perk.rank <= rank then
				pick = { perk = perk }
			end
		end
	end
	if page == "weapon" then
		drawWeaponPage(now, height, animate)
	elseif page == "family" then
		drawFamilyPage(now, height, animate)
	else
		drawTitlesPage()
	end
	if page ~= "titles" then
		drawInfo(now, height, rank, key)
	end
	drawTop(now)
	flashing = nil
end

function MasteryScreen.isOpen(): boolean
	return panel.Visible
end

-- Redraws an open screen after the state or one of the player's attributes changed.
function MasteryScreen.refresh(new: State?)
	if new then
		if state and state.weapon ~= new.weapon then
			pick = nil
		end
		state = new
	end
	if panel.Visible then
		redraw(false)
	end
end

function MasteryScreen.setOpen(open: boolean)
	if open then
		TouchHud.fit(HudLayout.PANELS.mastery, panel, { tabs }, WIDTH, Data.HEIGHT, Data.FILL)
		local scale = panel:FindFirstChildOfClass("UIScale")
		local camera = Workspace.CurrentCamera
		if scale and camera and not TouchHud.isTouch() then
			local view = camera.ViewportSize
			scale.Scale = math.min(Data.MAX_SCALE, Data.FILL * view.X / WIDTH, (view.Y - 2 * 58) / Data.HEIGHT)
		end
		page = "weapon"
		pick = nil
	end
	panel.Visible = open
	backdrop.Enabled = open
	if open then
		redraw(true)
	else
		body:ClearAllChildren()
		swaying = nil
	end
end

function MasteryScreen.build(handlers: Callbacks)
	callbacks = handlers
	local playerGui = player:WaitForChild("PlayerGui")
	backdrop = Instance.new("ScreenGui")
	backdrop.Name = "MasteryBackdrop"
	backdrop.ResetOnSpawn = false
	backdrop.Enabled = false
	backdrop.DisplayOrder = 5
	backdrop.ScreenInsets = Enum.ScreenInsets.None
	local wall = Instance.new("ImageLabel")
	wall.Active = true
	wall.BorderSizePixel = 0
	wall.BackgroundColor3 = C.track
	wall.Image = Data.IMAGES.backdrop
	wall.ScaleType = Enum.ScaleType.Crop
	wall.Size = UDim2.fromScale(1, 1)
	wall.Parent = backdrop
	backdrop.Parent = playerGui

	menu = Instance.new("ScreenGui")
	menu.Name = "MasteryPanel"
	menu.ResetOnSpawn = false
	menu.DisplayOrder = 6
	menu.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	menu.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Visible = false
	panel.BackgroundTransparency = 1
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(WIDTH, Data.HEIGHT)
	Instance.new("UIScale").Parent = panel
	panel.Parent = menu
	body = box(panel, 0, 0, 0, 0)
	body.Size = UDim2.fromScale(1, 1)
	tabs = box(panel, 36, 22, 580, 56)
	tabs.ZIndex = 2
	menu.Parent = playerGui

	-- The weapon rocks slowly, so its facets catch the light.
	RunService.RenderStepped:Connect(function()
		local moving = swaying
		if moving then
			local angle = math.sin(os.clock() * 2 * math.pi / ANIM.sway) * math.rad(ANIM.swayDegrees)
			moving.part.CFrame = moving.home * CFrame.Angles(0, angle, 0)
		end
	end)
end

return MasteryScreen
