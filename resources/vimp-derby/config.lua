-- vimp-derby: configuración compartida (servidor y cliente).
--
-- Calibra arenas y salidas en vivo con /ddadmin setarena y /ddadmin addspawn: lo guardado queda en la base del
-- servidor (KVP) y manda sobre lo de este archivo.

Config = {}

-- ---- Lobby y partidas --------------------------------------------------------------------------------------------
Config.MinPlayers         = 2      -- jugadores en cola para que arranque la cuenta del lobby (1 = pruebas a solas; 2 para jugar)
Config.MaxPlayers         = 16     -- cupos por partida (el resto espera la siguiente)
Config.AutoJoin           = false  -- entrar al servidor nunca inscribe en una ronda
Config.LobbyCountdown     = 10     -- segundos de lobby antes de cada partida
Config.FullLobbyCountdown = 5      -- si la cola se llena, la cuenta baja a esto
Config.PrepareTimeout     = 25     -- segundos para que todos aparezcan en su auto; el que no, queda fuera
Config.StartCountdown     = 5      -- 5..1 con los autos congelados, luego ¡YA!
Config.MatchDuration      = 240    -- tope de una partida, en segundos
Config.EndScreen          = 8      -- segundos mostrando al ganador antes de volver al lobby
Config.ArenaRotation      = 'random'  -- 'random' o 'order'

-- Dónde esperan los jugadores (y adónde vuelven al quedar fuera).
Config.Lobby = { x = -377.9, y = 477.1, z = 5.2, heading = 0.0 }
Config.TeleportToLobbyOnJoin = false  -- el mundo, lobby y garaje son de acceso libre
Config.LobbyGodmode          = true   -- protege mientras esperas en la cola del lobby

-- Señalización y zonas del recinto: las entradas se ubican A PIE, fuera de la pista.
-- Son coordenadas iniciales a nivel del lobby de Sahara: valida suelo, altura y acceso en tu mapa.
-- Altura = tolerancia vertical desde el centro; radio = distancia horizontal en metros.
-- /ddadmin setentry <id> y /ddadmin setgarage recalibran las zonas sin cambiar el mapa del juego.
Config.Entry = { radius = 5.0, height = 3.0, dwellMs = 750, leaveMargin = 1.0 }
Config.GridCamera = true  -- toma breve del auto antes de la salida; vuelve al volante en los últimos dos segundos
Config.Garage = {
    Zone = { x = -389.9, y = 477.1, z = 5.2, radius = 4.5, height = 3.0 },
    Key = 'J',
    Showroom = {
        Anchor = { x = -513.0, y = 563.1, z = 184.1, heading = 0.0 },
        Camera = { x = -499.1, y = 563.8, z = 186.3, fov = 19.0 },
    },
    -- Identificadores cortos para la interfaz; las claves de 64 bits se quedan en Lua.
    Models = {
        { id = 'dominatorbuggy', label = 'Dominator Buggy', model = 0x10B562DEC1E138AA },
        { id = 'montagne', label = 'Vapid Montagne', model = 0xAB8A9425D879B1C4 },
    },
}
Config.Power = { Enabled = true, WindowMs = 2500, CooldownMs = 18000, Bonus = 40, Key = 'H' }

-- ---- Reglas de la ronda ------------------------------------------------------------------------------------------
Config.FallDepth          = 4.0    -- metros bajo el suelo de tu punto de salida = te caíste (si la arena no define minZ)
Config.MinZ               = nil    -- altura Z mínima global opcional (cada arena puede fijar su propio minZ)
Config.OutsideZoneSeconds = 3.0    -- segundos fuera de la zona antes de quedar eliminado
Config.ExitVehicleSeconds = 3.0    -- segundos fuera del auto antes de quedar eliminado (0 = salir no elimina)
Config.IdleSeconds        = 25     -- segundos casi quieto = eliminado por campear (0 = desactivado)
Config.IdleSpeed          = 1.5    -- m/s; por debajo de esto cuenta como quieto
Config.WaterIsDeath       = true
Config.LockDoors          = true   -- cierra las puertas con el piloto adentro
Config.ContactRange       = 6.5    -- metros: un auto así de cerca cuenta como "te chocó"
Config.ContactMemory      = 5.0    -- segundos que se recuerda el último choque (para dar la eliminación)

-- ---- Vida y choques (HP de Derby) ----------------------------------------------------------------------------------
Config.MaxHealth          = 1000    -- vida inicial de cada auto
Config.RamMinDeltaV       = 5.0    -- m/s: tu velocidad tiene que cambiar al menos esto de golpe (choque real) y el
                                   -- acercamiento al rival también; antes bastaba con ir rápido cerca de alguien
