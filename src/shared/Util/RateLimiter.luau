--!strict
--[[
	RateLimiter
	Token bucket keyed by any value (usually a Player). The server uses one per remote
	category to drop floods of requests before doing any expensive validation.

	local limiter = RateLimiter.new(30, 12) -- 30 requests/s sustained, bursts of 12
	if not limiter:Allow(player) then return end
	Players.PlayerRemoving:Connect(function(player) limiter:Forget(player) end)
]]

type Bucket = {
	tokens: number,
	last: number,
}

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

-- `clock` is injectable for deterministic tests; defaults to os.clock.
function RateLimiter.new(ratePerSecond: number, burst: number, clock: (() -> number)?): RateLimiter
	assert(ratePerSecond > 0, "RateLimiter rate must be positive")
	assert(burst >= 1, "RateLimiter burst must be at least 1")
	return setmetatable({
		_rate = ratePerSecond,
		_burst = burst,
		_clock = clock or os.clock,
		_buckets = {},
	}, RateLimiter)
end

function RateLimiter.Allow(self: RateLimiter, key: any, cost: number?): boolean
	local now = self._clock()
	local price = cost or 1
	local bucket = self._buckets[key]
	if bucket == nil then
		bucket = { tokens = self._burst, last = now }
		self._buckets[key] = bucket
	else
		local elapsed = math.max(now - bucket.last, 0)
		bucket.tokens = math.min(self._burst, bucket.tokens + elapsed * self._rate)
		bucket.last = now
	end
	if bucket.tokens >= price then
		bucket.tokens -= price
		return true
	end
	return false
end

function RateLimiter.Forget(self: RateLimiter, key: any)
	self._buckets[key] = nil
end

return RateLimiter
