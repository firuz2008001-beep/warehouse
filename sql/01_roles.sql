-- Роли и пользователи СУБД (создаются на уровне кластера PostgreSQL)
-- Групповые роли без входа
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'wh_admin')    THEN CREATE ROLE wh_admin    NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'wh_operator') THEN CREATE ROLE wh_operator NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'wh_guest')    THEN CREATE ROLE wh_guest    NOLOGIN; END IF;
END $$;

-- Учебные пользователи (пароли заменить перед эксплуатацией)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'admin1')    THEN CREATE ROLE admin1    LOGIN PASSWORD 'admin123'    IN ROLE wh_admin;    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'operator1') THEN CREATE ROLE operator1 LOGIN PASSWORD 'operator123' IN ROLE wh_operator; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'guest1')    THEN CREATE ROLE guest1    LOGIN PASSWORD 'guest123'    IN ROLE wh_guest;    END IF;
END $$;
