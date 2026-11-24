## Changements

<!-- Ce que fait cette MR, en une ou deux phrases. -->

## Décision structurante

Cette MR tranche-t-elle une décision structurante ? Coche une seule case.

- [ ] Non
- [ ] Oui, un ADR est ajouté dans `docs/adr/`

<!-- Structurante = au moins un de ces cas :
     - une dépendance externe ajoutée, retirée ou remplacée
     - un changement de schéma de données
     - un module, une couche ou un service qui apparaît
     - une API publique ou un contrat d'échange qui change
     - un choix d'hébergement, de stockage ou d'authentification
     La CI échoue si aucune case n'est cochée, si « Oui » l'est sans
     nouveau fichier dans docs/adr/, ou si « Non » l'est alors que le
     diff touche une dépendance, une migration ou crée un module.
     Faux positif : label adr-non-structurant. -->

## Checklist

- [ ] `CHANGELOG.md` : une entrée sous `[Non publié]`
- [ ] `docs/security/owasp.md` : ligne à jour si auth / données / entrées
- [ ] `design/contexte.md` : à jour si une valeur de design a été introduite

<!-- MR sans impact fonctionnel (typo, CI) : pose le label skip-changelog,
     la vérification automatique sera ignorée. -->
