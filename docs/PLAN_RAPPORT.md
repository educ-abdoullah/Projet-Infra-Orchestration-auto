# Plan du rapport final

Couverture avec titre et cas A, module Infrastructure Orchestration & Automation, formation, prénoms et noms complets et date de remise. Corps de 12 à 20 pages hors couverture et annexes. Ce plan sert à répartir les sections et à préparer les preuves.

| Section demandée | Responsable | Éléments à préparer |
|---|---|---|
| 1. Contexte et périmètre | Infra-data | Cas, objectifs, volume, risques du cadrage et sources |
| 2. Architecture | Infra-data, revue du binôme | Schéma annoté, services, Terraform/Compose et transposition cloud |
| 3. Automatisation et orchestration | Infra-data | DAG, contrôle qualité, résultat, exécution et échec provoqué |
| 4. Conteneurisation et IaC | Infra-data | Choix, extraits versionnés, plan/apply, ordre de nettoyage et propriété |
| 5. Supervision et alertes | Monitoring-security | Cibles, métriques, dashboard provisionné, incidents observés |
| 6. Sécurité, résilience et conformité | Monitoring-security | Audit, corrections avant/après, protections, RPO/RTO, sauvegarde, restauration, panne et gouvernance |
| 7. Optimisation | Infra-data | Protocole et durées benchmark, résultat comparé, gain opérationnel |
| 8. Risques, limites et recommandations | Les deux | Limites observées, points non testés et recommandations pour la production |
| 9. Répartition du travail | Les deux | Réalisations réelles de chacun et absence d'extension obligatoire |
| Annexe. Sources | Les deux | TP, énoncé, versions, documentation et outils d'aide utilisés |

## Captures et preuves à conserver

- Docker et Terraform : outputs, plan/apply, état des services et des volumes, santé, vérification destroy sur environnement isolé après accord.
- Airflow et SQL : graphe, horaires des branches, succès programmé, retry, échec qualité, callback, requêtes de contrôle et replay du lot.
- Supervision : Targets, métriques d'un run, dashboard provisionné, états des alertes avant, pendant et après chaque incident.
- Audit : constats et corrections avant/après, preuves des permissions, ports et UID. Rétention et traçabilité d'un lot.
- Résilience : point récupérable, vérification du contenu restauré, durée et retour de l'API après panne.
- Livraison : vérification du README depuis l'archive extraite et inventaire final sans secrets.

## Tableaux à compléter après les essais

| Tableau | Colonnes à relever |
|---|---|
| Exécutions Airflow | Horodatage, lot, run, mode, tâches, durée, lignes lues/traitées/rejetées, statut et preuve |
| Alertes | Règle, incident, seuil, début, Pending, Firing, Inactive, action de reprise et preuve |
| Audit | Référence, constat, catégorie, gravité, recommandation, avant/après et contrôle final |
| Récupération | Point de sauvegarde, taille, perte admissible et observée, début/fin de restauration, durée, comptages et réponse API |
| Benchmark | Variante, lot, conditions, répétition, durée, résultat d'intégrité, médiane et gain |
| Efficacité opérationnelle | Procédure initiale, procédure automatisée, manipulations ou temps évités et méthode |
| Test depuis le ZIP | Étape README, résultat, version ou environnement, anomalie et correction |
| Répartition | Étudiant, livrable, vérification croisée et preuve |

Les captures et données de développement portent leur contexte. Les mesures du rapport proviennent des tests réellement exécutés sur la plateforme et sont expurgées.
