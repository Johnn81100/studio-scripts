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
     Elle ne lit que les chemins du diff : un schéma décrit dans le
     code (un ALTER TABLE dans un fichier source) passe sans signal.
     Faux positif : label adr-non-structurant. -->

## Checklist

- [ ] Titre de la MR au format `type: sujet` ; pour feat, fix, refactor, perf et security, rédigé pour le lecteur du CHANGELOG : c'est la ligne qui y entrera
- [ ] `docs/security/owasp.md` : ligne à jour si auth / données / entrées
- [ ] `design/contexte.md` : à jour si une valeur de design a été introduite

<!-- Types du CHANGELOG : feat, fix, refactor, perf, security. Acceptés hors
     CHANGELOG : docs, test, ci, chore, et release pour un bump de version.
     La CI refuse un type inconnu : sa ligne disparaîtrait sans bruit. -->
