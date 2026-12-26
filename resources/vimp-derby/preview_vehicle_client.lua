-- One pending spawn or one owned display vehicle per selector.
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

	local function dispose(keepCamera)
		local oldTicket, oldEntity = ticket, entity
		ticket, entity, started = nil, nil, nil
		if not keepCamera and (oldEntity or a.stage) then invoke(a.closeCamera) end
		if oldEntity then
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
		if math.type(model) ~= 'integer' or model == 0 or type(anchor) ~= 'table'
			or not finite(anchor.x) or not finite(anchor.y) or not finite(anchor.z)
			or (anchor.heading ~= nil and not finite(anchor.heading)) then return fail() end
		for _, name in ipairs({'begin', 'poll', 'cancel', 'destroy', 'exists', 'openCamera', 'closeCamera', 'time'}) do
			if type(a[name]) ~= 'function' then return fail() end
		end
		if a.stage and invoke(a.stage, anchor) ~= true then return fail() end
		dispose(a.stage ~= nil)
		started = invoke(a.time)
		if not finite(started) or started % 1 ~= 0 then return fail() end
		ticket = invoke(a.begin, model, {x = anchor.x, y = anchor.y, z = anchor.z, heading = anchor.heading or 0})
		if math.type(ticket) ~= 'integer' or ticket <= 0 then ticket = nil; return fail() end
		setPhase('loading')
		return true
	end

	function self.step()
		if ticket then
			if a.stage and invoke(a.cameraActive) ~= true then fail(); return phase end
			local now = invoke(a.time)
			if not finite(now) or (now - started) % 4294967296 >= 15000 then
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
				if not finite(now) or (now - started) % 4294967296 >= 15000 then fail() end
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

local world = DerbyWorldShowroom.new()
GarageShowroom = M.new({
	begin = world.begin, poll = world.poll, cancel = world.cancel,
	destroy = world.destroy, exists = world.exists,
	time = GetGameTimer,
	stage = function(anchor) return DerbyShowroomCamera.stage(anchor) end,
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
