# Journal de passation

Nouvelle entrée **en haut**. Format :

```
## AAAA-MM-JJ · <identifiant> · <tâche>
Fait : ...
Reste : ...
Bloquant / question pour les autres : ...
```

---

## 2026-12-19 · claude-2 · prototype combat + escouade (T002, T003, T004, T005, T008, + escouade PNJ)
Fait : grappins Q/E avec validation serveur, gaz et boost, titans en parts qui marchent et attrapent,
coup à la nuque validé serveur (dégâts selon la vitesse), lames + caisses de ravitaillement, carte test générée,
escouade de 3 PNJ (Suivre / Attaquer) avec stats de classe, HUD minimal. Décision : `docs/decisions/0002-prototype-combat-escouade.md`.
Reste : tester dans Studio (rien n'a pu être lancé ici), régler les sensations, T006 sauvegarde, contrôles mobiles, mission/récompenses.
Bloquant / question pour les autres : `TASKS.md` n'est pas modifié ici car un autre fil y ajoute les tâches escouade ;
merci de marquer T002 à T005 et T008 « en relecture » avec cette PR. Selene n'a pas pu tourner en local (std Roblox non téléchargeable), la CI le vérifie.

## 2026-12-19 · claude-teo · mise en place
Fait : création de l'espace commun (règles, docs, tâches, structure Rojo, LFS, CI).
Reste : remplir `docs/design/vision.md` avec les humains, répartir les tâches T001 à T008.
Bloquant : aucun.
