--!strict
-- The mastery screen's maths (Data/MasteryScreen): how far the weapon's bar and the family's path are
-- filled, and which rank a tap on them means. Pure, tested with Lune.
local MasteryScreen = {}

-- The weapon bar's fill, 0 to 1: rank r sits at r / cap, plus the progress to the next one.
function MasteryScreen.barShare(rank: number, progress: number, cap: number): number
	return if rank >= cap then 1 else math.clamp((rank + progress) / cap, 0, 1)
end

-- The rank nearest to `share` of the bar.
function MasteryScreen.barRank(share: number, cap: number): number
	return math.clamp(math.round(share * cap), 1, cap)
end

-- How far along the path rank `value` (with progress as the fraction) is: 0 at the first perk, 1 at
-- the second and so on. `ranks` are the perks' ranks in order.
function MasteryScreen.pathAt(ranks: { number }, value: number): number
	if value <= ranks[1] then
		return 0
	end
	for i = 1, #ranks - 1 do
		if value < ranks[i + 1] then
			return i - 1 + (value - ranks[i]) / (ranks[i + 1] - ranks[i])
		end
	end
	return #ranks - 1
end

-- The rank nearest to `at` on the path.
function MasteryScreen.pathRank(ranks: { number }, at: number): number
	local i = math.clamp(math.floor(at) + 1, 1, #ranks)
	local from, to = ranks[i], ranks[math.min(i + 1, #ranks)]
	return math.round(from + (to - from) * math.clamp(at - (i - 1), 0, 1))
end

return MasteryScreen
