--!strict
-- Mission 01 : le titan anormal (mini-boss). Construit avec TitanService (même nuque, mêmes coups
-- validés par CombatService), mais piloté ici (external = true) :
-- - course rapide en zigzag vers le convoi, changements de direction brusques ;
-- - attaques annoncées par des mouvements lisibles (yeux qui rougissent + pose) : charge, prise, revers ;
-- - esquives quand un joueur fonce sur sa nuque ;
-- - points faibles : deux tendons derrière les chevilles. Les trancher tous les deux le met à genoux
--   (nuque sans armure). Sinon sa nuque est blindée (dégâts réduits).

local Players = game:GetService("Players")

local Characters = require(script.Parent.Parent.Util.Characters)
local TitanService = require(script.Parent.Parent.Services.TitanService)
local Set = require(script.Parent.Mission01Set)

local V = Vector3.new

local Boss = {}

export type Callbacks = {
	telegraph: (kind: string, position: Vector3) -> (),
	dodge: () -> (),
	stagger: () -> (),
	recovered: () -> (),
	hitPlayer: (player: Player, damage: number, push: Vector3) -> (),
	hitConvoy: (damage: number) -> (),
	tendonCut: (index: number) -> (),
}

type State = "Idle" | "Run" | "Telegraph" | "Lunge" | "Grab" | "Swat" | "Recover" | "Dodge" | "Stagger" | "Dead"

local HEIGHT = 27
local RUN_SPEED = 36
local LUNGE_SPEED = 95
local TENDON_HEALTH = 70

local model: Model? = nil
local record: any = nil
local callbacks: Callbacks? = nil
local state: State = "Idle"
local stateTime = 0
local attack = ""
local attackDir = Vector3.zero
local zigTimer = 0
local zigAngle = 0
local cooldown = 3
local dodgeCooldown = 0
local tendons: { BasePart } = {}
local tendonHealth: { number } = {}
local convoy: Model? = nil
local hitThisAttack: { [Player]: boolean } = {}
local convoyHit = false
local weakConn: RBXScriptConnection? = nil
local rng = Random.new()
local eyeColor = Color3.fromRGB(255, 154, 65)
local forcedGoal: Vector3? = nil

local function setState(s: State)
	state = s
	stateTime = 0
	if record then
		record.reach = nil
		if s == "Run" or s == "Lunge" or s == "Dodge" then
			TitanService.setState(model :: Model, "Walk")
		elseif s == "Telegraph" and (attack == "Grab" or attack == "Swat") then
			TitanService.setState(model :: Model, "Windup")
		elseif s ~= "Dead" then
			TitanService.setState(model :: Model, "Recover")
		end
	end
end

local function setEyes(color: Color3, big: boolean)
	local m = model
	if not m then
		return
	end
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") and p.Name == "Regard" then
			p.Color = color
			p.Transparency = if big then 0 else 0
		end
	end
end

local function flat(v: Vector3): Vector3
	return V(v.X, 0, v.Z)
end

local function nearestPlayer(radius: number): (Player?, BasePart?, number)
	local best: Player? = nil
	local bestRoot: BasePart? = nil
	local bestD = radius
	local pos = record.position
	for _, player in Players:GetPlayers() do
		local root = Characters.getRoot(player)
		if root and Characters.getAliveHumanoid(player) then
			local d = (flat(root.Position - pos)).Magnitude
			if d < bestD then
				best, bestRoot, bestD = player, root, d
			end
		end
	end
	return best, bestRoot, bestD
end

local function napePosition(): Vector3
	local m = model
	local nape = m and m:FindFirstChild("Nape")
	return if nape and nape:IsA("BasePart") then nape.Position else record.position + V(0, HEIGHT * 0.8, 0)
end

local function placeTendons()
	local m = model
	if not m then
		return
	end
	for i, side in { "LeftLeg", "RightLeg" } do
		local leg = m:FindFirstChild(side)
		local t = tendons[i]
		if leg and leg:IsA("BasePart") and t then
			t.CFrame = leg.CFrame * CFrame.new(0, -leg.Size.Y / 2 + 2, leg.Size.Z / 2 + 0.35)
		end
	end
end

