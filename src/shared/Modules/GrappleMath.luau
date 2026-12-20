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

-- Contrainte du câble (balancier). Le câble ne tire pas : il empêche de s'éloigner
-- de `anchor` au-delà de `length`. Si on est plus loin (le câble s'enroule), la vitesse
-- vers l'ancre est relevée à au moins `(distance - length) * stiffness`.
-- La vitesse perpendiculaire au câble est conservée : c'est elle qui fait tourner autour du point.
function GrappleMath.ropeConstraint(
	position: Vector3,
	velocity: Vector3,
	anchor: Vector3,
	length: number,
	stiffness: number
): Vector3
	local toAnchor = anchor - position
	local distance = toAnchor.Magnitude
	if distance < 1e-3 or distance <= length then
		return velocity
	end
	local direction = toAnchor / distance
	local inward = velocity:Dot(direction)
	local wanted = (distance - length) * stiffness
	if inward >= wanted then
		return velocity
	end
	return velocity + direction * (wanted - inward)
end

-- Limite la norme d'un vecteur.
function GrappleMath.clampMagnitude(v: Vector3, maxMagnitude: number): Vector3
	local magnitude = v.Magnitude
	if magnitude > maxMagnitude then
		return v * (maxMagnitude / magnitude)
	end
	return v
end

return GrappleMath
