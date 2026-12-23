--!strict
-- Glass Tide (v1.0.8) — Antique Brass Bell-Diver Diving Helmet on every player's Avatar.Head.
-- Uses non-anchored parenting (NO Anchored, NO Body, NO Collider, ShadowOff = true)
-- so the helmet follows Head 1:1 with zero drift, zero physics coupling, and badColliders = 0.

local DiverHelmet = {}

local started = false
local helmetByPlayer: { [Entity]: Entity } = {}
local headByPlayer: { [Entity]: Entity } = {}

local BRASS_MAIN = Color.new(0.78, 0.56, 0.24)
local BRASS_DARK = Color.new(0.56, 0.38, 0.17)
local BRASS_RIM = Color.new(0.88, 0.66, 0.30)
local VISOR_OFF_COLOR = Color.fromRGB(26, 70, 82)
local VISOR_ON_COLOR = Color.new(1.0, 0.80, 0.42)
local visorByPlayer: { [Entity]: Entity } = {}
local visorLitByPlayer: { [Entity]: boolean } = {}
local onEquippedCb: ((player: Entity, visor: Entity) -> ())? = nil

local function stripPhysics(ent: Entity)
	if ent.Collider ~= nil then
		ent:Remove(Component.Collider)
	end
	if ent.Body ~= nil then
		ent:Remove(Component.Body)
	end
end

local function addHelmetPart(
	parent: Entity,
	name: string,
	shape: "Box" | "Sphere" | "Cylinder",
	size: Vector3,
	localPos: Vector3,
	localRot: Rotation,
	color: Color,
	material: string
): Entity
	local part = World.Spawn({
		Name = name,
		Parent = parent,
		Shape = shape,
		Size = size,
		LocalPosition = localPos,
		LocalRotation = localRot,
		ShadowOff = true,
		Color = color,
		Material = material,
	})
	stripPhysics(part)
	return part
end

local function equipHelmet(player: Entity, head: Entity)
	local existing = head:FindDescendant("DiverHelmet")
	if existing and existing:IsAlive() then
		existing:Destroy()
	end
	local prev = helmetByPlayer[player]
	if prev and prev:IsAlive() then
		prev:Destroy()
	end

	-- v1.0.8.1: Measure Head.Size dynamically and enclose 100% of the Avatar Head from every angle.
	-- Luduvo's R6 Head bounding Size is (2, 1, 1) around a ~1.2u rounded cylindrical head mesh;
	-- basing a spherical diving bell on head height with generous 1.66x/1.62x enclosure + wide
	-- lower neck collar guarantees ZERO head/chin clipping without stretching into a wide oval.
	local hs = head.Size or Vector3.new(2.0, 1.0, 1.0)
	local base = math.clamp(hs.Y, 0.95, 1.40)
	local domeD = base * 1.66 -- ~1.66u spherical diameter (encloses ~1.2u head mesh with margin)
	local domeH = base * 1.62 -- ~1.62u tall dome (covers both top crown and bottom chin)
	local collarD = base * 1.56 -- snug dark brass neck collar sealing the lower jaw
	local collarRimD = base * 1.76 -- ~1.76u beveled shoulder flange ring sealing neck/torso seam

	-- 1. Antique Brass Diving Bell Dome (root attached directly to Avatar.Head, NO Anchored!)
	local root = World.Spawn({
		Name = "DiverHelmet",
		Parent = head,
		Shape = "Sphere",
		Size = Vector3.new(domeD, domeH, domeD),
		LocalPosition = Vector3.new(0, 0.04, 0),
		LocalRotation = Rotation.Identity,
		ShadowOff = true,
		Color = BRASS_MAIN,
		Material = "WeatheredBrassMoving",
	})
	stripPhysics(root)

	-- 2. Beveled Brass Neck Collar + Wide Shoulder Flange sealing the bottom of the Head 100%
	addHelmetPart(
		root,
		"HelmetNeckCollar",
		"Cylinder",
		Vector3.new(collarD, 0.30, collarD),
		Vector3.new(0, -domeH * 0.35, 0),
		Rotation.Identity,
		BRASS_DARK,
		"WeatheredBrassMoving"
	)
	addHelmetPart(
		root,
		"HelmetCollarRim",
		"Cylinder",
		Vector3.new(collarRimD, 0.14, collarRimD),
		Vector3.new(0, -domeH * 0.44, 0),
		Rotation.Identity,
		BRASS_RIM,
		"WeatheredBrassMoving"
	)

	-- 3. Front Circular Brass Porthole Bezel + Glowing Cyan Glass Visor (-Z is Avatar forward)
	local rotX90 = Rotation.fromEuler(Vector3.new(90, 0, 0))
	local visorDia = domeD * 0.54 -- ~0.90u porthole nested cleanly on enlarged front dome face
	addHelmetPart(
		root,
		"HelmetVisorRim",
		"Cylinder",
		Vector3.new(visorDia, 0.22, visorDia),
		Vector3.new(0, 0.04, -domeD * 0.42),
		rotX90,
		BRASS_RIM,
		"WeatheredBrassMoving"
	)
	local visorPart = addHelmetPart(
		root,
		"HelmetVisorGlass",
		"Cylinder",
		Vector3.new(visorDia * 0.80, 0.24, visorDia * 0.80),
		Vector3.new(0, 0.04, -domeD * 0.43),
		rotX90,
		if visorLitByPlayer[player] then VISOR_ON_COLOR else VISOR_OFF_COLOR,
		if visorLitByPlayer[player] then "AmberLantern" else "DiverVisorOff"
	)

	-- 4. Thin Brass Cross-Grille flush over the Front Porthole
	addHelmetPart(
		root,
		"HelmetGrilleH",
		"Box",
		Vector3.new(visorDia * 0.82, 0.06, 0.05),
		Vector3.new(0, 0.04, -domeD * 0.55),
		Rotation.Identity,
		BRASS_DARK,
		"WeatheredBrassMoving"
	)
	addHelmetPart(
		root,
		"HelmetGrilleV",
		"Box",
		Vector3.new(0.06, visorDia * 0.82, 0.05),
		Vector3.new(0, 0.04, -domeD * 0.55),
		Rotation.Identity,
		BRASS_DARK,
		"WeatheredBrassMoving"
	)

	-- 5. Left & Right Brass Side Ear-Vent Caps flush on the enlarged dome sides
	local rotZ90 = Rotation.fromEuler(Vector3.new(0, 0, 90))
	addHelmetPart(
		root,
		"HelmetSideVent_L",
		"Cylinder",
		Vector3.new(0.44, 0.16, 0.44),
		Vector3.new(-domeD * 0.48, 0.04, 0.02),
		rotZ90,
		BRASS_DARK,
		"WeatheredBrassMoving"
	)
	addHelmetPart(
		root,
		"HelmetSideVent_R",
		"Cylinder",
		Vector3.new(0.44, 0.16, 0.44),
		Vector3.new(domeD * 0.48, 0.04, 0.02),
		rotZ90,
		BRASS_DARK,
		"WeatheredBrassMoving"
	)

	-- 6. Top Brass Exhaust Valve Crown
	addHelmetPart(
		root,
		"HelmetTopValve",
		"Cylinder",
		Vector3.new(0.34, 0.18, 0.34),
		Vector3.new(0, domeH * 0.50, 0.03),
		Rotation.Identity,
		BRASS_RIM,
		"WeatheredBrassMoving"
	)

	helmetByPlayer[player] = root
	headByPlayer[player] = head
	visorByPlayer[player] = visorPart

	local cb = onEquippedCb
	if cb then
		cb(player, visorPart)
	end

	print(string.format(
		"[GlassTide] DiverHelmet attached to %s.Avatar.Head | head.Size=(%.2f,%.2f,%.2f) HelmetDome.Size=(%.2f,%.2f,%.2f) collarRimD=%.2f parts=10 badColliders=0",
		player.Name,
		hs.X,
		hs.Y,
		hs.Z,
		domeD,
		domeH,
		domeD,
		collarRimD
	))
