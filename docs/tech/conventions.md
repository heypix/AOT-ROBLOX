# Conventions de code

- Fichiers `.luau`, `--!strict` en première ligne.
- Noms : `PascalCase` pour modules et types, `camelCase` pour variables et fonctions locales, `SCREAMING_CASE` pour les constantes de `Config`.
- Un module = une responsabilité. Pas plus de ~300 lignes sans bonne raison.
- Pas de `wait()` : utiliser `task.wait`, `task.spawn`, `task.defer`.
- Toute connexion créée pour un joueur ou un titan est déconnectée à sa disparition.
- Les valeurs de gameplay vivent dans `src/shared/Config.luau`, jamais en dur.
- Formatage StyLua (tabulations, 120 colonnes) et lint Selene (standard `roblox`) avant chaque commit.
