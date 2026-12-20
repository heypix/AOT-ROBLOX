--!strict
-- Mission 01 « Le jour où tout bascule » : toutes les données réglables au même endroit.
-- Positions en studs, relatives au centre du sol du secteur « Rempart » (sa face du dessus).
-- +X = est (porte extérieure), -X = ouest (porte intérieure). Le serveur et le client lisent ce module.
--
-- Pour changer une musique ou un son : remplacer l'id ici. Pour changer une réplique : la ligne de LINES.

local V = Vector3.new

local Data = {}

Data.MISSION_ID = "rempart_patrouille"
Data.SECTOR = "Rempart"

-- Carton d'ouverture (histoire originale, calendrier inventé).
Data.DISTRICT = "DISTRICT DE HAUTEPIERRE"
Data.QUARTER = "Quartier du Rempart Est"
Data.DATE = "An 812 · 14e jour du mois des Moissons"
Data.HOUR = "16 h 20"

-- Personnages (originaux).
Data.CAST = {
	captain = { name = "Capitaine Delcourt", short = "Delcourt", color = Color3.fromRGB(37, 69, 68) },
	sergeant = { name = "Sergent Bram", short = "Bram", color = Color3.fromRGB(90, 120, 70) },
	ines = { name = "Soldate Ines", short = "Ines", color = Color3.fromRGB(70, 120, 200) },
	watch = { name = "Guetteur Tobin", short = "Tobin", color = Color3.fromRGB(150, 120, 80) },
}

