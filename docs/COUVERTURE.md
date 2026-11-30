# Couverture de l'énoncé

Le projet rend le socle obligatoire pour deux étudiants. I désigne infra-data et M monitoring-security. Les références J1 à J4 renvoient aux quatre TP. Chaque contrôle alimente le rapport ou le test du ZIP. La colonne validation décrit des essais à effectuer, sauf mention d'un résultat déjà observé.

| Exigence de l'énoncé | Responsable | Lot et référence | Validation |
|---|---|---|---|
| Cas, architecture, équipe, risques et répartition | I, revue M | 0, énoncé §§1 et 3 | Cas A confirmé, architecture proposée à faire approuver, rôles et dépendances écrits. |
| Données fictives et générateur livré, volume crédible | I | 2, énoncé §1, J1 §3 | Génération reproductible d'environ 50 000 lignes, contrôle des données et présence du script dans le ZIP. |
| DAG ≥ 4 tâches, ≥ 2 branches possibles en parallèle, planifié | I | 2, §2.1 A, J1 §§2–4 | Chronologie et graphe, exécution planifiée observée. |
| Retries, contrôle qualité bloquant, signalement et données persistantes | I | 2, A, J1 §§4–6 et J2 §4 | Cas transitoire, lot invalide, callback et transaction de chargement. Vérification SQL après recréation. |
| Compose ≥ 4 services, healthchecks, restart, volumes, limite sur ≥ 1 service | I | 1 et 3, B, J1 §1, J2 §§2–4, J4 A §§2 et 7 | Examiner services et inspecter health, restart et limites. Vérifier persistance et reprise. |
| Images précises, aucun latest, .env local et modèle sans secret | I, contrôle M | 1 et 5, B, J2 §2 et J4 A §2 | Inspecter les références, git check-ignore et contenu du ZIP. |
| Terraform ≥ 1 réseau, 1 volume, 2 conteneurs, variables et outputs | I | 1, C, J3 §§2–5 | plan/apply, état et outputs. Propriété unique par ressource, deuxième plan stable. |
| Destroy utilisable, exclusions état et .terraform/ | I | 5, C, J3 §§3 et 8 | Destruction approuvée d'une pile de validation, archive et Git contrôlés. |
| Trois cibles et métriques techniques et métier d'une app du projet | M | 3, D, J4 A §§1–4 | Targets UP, variation du trafic, concordance des vues et des métriques du DAG. |
| Grafana ≥ 5 panneaux, seuils et JSON chargé automatiquement | M | 3, D, J4 A §5 | Démarrage avec volume neuf, affichage du dashboard et seuils vérifiés, présence du JSON. |
| ≥ 3 alertes dont une sur le flux, incident et réaction documentés pour chacune | M, I fournit le lot invalide | 4, D, J4 A §6 | Trois cycles réels Pending/Firing/Inactive horodatés après arrêt API, arrêt SQL et échec du DAG. |
| Audit ≥ 8 constats avec gravité, catégorie et recommandation, plusieurs sécurité et ≥ 1 résilience | M | 4, E, J4 B §§8–9 | Grille sur le projet réel, constats en lien avec fichiers et observations. |
| Corrections prioritaires avant/après et ≥ 3 mesures vérifiables | M valide, I applique les changements de ses fichiers | 4, E, J4 A §§2 et 7, J4 B §§8–9 | Comparer les états et contrôler ports, rôles, UID et secrets. |
| RPO/RTO, sauvegarde et restauration chronométrée | M | 4, E, J2 §4, J4 B §8 | Vérifier point récupérable, durée réelle, intégrité et consultation après restauration. |
| Panne de service et réaction | M | 4, E, J4 A §7 | Noter indisponibilité et retour, distinguer restart automatique et arrêt volontaire. |
| Gouvernance et conformité | M, I fournit la traçabilité | 4, E, J1 §6, J4 B §8 | Vérifier accès, durées et lien source/run. Expliquer l'absence de données personnelles dans le flux métier. |
| Amélioration avant/après et gain opérationnel | I, M fournit la preuve de provisioning | 4, F, J4 A §§4–5 | Benchmark avec mêmes données et mesures réelles. Prouver les manipulations Grafana évitées. |
| Extensions selon effectif | I | 0 et 5, §2.2 | Deux étudiants confirmés, aucune extension obligatoire. |
| Git, sources et répartition réelle | Les deux | 0–5, §3.2, J2 §8, J3 §§6–7 pour les échanges Git | Historique local, relecture croisée et tableaux de contributions et sources. |
| Rapport 12–20 pages, couverture et neuf sections, transposition cloud et limites | I assemble, M produit ses sections | 5, §§4.3 et 5 | Contrôle pagination, garde, sources, preuves et résultats réellement obtenus. |
| README complet, seul suffisant | I assemble, M relit | 5, §§4.2 et 5 | Rejouer prérequis, adresses, comptes fictifs, lancement, incidents, arrêt et nettoyage. |
| ZIP unique, nom conforme, rapport et code, propreté et test après extraction | I assemble, M vérifie | 5, §§4.1 et 5 | Ouvrir l'archive, contrôler taille cible < 20 Mo, nom, fichiers et exclusions. Tester le démarrage depuis un dossier vierge. |
