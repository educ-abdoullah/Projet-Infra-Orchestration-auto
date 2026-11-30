"""Extraction, nettoyage, qualité et agrégations du pipeline des ventes."""

import csv
import hashlib
import json
import logging
import re
from collections import Counter, defaultdict
from datetime import date
from pathlib import Path


LOG = logging.getLogger(__name__)
COLONNES = (
    "date_vente", "vente_id", "magasin_id", "produit_id", "quantite",
    "prix_unitaire_centimes",
)
MAGASINS = ("M01", "M02", "M03", "M04")
ENTREE = Path("/opt/airflow/data/input")
STAGING = Path("/opt/airflow/data/staging")


def espace_lot(date_lot, run_id):
    cle = hashlib.sha256(run_id.encode()).hexdigest()
    dossier = STAGING / date_lot / cle
    dossier.mkdir(parents=True, exist_ok=True)
    return dossier


def _ecrire_json(chemin, objet):
    temporaire = chemin.with_suffix(".tmp")
    temporaire.write_text(json.dumps(objet, sort_keys=True), encoding="utf-8")
    temporaire.replace(chemin)


def _lignes_json(chemin):
    with chemin.open(encoding="utf-8") as fichier:
        for ligne in fichier:
            yield json.loads(ligne)


def _ligne_csv(octets, encodage="utf-8"):
    return next(csv.reader([octets.decode(encodage)], strict=True))


def extraire(date_lot, dossier):
    """Crée un instantané local reproductible par run, avec provenance et diagnostics."""
    manifeste = dossier / "sources.json"
    if manifeste.exists():
        return json.loads(manifeste.read_text(encoding="utf-8"))

    sources = []
    anomalies = []
    extrait = dossier / "extrait.jsonl"
    temporaire = extrait.with_suffix(".tmp")
    with temporaire.open("w", encoding="utf-8", newline="\n") as sortie:
        for magasin in MAGASINS:
            nom = f"{date_lot}/ventes_{magasin}.csv"
            try:
                contenu = (ENTREE / nom).read_bytes()
            except FileNotFoundError:
                anomalies.append({"source": nom, "code": "SOURCE_ABSENTE"})
                continue
            lignes = contenu.splitlines()
            try:
                entete_valide = bool(lignes) and tuple(_ligne_csv(lignes[0], "utf-8-sig")) == COLONNES
            except (UnicodeError, csv.Error, StopIteration):
                entete_valide = False
            if not entete_valide:
                anomalies.append({"source": nom, "code": "COLONNES_INVALIDES"})
            elif len(lignes) == 1:
                anomalies.append({"source": nom, "code": "SOURCE_VIDE"})
            sources.append({
                "fichier_source": nom,
                "sha256": hashlib.sha256(contenu).hexdigest(),
                "lignes_lues": max(0, len(lignes) - 1),
            })
            for numero, ligne in enumerate(lignes[1:], 2):
                valeurs = None
                if entete_valide:
                    try:
                        valeurs = _ligne_csv(ligne)
                    except (UnicodeError, csv.Error, StopIteration):
                        pass
                sortie.write(json.dumps([nom, magasin, numero, valeurs]) + "\n")
    temporaire.replace(extrait)
    resultat = {"sources": sources, "anomalies": anomalies}
    _ecrire_json(manifeste, resultat)
    return resultat


def _normaliser(valeurs, magasin, date_lot, identifiants):
    if valeurs is None or len(valeurs) != len(COLONNES):
        raise ValueError("STRUCTURE_LIGNE")
    jour, vente_id, magasin_id, produit_id, quantite, prix = (v.strip() for v in valeurs)
    if not all((jour, vente_id, magasin_id, produit_id, quantite, prix)):
        raise ValueError("VALEUR_MANQUANTE")
    try:
        date_canonique = date.fromisoformat(jour).isoformat()
    except ValueError:
        raise ValueError("DATE_INVALIDE") from None
    if jour != date_canonique or jour != date_lot:
        raise ValueError("DATE_INVALIDE")
    if not re.fullmatch(r"[A-Z0-9_-]{1,64}", vente_id):
        raise ValueError("VENTE_ID_INVALIDE")
    if magasin_id != magasin or not re.fullmatch(r"[A-Z0-9_-]{1,32}", produit_id):
        raise ValueError("ORIGINE_OU_PRODUIT_INVALIDE")
    for texte, borne_min, borne_max, code in (
        (quantite, 1, 10000, "QUANTITE_INVALIDE"),
        (prix, 0, 100000000, "PRIX_INVALIDE"),
    ):
        if not re.fullmatch(r"-?[0-9]{1,10}", texte) or not borne_min <= int(texte) <= borne_max:
            raise ValueError(code)
    if vente_id in identifiants:
        raise ValueError("DOUBLON")
    identifiants.add(vente_id)
    return jour, vente_id, magasin_id, produit_id, int(quantite), int(prix), int(quantite) * int(prix)


def nettoyer(date_lot, dossier):
    identifiants = set()
    motifs = Counter()
    exemples = []
    chemin = dossier / "ventes.csv"
    temporaire = chemin.with_suffix(".tmp")
    with temporaire.open("w", encoding="utf-8", newline="") as fichier:
        sortie = csv.writer(fichier)
        sortie.writerow((*COLONNES, "montant_centimes", "fichier_source"))
        for source, magasin, numero, valeurs in _lignes_json(dossier / "extrait.jsonl"):
            try:
                sortie.writerow((*_normaliser(valeurs, magasin, date_lot, identifiants), source))
            except ValueError as erreur:
                code = str(erreur)
                motifs[code] += 1
                if len(exemples) < 8:
                    exemples.append({"fichier": source, "ligne": numero, "code": code})
    temporaire.replace(chemin)
    return {"rejets": sum(motifs.values()), "motifs": dict(motifs), "exemples": exemples}


def ventes_nettoyees(dossier):
    with (dossier / "ventes.csv").open(encoding="utf-8", newline="") as fichier:
        for jour, vente, magasin, produit, quantite, prix, montant, source in list_entetes(fichier):
            yield jour, vente, magasin, produit, int(quantite), int(prix), int(montant), source


def list_entetes(fichier):
    lignes = csv.reader(fichier)
    next(lignes)
    return lignes


def agreger(dossier, dimension):
    index = {"magasin": 2, "produit": 3}[dimension]
    indicateurs = defaultdict(lambda: [0, 0, 0])
    for vente in ventes_nettoyees(dossier):
        compteur = indicateurs[vente[index]]
        compteur[0] += 1
        compteur[1] += vente[4]
        compteur[2] += vente[6]
    fichier = dossier / f"agregat_{dimension}.json"
    _ecrire_json(fichier, dict(indicateurs))
    LOG.info("Agrégation %s terminée groupes=%s ventes=%s", dimension,
             len(indicateurs), sum(compteur[0] for compteur in indicateurs.values()))


def lire_agregat(dossier, dimension):
    return json.loads((dossier / f"agregat_{dimension}.json").read_text(encoding="utf-8"))
