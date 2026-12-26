--!strict
-- Curved strands for the slash smear, from a clip's exported blade path (Data/SlashPaths).
-- Stepped strikes move the blade far between samples, so straight chords would look like a fan
-- of sticks: each segment is instead a cubic Bezier that follows a circle around `pivot` (the
-- shoulders). Vectors are { x, y, z } so Lune can test this without Roblox types.
local SlashArc = {}

export type Vec = { number }

export type Strand = {
	points: { Vec },
	-- Clip frame of each point.
	frames: { number },
	-- Unit direction of travel at each point.
	tangents: { Vec },
	-- The blade at each point, base to tip.
	blades: { Vec },
	-- Per segment i (points i to i + 1): the Bezier handle lengths at its start and end.
	handles: { { number } },
}

-- Samples closer than this to the previous one are a held frame and are dropped.
local HELD = 0.05

local function sub(a: Vec, b: Vec): Vec
	return { a[1] - b[1], a[2] - b[2], a[3] - b[3] }
end

local function scale(a: Vec, s: number): Vec
	return { a[1] * s, a[2] * s, a[3] * s }
end

local function dot(a: Vec, b: Vec): number
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

local function length(a: Vec): number
	return math.sqrt(dot(a, a))
end

local function unit(a: Vec): Vec
	local l = length(a)
	return if l > 1e-9 then scale(a, 1 / l) else { 0, 0, 0 }
end

local function lerp(a: Vec, b: Vec, t: number): Vec
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- Handle length that makes a cubic Bezier follow a circular arc of `angle` radians and `radius`.
function SlashArc.arcHandle(angle: number, radius: number): number
	return 4 / 3 * math.tan(angle / 4) * radius
end

-- The point `fraction` of the way from base (0) to tip (1) on every sample, held frames dropped,
-- with tangents and handles for a smooth curve through them.
function SlashArc.strand(base: { Vec }, tip: { Vec }, frames: { number }, fraction: number, pivot: Vec): Strand
	local points: { Vec } = {}
	local kept: { number } = {}
	local blades: { Vec } = {}
	for i, frame in frames do
		local point = lerp(base[i], tip[i], fraction)
		if #points == 0 or length(sub(point, points[#points])) > HELD then
			table.insert(points, point)
			table.insert(kept, frame)
			table.insert(blades, sub(tip[i], base[i]))
		end
	end

	local tangents: { Vec } = {}
	for i, point in points do
		local before = points[math.max(i - 1, 1)]
		local after = points[math.min(i + 1, #points)]
		local travel = sub(after, before)
		-- Along the circle around the pivot: drop the part of the travel that points at it.
		local radial = unit(sub(point, pivot))
		local along = sub(travel, scale(radial, dot(travel, radial)))
		tangents[i] = if length(along) > 1e-6 then unit(along) else unit(travel)
	end

	local handles: { { number } } = {}
	for i = 1, #points - 1 do
		local a, b = sub(points[i], pivot), sub(points[i + 1], pivot)
		local ra, rb = length(a), length(b)
		local chord = length(sub(points[i + 1], points[i]))
		local h = chord / 3
		if ra > 1e-6 and rb > 1e-6 then
			local angle = math.acos(math.clamp(dot(a, b) / (ra * rb), -1, 1))
			if angle > 1e-3 then
				h = SlashArc.arcHandle(angle, (ra + rb) / 2)
			end
		end
		handles[i] = { h, h }
	end

	return { points = points, frames = kept, tangents = tangents, blades = blades, handles = handles }
end

-- When each frame's part of the smear appears, in seconds after the hit: everything up to the hit
-- at once (the smear frame), the rest after hitstop at the clip's own pace.
function SlashArc.revealTime(frame: number, hitFrame: number, fps: number, hold: number, timeScale: number): number
	if frame <= hitFrame then
		return 0
	end
	return hold + (frame - hitFrame) / fps * timeScale
end

return SlashArc
