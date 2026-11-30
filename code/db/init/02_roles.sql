\set ON_ERROR_STOP on
\set etl_password ''
\set api_password ''
\set exporter_password ''
\getenv etl_password VENTES_ETL_PASSWORD
\getenv api_password VENTES_API_PASSWORD
\getenv exporter_password VENTES_EXPORTER_PASSWORD

-- Le bootstrap doit fournir trois secrets distincts et non vides.
SELECT length(:'etl_password') > 0 AND length(:'api_password') > 0
    AND length(:'exporter_password') > 0
    AND :'etl_password' <> :'api_password'
    AND :'etl_password' <> :'exporter_password'
    AND :'api_password' <> :'exporter_password' AS bootstrap_passwords_valid
\gset
\if :bootstrap_passwords_valid
\else
DO $$ BEGIN RAISE EXCEPTION 'Fournir trois secrets distincts et non vides.'; END $$;
\endif

SELECT current_database() AS db_name \gset

BEGIN;

SET LOCAL password_encryption = 'scram-sha-256';

-- Les rôles sont globaux au cluster. Leur création est rejouable pour une base de restauration.
SELECT format('CREATE ROLE %I NOLOGIN', role_name)
FROM (VALUES ('ventes_etl'), ('ventes_api'), ('ventes_exporter')) AS roles (role_name)
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = role_name)
\gexec

ALTER ROLE ventes_etl LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS
    PASSWORD :'etl_password';
ALTER ROLE ventes_api LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS
    PASSWORD :'api_password';
ALTER ROLE ventes_exporter LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS
    PASSWORD :'exporter_password';

REVOKE CONNECT, TEMPORARY ON DATABASE :"db_name" FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT CONNECT ON DATABASE :"db_name" TO ventes_etl, ventes_api, ventes_exporter;

GRANT USAGE ON SCHEMA ventes, suivi TO ventes_etl, ventes_api;
GRANT SELECT, INSERT, UPDATE ON suivi.pipeline_run, suivi.pipeline_source TO ventes_etl;
GRANT SELECT, INSERT, DELETE ON ventes.vente, ventes.agregat_magasin, ventes.agregat_produit
    TO ventes_etl;
GRANT SELECT ON ventes.agregat_magasin, ventes.agregat_produit,
    suivi.v_derniere_execution, suivi.v_dernier_succes TO ventes_api;

GRANT pg_monitor TO ventes_exporter;

COMMIT;
