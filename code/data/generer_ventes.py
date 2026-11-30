"""Génère des lots CSV de ventes entièrement fictives."""

import argparse
import csv
import random
import tempfile
from datetime import date, timedelta
from pathlib import Path


COLONNES = (
    "date_vente", "vente_id", "magasin_id", "produit_id", "quantite",
    "prix_unitaire_centimes",
)
MAGASINS = ("M01", "M02", "M03", "M04")
PRIX = (149, 275, 399, 550, 795, 1250, 1849, 2490, 3990, 5490, 7990, 12990)
SCENARIOS = (
    "valide", "valeur_manquante", "doublon", "quantite_invalide",
    "prix_invalide", "date_invalide", "fichier_absent", "colonne_absente", "contrainte",
)
ANOMALIES = {
    "valeur_manquante": (3, ""),
    "doublon": (1, None),
    "quantite_invalide": (4, -1),
    "prix_invalide": (5, -1),
    "date_invalide": (0, "31/02/2026"),
    "contrainte": (5, 100000001),
}


def generer(dossier, jour, lignes, graine, scenario):
    """Écrit un nouveau jour et renvoie le nombre de lignes physiques produites."""
    destination = dossier / jour.isoformat()
    if destination.exists():
        raise FileExistsError(f"Le lot {destination} existe déjà.")

    rng = random.Random(f"{graine}:{jour.isoformat()}")
    total = 0
    date_id = jour.strftime("%Y%m%d")
    with tempfile.TemporaryDirectory(prefix=".lot-", dir=dossier) as temporaire:
        lot_temporaire = Path(temporaire) / jour.isoformat()
        lot_temporaire.mkdir()
        for indice, magasin in enumerate(MAGASINS):
            if indice == 0 and scenario == "fichier_absent":
                continue
            colonne_absente = indice == 0 and scenario == "colonne_absente"
            with (lot_temporaire / f"ventes_{magasin}.csv").open(
                "w", encoding="utf-8", newline=""
            ) as fichier:
                writer = csv.writer(fichier, lineterminator="\n")
                writer.writerow(COLONNES[:-1] if colonne_absente else COLONNES)
                for position in range(indice, lignes, len(MAGASINS)):
                    produit = rng.randrange(len(PRIX))
                    vente = [
                        jour.isoformat(), f"V{date_id}{position + 1:08d}", magasin,
                        f"P{produit + 1:02d}", rng.choices((1, 2, 3, 4, 5), (65, 20, 9, 4, 2))[0],
                        PRIX[produit],
                    ]
                    if position == len(MAGASINS) and scenario in ANOMALIES:
                        colonne, valeur = ANOMALIES[scenario]
                        vente[colonne] = f"V{date_id}00000001" if scenario == "doublon" else valeur
                    writer.writerow(vente[:-1] if colonne_absente else vente)
                    total += 1
        lot_temporaire.rename(destination)
    return total


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--date", required=True, type=date.fromisoformat, help="Premier lot YYYY-MM-DD")
    parser.add_argument("--jours", type=int, default=1)
    parser.add_argument("--lignes", type=int, default=50000, help="Ventes prévues par jour")
    parser.add_argument("--graine", type=int, default=42)
    parser.add_argument("--scenario", choices=SCENARIOS, default="valide")
    parser.add_argument("--sortie", type=Path, default=Path(__file__).parent / "generated")
    args = parser.parse_args()
    if args.jours < 1 or args.lignes < len(MAGASINS) + 1:
        parser.error("--jours doit être positif et --lignes doit être au moins 5.")
    jours = [args.date + timedelta(days=offset) for offset in range(args.jours)]
    for jour in jours:
        if (args.sortie / jour.isoformat()).exists():
            parser.error(f"Le lot {jour} existe déjà dans {args.sortie}. Choisir une autre destination.")
    args.sortie.mkdir(parents=True, exist_ok=True)
    for jour in jours:
        total = generer(args.sortie, jour, args.lignes, args.graine, args.scenario)
        print(f"{jour} scenario={args.scenario} lignes={total} dossier={args.sortie / jour.isoformat()}")


if __name__ == "__main__":
    main()
