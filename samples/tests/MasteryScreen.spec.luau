--!strict
local Logic = require("../src/MasteryScreen")

return {
	["the bar fills to the cap and a tap finds its rank"] = function()
		assert(Logic.barShare(10, 0, 30) == 1 / 3 and Logic.barShare(30, 1, 30) == 1, "share")
		assert(Logic.barShare(22, 0.5, 30) == 22.5 / 30, "progress counts")
		for rank = 1, 30 do
			assert(Logic.barRank(rank / 30, 30) == rank, `rank {rank}`)
		end
		assert(Logic.barRank(-1, 30) == 1 and Logic.barRank(2, 30) == 30, "clamped")
	end,
	["the path runs perk to perk and a tap finds its rank"] = function()
		local ranks = { 1, 5, 10, 15, 20, 25, 30, 35, 40 }
		assert(Logic.pathAt(ranks, 1) == 0 and Logic.pathAt(ranks, 5) == 1 and Logic.pathAt(ranks, 40) == 8, "at perks")
		assert(Logic.pathAt(ranks, 12.5) == 2.5 and Logic.pathAt(ranks, 99) == 8, "between and past")
		for rank = 1, 40 do
			assert(Logic.pathRank(ranks, Logic.pathAt(ranks, rank)) == rank, `rank {rank}`)
		end
	end,
}
