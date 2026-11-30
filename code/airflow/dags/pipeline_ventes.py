"""Pipeline quotidien pour les ventes fictives des magasins."""

import logging
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

import pendulum
from airflow.exceptions import AirflowFailException
from airflow.sdk import Param, dag, get_current_context, task
from airflow.timetables.interval import CronDataIntervalTimetable

from pipeline import postgres, transformations


LOG = logging.getLogger(__name__)
PARIS = "Europe/Paris"
CODES_ECHEC = {
    "extraire_lot": "EXTRACTION",
    "nettoyer_donnees": "NETTOYAGE",
    "controler_qualite": "QUALITE",
    "charger_postgres": "CHARGEMENT",
}


def date_metier(contexte):
    if contexte["dag_run"].run_type == "scheduled":
        fin = contexte["data_interval_end"].astimezone(ZoneInfo(PARIS))
        return (fin.date() - timedelta(days=1)).isoformat()
    valeur = contexte["params"].get("date_lot")
    if not valeur or date.fromisoformat(valeur).isoformat() != valeur:
        raise AirflowFailException("Un déclenchement manuel exige date_lot au format YYYY-MM-DD.")
    return valeur


def notifier_echec(contexte):
    run_id = contexte["run_id"]
    tache = contexte["task_instance"].task_id
    code = CODES_ECHEC.get(tache, "PIPELINE")
    etat = "déjà terminal ou suivi absent"
    try:
        if postgres.enregistrer_echec(run_id, code):
            etat = "échec enregistré en transaction séparée"
    except Exception as erreur:
        etat = f"suivi indisponible ({type(erreur).__name__})"
    message = f"PIPELINE_ECHEC run={run_id} tache={tache} code={code} suivi={etat}"
    LOG.error("%s", message)
    with Path("/opt/airflow/logs/pipeline_ventes_incidents.log").open("a", encoding="utf-8") as journal:
        journal.write(f"{datetime.now(timezone.utc).isoformat()} {message}\n")


@dag(
    dag_id="pipeline_ventes",
    description="Valide, agrège et publie les ventes fictives du jour précédent.",
    start_date=pendulum.datetime(2026, 1, 1, tz=PARIS),
    schedule=CronDataIntervalTimetable("0 6 * * *", timezone=PARIS),
    catchup=False,
    max_active_runs=1,
    default_args={"retries": 1, "retry_delay": timedelta(seconds=10), "on_failure_callback": notifier_echec},
    params={
        "date_lot": Param(None, type=["null", "string"], format="date"),
        "panne_test": Param("aucune", enum=["aucune", "extraction_retry", "chargement_rollback"]),
    },
    tags=["ventes", "etl", "qualite"],
)
def pipeline_ventes():
    @task
    def initialiser_traitement():
        contexte = get_current_context()
        jour = date_metier(contexte)
        run_id = contexte["run_id"]
        postgres.initialiser(run_id, jour, datetime.now(timezone.utc))
        dossier = transformations.espace_lot(jour, run_id)
        return {"date_lot": jour, "run_id": run_id, "dossier": str(dossier)}

    @task
    def extraire_lot(lot):
        contexte = get_current_context()
        if contexte["params"]["panne_test"] == "extraction_retry" and contexte["ti"].try_number == 1:
            raise RuntimeError("EXTRACTION_RETRY_TEST : première tentative volontairement interrompue.")
        extrait = transformations.extraire(lot["date_lot"], Path(lot["dossier"]))
        sources = extrait["sources"]
        postgres.enregistrer_sources(lot["run_id"], sources)
        lignes = sum(source["lignes_lues"] for source in sources)
        LOG.info("Extraction lot=%s fichiers=%s lignes=%s sources=%s",
                 lot["date_lot"], len(sources), lignes, [s["fichier_source"] for s in sources])
        return {"lignes": lignes, "fichiers": len(sources), "anomalies": extrait["anomalies"]}

    @task
    def nettoyer_donnees(lot):
        return transformations.nettoyer(lot["date_lot"], Path(lot["dossier"]))

    @task
    def controler_qualite(lot, extrait, nettoyage):
        rejets = nettoyage["rejets"]
        lignes = 0
        for *_, quantite, prix, montant, _source in transformations.ventes_nettoyees(Path(lot["dossier"])):
            if montant != quantite * prix:
                raise ValueError("MONTANT_INCOHERENT dans le fichier nettoyé.")
            lignes += 1
        if lignes + rejets != extrait["lignes"]:
            raise ValueError("Écart entre les comptages d'extraction et de nettoyage.")
        if extrait["anomalies"] or rejets or not lignes:
            codes = {a["code"] for a in extrait["anomalies"]}
            code = "SOURCE_ABSENTE" if "SOURCE_ABSENTE" in codes else "QUALITE"
            LOG.error("Qualité lot=%s fichiers=%s lues=%s rejetées=%s anomalies=%s motifs=%s exemples=%s",
                      lot["date_lot"], extrait["fichiers"], extrait["lignes"], rejets,
                      extrait["anomalies"], nettoyage["motifs"], nettoyage["exemples"])
            postgres.enregistrer_echec(lot["run_id"], code, rejets)
            raise AirflowFailException(f"{code} : lot bloqué, {rejets} ligne(s) rejetée(s).")
        LOG.info("Qualité validée lot=%s fichiers=%s lignes=%s", lot["date_lot"], extrait["fichiers"], lignes)

    @task
    def agreger_par_magasin(lot):
        transformations.agreger(Path(lot["dossier"]), "magasin")

    @task
    def agreger_par_produit(lot):
        transformations.agreger(Path(lot["dossier"]), "produit")

    @task
    def charger_postgres(lot):
        simuler_echec = get_current_context()["params"]["panne_test"] == "chargement_rollback"
        return postgres.publier(lot["run_id"], lot["date_lot"], Path(lot["dossier"]), simuler_echec)

    @task
    def finaliser_traitement(lot, publication):
        LOG.info("Publication terminée lot=%s run=%s ventes=%s ca_centimes=%s",
                 lot["date_lot"], lot["run_id"], publication["ventes"], publication["ca_centimes"])

    lot = initialiser_traitement()
    extrait = extraire_lot(lot)
    nettoyage = nettoyer_donnees(lot)
    extrait >> nettoyage
    qualite = controler_qualite(lot, extrait, nettoyage)
    par_magasin = agreger_par_magasin(lot)
    par_produit = agreger_par_produit(lot)
    qualite >> [par_magasin, par_produit]
    publication = charger_postgres(lot)
    [par_magasin, par_produit] >> publication
    finaliser_traitement(lot, publication)


pipeline_ventes()
