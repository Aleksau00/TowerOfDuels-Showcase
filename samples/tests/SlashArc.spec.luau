--!strict
local SlashArc = require("../src/SlashArc")

local function near(a: number, b: number, what: string, tolerance: number?)
	assert(math.abs(a - b) < (tolerance or 1e-6), `{what}: {a} ~= {b}`)
end

return {
	["sizes handles so a quarter circle stays round"] = function()
		near(SlashArc.arcHandle(math.pi / 2, 2), 2 * 0.5522847498, "quarter circle handle")
	end,
	["drops held frames and curves around the pivot"] = function()
		-- A quarter turn around the pivot, with frame 2 held on frame 3.
		local base = { { 1, 0, 0 }, { 0.7071, 0.7071, 0 }, { 0.7071, 0.7071, 0 }, { 0, 1, 0 } }
		local tip = { { 3, 0, 0 }, { 2.1213, 2.1213, 0 }, { 2.1213, 2.1213, 0 }, { 0, 3, 0 } }
		local strand = SlashArc.strand(base, tip, { 10, 11, 12, 13 }, 1, { 0, 0, 0 })
		assert(#strand.points == 3, `held frame not dropped: {#strand.points} points`)
		assert(strand.frames[2] == 11 and strand.frames[3] == 13, "kept the wrong frames")
		for i, t in strand.tangents do
			local p = strand.points[i]
			local radial = (p[1] * t[1] + p[2] * t[2] + p[3] * t[3]) / math.sqrt(p[1] ^ 2 + p[2] ^ 2 + p[3] ^ 2)
			near(radial, 0, `tangent {i} points at the pivot`, 1e-4)
			near(t[1] ^ 2 + t[2] ^ 2 + t[3] ^ 2, 1, `tangent {i} length`)
		end
		near(strand.handles[1][1], SlashArc.arcHandle(math.pi / 4, 3), "eighth-circle handle", 1e-4)
	end,
}
