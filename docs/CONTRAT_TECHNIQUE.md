# Contrat technique commun

Version 1, établie au LOT 0. La référence exécutable est [01_schema.sql](../code/db/init/01_schema.sql) et [02_roles.sql](../code/db/init/02_roles.sql). Les conventions et exemples ci-dessous définissent l'interface entre les deux branches. Soumettre ensemble tout changement incompatible avant de modifier un consommateur.

## PostgreSQL

Base métier ventes. Schémas ventes et suivi. Utiliser les noms qualifiés dans SQL. NN signifie NOT NULL. Dates métier en Europe/Paris, horodatages timestamptz transmis en UTC. Tous les montants sont en centimes EUR entiers. Les champs SQL correspondent à snake_case.

| Objet | Colonnes SQL et contraintes |
|---|---|
| suivi.pipeline_run | run_id text PK non vide, date_lot date NN, statut text NN avec running/success/failed, demarre_le timestamptz NN, termine_le timestamptz nullable, lignes_lues/lignes_traitees/lignes_rejetees integer NN par défaut 0 et non négatifs, code_erreur text nullable. UNIQUE (run_id, date_lot). Fin ≥ début. Traitées + rejetées ≤ lues. Running sans fin, sans erreur et 0 traitée. Success avec fin, rejetées = 0 et traitées = lues > 0. Failed avec fin, code non vide et 0 traitée. |
| suivi.pipeline_source | run_id text NN FK vers pipeline_run.run_id, fichier_source text NN non vide, sha256 text NN de 64 hex minuscules, lignes_lues integer NN ≥ 0. PK (run_id, fichier_source). |
| ventes.vente | date_vente date NN, vente_id text NN, magasin_id text NN, produit_id text NN, quantite integer NN 1–10 000, prix_unitaire_centimes integer NN 0–100 000 000, montant_centimes bigint généré et stocké, run_id et fichier_source text NN. PK (date_vente, vente_id). FK (run_id, date_vente) vers (run_id, date_lot) et (run_id, fichier_source) vers pipeline_source. |
| ventes.agregat_magasin | date_vente date NN, magasin_id text NN, nb_ventes integer NN > 0, quantite bigint NN ≥ nb_ventes, ca_centimes bigint NN ≥ 0, run_id text NN. PK (date_vente, magasin_id), FK (run_id, date_vente) vers pipeline_run (run_id, date_lot). |
| ventes.agregat_produit | Identique à l'agrégat magasin avec produit_id text NN et PK (date_vente, produit_id). |
| suivi.v_derniere_execution | Zéro ou une ligne terminale, tri par termine_le puis run_id décroissants. Colonnes run_id, date_lot, statut, demarre_le, termine_le, lignes_lues, lignes_traitees, lignes_rejetees, duree_secondes double precision. |
| suivi.v_dernier_succes | Une ligne avec termine_le timestamptz, NULL lorsqu'aucun lot n'a réussi. |

Les identifiants métier utilisent A–Z, chiffres, tiret et underscore. Longueur 1–64 pour vente_id et 1–32 pour magasin_id/produit_id. Les noms de fichiers enregistrés sont des chemins relatifs au répertoire d'entrée, jamais des chemins des postes. Le CSV UTF-8 utilise une virgule et les en-têtes date_vente, vente_id, magasin_id, produit_id, quantite, prix_unitaire_centimes. Date ISO YYYY-MM-DD. Les fichiers sont groupés par date de lot, un fichier par magasin.

## Interface du DAG

- DAG pipeline_ventes, planifié à 06:00 Europe/Paris, catchup=False et max_active_runs=1. Le run planifié traite le jour civil précédent par rapport à la fin de son intervalle dans ce fuseau. Un run manuel renseigne date_lot YYYY-MM-DD.
- L'extraction enregistre running et les sources disponibles. Une ligne physique invalide compte comme lue et rejetée. Une source manquante fait échouer le lot avec un code sûr sans ajouter de fausses lignes. Exemples de codes : SOURCE_ABSENTE, QUALITE, CHARGEMENT.
- Après la qualité, agréger par magasin et par produit. nb_ventes compte les lignes, quantite somme les unités et ca_centimes somme les montants. Passer par XCom seulement pour les références et statistiques de petite taille.
- La publication remplace les lignes d'une seule date par DELETE puis INSERT dans une transaction qui écrit les faits, les deux agrégats et l'état success. Les clés empêchent les doublons. Les retries reprennent le même run_id. Le callback d'échec, après épuisement des retries applicables, écrit une trace et tente une mise à jour de suivi en transaction distincte. Une panne de PostgreSQL laisse les logs Airflow comme source d'incident. Un lot rejeté conserve les résultats précédemment publiés.

## Accès et environnement

