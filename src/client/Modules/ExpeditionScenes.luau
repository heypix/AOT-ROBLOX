-- Coordonnées en studs relatives au sol de chaque secteur.
local V=Vector3.new
local book={}
book.shots={
	rempart_patrouille={
		index="01",title="La garde du soir",voice="Capitaine Armand",
		line="Quatre silhouettes à l’est. Tenez la porte !",
		cue="bell",role="officier",actor=V(4,55,-217),
		from=V(-62,109,-92),to=V(12,82,-142),look=V(0,82,-332),lens=57,
		close=V(-6,4.2,12),endAt=V(1,3.8,8.6),focal=4.1,
	},
	rempart_marche={
		index="02",title="Les halles désertées",voice="Infirmière Lise",
		line="Deux blessés dans les halles. Je garde le passage libre.",
		cue="raven",role="soigneur",actor=V(-300,0,-115),
		from=V(-320,25,-61),to=V(-311,9,-91),look=V(-312,4,-140),lens=55,
		close=V(-5,2.1,10),endAt=V(-1,4,8),focal=3.6,
	},
	port_brume={
		index="03",title="La dernière marée",voice="Contremaître Nils",
		line="Trois cargaisons sur les quais. On appareille dès votre retour.",
		cue="horn",role="docker",actor=V(-174,.86,-171),
		from=V(76,112,-113),to=V(-38,84,-147),look=V(0,62,-367),lens=60,
		close=V(7,3.2,11),endAt=V(.8,4,9),focal=3.5,
	},
	foret_chasse={
		index="04",title="La piste haute",voice="Éclaireuse Alma",
		line="Le convoi attend notre signal. Allumez les trois balises.",
		cue="wood",role="guetteur",actor=V(3,66.5,-377),
		from=V(-16,20,-314),to=V(17,57,-342),look=V(10,78,-393),lens=67,
		close=V(-5,5,11),endAt=V(1,3.8,8),focal=4,
	},
	cite_dernier_rempart={
		index="05",title="Sous les arches",voice="Sergente Maud",
		line="Quatre soldats manquent à l’appel. Couvrez leur évacuation !",
		cue="thunder",role="officier",actor=V(32,0,-48),
		from=V(108,127,-167),to=V(29,91,-119),look=V(48,58,-382),lens=61,
		close=V(-6,4.1,12),endAt=V(-2,3.6,8),focal=3.9,
	},
	nuit_sans_aube={
		index="06",title="Le dernier signal",voice="Veilleur Éloi",
		line="Les feux se sont éteints. Suivez ma lanterne et rallumez les balises.",
		cue="owl",role="veilleur",actor=V(12,0,-49),
		from=V(-9,6,-109),to=V(5,17,-151),look=V(22,12,-220),lens=57,
		close=V(2,3.9,7),endAt=V(-5,3.6,10),focal=3.6,
	},
}
-- Rôle, point initial, destination éventuelle, vitesse, orientation au repos.
local function path(role,x,z,tx,tz,speed,y,angle)
	return {role=role,a=V(x,y or 0,z),b=tx and V(tx,y or 0,tz),speed=speed or 4,yaw=math.rad(angle or 0)}
end
book.routes={
	Rempart={
		path("garde",-15,-36,-15,-136,5),path("garde",-22,-40,-22,-140,5),
		path("civil",25,-105,25,-24,8),path("marchand",-67,-85,nil,nil,nil,0,45),
		path("docker",57,-81,57,-122,3.6),path("civil",-36,21,-106,21,6),
		path("veilleur",20,-222,20,-241,3,55),path("garde",-12,-223,nil,nil,nil,55),
		path("marchand",-291,-146,nil,nil,nil,0,68),path("civil",-318,-175,-318,-96,8),
		path("civil",-297,-84,-297,-110,6),path("marchand",344,132,nil,nil,nil,0,90),
		path("soigneur",331,137,nil,nil,nil,0,120),path("docker",305,100,305,181,4),
		path("garde",14,142,14,39,5),path("civil",-150,25,-206,25,5),
	},
	Port={
		path("garde",-15,-39,-15,-150,5),path("docker",17,-116,17,-29,4),
		path("docker",-131,-152,-42,-152,4),path("civil",129,-147,41,-147,5),
		path("docker",58,-170,58,-199,3,.86),path("veilleur",116,-180,nil,nil,nil,.86,75),
		path("docker",-278,-208,-329,-208,3.6,.41),path("garde",-260,-150,-189,-150,5),
		path("docker",168,314,168,383,3.6,.86),path("veilleur",174,182,nil,nil,nil,.86,180),
		path("docker",285,-287,354,-287,4),path("garde",280,-301,nil,nil,nil,0,-65),
		path("docker",-16,28,-16,113,4),path("garde",-174,-189,nil,nil,nil,.86,86),
		path("civil",66,143,147,143,6),
	},
	Foret={
		path("guetteur",-11,-36,-11,-128,5),path("garde",14,-110,14,-38,4),
		path("veilleur",-31,-63,nil,nil,nil,0,-20),path("civil",32,34,32,105,6),
		path("garde",-126,-381,-30,-381,4,66.5),path("veilleur",-92,-380,nil,nil,nil,66.5),
		path("guetteur",112,-381,190,-381,5,66.5),path("garde",92,-380,nil,nil,nil,66.5),
		path("guetteur",-309,118,nil,nil,nil,0,125),path("veilleur",89,-311,nil,nil,nil,0,-110),
		path("garde",343,219,nil,nil,nil,0,68),path("garde",-122,17,-39,17,5),
		path("docker",33,-21,124,-21,4),
	},
	Ruines={
		path("civil",-12,-151,-12,-29,9),path("civil",-20,-139,-20,-34,8),
		path("garde",21,-70,21,-145,5),path("veilleur",-32,-54,nil,nil,nil,0,-56),
		path("civil",-93,16,-26,16,7),path("garde",124,16,32,16,6),
		path("soigneur",-338,-146,nil,nil,nil,0,-128),path("veilleur",-320,-158,nil,nil,nil,0,52),
		path("soigneur",317,-284,nil,nil,nil,0,-107),path("garde",335,-282,nil,nil,nil,0,123),
		path("soigneur",-247,323,nil,nil,nil,0,101),path("soigneur",282,146,nil,nil,nil,0,-126),
		path("veilleur",298,147,nil,nil,nil,0,125),path("garde",12,29,12,134,6),
		path("civil",-14,131,-14,38,7),
	},
}
return book