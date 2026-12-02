# Documentation - {{PROJET}}

| Fichier | Quand l'ouvrir |
|---|---|
| `architecture.md` | Au démarrage, puis à chaque fin de phase |
| `security/owasp.md` | À chaque feature touchant auth / données / entrées |
| `adr/` | À chaque décision technique structurante |

## Les dossiers cachés

Ces dossiers commencent par un point : `ls` ne les montre pas, mais ils sont
commités et ils travaillent.

| Dossier | Pourquoi il existe |
|---|---|
| `.ci/` | Le script de vérification des ADR et ses signaux. Ce n'est pas une convention, c'est un choix de ce projet : le script est appelé à l'identique par GitHub et par GitLab, donc le loger dans le dossier de l'une l'aurait rendu inutilisable pour l'autre. |
| `.github/` ou `.gitlab/` | Imposés par la forge, qui ne lit que ces chemins exacts : template de PR/MR, et job CI qui fait échouer la fusion si le titre n'a pas de type connu, si `CHANGELOG.md` ne correspond plus à l'historique, ou si une décision structurante est déclarée sans ADR. |
| `.claude/` | La configuration Claude Code du projet, plus ses skills et ses agents. |

### Deux fichiers de réglages, un seul commité

`.claude/settings.json` est versionné : ce qui vaut pour tout le monde y va — permissions partagées, hooks du projet. Il arrive vide, c'est normal : il déclare l'emplacement, pas un contenu.

Le second, `settings.local.json`, est ignoré par git. C'est le tien, et **c'est là qu'atterrit une permission accordée à la volée** pendant une session. Elle ne profite donc à personne d'autre tant qu'elle y reste.

> Une permission que toute l'équipe devrait avoir se recopie à la main dans `settings.json`. Sans ce geste, chacun réautorise la même chose de son côté, et le projet n'en garde aucune trace.

Aucun secret dans l'un ni dans l'autre : ni jeton, ni clé, ni chaîne de connexion. Ils vont dans les variables d'environnement.

## Le CHANGELOG

`CHANGELOG.md` ne s'écrit pas à la main : `changelog.sh`, à la racine, le
reconstruit depuis les commits de `main`, une ligne par PR fusionnée en
squash, pour les seules versions taguées. Le titre de la PR est donc la
ligne du CHANGELOG. Les mêmes contrôles que la CI se lancent à la main :

```bash
bash changelog.sh --titre "feat: export CSV des commandes"
bash changelog.sh --verifier
```

Sous Windows, ces commandes se tapent dans Git Bash. Dans PowerShell, `bash`
lance WSL, qui ne lit pas un dépôt ou un worktree Windows et peut annoncer à
tort un CHANGELOG périmé. Depuis PowerShell, appeler Git Bash par son chemin :
`& "$env:ProgramFiles\Git\bin\bash.exe" changelog.sh --verifier`.

Publier une version : voir la section du même nom dans `AGENTS.md`.

Créé le {{DATE}}