-- Géographie ---------------------------------------------------------------------------
Data.EAST_WALL_X = 494 -- face intérieure de la muraille est
Data.WEST_WALL_X = -494
Data.GATE_WIDTH = 40 -- ouverture des deux portes (sur l'avenue, z = 0)
Data.GATE_HEIGHT = 62

Data.START = V(-40, 0, 0) -- rassemblement de l'escouade (avenue, près du centre)
Data.START_YAW = -math.pi / 2 -- regarde vers l'est (+X)

-- Patrouille : points sur les toits (X, Z). La hauteur est trouvée par lancer de rayon.
Data.PATROL = {
	{ xz = Vector2.new(100, -80), label = "Toits des halles" },
	{ xz = Vector2.new(232, -105), label = "Rue des Tanneurs" },
	{ xz = Vector2.new(345, -165), label = "Faubourg Est" },
	{ xz = Vector2.new(420, -155), label = "Maison du guet" },
}
-- La tour de surveillance : le bastion sur la muraille est (dernier point de la patrouille).
Data.WATCHTOWER = V(487, 109, -118)

-- Phase 3 : quartier Est.
Data.CONVOY_START = V(190, 0, 0)
Data.CONVOY_PATH = { V(150, 0, 0), V(40, 0, 0), V(-100, 0, 0), V(-260, 0, 0), V(-430, 0, 0) }
Data.CONVOY_SAFE_INDEX = 3 -- le convoi est « hors de danger » une fois ce point atteint (phase 3 réussie)
Data.BLOCKERS = { V(300, 0, -14), V(335, 0, 18), V(380, 0, -8) }
Data.INES_SPOT = V(260, 0, 70)
Data.CIVILIAN_ZONE = { center = V(330, 0, 0), radius = 150 }
Data.BOSS_SPAWN = V(300, 0, -330)
Data.BOSS_BARRICADE = V(120, 0, -60)
Data.RETREAT_GATE = V(-494, 0, 0)
Data.RETREAT_ZONE = V(-470, 0, 0) -- au-delà (x plus petit), le joueur est à l'abri
Data.LAST_SURVIVORS = V(-150, 0, -55)
Data.COLLAPSES = { V(120, 0, -22), V(-60, 0, 24), V(-250, 0, -22) }
Data.ENDING_SPOT = V(-494, 100, 0) -- chemin de ronde de la muraille ouest

-- Carte de la mission : le district de Hautepierre, en demi-cercle contre la muraille principale.
-- Construit au début de la mission (Scenarios/Mission01District), retiré à la fin : les autres
-- missions gardent le quartier du Rempart d'origine. Le plan des maisons est généré par
-- tools/district/generate.py (mêmes valeurs à garder d'accord avec ce script).
Data.DISTRICT = {
	enabled = true, -- false : la mission se joue dans le quartier du Rempart d'origine
	centerX = -123.5, -- centre du demi-cercle (z = 0)
	radius = 617.5, -- face intérieure de la muraille en arc (passe par la porte de l'Est, x = 494)
	wallHeight = 100,
	wallThickness = 30,
	mainWallFace = -490, -- face de la muraille principale côté district (elle va jusqu'à x = -528)
	canal = { -335, -305 }, -- canal nord-sud (x)
	belfry = V(-125, 0, -128), -- beffroi au nord de la grand-place
	detailed = true, -- false : maisons simples partout (machines modestes)
}

-- Durées (secondes) ----------------------------------------------------------------------
Data.INTRO_MAX = 26
Data.ALERT_MAX = 26
Data.BOSS_INTRO_MAX = 12
Data.ENDING_MAX = 28
Data.INES_TIME_LIMIT = 210
Data.CIVILIAN_GRACE = 28 -- temps qu'un civil tient quand un titan s'approche
Data.CHAOS_MAX_TIME = 9 * 60 -- sécurité : le boss arrive au plus tard après ce délai
Data.RETREAT_TIME = 150
Data.RESULT_TIME = 20

-- Difficulté selon le nombre de joueurs ---------------------------------------------------
function Data.scale(players: number): { titans: number, strength: number, boss: number }
	local extra = math.max(0, players - 1)
	return {
		titans = 1 + 0.45 * extra,
		strength = 0.8 * (1 + 0.2 * extra),
		boss = 1 + 0.6 * extra,
	}
end

-- Musique (Creator Store, sous licence Roblox). Aucune musique officielle de l'anime.
-- Si une piste ne charge pas, la sortie affiche « [Mission01] musique introuvable ».
Data.MUSIC = {
	calm = 9045291036, -- Spirit Of Adventure (APM)
	calm2 = 121655004195658, -- Peaceful Kingdom
	tension = 9046506025, -- Imminent Closure (APM)
	combat = 9043656661, -- Star Chasing (APM)
	boss = 1839943141, -- Into Battle
	retreat = 9046506025,
	sad = 1838635121, -- Sad End (Solo Piano)
}

-- Bruitages : sons du Creator Store déjà utilisés par le jeu + son d'explosion intégré à Studio.
Data.SFX = {
	explosion = "rbxasset://sounds/impact_explosion_03.mp3",
	bell = "rbxassetid://9113804436",
	alarm = "rbxassetid://6875748361",
	thunder = "rbxassetid://9120018172",
	horn = "rbxassetid://8784527484",
	fire = "rbxassetid://150367086",
	crowd = "rbxassetid://9120112286",
	market = "rbxassetid://9112841064",
	wind = "rbxassetid://9113286969",
	birds = "rbxassetid://9116971178",
	raven = "rbxassetid://9118067220",
	wood = "rbxassetid://9126282474",
	flare = "rbxassetid://6695868929",
	hit = "rbxassetid://9116488211",
	landing = "rbxassetid://9113535217",
}

-- Répliques (sous-titres). { orateur, texte, durée }.
export type Line = { any } -- { orateur, texte, durée }
Data.LINES = {
	intro = {
		{
			"captain",
			"Une simple reconnaissance. On vérifie les remparts et on rentre avant la tombée de la nuit.",
			5,
		},
		{ "ines", "Comme tous les jours depuis trois ans, capitaine.", 3.2 },
		{ "sergeant", "Et comme tous les jours, rien à signaler. Allez, en selle... enfin, en câbles.", 3.6 },
	},
	patrol = {
		{ { "captain", "Restez dans mon sillage. On passe par les toits des halles.", 3.6 } },
		{
			{ "ines", "Regarde-moi ce marché. On dirait que tout le district est sorti aujourd'hui.", 4 },
			{ "sergeant", "Jour de foire. Les gamins vont encore grimper sur les canons.", 3.5 },
		},
		{
			{ "watch", "Escouade Delcourt ! Rien en vue côté plaine. Juste de la brume.", 3.6 },
			{ "captain", "De la brume en plein après-midi... Montons voir ça depuis la tour.", 4 },
		},
		{ { "sergeant", "Dernier saut. La tour de guet est juste là.", 3 } },
	},
	patrolEvents = {
		{ "ines", "Hé ! Le marchand de pommes vient de perdre toute sa charrette.", 3.5 },
		{ "sergeant", "Les cloches de la garnison sonnent la relève. Tout est normal.", 3.5 },
		{ "captain", "Garde un œil sur ton gaz. On ne ravitaille qu'à la caserne.", 3.5 },
	},
	alert = {
		{ "watch", "C-capitaine... la brume... elle bouge...", 3 },
		{ "captain", "Une brèche ! Toutes les unités, protégez les civils !", 3.5 },
	},
	chaosStart = {
		{ "captain", "Bram, avec moi sur la grande rue ! Ines, les ruelles nord !", 3.5 },
		{ "captain", "Toi, la recrue : les civils d'abord. Ensuite on dégage la route du convoi !", 4 },
	},
	civilianSaved = {
		"Par ici ! Courez vers les charrettes !",
		"Celle-là est sauve. Suivante !",
		"Ne vous arrêtez pas, filez !",
	},
	civilianLost = { "Non... on l'a perdu.", "Trop tard pour lui...", "Bon sang ! Concentre-toi sur les autres !" },
	civilianDanger = "Un civil est en danger, un titan approche !",
	blockersDone = { "captain", "La route est libre ! Convoi, en avant !", 3 },
	convoyHit = { "Le convoi est attaqué !", "Protégez les charrettes !", "Ils s'en prennent aux chevaux !" },
	inesTrapped = { "ines", "Ici ! Ma jambe est coincée sous la charrette... il arrive !", 4 },
	inesFreed = { "ines", "Merci... je peux encore voler. Je te couvre !", 3.5 },
	inesLost = { "sergeant", "On a sorti Ines, mais elle ne volera plus aujourd'hui.", 4 },
	chaosCalm = { "sergeant", "On dirait qu'on reprend le contrôle...", 3 },
	bossIntro = {
		{ "watch", "Il y en a un qui court ! Il ne marche pas comme les autres !", 3 },
		{ "sergeant", "Je l'arrête ! Emmenez le convoi !", 2.5 },
	},
	bossThrow = { "captain", "BRAM ! ... Il est vivant. Recrue, à toi : vise ses chevilles, puis la nuque !", 4.5 },
	bossStagger = { "captain", "Il est à genoux ! La nuque, maintenant !", 3 },
	bossDodge = { "Il esquive ! Attaque par l'angle mort !", "Il anticipe tes trajectoires !", "Change de direction !" },
	bossDead = { "captain", "...Il est tombé. Bien joué, soldat.", 3 },
	retreat = {
		{ "watch", "Capitaine ! Une deuxième vague à la porte est ! Une dizaine, au moins !", 3.5 },
		{ "captain", "On ne tiendra pas le quartier. Retraite vers la porte intérieure ! Tout le monde !", 4 },
	},
	survivors = { "sergeant", "Il reste des gens dans la maison en feu, à gauche ! Mais on n'a pas le temps...", 4 },
	survivorsSaved = { "captain", "Tu les as sortis... Maintenant cours !", 3 },
	gateClosing = { "captain", "Fermez la herse ! MAINTENANT !", 2.5 },
	ending = {
		{ "captain", "Ce quartier était notre maison... et ce n'est que le début.", 5 },
	},
	failed = { "captain", "Repli ! On recommence depuis le dernier point sûr.", 3 },
}

-- Objectifs secondaires aléatoires (un par partie, pendant la phase 3).
Data.SIDE_OBJECTIVES = {
	{
		id = "registers",
		text = "Récupérer les registres de la garnison",
		prompt = "Récupérer",
		spots = { V(220, 0, -70), V(310, 0, 60), V(400, 0, 40) },
	},
	{
		id = "bell",
		text = "Sonner la cloche d'alerte du faubourg",
		prompt = "Sonner",
		spots = { V(250, 0, 90), V(200, 0, -90) },
	},
	{
		id = "supplies",
		text = "Sauver la réserve de gaz de la garnison",
		prompt = "Charger",
		spots = { V(160, 0, 80), V(350, 0, -70) },
	},
}

-- Rang final : points sur 100.
function Data.rank(score: number): string
	if score >= 88 then
		return "S"
	elseif score >= 72 then
		return "A"
	elseif score >= 55 then
		return "B"
	elseif score >= 38 then
		return "C"
	end
	return "D"
end

Data.RANK_REWARD = { S = 1.6, A = 1.3, B = 1.1, C = 1, D = 0.8 }

return table.freeze(Data)