Config.RamDamageScale     = 0.8    -- HP de daño por cada m/s de velocidad de impacto (acercamiento entre los dos autos)
Config.RamMinDamage       = 2      -- daño mínimo por choque válido
Config.RamMaxDamage       = 12     -- tope de daño por un solo choque
Config.RamSelfRatio       = 0.10   -- fracción del daño que recibe quien embiste (no lo mata por rebote)
Config.RamCooldownMs      = 1200   -- ms mínimos entre dos choques registrados contra el mismo rival
Config.StartGraceSeconds  = 3.0    -- segundos tras el ¡YA! en que nada quita vida (el auto cae al soltarse)

-- Daño propio del juego (paredes, caídas, roces). El motor del auto no baja de EngineHealthFloor mientras la
-- ronda sigue, para que el juego no lo incendie ni lo explote solo: lo que baje cuenta como daño a la vida del derby,
-- multiplicado por NativeDamageScale. Solo explota cuando la vida del derby llega a 0.
Config.NativeDamageScale  = 0.15   -- 1.0 = todo el daño del motor cuenta; 0 = solo cuentan los choques entre jugadores
Config.EngineHealthFloor  = 0.60   -- 0..1 (en esta build la salud del motor va de 1.0 sana a 0.0 destruida)
Config.BodyHealthFloor    = 0.50   -- 0..1: la carrocería del juego tampoco baja de esto mientras la ronda sigue


-- La zona: empieza en el radio de la arena y se achica desde ShrinkAfter hasta ShrinkMinRadius.
Config.ShrinkAfter        = 75     -- segundos desde el ¡YA!
Config.ShrinkDuration     = 90     -- segundos que tarda en llegar al mínimo
Config.ShrinkMinRadius    = 8.0

-- Puntos (se guardan por licencia en la base del servidor).
Config.Points = { win = 5, elimination = 2, survivedTimeout = 2 }

-- GTA VI en esta build usa radianes en GetEntityHeading y CreateVehicle.
Config.HeadingUnits = 'radians'

-- ---- Autos -------------------------------------------------------------------------------------------------------
-- Llaves de modelo de 64 bits de GTA VI (ver vimp-trainer/data/vehicles.lua).
Config.Vehicles = {
	0x10B562DEC1E138AA,  -- dominatorbuggy
}
Config.SameCarForAll = false  -- el servidor bloquea el auto elegido al preparar la ronda

-- ---- Arenas ------------------------------------------------------------------------------------------------------
-- Cada arena define sus propias zonas de spawn pre-definidas (`spawns = { { x, y, z, heading }, ... }`).
Config.Arenas = {
	{
		id = 'sahara',
		name = 'Sahara Arena',
		-- Zona de inscripción en el lobby; NO la plataforma elevada donde se combate.
		entry = { x = -365.9, y = 477.1, z = 5.2, radius = 5.0, height = 3.0 },
		x = -302.0,
		y = 453.5,
		z = 41.9,
		minZ = 35.0,
		radius = 68.0,
		spawns = {
			{ x = -243.00, y = 453.50, z = 39.0, heading = 1.5708 },
			{ x = -248.70, y = 473.02, z = 39.0, heading = 1.9218 },
			{ x = -262.98, y = 487.63, z = 39.0, heading = 2.2895 },
			{ x = -281.63, y = 496.20, z = 39.0, heading = 2.6964 },
			{ x = -302.00, y = 499.00, z = 39.0, heading = 3.1416 },
			{ x = -322.37, y = 496.20, z = 39.0, heading = 3.5867 },
			{ x = -341.02, y = 487.63, z = 39.0, heading = 3.9937 },
			{ x = -355.30, y = 473.02, z = 39.0, heading = 4.3614 },
			{ x = -361.00, y = 453.50, z = 39.0, heading = 4.7124 },
			{ x = -355.30, y = 433.98, z = 39.0, heading = 5.0634 },
			{ x = -341.02, y = 419.37, z = 39.0, heading = 5.4311 },
			{ x = -322.37, y = 410.80, z = 39.0, heading = 5.8380 },
			{ x = -302.00, y = 408.00, z = 39.0, heading = 0.0000 },
			{ x = -281.63, y = 410.80, z = 39.0, heading = 0.4452 },
			{ x = -262.98, y = 419.37, z = 39.0, heading = 0.8521 },
			{ x = -248.70, y = 433.98, z = 39.0, heading = 1.2198 },
		},
	},
}
