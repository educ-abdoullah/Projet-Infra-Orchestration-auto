\set ON_ERROR_STOP on

BEGIN;

CREATE SCHEMA ventes;
CREATE SCHEMA suivi;

CREATE TABLE suivi.pipeline_run (
    run_id          text PRIMARY KEY CHECK (run_id <> ''),
    date_lot        date NOT NULL,
    statut          text NOT NULL CHECK (statut IN ('running', 'success', 'failed')),
    demarre_le      timestamptz NOT NULL,
    termine_le      timestamptz,
    lignes_lues     integer NOT NULL DEFAULT 0 CHECK (lignes_lues >= 0),
    lignes_traitees integer NOT NULL DEFAULT 0 CHECK (lignes_traitees >= 0),
    lignes_rejetees integer NOT NULL DEFAULT 0 CHECK (lignes_rejetees >= 0),
    code_erreur     text,
    UNIQUE (run_id, date_lot),
    CHECK (lignes_traitees::bigint + lignes_rejetees <= lignes_lues),
    CHECK (termine_le IS NULL OR termine_le >= demarre_le),
    CHECK (
        (statut = 'running' AND termine_le IS NULL AND code_erreur IS NULL
            AND lignes_traitees = 0)
        OR (statut = 'success' AND termine_le IS NOT NULL AND code_erreur IS NULL
            AND lignes_rejetees = 0 AND lignes_traitees = lignes_lues AND lignes_lues > 0)
        OR (statut = 'failed' AND termine_le IS NOT NULL AND code_erreur IS NOT NULL
            AND code_erreur <> '' AND lignes_traitees = 0)
    )
);

CREATE INDEX pipeline_run_fin_idx ON suivi.pipeline_run (termine_le DESC, run_id DESC)
    WHERE statut IN ('success', 'failed');

CREATE TABLE suivi.pipeline_source (
    run_id          text NOT NULL REFERENCES suivi.pipeline_run (run_id),
    fichier_source  text NOT NULL CHECK (fichier_source <> ''),
    sha256          text NOT NULL CHECK (sha256 ~ '^[0-9a-f]{64}$'),
    lignes_lues     integer NOT NULL CHECK (lignes_lues >= 0),
    PRIMARY KEY (run_id, fichier_source)
);

CREATE TABLE ventes.vente (
    date_vente              date NOT NULL,
    vente_id                text NOT NULL CHECK (vente_id ~ '^[A-Z0-9_-]{1,64}$'),
    magasin_id              text NOT NULL CHECK (magasin_id ~ '^[A-Z0-9_-]{1,32}$'),
    produit_id              text NOT NULL CHECK (produit_id ~ '^[A-Z0-9_-]{1,32}$'),
    quantite                integer NOT NULL CHECK (quantite BETWEEN 1 AND 10000),
    prix_unitaire_centimes  integer NOT NULL CHECK (prix_unitaire_centimes BETWEEN 0 AND 100000000),
    montant_centimes        bigint GENERATED ALWAYS AS (quantite::bigint * prix_unitaire_centimes) STORED,
    run_id                  text NOT NULL,
    fichier_source          text NOT NULL,
    PRIMARY KEY (date_vente, vente_id),
    FOREIGN KEY (run_id, date_vente) REFERENCES suivi.pipeline_run (run_id, date_lot),
    FOREIGN KEY (run_id, fichier_source) REFERENCES suivi.pipeline_source (run_id, fichier_source)
);

CREATE TABLE ventes.agregat_magasin (
    date_vente      date NOT NULL,
    magasin_id      text NOT NULL CHECK (magasin_id ~ '^[A-Z0-9_-]{1,32}$'),
    nb_ventes       integer NOT NULL CHECK (nb_ventes > 0),
    quantite        bigint NOT NULL CHECK (quantite >= nb_ventes),
    ca_centimes     bigint NOT NULL CHECK (ca_centimes >= 0),
    run_id          text NOT NULL,
    PRIMARY KEY (date_vente, magasin_id),
    FOREIGN KEY (run_id, date_vente) REFERENCES suivi.pipeline_run (run_id, date_lot)
);

CREATE TABLE ventes.agregat_produit (
    date_vente      date NOT NULL,
    produit_id      text NOT NULL CHECK (produit_id ~ '^[A-Z0-9_-]{1,32}$'),
    nb_ventes       integer NOT NULL CHECK (nb_ventes > 0),
    quantite        bigint NOT NULL CHECK (quantite >= nb_ventes),
    ca_centimes     bigint NOT NULL CHECK (ca_centimes >= 0),
    run_id          text NOT NULL,
    PRIMARY KEY (date_vente, produit_id),
    FOREIGN KEY (run_id, date_vente) REFERENCES suivi.pipeline_run (run_id, date_lot)
);

CREATE VIEW suivi.v_derniere_execution AS
SELECT run_id, date_lot, statut, demarre_le, termine_le, lignes_lues, lignes_traitees,
       lignes_rejetees, EXTRACT(EPOCH FROM termine_le - demarre_le)::double precision AS duree_secondes
FROM suivi.pipeline_run
WHERE statut IN ('success', 'failed')
ORDER BY termine_le DESC, run_id DESC
LIMIT 1;

CREATE VIEW suivi.v_dernier_succes AS
SELECT max(termine_le) AS termine_le
FROM suivi.pipeline_run
WHERE statut = 'success';

COMMIT;
