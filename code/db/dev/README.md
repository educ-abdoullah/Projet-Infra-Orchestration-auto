# Base de développement du binôme

Les deux fichiers SQL simulent des états du pipeline pour développer l'API et l'instrumentation sans Airflow. Ce sont des fixtures. Les scripts les refusent sur toute base dont le nom diffère de ventes_dev. Garder ce dossier hors du montage d'initialisation métier. Le runtime métier charge uniquement db/init/.

## Démarrage local indépendant

Depuis la racine du dépôt, créer code/.env.dev, ignoré par Git, avec quatre lignes au format NOM=valeur. Utiliser des secrets locaux distincts pour POSTGRES_PASSWORD, VENTES_ETL_PASSWORD, VENTES_API_PASSWORD et VENTES_EXPORTER_PASSWORD. POSTGRES_PASSWORD initialise le compte postgres du cluster de test. Utiliser un nouveau volume de dev si cet environnement n'existe pas.

~~~powershell
$codePath = (Resolve-Path .\code).Path
$image = 'postgres:16@sha256:f1c3376c26f2609ab9f29f71f824103fe2fcd8ee0346485cb6122a4f93df6f94'
docker run -d --name ventes-dev-db --env-file .\code\.env.dev --env POSTGRES_DB=ventes_dev --publish 127.0.0.1:15432:5432 --mount 'type=volume,source=ventes-dev-pg,target=/var/lib/postgresql/data' --mount "type=bind,source=$codePath,target=/partage,readonly" $image
docker exec ventes-dev-db pg_isready -h 127.0.0.1 -U postgres -d ventes_dev
~~~

Attendre que pg_isready confirme la disponibilité avant de lancer les commandes suivantes dans l'ordre sur cette base neuve.

~~~powershell
docker exec ventes-dev-db psql -X -U postgres -d ventes_dev -f /partage/db/init/01_schema.sql
docker exec ventes-dev-db psql -X -U postgres -d ventes_dev -f /partage/db/init/02_roles.sql
docker exec ventes-dev-db psql -X -U postgres -d ventes_dev -f /partage/db/dev/01_succes.sql
~~~

Faire tourner Flask sur le poste avec VENTES_DB_HOST=127.0.0.1, VENTES_DB_PORT=15432, VENTES_DB_NAME=ventes_dev, VENTES_API_USER=ventes_api et VENTES_API_PASSWORD chargé localement avec la même valeur que celle utilisée au bootstrap. La fixture du 15 janvier 2026 fournit quatre ventes et un chiffre d'affaires de 6 750 centimes dans chacun des deux regroupements. Le dernier run est success, avec 4 lignes traitées et 4 secondes de durée simulée.

Pour simuler un échec plus récent :

~~~powershell
docker exec ventes-dev-db psql -X -U postgres -d ventes_dev -f /partage/db/dev/02_echec.sql
~~~

Le suivi passe à failed, 0 traitée, 2 rejetées, durée simulée 3 secondes. Le dernier succès et les agrégats restent disponibles. Les deux scripts de fixture sont rejouables. Les dates sont fixes et destinées à vérifier les fonctionnalités, et les scénarios d'alerte du rendu utilisent un vrai run. Pour mettre en pause la base de développement, utiliser docker stop ventes-dev-db et, pour reprendre, docker start ventes-dev-db.
