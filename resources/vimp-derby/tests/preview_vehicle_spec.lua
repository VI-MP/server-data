DerbyWorldShowroom = {new=function() return {} end}
local dir = arg[1] or 'resources/vimp-derby'
dofile(dir .. '/preview_vehicle_client.lua')

local anchor = {x = 25, y = 40, z = 3}
assert(GarageShowroom.open(0xAB8A9425D879B1C4, anchor) == false)
assert(GarageShowroom.step() == 'unavailable')

local time, serial, calls = 100, 0, {}
local completed, camera, live, rendered = {}, nil, {}, false
local function log(msg) calls[#calls+1] = msg end
local ctl = DerbyGaragePreview.new({
	begin = function(model, place)
		serial = serial + 1
		assert(math.type(model) == 'integer' and place ~= anchor and place.x == 25)
		log('begin' .. serial)
		return serial
	end,
	poll = function(t) return completed[t] end,
	cancel = function(t) log('cancel' .. t) end,
	destroy = function(e) log('destroy' .. e); live[e] = nil end,
	exists = function(e) return live[e] == true end,
	openCamera = function(e) assert(live[e] and not camera); camera = e; log('camera' .. e); return true end,
	closeCamera = function() camera = nil; log('close') end,
	cameraActive = function() return camera ~= nil end,
	cameraRendered = function() return rendered end,
	nudgeCamera = function(d) log('nudge' .. d); return true end,
	time = function() return time end,
})
assert(ctl.open(42, anchor))
assert(ctl.step() == 'loading')
assert(ctl.open(82, anchor))
completed[1], live[101] = 101, true  -- stale provider completion: its owner, not this loop, deletes it
assert(ctl.step() == 'loading' and camera == nil)
completed[2], live[102] = 102, true
assert(ctl.step() == 'loading' and camera == 102 and not ctl.rotate(1))
rendered = true
assert(ctl.step() == 'ready' and camera == 102)
assert(ctl.rotate(-1) and not ctl.rotate(2))
ctl.close()
ctl.close()
assert(ctl.status() == 'idle' and camera == nil and not live[102])
assert(table.concat(calls, ',') == 'begin1,cancel1,begin2,camera102,nudge-1,close,destroy102')

assert(ctl.open(42, anchor))
time = time + 15000
assert(ctl.step() == 'unavailable' and calls[#calls] == 'cancel3')
assert(not ctl.open(42, {x = 0 / 0, y = 0, z = 0}))
assert(calls[#calls] == 'cancel3')

assert(ctl.open(42, anchor))
completed[4], live[104] = 104, true
assert(ctl.step() == 'ready')
camera = nil  -- renderer released or another resource owns the camera
assert(ctl.step() == 'unavailable' and calls[#calls] == 'destroy104')
print('preview vehicle tests passed')