local function damagePlayersNear(center: Vector3, radius: number, damage: number, push: Vector3)
	local cb = callbacks
	if not cb then
		return
	end
	for _, player in Players:GetPlayers() do
		if not hitThisAttack[player] then
			local root = Characters.getRoot(player)
			if root and Characters.getAliveHumanoid(player) and (root.Position - center).Magnitude <= radius then
				hitThisAttack[player] = true
				cb.hitPlayer(player, damage, push)
			end
		end
	end
end

local function convoyPosition(): Vector3?
	local c = convoy
	if c and c.Parent and c.PrimaryPart then
		local h = c:FindFirstChildOfClass("Humanoid")
		if h and h.Health > 0 then
			return c.PrimaryPart.Position
		end
	end
	return nil
end

local function startAttack(kind: string, toward: Vector3)
	attack = kind
	attackDir = flat(toward - record.position)
	if attackDir.Magnitude < 0.1 then
		attackDir = V(0, 0, -1)
	end
	attackDir = attackDir.Unit
	record.yaw = math.atan2(-attackDir.X, -attackDir.Z)
	table.clear(hitThisAttack)
	convoyHit = false
	setEyes(Color3.fromRGB(255, 30, 20), true)
	setState("Telegraph")
	local cb = callbacks
	if cb then
		cb.telegraph(kind, record.position)
	end
end

