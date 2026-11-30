# Architecture locale proposée

Le cas A est validé. Cette architecture fixe la base de travail du binôme. La validation de l'enseignant reste à confirmer.

## Services et propriété

| Service | Gestionnaire | Rôle | Réseaux | Port interne → hôte |
|---|---|---|---|---|
| db-ventes | Compose | PostgreSQL métier et suivi des traitements | data | 5432 → aucun |
| db-airflow | Compose | PostgreSQL des métadonnées Airflow | airflow | 5432 → aucun |
| airflow-init | Compose | Migration de la base et création du compte UI | airflow | Aucun |
| airflow-apiserver | Compose | UI et API d'exécution Airflow | airflow, interfaces | 8080 → 18080 |
| airflow-dag-processor | Compose | Analyse des DAG | airflow | Aucun publié |
| airflow-scheduler | Compose | LocalExecutor et exécution des tâches | airflow, data | Aucun publié |
| api | Compose | Flask, consultation et instrumentation | data, monitoring | 8000 → 8000 |
| grafana | Compose | Consultation du dashboard provisionné | monitoring | 3000 → 3000 |
| prometheus | Terraform | Scrape, stockage des séries et règles d'alerte | monitoring | 9090 → 9090 |
| postgres-exporter | Terraform | Lecture des statistiques PostgreSQL | data, monitoring | 9187 → aucun |

Les ports hôte sont liés à 127.0.0.1. Docker Desktop utilise les conteneurs Linux. Terraform utilise le provider Docker local avec le contexte desktop-linux ou le socket équivalent vérifié au LOT 1.

- Terraform possède les bridges ventes-data (interne) et ventes-monitoring, le volume ventes-prometheus et les deux conteneurs de supervision. Les noms réels dérivent de PROJECT_PREFIX. Il publie les noms des réseaux, du volume et l'URL Prometheus comme outputs.
- Compose crée les bridges privés airflow (interne) et interfaces, et rattache ses services aux deux réseaux Terraform déclarés external. Compose possède les volumes pg-ventes, pg-airflow, airflow-logs et grafana, préfixés par le nom de projet.
- L'API et l'exporter font le lien entre data et monitoring. L'interface Airflow est publiée via son bridge interfaces. Les bases restent internes.
- Les sources applicatives, CSV d'entrée et configurations de supervision sont montés en lecture seule là où ils sont consommés. Les données intermédiaires ont un emplacement d'écriture distinct. Les dumps vont dans un répertoire hôte exclu de Git. Prometheus et Grafana utilisent leurs volumes respectifs.
- Ordre de démarrage prévu : Terraform, bases et initialisation Airflow, services Compose. Les deux conteneurs Terraform peuvent démarrer avant la base et l'API. Les cibles deviennent saines après la mise en service de leurs dépendances. Au nettoyage, retirer les services Compose avant les réseaux Terraform.

## Versions de référence

| Technologie | Référence proposée |
|---|---|
| Airflow | apache/airflow:3.3.1, fab_auth_manager et LocalExecutor avec deux créneaux minimum. Configuration reprise du J1 en retirant Redis et le worker Celery. |
| PostgreSQL | postgres:16@sha256:f1c3376c26f2609ab9f29f71f824103fe2fcd8ee0346485cb6122a4f93df6f94, image locale vérifiée avec PostgreSQL 16.15 |
| API | python:3.12.13-slim-bookworm, Flask 3.0.3, psycopg2-binary 2.9.9, prometheus-client 0.21.1 |
| Supervision | prom/prometheus:v3.15.0, prometheuscommunity/postgres-exporter:v0.20.1, grafana/grafana:13.2.4 |
| Outils hôte | Terraform 1.16.6 et provider kreuzwerker/docker 4.6.0, Docker Compose v5.0.1, Python 3.12 |

Le LOT 1 inclut la vérification de démarrage et le verrouillage du provider. L'essai SQL du LOT 0 a exercé uniquement l'image PostgreSQL.

## Flux, secrets et permissions

~~~mermaid
flowchart LR
    CSV["CSV fictifs par magasin"] --> DAG["Airflow : qualité et deux agrégations"]
    DAG --> DB[("PostgreSQL ventes et suivi")]
    DAG --> AF[("PostgreSQL Airflow")]
    API["Flask"] -->|"Lecture des agrégats et vues"| DB
    EXP["postgres-exporter"] -->|"pg_monitor"| DB
    PROM["Prometheus"] -->|"Scrape /metrics"| API
    PROM -->|"Scrape /metrics"| EXP
    GRAF["Grafana"] -->|"PromQL"| PROM
    DB -->|"pg_dump"| DUMP["Dump local"]
~~~

Les secrets vivent dans code/.env, avec modèle vide. Les services reçoivent les variables nécessaires à leur rôle. Le futur script de préparation dérive le fichier code/.secrets/postgres_exporter.pass pour le montage en lecture seule dans le conteneur Terraform. Le HCL reçoit le chemin, et Compose ne gère pas ce conteneur. Les accès SQL et les mappings d'environnement sont détaillés dans le [contrat](CONTRAT_TECHNIQUE.md). HTTPS, haute disponibilité et reprise hors poste sortent du périmètre de cette plateforme locale.

Références de mise en œuvre : J1 §§1–6, J2 §§1–4, J3 §§2–5 et 8, J4 partie A §§1–7. [Airflow 3.3.1](https://airflow.apache.org/docs/apache-airflow/3.3.1/administration-and-deployment/production-deployment.html) · [PostgreSQL 16, privilèges](https://www.postgresql.org/docs/16/ddl-priv.html)
