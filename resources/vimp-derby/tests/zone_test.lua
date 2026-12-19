-- From server-data: lua5.4 resources/vimp-derby/tests/zone_test.lua
local path = arg[0]:match('^(.*[/\\])') or ''
dofile(path .. '../zone.lua')

local square = Zone.prepare({ polygon = { false, { 0, 0 }, { 8, 0 }, { 8, 8 }, { 0, 8 }, { math.huge, 2 } } })
assert(#square.polygon == 4 and square.x == 4 and square.y == 4)
for _, point in ipairs({ { 0, 0 }, { 0, 4 }, { 4, 0 }, { 8, 8 }, { 4, 8 }, { 8, 4 } }) do
	assert(Zone.inside(square, point[1], point[2]), 'an arena edge must count as inside')
end
assert(not Zone.inside(square, 8.01, 4))
square.scale = 0.5
assert(Zone.inside(square, 2, 4))
assert(not Zone.inside(square, 1.99, 4))
assert(not Zone.inside(square, 0/0, 4))
local circle = Zone.prepare({ x = 0, y = 0, radius = 3, polygon = { {} } })
assert(circle.polygon == nil and Zone.inside(circle, 3, 0))
assert(not Zone.inside(circle, 3.01, 0))
print('Derby zone tests passed')
