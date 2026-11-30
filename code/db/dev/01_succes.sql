\set ON_ERROR_STOP on

BEGIN;

DO $$
BEGIN
    IF current_database() <> 'ventes_dev' THEN
        RAISE EXCEPTION 'Les fixtures sont réservées à la base ventes_dev.';
    END IF;
END
$$;

INSERT INTO suivi.pipeline_run
    (run_id, date_lot, statut, demarre_le, termine_le, lignes_lues, lignes_traitees)
VALUES ('fixture_success', '2026-01-15', 'success',
    '2026-01-16T05:00:00Z', '2026-01-16T05:00:04Z', 4, 4)
ON CONFLICT DO NOTHING;

-- Empreintes fictives réservées à cette fixture.
INSERT INTO suivi.pipeline_source (run_id, fichier_source, sha256, lignes_lues)
VALUES ('fixture_success', 'ventes_M01.csv', repeat('a', 64), 2),
       ('fixture_success', 'ventes_M02.csv', repeat('b', 64), 2)
ON CONFLICT DO NOTHING;

INSERT INTO ventes.vente
    (date_vente, vente_id, magasin_id, produit_id, quantite, prix_unitaire_centimes, run_id, fichier_source)
VALUES ('2026-01-15', 'V001', 'M01', 'P01', 2, 1250, 'fixture_success', 'ventes_M01.csv'),
       ('2026-01-15', 'V002', 'M01', 'P02', 1,  750, 'fixture_success', 'ventes_M01.csv'),
       ('2026-01-15', 'V003', 'M02', 'P01', 1, 1250, 'fixture_success', 'ventes_M02.csv'),
       ('2026-01-15', 'V004', 'M02', 'P02', 3,  750, 'fixture_success', 'ventes_M02.csv')
ON CONFLICT DO NOTHING;

INSERT INTO ventes.agregat_magasin (date_vente, magasin_id, nb_ventes, quantite, ca_centimes, run_id)
SELECT date_vente, magasin_id, count(*)::integer, sum(quantite), sum(montant_centimes), run_id
FROM ventes.vente
WHERE run_id = 'fixture_success'
GROUP BY date_vente, magasin_id, run_id
ON CONFLICT DO NOTHING;

INSERT INTO ventes.agregat_produit (date_vente, produit_id, nb_ventes, quantite, ca_centimes, run_id)
SELECT date_vente, produit_id, count(*)::integer, sum(quantite), sum(montant_centimes), run_id
FROM ventes.vente
WHERE run_id = 'fixture_success'
GROUP BY date_vente, produit_id, run_id
ON CONFLICT DO NOTHING;

COMMIT;
