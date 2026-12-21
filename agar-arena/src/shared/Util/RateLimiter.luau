--!strict
--[[
	RateLimiter
	Token bucket per key (usually a Player). The server uses one per remote to drop
	floods before doing any work.

		local limiter = RateLimiter.new(30, 12) -- 30 per second, bursts of 12
		if not limiter:Allow(player) then return end
		limiter:Forget(player) -- when the player leaves
]]

type Bucket = { Tokens: number, Last: number }

local RateLimiter = {}
RateLimiter.__index = RateLimiter

export type RateLimiter = typeof(setmetatable(
	{} :: {
		_rate: number,
		_burst: number,
		_clock: () -> number,
		_buckets: { [any]: Bucket },
	},
	RateLimiter
))

-- `clock` can be replaced in tests; it defaults to os.clock.
function RateLimiter.new(ratePerSecond: number, burst: number, clock: (() -> number)?): RateLimiter
	return setmetatable({
		_rate = ratePerSecond,
		_burst = burst,
		_clock = clock or os.clock,
		_buckets = {},
	}, RateLimiter)
end

function RateLimiter.Allow(self: RateLimiter, key: any): boolean
	local now = self._clock()
	local bucket = self._buckets[key]
	if bucket == nil then
		bucket = { Tokens = self._burst, Last = now }
		self._buckets[key] = bucket
	end
	bucket.Tokens = math.min(self._burst, bucket.Tokens + (now - bucket.Last) * self._rate)
	bucket.Last = now
	if bucket.Tokens < 1 then
		return false
	end
	bucket.Tokens -= 1
	return true
end

function RateLimiter.Forget(self: RateLimiter, key: any)
	self._buckets[key] = nil
end

return RateLimiter
