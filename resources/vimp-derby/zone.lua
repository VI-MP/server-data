-- vimp-derby: la zona de una arena. Un círculo (x, y, radius) o un polígono (polygon = { {x, y}, ... }, en orden,
-- como se recorren las esquinas). Lo usan el servidor (salidas, radio que se achica) y el cliente (¿estoy dentro?).
-- El polígono se achica igual que el círculo: escalado hacia su centro por radio actual / radio inicial.
Zone = {}

local function finite(n)
	return type(n) == 'number' and n == n and n > -math.huge and n < math.huge
end

local function pt(p)
	if type(p) ~= 'table' then return nil end
	local x, y = tonumber(p.x or p[1]), tonumber(p.y or p[2])
	if finite(x) and finite(y) then return x, y end
end

-- Distancia de (px, py) al segmento a-b.
local function segDist(px, py, ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	local len2 = dx * dx + dy * dy
	local t = len2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / len2)) or 0
	local qx, qy = ax + dx * t, ay + dy * t
	return math.sqrt((px - qx) ^ 2 + (py - qy) ^ 2)
end

-- Completa una arena con polígono: polygon queda como { {x, y}, ... }; x, y = su centroide si no vienen; radius = la
-- esquina más lejana del centro (el radio "inicial" para achicar); inner = el borde más cercano (para las salidas).
function Zone.prepare(a)
	if a.polygon == nil then return a end
	if type(a.polygon) ~= 'table' or #a.polygon < 3 then
		a.polygon = nil
		return a
	end
	local poly = {}
	for _, p in ipairs(a.polygon) do
		local x, y = pt(p)
		if x and y then poly[#poly + 1] = { x, y } end
	end
	if #poly < 3 then a.polygon = nil; return a end
	a.polygon = poly
	if not (finite(a.x) and finite(a.y)) then
		-- Centroide por área (fórmula del polígono); si el área es casi 0, el promedio de las esquinas.
		local A, cx, cy = 0, 0, 0
		for i = 1, #poly do
			local x1, y1 = poly[i][1], poly[i][2]
			local x2, y2 = poly[i % #poly + 1][1], poly[i % #poly + 1][2]
			local c = x1 * y2 - x2 * y1
			A, cx, cy = A + c, cx + (x1 + x2) * c, cy + (y1 + y2) * c
		end
		if math.abs(A) > 1e-6 then
			a.x, a.y = cx / (3 * A), cy / (3 * A)
		else
			local sx, sy = 0, 0
			for _, p in ipairs(poly) do sx, sy = sx + p[1], sy + p[2] end
			a.x, a.y = sx / #poly, sy / #poly
		end
	end
	local far, near = 0, math.huge
	for i = 1, #poly do
		local p, q = poly[i], poly[i % #poly + 1]
		far = math.max(far, math.sqrt((p[1] - a.x) ^ 2 + (p[2] - a.y) ^ 2))
		near = math.min(near, segDist(a.x, a.y, p[1], p[2], q[1], q[2]))
	end
	a.radius = a.radius or far
	a.inner = near
	return a
end

-- ¿(x, y) está en la zona? zone: { x, y, radius, polygon?, scale? }. scale: 1 al empezar, menos al achicarse.
function Zone.inside(zone, x, y)
	if not (finite(x) and finite(y) and finite(zone.x) and finite(zone.y)) then return false end
	local poly = zone.polygon
	if not poly then
		return finite(zone.radius) and zone.radius >= 0
			and (x - zone.x) ^ 2 + (y - zone.y) ^ 2 <= zone.radius ^ 2
	end
	local s = zone.scale or 1
	if not finite(s) or s <= 0 then return false end
	-- En vez de achicar el polígono, se agranda el punto desde el centro.
	local px, py = zone.x + (x - zone.x) / s, zone.y + (y - zone.y) / s
	local inside, j = false, #poly
	for i = 1, #poly do
		local xi, yi, xj, yj = poly[i][1], poly[i][2], poly[j][1], poly[j][2]
		-- A point on any edge belongs to the arena, including the closing edge.
		if segDist(px, py, xi, yi, xj, yj) <= 1e-7 then return true end
		if (yi > py) ~= (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi) + xi then inside = not inside end
		j = i
	end
	return inside
end