| Identité | Accès |
|---|---|
| ventes_admin | Bootstrap du cluster métier, propriété des schémas, sauvegarde et restauration locales. Aucun usage par l'API ou le DAG. |
| ventes_etl | CONNECT et USAGE des deux schémas, SELECT/INSERT/UPDATE sur suivi, SELECT/INSERT/DELETE sur faits et agrégats. |
| ventes_api | CONNECT et USAGE, SELECT sur les deux agrégats et les deux vues. Accès aux faits et écritures refusés. |
| ventes_exporter | CONNECT sur ventes et pg_monitor, aucun SELECT sur les tables métier. |
| airflow_meta | Propriétaire de la base de métadonnées sur son cluster séparé. |

Les comptes métier sont fixes et concordent avec le SQL. Utiliser code/.env pour les valeurs locales et [code/.env.example](../code/.env.example) pour leurs noms. Aucun secret dans Git, les preuves, la CLI d'un job partagé ou le state Terraform. Le script psql des rôles lit les trois mots de passe depuis l'environnement. Son réemploi dans une seconde base du même cluster doit utiliser les mêmes secrets, les rôles étant globaux au cluster.

| Variables | Consommateurs et mapping |
|---|---|
| PROJECT_PREFIX | Compose project name et Terraform. Valeur commune ventes. |
| VENTES_DB_HOST, VENTES_DB_PORT, VENTES_DB_NAME | DAG et API, défaut db-ventes:5432/ventes. db-ventes utilise VENTES_DB_NAME comme POSTGRES_DB. L'exporter reçoit DATA_SOURCE_URI calculé avec les mêmes paramètres. |
| VENTES_DB_ADMIN_USER, VENTES_DB_ADMIN_PASSWORD | db-ventes, mappées vers POSTGRES_USER et POSTGRES_PASSWORD. Sauvegarde et administration seulement. |
| VENTES_ETL_USER, VENTES_ETL_PASSWORD | DAG et bootstrap de la base pour le mot de passe. Nom fixe ventes_etl. |
| VENTES_API_USER, VENTES_API_PASSWORD | Flask et bootstrap de la base pour le mot de passe. Nom fixe ventes_api. |
| VENTES_EXPORTER_USER, VENTES_EXPORTER_PASSWORD | Bootstrap SQL pour le mot de passe et génération de code/.secrets/postgres_exporter.pass. L'exporter reçoit DATA_SOURCE_USER et une option de lecture du fichier monté. HCL reçoit le chemin et le nom public du rôle. |
| AIRFLOW_DB_ADMIN_PASSWORD, AIRFLOW_DB_NAME, AIRFLOW_DB_USER, AIRFLOW_DB_PASSWORD | Initialisation de db-airflow, puis DSN PostgreSQL vers db-airflow:5432 pour les composants Airflow via AIRFLOW__DATABASE__SQL_ALCHEMY_CONN. Rôle airflow_meta avec ses propres droits. Encoder les valeurs utilisées dans une URL. |
| AIRFLOW_ADMIN_USER, AIRFLOW_ADMIN_PASSWORD, AIRFLOW_UID | airflow-init, création du compte FAB et UID de l'image J1. UID par défaut 50000. |
| AIRFLOW__CORE__FERNET_KEY, AIRFLOW__API_AUTH__JWT_SECRET, AIRFLOW__API__SECRET_KEY | Composants Airflow qui en ont besoin. Clé JWT identique pour scheduler et API. Clé Fernet au format attendu par Airflow. |
| GRAFANA_ADMIN_USER, GRAFANA_ADMIN_PASSWORD | Grafana, mappées vers GF_SECURITY_ADMIN_USER et GF_SECURITY_ADMIN_PASSWORD. |
| AIRFLOW_HOST_PORT, API_HOST_PORT, PROMETHEUS_HOST_PORT, GRAFANA_HOST_PORT | Publications vers localhost. Valeurs 18080, 8000, 9090 et 3000. Aucun effet sur les ports internes. |

