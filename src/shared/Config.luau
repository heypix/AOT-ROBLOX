--!strict
-- Valeurs de gameplay. Ne jamais les mettre en dur ailleurs.

local Config = {
	-- Grappin (T002)
	GRAPPLE_MAX_DISTANCE = 120,
	GRAPPLE_DISTANCE_TOLERANCE = 15, -- marge serveur pour la latence
	GRAPPLE_MIN_ANCHOR_DISTANCE = 4, -- en dessous, on arrête de tirer
	GRAPPLE_RATE_PER_SECOND = 14,
	GRAPPLE_HOOK_SPEED = 900, -- vitesse du crochet en vol (studs/s), la traction commence à l'impact
	GRAPPLE_RETRACT_TIME = 0.15, -- durée du rembobinage visuel
	GRAPPLE_ROPE_SLACK = 3, -- mou du câble pendant le vol du crochet
	-- Balancier (swing) : le câble a une longueur qui raccourcit peu à peu (enrouleur).
	GRAPPLE_REEL_SPEED = 32, -- enroulement du câble sans boost (studs/s) : A/E tirent déjà fort
	GRAPPLE_REEL_BOOST_SPEED = 60, -- enroulement avec boost (Espace = coup de boost en plus)
	GRAPPLE_ROPE_STIFFNESS = 5, -- vitesse de rappel quand le câble est trop long (1/s)
	GRAPPLE_GRAVITY_SCALE = 0.75, -- part de la gravité ressentie quand on est accroché
	GRAPPLE_AIR_CONTROL = 70, -- accélération des touches de déplacement pendant le swing
	GRAPPLE_BOOST_THRUST = 90, -- poussée du gaz vers la caméra et l'ancre
	GRAPPLE_MAX_SWING_SPEED = 160, -- vitesse max simulée par le client

	-- Sensations de vol (client, visuel seulement)
	ODM_FOV_BASE = 70,
	ODM_FOV_MAX_BONUS = 30, -- champ de vision en plus à grande vitesse
	ODM_FOV_SPEED_START = 40, -- vitesse à partir de laquelle le champ s'élargit
	ODM_SPEED_LINES_START = 70, -- vitesse à partir de laquelle les lignes de vitesse apparaissent
	-- Sons : sons intégrés à Roblox en attendant de vrais sons (remplacer par des rbxassetid://).
	ODM_SOUND_FIRE = "rbxassetid://9113612424",
	ODM_SOUND_IMPACT = "rbxassetid://9113612888",
	ODM_SOUND_WIND = "rbxassetid://687874741",
	ODM_SOUND_GAS = "rbxassetid://6695868929",
	ODM_POSE_SPEED = 25, -- vitesse au-dessus de laquelle on prend la pose de vol

	-- Gaz (T003)
	GAS_MAX = 300,
	GAS_GRAPPLE_COST_PER_SECOND = 2,
	GAS_BOOST_COST_PER_SECOND = 10,

	-- Lames et coups (T005)
	BLADE_DURABILITY = 8, -- coups par paire de lames
	BLADE_SETS = 4, -- paires de lames en réserve
	SLASH_RANGE = 14, -- distance max racine du joueur -> nuque
	SLASH_RANGE_TOLERANCE = 4,
	SLASH_COOLDOWN = 0.35,
	SLASH_BASE_DAMAGE = 35,
	SLASH_SPEED_FACTOR = 0.6, -- dégâts en plus par stud/s de vitesse
	SLASH_SPEED_CAP = 140, -- vitesse max prise en compte
	SLASH_MAX_DAMAGE = 120,
	SUPPLY_RANGE = 12, -- distance à une caisse de ravitaillement

	-- Titans (T004)
	TITAN_NAPE_DAMAGE_MULTIPLIER = 1,
	TITAN_NAPE_HEALTH = 100,
	TITAN_RESPAWN_DELAY = 6,
	TITAN_MIN_HEIGHT = 18,
	TITAN_MAX_HEIGHT = 34,
	TITAN_WALK_SPEED = 9,
	TITAN_DETECTION_RANGE = 450, -- les titans apparaissent à ~350 studs du centre
	TITAN_GRAB_RANGE_FACTOR = 0.55, -- portée d'attrape = hauteur x facteur
	TITAN_GRAB_WINDUP = 0.9,
	TITAN_GRAB_COOLDOWN = 2.5,
	TITAN_GRAB_DAMAGE = 35,
	TITAN_RETARGET_INTERVAL = 0.5,
	TITAN_CORPSE_TIME = 4,

	-- Difficulté (prototype : Facile seulement)
	DIFFICULTY_TITAN_STRENGTH = 1,

	-- Escouade (PNJ)
	SQUAD_SIZE = 3,
	SQUAD_BASE_HEALTH = 60, -- + Endurance
	SQUAD_ZIP_BASE_SPEED = 55, -- + Agilité x facteur
	SQUAD_ZIP_AGILITY_FACTOR = 0.6,
	SQUAD_WALK_SPEED = 20,
	SQUAD_FOLLOW_ZIP_DISTANCE = 35, -- au-delà, le membre « vole » vers le joueur
	SQUAD_SLASH_RANGE = 6,
	SQUAD_SLASH_COOLDOWN = 1.6,
	SQUAD_SLASH_BASE_DAMAGE = 10, -- + Attaque x facteur
	SQUAD_SLASH_ATTACK_FACTOR = 0.4,
	SQUAD_ATTACK_SEARCH_RANGE = 200,
	SQUAD_RESPAWN_TIME = 20, -- membre « blessé » : revient après ce délai (prototype)
	SQUAD_THINK_INTERVAL = 0.25,
	SQUAD_ORDER_RATE_PER_SECOND = 4,

	-- Missions et QG (T028)
	QG_ORIGIN = Vector3.new(0, 0, 2000), -- QG loin de la carte des missions : les titans n'y vont pas
	MISSION_BOARD_RANGE = 13, -- distance max joueur -> zone du tableau pour lancer ou rejoindre
	MISSION_PROMPT_KEY = Enum.KeyCode.F, -- Q et E servent déjà aux grappins
	MISSION_BRIEFING_TIME = 6, -- secondes entre « Partir » et le départ (les autres peuvent rejoindre)
	MISSION_TRAVEL_FADE = 0.8, -- fondu au noir avant la téléportation
	MISSION_RESULT_TIME = 8, -- durée de l'écran de résultat avant le retour au QG
	MISSION_REQUEST_RATE_PER_SECOND = 2,
}

return table.freeze(Config)
