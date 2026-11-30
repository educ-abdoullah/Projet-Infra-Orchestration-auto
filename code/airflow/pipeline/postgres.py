"""Transactions PostgreSQL et suivi métier du DAG."""

import os
from contextlib import closing
from datetime import date

import psycopg2
from psycopg2.extras import execute_values

from pipeline.transformations import lire_agregat, ventes_nettoyees


def _connexion():
    return psycopg2.connect(
        host=os.environ["VENTES_DB_HOST"],
        port=os.environ["VENTES_DB_PORT"],
        dbname=os.environ["VENTES_DB_NAME"],
        user=os.environ["VENTES_ETL_USER"],
        password=os.environ["VENTES_ETL_PASSWORD"],
        connect_timeout=5,
    )


def initialiser(run_id, date_lot, debut):
    with closing(_connexion()) as connexion, connexion, connexion.cursor() as curseur:
        curseur.execute(
            """
            INSERT INTO suivi.pipeline_run (run_id, date_lot, statut, demarre_le)
            VALUES (%s, %s, 'running', %s)
            ON CONFLICT (run_id) DO NOTHING
            """,
            (run_id, date_lot, debut),
        )
        curseur.execute("SELECT date_lot FROM suivi.pipeline_run WHERE run_id = %s", (run_id,))
        if curseur.fetchone()[0].isoformat() != date_lot:
            raise ValueError("Un run existant est associé à une autre date de lot.")


def enregistrer_sources(run_id, sources):
    with closing(_connexion()) as connexion, connexion, connexion.cursor() as curseur:
        if sources:
            execute_values(
                curseur,
                """
                INSERT INTO suivi.pipeline_source (run_id, fichier_source, sha256, lignes_lues)
                VALUES %s
                ON CONFLICT (run_id, fichier_source) DO UPDATE
                SET sha256 = EXCLUDED.sha256, lignes_lues = EXCLUDED.lignes_lues
                """,
                [(run_id, s["fichier_source"], s["sha256"], s["lignes_lues"]) for s in sources],
            )
        curseur.execute(
            "UPDATE suivi.pipeline_run SET lignes_lues = %s WHERE run_id = %s AND statut = 'running'",
            (sum(source["lignes_lues"] for source in sources), run_id),
        )


def enregistrer_echec(run_id, code, rejets=None):
    """Indépendant de la transaction de chargement, même lorsque celle-ci est annulée."""
    with closing(_connexion()) as connexion, connexion, connexion.cursor() as curseur:
        curseur.execute(
            """
            UPDATE suivi.pipeline_run
            SET statut = 'failed', termine_le = clock_timestamp(), code_erreur = %s,
                lignes_rejetees = COALESCE(%s, lignes_rejetees)
            WHERE run_id = %s AND statut = 'running'
            """,
            (code, rejets, run_id),
        )
        return curseur.rowcount == 1


def publier(run_id, date_lot, dossier, simuler_echec=False):
    faits = []
    quantites = 0
    ca = 0
    for jour, vente, magasin, produit, quantite, prix, montant, source in ventes_nettoyees(dossier):
        faits.append((jour, vente, magasin, produit, quantite, prix, run_id, source))
        quantites += quantite
        ca += montant

    magasins = lire_agregat(dossier, "magasin")
    produits = lire_agregat(dossier, "produit")
    attendus = (len(faits), quantites, ca)
    for groupes in (magasins, produits):
        totaux = tuple(sum(groupe[i] for groupe in groupes.values()) for i in range(3))
        if totaux != attendus:
            raise ValueError("Les agrégats divergent des ventes nettoyées.")

    with closing(_connexion()) as connexion, connexion, connexion.cursor() as curseur:
        curseur.execute("SELECT pg_advisory_xact_lock(%s, %s)", (7610, date.fromisoformat(date_lot).toordinal()))
        curseur.execute(
            "SELECT statut, lignes_lues FROM suivi.pipeline_run WHERE run_id = %s AND date_lot = %s FOR UPDATE",
            (run_id, date_lot),
        )
        suivi = curseur.fetchone()
        if suivi == ("success", len(faits)):
            return {"ventes": len(faits), "ca_centimes": ca}
        if suivi != ("running", len(faits)) or not faits:
            raise ValueError("État du suivi incompatible avec la publication.")

        curseur.execute("DELETE FROM ventes.agregat_magasin WHERE date_vente = %s", (date_lot,))
        curseur.execute("DELETE FROM ventes.agregat_produit WHERE date_vente = %s", (date_lot,))
        curseur.execute("DELETE FROM ventes.vente WHERE date_vente = %s", (date_lot,))
        execute_values(
            curseur,
            """
            INSERT INTO ventes.vente (date_vente, vente_id, magasin_id, produit_id, quantite,
                                      prix_unitaire_centimes, run_id, fichier_source)
            VALUES %s
            """,
            faits,
            page_size=1000,
        )
        if simuler_echec:
            curseur.execute("SELECT 1 / 0")  # Panne explicitement demandée par le test manuel.
        execute_values(
            curseur,
            """
            INSERT INTO ventes.agregat_magasin (date_vente, magasin_id, nb_ventes, quantite, ca_centimes, run_id)
            VALUES %s
            """,
            [(date_lot, identifiant, *indicateurs, run_id) for identifiant, indicateurs in magasins.items()],
        )
        execute_values(
            curseur,
            """
            INSERT INTO ventes.agregat_produit (date_vente, produit_id, nb_ventes, quantite, ca_centimes, run_id)
            VALUES %s
            """,
            [(date_lot, identifiant, *indicateurs, run_id) for identifiant, indicateurs in produits.items()],
        )
        curseur.execute(
            """
            UPDATE suivi.pipeline_run
            SET statut = 'success', termine_le = clock_timestamp(), lignes_traitees = %s
            WHERE run_id = %s AND statut = 'running'
            """,
            (len(faits), run_id),
        )
    return {"ventes": len(faits), "ca_centimes": ca}