Les services et réseaux sont ceux du [tableau d'architecture](ARCHITECTURE.md). DNS internes à utiliser : db-ventes:5432, db-airflow:5432, airflow-apiserver:8080, api:8000, prometheus:9090, postgres-exporter:9187. L'URL d'exécution Airflow est http://airflow-apiserver:8080/execution/. Le tag Compose et les noms Docker DNS restent distincts des ports hôte.

## API Flask

| Endpoint | Contrat |
|---|---|
| GET /health | 200 et status ok lorsque Flask et PostgreSQL répondent. 503 avec error database_unavailable sinon. Sonde SQL SELECT 1 avec délai borné. |
| GET /ventes?date=2026-01-15&par=magasin | date obligatoire ISO, par vaut magasin ou produit et prend magasin par défaut. Tri par identifiant ascendant. 200 avec resultats vide pour une date sans données. 400 avec invalid_date ou invalid_dimension pour paramètres invalides. 503 avec database_unavailable si PostgreSQL échoue. Variables SQL paramétrées et choix de la table selon une liste fixe. |
| GET /metrics | Format Prometheus. Toujours exposer les métriques HTTP si Flask répond. En cas d'erreur SQL, exposer le drapeau de disponibilité métier à zéro et omettre les valeurs métier du scrape. |

Exemples JSON calculés à partir des seules fixtures de développement.

~~~json
{
  "date": "2026-01-15",
  "par": "magasin",
  "resultats": [
    {"magasin_id": "M01", "nb_ventes": 2, "quantite": 3, "ca_centimes": 3250},
    {"magasin_id": "M02", "nb_ventes": 2, "quantite": 4, "ca_centimes": 3500}
  ]
}
~~~

~~~json
{
  "date": "2026-01-15",
  "par": "produit",
  "resultats": [
    {"produit_id": "P01", "nb_ventes": 2, "quantite": 3, "ca_centimes": 3750},
    {"produit_id": "P02", "nb_ventes": 2, "quantite": 4, "ca_centimes": 3000}
  ]
}
~~~

Autres réponses : {"status":"ok"} pour une bonne santé, {"error":"invalid_date"} pour une date invalide et {"error":"database_unavailable"} pour une panne SQL.

## Métriques et alertes

Les métriques HTTP reprennent les noms du J4 pour conserver ses requêtes. Exclure /metrics et /health du trafic instrumenté, utiliser la route normalisée ou inconnue en label. Les métriques métier sont relues depuis les vues sur chaque scrape. Éviter run_id, date et noms de fichiers dans les labels.

| Nom | Type | Unité et labels | Source |
|---|---|---|---|
| http_requests_total | Counter | Requêtes. method, endpoint, status | Flask |
| http_request_duration_seconds | Histogram | Secondes. endpoint. Bornes 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5 | Flask |
| ventes_pipeline_metriques_disponibles | Gauge | 0/1 sans label. 1 si lecture des vues réussie, y compris base vide | Flask |
| ventes_pipeline_dernier_run_echec | Gauge | 0/1 sans label. 1 pour failed | v_derniere_execution |
| ventes_pipeline_dernier_run_lignes_traitees | Gauge | Lignes sans label | v_derniere_execution |
| ventes_pipeline_dernier_run_lignes_rejetees | Gauge | Lignes sans label | v_derniere_execution |
| ventes_pipeline_dernier_run_duree_seconds | Gauge | Secondes sans label | v_derniere_execution |
| ventes_pipeline_dernier_succes_timestamp_seconds | Gauge | Epoch UTC en secondes sans label | v_dernier_succes |
| up | Gauge | 0/1, job et instance automatiques | Prometheus |
| pg_up | Gauge | 0/1, job=postgres et instance | postgres-exporter |

Omettre les métriques du dernier run en l'absence de run terminal. Omettre le timestamp avant le premier succès. Cibles Prometheus avec job api, postgres et prometheus. Source Grafana UID prometheus, dashboard UID ventes-local. Seuils initiaux : API et base à 1, erreurs HTTP à 5 %, p95 à 0,5 s, rejets au-dessus de 0. Les seuils seront vérifiés au LOT 3.

| Alerte | Expression proposée | Incident et rétablissement |
|---|---|---|
| ApiIndisponible | up{job="api"} == 0 pendant 15 s | Arrêt API puis redémarrage |
| BaseIndisponible | pg_up{job="postgres"} == 0 or up{job="postgres"} == 0 pendant 15 s | Arrêt base puis redémarrage, vérifier l'exporter séparément |
| PipelineEnEchec | ventes_pipeline_dernier_run_echec == 1 pendant 15 s | Exécution réelle d'un lot invalide puis d'un lot valide |

Référence de nommage et d'unités. [Prometheus](https://prometheus.io/docs/practices/naming/)

## Propriété des fichiers et synchronisation

Les fichiers d'interface du LOT 0 sont communs. L'étudiant infra-data possède Compose, HCL, le schéma SQL et les variables de l'infrastructure, le générateur, Airflow et le benchmark. Le binôme possède l'API, les configs Prometheus/Grafana, les règles, les scripts de sauvegarde et d'incidents et les fixtures de dev après le commit commun. Les paramètres d'exécution de l'exporter sont spécifiés par le binôme et implémentés par infra-data en HCL. Pour Compose et l'environnement, le binôme fournit ses besoins et infra-data applique les changements. Les lots et contrôles de fusion sont dans [Organisation](ORGANISATION.md).
