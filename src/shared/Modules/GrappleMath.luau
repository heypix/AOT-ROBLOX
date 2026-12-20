--!strict
-- Maths pures du grappin, utilisables côté client et serveur (et testables).

local GrappleMath = {}

-- Vrai si `point` (monde) est dans la boîte de `cframe`/`size`, avec une marge.
function GrappleMath.isPointNearBox(point: Vector3, cframe: CFrame, size: Vector3, margin: number): boolean
	local localPoint = cframe:PointToObjectSpace(point)
	local half = size / 2
	return math.abs(localPoint.X) <= half.X + margin
		and math.abs(localPoint.Y) <= half.Y + margin
		and math.abs(localPoint.Z) <= half.Z + margin
end

-- Vrai si le vecteur ne contient ni NaN ni infini.
function GrappleMath.isFiniteVector(v: Vector3): boolean
	local function finite(n: number): boolean
		return n == n and n > -math.huge and n < math.huge
	end
	return finite(v.X) and finite(v.Y) and finite(v.Z)
end

-- Nouvelle vitesse du joueur tiré vers `anchor`.
-- On garde l'élan perpendiculaire au câble (balancier) et on oriente
-- progressivement la vitesse vers l'ancre jusqu'à `pullSpeed`.
function GrappleMath.pullVelocity(
	position: Vector3,
	velocity: Vector3,
	anchor: Vector3,
	pullSpeed: number,
	steer: number,
	dt: number
): Vector3
	local toAnchor = anchor - position
	local distance = toAnchor.Magnitude
	if distance < 1e-3 then
		return velocity
	end
	local direction = toAnchor / distance
	local alongSpeed = velocity:Dot(direction)
	local tangential = velocity - direction * alongSpeed
	local targetAlong = math.max(alongSpeed, pullSpeed)
	local alpha = math.clamp(steer * dt, 0, 1)
	local newAlong = alongSpeed + (targetAlong - alongSpeed) * alpha
	-- Le balancier perd un peu d'élan latéral pour rester contrôlable.
	local newTangential = tangential * (1 - alpha * 0.5)
	return direction * newAlong + newTangential
end

return GrappleMath
