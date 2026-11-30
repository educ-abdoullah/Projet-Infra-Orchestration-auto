# Plateforme locale de ventes

Infrastructure du projet final et base PostgreSQL des ventes fictives.
Terraform provisionne les réseaux externes et la collecte des métriques.
Docker Compose démarre les deux bases et les composants Airflow.

## Prérequis et démarrage sous Windows

PowerShell 7, Docker Desktop actif en mode conteneurs Linux avec au moins 4 Gio, Docker Compose v5 et Terraform 1.16.6. Sélectionner le contexte Docker Desktop Linux. Libérer 18080 et 9090 ou définir des valeurs locales avant le démarrage. Les services API et Grafana utilisent plus tard 8000 et 3000.

Exécuter les commandes suivantes depuis la racine du dépôt.

~~~powershell
.\code\scripts\preparer.ps1 -Action Start
.\code\scripts\preparer.ps1 -Action Status
~~~

Le script crée une fois code/.env à partir du modèle, génère des secrets et clés Airflow, restreint les ACL Windows et monte le secret de l'exporter depuis code/.secrets/. Il vérifie les ports, valide Compose, initialise Terraform, applique le plan sans suppression ni remplacement et attend les healthchecks. Airflow-init migre la base et crée le compte FAB. Les scripts de base PostgreSQL s'exécutent à la création des volumes, avec db/init/ pour les ventes et db/airflow/ pour les métadonnées. Les fixtures de db/dev/ ont leur propre procédure.

Si le registre Terraform est inaccessible, passer -MiroirTerraform avec le chemin absolu d'un miroir local contenant le provider verrouillé pour Windows, par exemple le cache .terraform/providers du TP Jour 3 en lecture seule.

| Interface | Adresse |
|---|---|
| Airflow | http://localhost:18080 |
| Prometheus provisoire | http://localhost:9090 |
| API et Grafana après intégration | http://localhost:8000 et http://localhost:3000 |

Pour Airflow, l'utilisateur local est AIRFLOW_ADMIN_USER, par défaut airflow. Consulter AIRFLOW_ADMIN_PASSWORD dans code/.env sur le poste. Les interfaces et bases utilisent leurs ports internes en réseau Docker, et seules les interfaces prévues sont publiées sur localhost.

## Contrôle du LOT 1

Pour rendre disponible le DAG temporaire, ajouter -DagTechnique à l'appel Start ou Prepare. Exécuter les vérifications suivantes depuis code/.

~~~powershell
docker compose exec -T airflow-scheduler airflow dags list-import-errors
docker compose exec -T airflow-scheduler airflow dags unpause lot1_smoke
docker compose exec -T airflow-scheduler airflow dags trigger lot1_smoke
docker compose exec -T airflow-scheduler airflow dags list-runs lot1_smoke
terraform -chdir=terraform plan -detailed-exitcode
~~~

Dans l'UI Airflow, ouvrir lot1_smoke, puis le run manuel et les journaux des tâches. Le DAG est généré localement et ignoré par Git. Il peut être mis en pause et archivé hors du dossier des DAG une fois l'essai terminé. Le pipeline des ventes arrive au LOT 2.

## Intégration de la supervision

Le démarrage de base utilise la configuration temporaire code/.runtime/prometheus, générée localement. Terraform choisit code/monitoring/prometheus lorsque prometheus.yml s'y trouve. Après réception des fichiers du binôme, valider le dossier et préparer le plan depuis la racine.

~~~powershell
$config = (Resolve-Path '.\code\monitoring\prometheus').Path
docker run --rm --network none --mount "type=bind,source=$config,target=/etc/prometheus,readonly" --entrypoint /bin/promtool prom/prometheus:v3.15.0 check config /etc/prometheus/prometheus.yml
$plan = Join-Path (Resolve-Path '.\code\.runtime').Path 'monitoring-final.tfplan'
terraform -chdir=code/terraform plan -replace=docker_container.prometheus "-out=$plan"
~~~

Le plan doit remplacer uniquement le conteneur Prometheus et conserver son volume de séries. Après accord explicite, appliquer ce plan avec terraform -chdir=code/terraform apply $plan. Le profil Compose integration active ensuite Flask et Grafana.

~~~powershell
.\code\scripts\preparer.ps1 -Action Start -Integration
~~~

## Arrêt

~~~powershell
.\code\scripts\preparer.ps1 -Action Stop
~~~

Les volumes, réseaux et le state sont conservés. Relancer Start pour reprendre. La suppression des volumes et la destruction Terraform sont des opérations distinctes.
