-- Установка базы «Учёт складских запасов».
-- Запуск из корня проекта под суперпользователем:
--   psql -U postgres -f sql/install.sql
-- ВНИМАНИЕ: существующая база warehouse_db будет удалена и создана заново.
\set ON_ERROR_STOP on
\encoding UTF8

DROP DATABASE IF EXISTS warehouse_db;
CREATE DATABASE warehouse_db WITH ENCODING 'UTF8' TEMPLATE template0;
\connect warehouse_db

\i sql/01_roles.sql
\i sql/02_schema.sql
\i sql/03_functions_triggers.sql
\i sql/04_privileges.sql
\i sql/05_data.sql

\echo Установка завершена.
