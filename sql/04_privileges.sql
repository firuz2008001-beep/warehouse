-- Разграничение прав: GRANT / REVOKE
-- Сначала отзываем все права у роли PUBLIC
REVOKE ALL ON ALL TABLES    IN SCHEMA public FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON ALL FUNCTIONS  IN SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON ALL PROCEDURES IN SCHEMA public FROM PUBLIC;

-- Администратор: полный доступ к объектам
GRANT ALL ON ALL TABLES    IN SCHEMA public TO wh_admin;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO wh_admin;
GRANT EXECUTE ON ALL FUNCTIONS  IN SCHEMA public TO wh_admin;
GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA public TO wh_admin;

-- Оператор: просмотр данных, оформление движений через процедуру, добавление поставщиков
GRANT SELECT ON categories, suppliers, products, stock_movements, v_stock TO wh_operator;
GRANT INSERT ON suppliers TO wh_operator;
GRANT USAGE ON SEQUENCE suppliers_id_seq TO wh_operator;
GRANT EXECUTE ON PROCEDURE register_movement(INTEGER, VARCHAR, INTEGER, INTEGER, NUMERIC, VARCHAR) TO wh_operator;
GRANT EXECUTE ON FUNCTION fn_stock_value(), fn_low_stock(), rpt_stock_by_category(),
                          rpt_movements(DATE, DATE), rpt_supplier_turnover(DATE, DATE) TO wh_operator;

-- Гость: только просмотр остатков и два отчёта
GRANT SELECT ON categories, products, v_stock TO wh_guest;
GRANT EXECUTE ON FUNCTION fn_low_stock(), rpt_stock_by_category() TO wh_guest;
