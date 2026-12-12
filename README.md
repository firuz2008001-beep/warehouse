# Учёт складских запасов

Учебный проект (УП по ПМ.11, вариант 2): база данных PostgreSQL + клиентское приложение на Java (Swing).

## Структура
- `sql/` – скрипты БД: `01_roles.sql` (роли и пользователи), `02_schema.sql` (таблицы, индексы), `03_functions_triggers.sql` (триггеры, процедура, функции отчётов), `04_privileges.sql` (GRANT/REVOKE), `05_data.sql` (тестовые данные), `06_tests.sql` (тесты), `install.sql` (запускает всё по порядку).
- `src/main/java/ru/nsuem/warehouse/` – клиентское приложение.
- `docs/` – схемы и дамп БД `warehouse_db_dump.sql`.
- `pom.xml` – сборка Maven.

## Требования
JDK 17+, Maven 3.8+, PostgreSQL 14+ (проверено на 16). Клиент `psql` в PATH.

## 1. Создание БД
Из корня проекта, под суперпользователем `postgres`:

    psql -U postgres -f sql/install.sql

Скрипт пересоздаёт базу `warehouse_db`, роли, таблицы, триггеры, права и тестовые данные.

Восстановление из дампа (роли должны существовать):

    psql -U postgres -f sql/01_roles.sql
    psql -U postgres -c "CREATE DATABASE warehouse_db TEMPLATE template0 ENCODING 'UTF8'"
    psql -U postgres -d warehouse_db -f docs/warehouse_db_dump.sql

Резервная копия: `pg_dump -U postgres --no-owner warehouse_db > backup.sql`

## 2. Запуск клиента
По умолчанию подключение к `jdbc:postgresql://localhost:5432/warehouse_db`.
Другой адрес: `-Dwarehouse.url=jdbc:postgresql://host:5432/warehouse_db` или переменная `WAREHOUSE_URL`.

    mvn compile exec:java
    # или
    mvn package
    java -jar target/warehouse-client-1.0.0.jar

В VS Code: расширение «Extension Pack for Java», открыть папку проекта, команда `mvn compile exec:java` в терминале.

## 3. Учётные записи (учебные)
| Логин | Пароль | Роль |
|---|---|---|
| admin1 | admin123 | администратор |
| operator1 | operator123 | оператор |
| guest1 | guest123 | гость |

Права проверяет сама СУБД: приложение подключается под учётной записью пользователя. Пароли заменить перед эксплуатацией.

## 4. Тесты БД
`psql -U postgres -f sql/06_tests.sql` (меняет данные; после запуска повторите `install.sql`).
