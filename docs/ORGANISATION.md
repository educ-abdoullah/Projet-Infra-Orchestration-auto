# Organisation du binôme

Deux étudiants, cas A, travail local, socle obligatoire. Les fichiers communs du LOT 0 sont sous docs/ et code/. Le suivi individuel et les preuves de travail restent hors Git. Chaque lot technique fait l'objet d'un contrôle à sa fin. Les commandes ci-dessous se lancent à la racine du dépôt, sauf mention contraire.

## Responsabilités

| Propriétaire | Périmètre et fichiers |
|---|---|
| Étudiant infra-data | code/docker-compose.yml, code/terraform/, code/db/init/, code/.env.example, code/scripts/preparer.ps1. Infrastructure, PostgreSQL, secrets d'exécution, réseaux, volumes et healthchecks. |
| Étudiant infra-data | code/data/, code/airflow/, code/scripts/benchmark.ps1. Générateur, DAG, qualité, parallélisme, idempotence et optimisation. |
| Étudiant monitoring-security | code/api/, code/monitoring/, code/db/dev/. Flask, instrumentation, Prometheus, exporter au niveau fonctionnel, Grafana et alertes. |
| Étudiant monitoring-security | code/scripts/sauvegarder.ps1, restaurer.ps1, incident.ps1. Audit, sécurité, sauvegarde, restauration, incidents, résilience et gouvernance. |
| Tous les deux | Contrat, revue croisée, test de bout en bout, README et rapport. Vous convenez des changements visibles par les deux branches. Infra-data assemble le README, le rapport et le ZIP. |

Le service Terraform exporter a un seul éditeur HCL, infra-data. Monitoring-security définit les besoins de l'exporter, vérifie ses métriques et remonte les corrections. De même, le binôme propose les mappings et ports de son service pour Compose sans éditer en parallèle le même fichier. Chaque étudiant conserve ses preuves locales expurgées et transmet celles qui alimentent le rapport.

~~~text
Projet/
├── .gitignore
├── docs/                         # Contrat, architecture, coordination, rapport
├── code/
│   ├── .env.example
│   ├── db/
│   │   ├── init/                 # Schéma et rôles du runtime
│   │   └── dev/                  # Fixtures chargées manuellement
│   ├── docker-compose.yml        # LOT 1
│   ├── terraform/                # LOT 1
│   ├── airflow/ et data/         # LOT 2
│   ├── api/ et monitoring/       # Branche du binôme
│   └── scripts/ et README.md     # Complétés au fil des lots
└── SUIVI_PROJET/                 # Local et exclu
~~~

## Lots parallèles et synchronisation

Budget d'environ 14 h de projet. Les deux colonnes avancent en parallèle dès que le contrat le permet. Les durées sont des créneaux de pilotage, pas des heures à cumuler par étudiant.

| Lot et durée | Infra-data | Monitoring-security | Point de synchronisation et validation |
|---|---|---|---|
| 0 Cadrage · 45 min | Schéma commun, versions, plan et branches | Revue des métriques, droits API et fixtures | S0 Commit commun et essai PostgreSQL isolé. Validation externe consignée séparément. |
| 1 Infrastructure · 1 h 30 | Terraform, services Docker, PostgreSQL, Airflow et healthchecks | API sur ventes_dev, instrumentation HTTP, brouillon Grafana/Prometheus | S1 Particularités Docker, noms DNS, UID, ports et rôle lecture. Confirmer que le réseau et les ressources appartiennent à leur gestionnaire. |
| 2 Flux · 2 h | Générateur, qualité bloquante, retries, Airflow et publication | API et métriques de run sur fixtures succès/échec. Préparer scénarios et scripts de sauvegarde | S2 Schéma réellement utilisé, agrégats, réexécution et états success/failed comparés au contrat. |
| 3 Intégration · 2 h 30 | Attaches réseau, paramètres HCL/Compose, raccordement au vrai DAG | API, exporter, dashboard, cibles et 3 règles | S3 Parcours réel CSV→DAG→SQL→API→Prometheus/Grafana. Dashboard provisionné et alertes prêtes. |
| 4 Validation, sécurité et optimisation · 3 h | Mesures avant/après, améliorations et corrections infra/SQL | Trois incidents, audit, protections, sauvegarde, restauration et reprise | S4 Revue des preuves, résultats expurgés et décisions de correction. |
| 5 Livraison · 4 h 15 | Validation depuis zéro, assemblage README, rapport et ZIP | Sections supervision, sécurité et reprise, contrôle croisé du ZIP | S5 Démarrage depuis l'archive, nom et inventaire contrôlés, limites documentées. |

Les références TP par étape et la grille de contrôle sont réunies dans [Couverture](COUVERTURE.md). Le [plan de rapport](PLAN_RAPPORT.md) précise les preuves à conserver.

## Git

Le premier commit sert de base commune. main est la branche d'intégration. Chaque étudiant travaille dans son propre clone ou worktree, sur sa branche. Les checkpoints S1 à S5 servent à intégrer après revue. Éviter les modifications simultanées d'un fichier partagé. Les secrets sont créés localement par chaque étudiant.

~~~powershell
git status --short
git switch infra-data
# Pour le binôme, utiliser : git switch monitoring-security
# Indexer uniquement les fichiers concernés par son lot.
# Exemple pour infra-data : git add -- code/docker-compose.yml
# Exemple pour monitoring-security : git add -- code/api/app.py
git commit -m "Décrire le travail réalisé"
~~~

Le dépôt actuel est local. Pour remettre le commit commun au binôme sans distant, créer un bundle en dehors du dossier du projet, puis lui transmettre le fichier par votre canal habituel.

~~~powershell
git bundle create ..\ventes-lot0.bundle main infra-data monitoring-security
git bundle verify ..\ventes-lot0.bundle
# Chez le binôme
git clone --branch monitoring-security .\ventes-lot0.bundle ventes
cd ventes
git remote rename origin amorcage
# Si nécessaire, créer la branche locale d'intégration
git branch --track main amorcage/main
~~~

Pour des échanges locaux ultérieurs, produire un bundle actualisé avec les trois branches et récupérer ses refs sur le poste destinataire.

~~~powershell
git fetch ..\ventes-echange.bundle refs/heads/infra-data:refs/remotes/echange/infra-data refs/heads/monitoring-security:refs/remotes/echange/monitoring-security
git switch main
git merge --no-ff echange/monitoring-security
~~~

Si le binôme choisit un dépôt distant qu'il contrôle, le configurer et publier seulement après accord.

~~~powershell
git remote add origin 'URL_DU_DEPOT'
git remote -v
git push -u origin main
git push -u origin infra-data
git push -u origin monitoring-security
# Synchronisation ultérieure
git fetch origin
git switch infra-data
git merge origin/main
~~~

Le bundle est un moyen de transfert Git. Le ZIP final de l'énoncé est préparé séparément à partir d'une liste de fichiers de rendu.