local function update(dt: number)
	local m = model
	if not m or not record then
		return
	end
	stateTime += dt
	cooldown -= dt
	dodgeCooldown -= dt
	if state == "Dead" then
		return
	end
	if not TitanService.isAlive(m) then
		state = "Dead"
		return
	end
	local pos: Vector3 = record.position
	local cb = callbacks

	if state == "Idle" then
		record.tilt = 0
	elseif state == "Run" then
		record.tilt = math.rad(18)
		local goal = forcedGoal or convoyPosition()
		local player, proot, pd = nearestPlayer(70)
		if not goal and proot then
			goal = proot.Position
		end
		if goal then
			local to = flat(goal - pos)
			local d = to.Magnitude
			-- Zigzag : changements de direction brusques et imprévisibles.
			zigTimer -= dt
			if zigTimer <= 0 then
				zigTimer = rng:NextNumber(0.9, 1.8)
				zigAngle = if forcedGoal then 0 else rng:NextNumber(-0.65, 0.65)
			end
			local dir = if d > 0.1 then to.Unit else V(0, 0, -1)
			if d > 40 then
				dir = (CFrame.Angles(0, zigAngle, 0) * dir).Unit
			end
			local targetYaw = math.atan2(-dir.X, -dir.Z)
			local diff = (targetYaw - record.yaw + math.pi) % (2 * math.pi) - math.pi
			record.yaw += math.clamp(diff, -dt * 5, dt * 5)
			local face = V(-math.sin(record.yaw), 0, -math.cos(record.yaw))
			if d > 12 then
				record.position = pos + face * RUN_SPEED * dt
				record.walkPhase += dt * 9
			end
			if forcedGoal and d < 18 then
				forcedGoal = nil
			end
			-- Choix d'attaque.
			if cooldown <= 0 and not forcedGoal then
				local convoyPos = convoyPosition()
				if player and proot and pd < 22 then
					local above = proot.Position.Y - pos.Y > HEIGHT * 0.55
					startAttack(if above then "Swat" else "Grab", proot.Position)
				elseif player and proot and pd < 70 and pd > 30 and rng:NextNumber() < 0.6 then
					startAttack("Lunge", proot.Position)
				elseif convoyPos and (flat(convoyPos - pos)).Magnitude < 24 then
					startAttack("Grab", convoyPos)
				elseif convoyPos and (flat(convoyPos - pos)).Magnitude < 90 and rng:NextNumber() < 0.35 then
					startAttack("Lunge", convoyPos)
				end
			end
		end
	elseif state == "Telegraph" then
		-- Pose lisible : la charge se prépare accroupi, la prise et le revers bras levé.
		local windup = if attack == "Lunge" then 0.95 elseif attack == "Grab" then 0.9 else 0.65
		local k = math.clamp(stateTime / windup, 0, 1)
		if attack == "Lunge" then
			record.tilt = math.rad(18 + 22 * k)
			record.position = pos - attackDir * dt * 4
		elseif attack == "Swat" then
			record.reach = -1.2 * k
		end
		if stateTime >= windup then
			setEyes(eyeColor, false)
			setState(if attack == "Lunge" then "Lunge" elseif attack == "Grab" then "Grab" else "Swat")
		end
	elseif state == "Lunge" then
		record.tilt = math.rad(35)
		record.position = pos + attackDir * LUNGE_SPEED * dt
		record.walkPhase += dt * 14
		damagePlayersNear(pos + attackDir * 6 + V(0, 8, 0), 16, 30, attackDir * 120 + V(0, 70, 0))
		local cpos = convoyPosition()
		if cpos and (flat(cpos - pos)).Magnitude < 16 and not convoyHit then
			convoyHit = true
			if cb then
				cb.hitConvoy(80)
			end
		end
		if stateTime > 0.75 then
			cooldown = rng:NextNumber(2.5, 4)
			setState("Recover")
		end
	elseif state == "Grab" then
		record.reach = 1.53 * math.clamp(stateTime / 0.35, 0, 1)
		if stateTime > 0.25 and stateTime < 0.5 then
			local hand = pos + attackDir * HEIGHT * 0.5 + V(0, HEIGHT * 0.35, 0)
			damagePlayersNear(hand, 14, 45, attackDir * 60 + V(0, 90, 0))
			local cpos = convoyPosition()
			if cpos and (flat(cpos - pos)).Magnitude < 26 and not convoyHit then
				convoyHit = true
				if cb then
					cb.hitConvoy(110)
				end
			end
		end
		if stateTime > 1.1 then
			cooldown = rng:NextNumber(2, 3.5)
			setState("Recover")
		end
	elseif state == "Swat" then
		record.reach = -1.2 + 2.6 * math.clamp(stateTime / 0.3, 0, 1)
		record.yaw += dt * 4
		if stateTime < 0.4 then
			damagePlayersNear(pos + V(0, HEIGHT * 0.85, 0), HEIGHT * 0.75, 28, attackDir * 90 + V(0, 40, 0))
		end
		if stateTime > 0.9 then
			cooldown = rng:NextNumber(2, 3)
			setState("Recover")
		end
	elseif state == "Recover" then
		record.tilt = math.rad(8)
		if stateTime > 0.9 then
			setState("Run")
		end
	elseif state == "Dodge" then
		record.tilt = math.rad(-10)
		record.position = pos + attackDir * 70 * dt
		record.walkPhase += dt * 12
		if stateTime > 0.45 then
			setState("Run")
		end
	elseif state == "Stagger" then
		-- À genoux : très bas, la nuque est à portée et sans armure.
		record.tilt = math.rad(-12)
		record.position = V(pos.X, math.max(pos.Y - dt * 30, -HEIGHT * 0.32), pos.Z)
		if stateTime > 8 then
			record.position = V(pos.X, 0, pos.Z)
			record.napeArmor = 0.3
			for i, t in tendons do
				tendonHealth[i] = TENDON_HEALTH
				t.Transparency = 0
				t.Color = Color3.fromRGB(255, 70, 70)
			end
			setEyes(eyeColor, false)
			if cb then
				cb.recovered()
			end
			setState("Run")
		end
	end

	-- Esquive : un joueur qui fonce vers la nuque par-derrière se fait surprendre.
	if (state == "Run" or state == "Recover") and dodgeCooldown <= 0 then
		local nape = napePosition()
		for _, player in Players:GetPlayers() do
			local root = Characters.getRoot(player)
			if root then
				local toNape = nape - root.Position
				local speed = root.AssemblyLinearVelocity
				if toNape.Magnitude < 34 and speed.Magnitude > 45 and speed.Unit:Dot(toNape.Unit) > 0.75 then
					if rng:NextNumber() < 0.45 then
						local side = V(-math.cos(record.yaw), 0, math.sin(record.yaw))
							* (if rng:NextNumber() < 0.5 then 1 else -1)
						attackDir = side
						record.yaw += math.pi * 0.6 * (if rng:NextNumber() < 0.5 then 1 else -1)
						setState("Dodge")
						if cb then
							cb.dodge()
						end
					end
					dodgeCooldown = 3.5
					break
				end
			end
		end
	end
	placeTendons()
