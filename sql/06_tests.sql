-- Проверка триггеров, процедур и прав доступа.
-- Запуск (изменяет данные! после проверки выполните install.sql заново):
--   psql -U postgres -f sql/06_tests.sql
\set ON_ERROR_STOP off
\set VERBOSITY terse
\encoding UTF8
\pset footer off

\echo === T1. Оператор оформляет приход через процедуру
\connect warehouse_db operator1
SELECT sku, quantity FROM products WHERE id = 1;
CALL register_movement(1, 'IN', 10, 1, NULL, 'Тест прихода');
SELECT sku, quantity FROM products WHERE id = 1;

\echo === T2. Расход больше остатка (должна быть ошибка триггера)
CALL register_movement(1, 'OUT', 100000, NULL, NULL, 'Тест превышения');
SELECT sku, quantity FROM products WHERE id = 1;

\echo === T3. Допустимый расход
CALL register_movement(1, 'OUT', 5, NULL, NULL, 'Тест расхода');
SELECT sku, quantity FROM products WHERE id = 1;

\echo === T4. Неверный тип операции и неверное количество
CALL register_movement(1, 'MOVE', 5);
CALL register_movement(1, 'IN', 0);
CALL register_movement(9999, 'IN', 5);

\echo === T5. Оператор: прямая вставка в журнал, изменение цены, удаление товара (запрещено)
INSERT INTO stock_movements (product_id, move_type, qty, unit_price) VALUES (1, 'IN', 1, 1);
UPDATE products SET price = 1 WHERE id = 1;
DELETE FROM products WHERE id = 1;

\echo === T6. Оператор: добавление поставщика (разрешено)
INSERT INTO suppliers (name, phone) VALUES ('ООО «Тест-Снаб»', '+7 383 000-00-00');
SELECT id, name FROM suppliers ORDER BY id DESC LIMIT 1;

\echo === T7. Гость: просмотр остатков и отчёты (разрешено)
\connect warehouse_db guest1
SELECT count(*) AS товаров_в_остатках FROM v_stock;
SELECT * FROM rpt_stock_by_category();

\echo === T8. Гость: запрещённые операции
SELECT * FROM stock_movements;
SELECT * FROM suppliers;
CALL register_movement(1, 'IN', 1);
SELECT * FROM rpt_movements('2026-11-01', '2026-12-31');
UPDATE products SET price = 1 WHERE id = 1;

\echo === T9. Администратор: ручное изменение остатка (запрещено триггером)
\connect warehouse_db admin1
UPDATE products SET quantity = 1000 WHERE id = 1;

\echo === T10. Администратор: изменение цены попадает в журнал price_audit
UPDATE products SET price = 400.00 WHERE id = 1;
UPDATE products SET price = 400.00 WHERE id = 1;
SELECT product_id, old_price, new_price, changed_by FROM price_audit;

\echo === T11. Администратор: новый товар всегда с нулевым остатком
INSERT INTO products (sku, name, category_id, price, quantity) VALUES ('TST-001', 'Тестовый товар', 1, 100, 500);
SELECT sku, quantity FROM products WHERE sku = 'TST-001';

\echo === T12. Журнал движений не изменяется и не удаляется
UPDATE stock_movements SET qty = 999 WHERE id = 1;
DELETE FROM stock_movements WHERE id = 1;

\echo === T13. Целостность: удаление категории, на которую ссылаются товары
DELETE FROM categories WHERE id = 1;

\echo === T14. Ограничение CHECK: расход с указанием поставщика
INSERT INTO stock_movements (product_id, supplier_id, move_type, qty, unit_price) VALUES (1, 1, 'OUT', 1, 1);

\echo === Отчёты
\echo --- Остатки (первые строки)
SELECT sku, name, category, quantity, min_stock, state FROM v_stock ORDER BY sku LIMIT 5;
\echo --- Сводка по категориям
SELECT * FROM rpt_stock_by_category();
\echo --- Товары ниже минимума
SELECT * FROM fn_low_stock();
\echo --- Оборот по поставщикам за ноябрь
SELECT * FROM rpt_supplier_turnover('2026-11-01', '2026-11-30');
\echo --- Движения за 2–5 декабря
SELECT to_char(moved_at AT TIME ZONE 'Asia/Novosibirsk', 'DD.MM.YYYY HH24:MI') AS moved, sku, move_type, qty, unit_price, amount, supplier FROM rpt_movements('2026-12-02', '2026-12-05');
\echo --- Стоимость запасов
SELECT fn_stock_value();