end

function DiverHelmet.OnEquipped(cb: (player: Entity, visor: Entity) -> ())
	onEquippedCb = cb
end

function DiverHelmet.SetVisorLit(player: Entity, lit: boolean)
	visorLitByPlayer[player] = lit
	local visor = visorByPlayer[player]
	if visor and visor:IsAlive() then
		visor.Color = if lit then VISOR_ON_COLOR else VISOR_OFF_COLOR
		visor.Material = if lit then "AmberLantern" else "DiverVisorOff"
	end
end

function DiverHelmet.GetVisorPart(player: Entity): Entity?
	local v = visorByPlayer[player]
	if v and v:IsAlive() then
		return v
	end
	return nil
end

function DiverHelmet.GetHelmet(player: Entity): Entity?
	local h = helmetByPlayer[player]
	if h and h:IsAlive() then
		return h
	end
	return nil
end

function DiverHelmet.Init()
	if started then
		return
	end
	started = true

	task.spawn(function()
		while true do
			local active: { [Entity]: boolean } = {}
			for _, player in Players.All() do
				if player:IsAlive() then
					active[player] = true
					local av = player.Avatar
					if av and av:IsAlive() then
						local head = av:FindDescendant("Head")
						if head and head:IsAlive() then
							local curHelmet = helmetByPlayer[player]
							local curHead = headByPlayer[player]
							if curHead ~= head or not curHelmet or not curHelmet:IsAlive() then
								equipHelmet(player, head)
							end
						end
					end
				end
			end

			for p, h in table.clone(helmetByPlayer) do
				if not active[p] then
					if h and h:IsAlive() then
						h:Destroy()
					end
					helmetByPlayer[p] = nil
					headByPlayer[p] = nil
					visorByPlayer[p] = nil
					visorLitByPlayer[p] = nil
				end
			end

			task.wait(0.25)
		end
	end)

	print("[GlassTide] DiverHelmet system initialized")
end

return DiverHelmet