end

function Boss.spawn(localPos: Vector3, strength: number, healthScale: number, convoyModel: Model?, cb: Callbacks): Model
	callbacks = cb
	convoy = convoyModel
	local at = Set.at(localPos)
	local m = TitanService.spawnAt(at, strength, {
		height = HEIGHT,
		external = true,
		name = "Titan anormal",
		napeHealth = 520 * healthScale,
		noBar = true,
		yaw = 0,
	})
	model = m
	record = TitanService.getRecord(m)
	record.napeArmor = 0.3
	m:SetAttribute("Boss", true)
	m:SetAttribute("BossName", "TITAN ANORMAL")
	-- Silhouette différente : plus maigre, bras longs, peau grise.
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") and (p.Name == "LeftArm" or p.Name == "RightArm") then
			p.Size = V(p.Size.X * 0.85, p.Size.Y * 1.3, p.Size.Z * 0.85)
		end
		if
			p:IsA("BasePart") and (p.Name == "Head" or p.Name == "Torso" or p.Name == "LeftArm" or p.Name == "RightArm")
		then
			p.Color = Color3.fromRGB(176, 160, 150)
		end
	end
	tendons = {}
	tendonHealth = {}
	for i = 1, 2 do
		local t = Instance.new("Part")
		t.Name = "WeakPoint"
		t.Size = V(1.6, 2.6, 1)
		t.Color = Color3.fromRGB(255, 70, 70)
		t.Material = Enum.Material.Neon
		t.Anchored = true
		t.CanCollide = false
		t.CanTouch = false
		t.CanQuery = true
		t:SetAttribute("Tendon", i)
		t.Parent = m
		tendons[i] = t
		tendonHealth[i] = TENDON_HEALTH
	end
	placeTendons()
	if weakConn then
		weakConn:Disconnect()
	end
	weakConn = TitanService.WeakPointHit:Connect(function(titan: Model, weak: BasePart, damage: number)
		if titan ~= model or state == "Stagger" or state == "Dead" then
			return
		end
		local index = weak:GetAttribute("Tendon")
		if typeof(index) ~= "number" or tendonHealth[index] <= 0 then
			return
		end
		tendonHealth[index] -= damage
		weak.Color = Color3.fromRGB(255, 200, 120)
		task.delay(0.12, function()
			if tendonHealth[index] > 0 then
				weak.Color = Color3.fromRGB(255, 70, 70)
			end
		end)
		if tendonHealth[index] <= 0 then
			weak.Transparency = 1
			if callbacks then
				callbacks.tendonCut(index)
			end
			if tendonHealth[1] <= 0 and tendonHealth[2] <= 0 then
				record.napeArmor = 1
				setEyes(Color3.fromRGB(90, 60, 50), false)
				setState("Stagger")
				if callbacks then
					callbacks.stagger()
				end
			end
		end
	end)
	setState("Idle")
	return m
end

-- Course scénarisée (cinématique d'entrée) : fonce vers un point sans attaquer.
function Boss.rushTo(localPos: Vector3)
	forcedGoal = Set.at(localPos)
	cooldown = 2.5
	setState("Run")
end

function Boss.unleash()
	forcedGoal = nil
	cooldown = 2
	setState("Run")
end

function Boss.getModel(): Model?
	return model
end

function Boss.getPosition(): Vector3?
	return if record then record.position else nil
end

function Boss.isDead(): boolean
	local m = model
	return m == nil or not TitanService.isAlive(m)
end

function Boss.setConvoy(c: Model?)
	convoy = c
end

function Boss.step(dt: number)
	if model and record then
		update(dt)
	end
end

function Boss.cleanup()
	if weakConn then
		weakConn:Disconnect()
		weakConn = nil
	end
	local m = model
	if m then
		TitanService.remove(m)
	end
	model = nil
	record = nil
	callbacks = nil
	convoy = nil
	tendons = {}
	tendonHealth = {}
	state = "Idle"
	forcedGoal = nil
end

return Boss
