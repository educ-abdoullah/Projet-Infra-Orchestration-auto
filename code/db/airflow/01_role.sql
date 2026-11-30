\set ON_ERROR_STOP on
\getenv airflow_user AIRFLOW_DB_USER
\getenv airflow_password AIRFLOW_DB_PASSWORD
SELECT current_database() AS db_name \gset

BEGIN;
SET LOCAL password_encryption = 'scram-sha-256';
CREATE ROLE :"airflow_user" LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION
    PASSWORD :'airflow_password';
ALTER DATABASE :"db_name" OWNER TO :"airflow_user";
REVOKE CONNECT, TEMPORARY ON DATABASE :"db_name" FROM PUBLIC;
COMMIT;
