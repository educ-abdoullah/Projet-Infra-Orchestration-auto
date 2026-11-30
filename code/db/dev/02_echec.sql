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
    (run_id, date_lot, statut, demarre_le, termine_le, lignes_lues, lignes_rejetees, code_erreur)
VALUES ('fixture_failed', '2026-01-16', 'failed',
    '2026-01-17T05:00:00Z', '2026-01-17T05:00:03Z', 2, 2, 'QUALITE')
ON CONFLICT DO NOTHING;

INSERT INTO suivi.pipeline_source (run_id, fichier_source, sha256, lignes_lues)
VALUES ('fixture_failed', 'ventes_M01.csv', repeat('c', 64), 2)
ON CONFLICT DO NOTHING;

COMMIT;
