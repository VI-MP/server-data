-- A preview is not a Derby car. Never use CreateVehicle here: it can become a normal
-- synchronized car and its async completion can outlive the resource that requested it.
local M = {}
DerbyGaragePreview = M

local function finite(n)
	return type(n) == 'number' and n == n and n > -math.huge and n < math.huge
end

local function invoke(fn, ...)
	if type(fn) ~= 'function' then return nil end
	local ok, value = pcall(fn, ...)
	if ok then return value end
	return nil
end

function M.new(adapter)
	local a = adapter or {}
	local ticket, entity, started
	local phase = 'idle'
	local self = {}

	local function setPhase(nextPhase)
		if phase ~= nextPhase then
			phase = nextPhase
			invoke(a.onStatus, phase)
		end
	end

	local function dispose()
		local oldTicket, oldEntity = ticket, entity
		ticket, entity, started = nil, nil, nil
		if oldEntity then
			invoke(a.closeCamera)
			invoke(a.destroy, oldEntity)
		end
		if oldTicket then invoke(a.cancel, oldTicket) end
	end

	local function fail()
		dispose()
		setPhase('unavailable')
		return false
	end

	function self.open(model, anchor)
		dispose()
		if math.type(model) ~= 'integer' or model == 0 or type(anchor) ~= 'table'
			or not finite(anchor.x) or not finite(anchor.y) or not finite(anchor.z)
			or (anchor.heading ~= nil and not finite(anchor.heading)) then return fail() end
		for _, name in ipairs({'begin', 'poll', 'cancel', 'destroy', 'exists', 'openCamera', 'closeCamera', 'time'}) do
			if type(a[name]) ~= 'function' then return fail() end
		end
		started = invoke(a.time)
		if not finite(started) or started % 1 ~= 0 then return fail() end
		ticket = invoke(a.begin, model, {x = anchor.x, y = anchor.y, z = anchor.z, heading = anchor.heading or 0})
		if math.type(ticket) ~= 'integer' or ticket <= 0 then ticket = nil; return fail() end
		setPhase('loading')
		return true
	end

	function self.step()
		if ticket then
			local now = invoke(a.time)
			if not finite(now) or (now - started) % 4294967296 >= 5000 then
				fail()
				return phase
			end
			local ok, result = pcall(a.poll, ticket)
			if not ok or result == false then
				fail()
				return phase
			end
			if result ~= nil then
				if math.type(result) ~= 'integer' or result == 0 then fail(); return phase end
				ticket, entity = nil, result
				if invoke(a.exists, entity) ~= true or invoke(a.openCamera, entity) ~= true then
					fail()
					return phase
				end
				if type(a.cameraRendered) ~= 'function' or invoke(a.cameraRendered) == true then setPhase('ready') end
			end
		elseif entity then
			if invoke(a.exists, entity) ~= true or (type(a.cameraActive) == 'function' and invoke(a.cameraActive) ~= true) then
				fail()
			elseif phase == 'loading' and invoke(a.cameraRendered) == true then
				setPhase('ready')
			elseif phase == 'loading' then
				local now = invoke(a.time)
				if not finite(now) or (now - started) % 4294967296 >= 5000 then fail() end
			end
		end
		return phase
	end

	function self.rotate(direction)
		return phase == 'ready' and (direction == -1 or direction == 1)
			and invoke(a.nudgeCamera, direction) == true or false
	end

	function self.close()
		dispose()
		setPhase('idle')
	end

	function self.status() return phase end
	return self
end

-- Production remains fail-closed until the core supplies all five owner-scoped primitives.
-- These are resource-scoped game-thread functions (none may yield). The creator must hide,
-- freeze, disable collision and entry, and exclude the car from sync before exposing it.
-- Cancel must own disposal even when a worker finishes after the resource/VM is gone.
local testProvider = DerbyWorldShowroomTest and DerbyWorldShowroomTest.new()
GarageShowroom = M.new({
	begin = testProvider and testProvider.begin or type(ViBeginLocalVehiclePreview) == 'function' and function(model, anchor)
		return ViBeginLocalVehiclePreview(model, anchor.x, anchor.y, anchor.z, anchor.heading)
	end or nil,
	poll = testProvider and testProvider.poll or ViPollLocalVehiclePreview,
	cancel = testProvider and testProvider.cancel or ViCancelLocalVehiclePreview,
	destroy = testProvider and testProvider.destroy or ViDeleteLocalVehiclePreview,
	exists = testProvider and testProvider.exists or ViOwnsLocalVehiclePreview,
	time = GetGameTimer,
	openCamera = function(vehicle)
		return DerbyShowroomCamera and type(DerbyShowroomCamera.rendered) == 'function'
			and DerbyShowroomCamera.open(vehicle) or false
	end,
	cameraRendered = function()
		return DerbyShowroomCamera and DerbyShowroomCamera.rendered and DerbyShowroomCamera.rendered() or false
	end,
	closeCamera = function()
		if DerbyShowroomCamera then DerbyShowroomCamera.close() end
	end,
	cameraActive = function()
		return DerbyShowroomCamera and DerbyShowroomCamera.active() or false
	end,
	nudgeCamera = function(direction)
		return DerbyShowroomCamera and DerbyShowroomCamera.nudge and DerbyShowroomCamera.nudge(direction) or false
	end,
})
