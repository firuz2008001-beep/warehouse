-- Представление, хранимые процедуры, функции отчётов и триггеры

-- Остатки с признаком «мало»
CREATE VIEW v_stock AS
SELECT p.id,
       p.sku,
       p.name,
       c.name                      AS category,
       p.unit,
       p.price,
       p.min_stock,
       p.quantity,
       (p.quantity * p.price)      AS total_value,
       CASE WHEN p.quantity <= p.min_stock THEN 'Мало' ELSE 'Норма' END AS state
FROM products p
JOIN categories c ON c.id = p.category_id;

-- ============ Триггерные функции ============

-- Контроль и пересчёт остатка при записи движения (BEFORE INSERT):
-- при расходе остаток не должен стать отрицательным, затем остаток товара пересчитывается.
-- Пересчёт выполняется в BEFORE-триггере, чтобы пакетная вставка нескольких строк
-- видела актуальный остаток после каждой строки.
CREATE FUNCTION fn_movement_before() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
    v_qty INTEGER;
BEGIN
    -- блокируем строку товара, чтобы два расхода не прошли одновременно
    SELECT quantity INTO v_qty FROM products WHERE id = NEW.product_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Товар с кодом % не найден', NEW.product_id;
    END IF;
    IF NEW.move_type = 'OUT' AND v_qty < NEW.qty THEN
        RAISE EXCEPTION 'Недостаточно товара на складе: в наличии %, запрошено %', v_qty, NEW.qty;
    END IF;
    UPDATE products
       SET quantity = quantity + CASE NEW.move_type WHEN 'IN' THEN NEW.qty ELSE -NEW.qty END
     WHERE id = NEW.product_id;
    RETURN NEW;
END $$;

-- Журнал движений не изменяется и не удаляется
CREATE FUNCTION fn_movement_immutable() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'Записи журнала движений нельзя изменять или удалять';
END $$;

-- Новый товар всегда создаётся с нулевым остатком
CREATE FUNCTION fn_product_insert() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    NEW.quantity := 0;
    RETURN NEW;
END $$;

-- Остаток нельзя менять вручную: только через движения (глубина вызова триггеров 2)
CREATE FUNCTION fn_product_quantity_guard() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF pg_trigger_depth() < 2 THEN
        RAISE EXCEPTION 'Остаток изменяется только оформлением прихода или расхода';
    END IF;
    RETURN NEW;
END $$;

-- Журнал изменения цен
CREATE FUNCTION fn_price_audit() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
    INSERT INTO price_audit (product_id, old_price, new_price)
    VALUES (NEW.id, OLD.price, NEW.price);
    RETURN NEW;
END $$;

-- ============ Триггеры ============
CREATE TRIGGER trg_movement_before BEFORE INSERT ON stock_movements
    FOR EACH ROW EXECUTE FUNCTION fn_movement_before();
CREATE TRIGGER trg_movement_immutable BEFORE UPDATE OR DELETE ON stock_movements
    FOR EACH ROW EXECUTE FUNCTION fn_movement_immutable();
CREATE TRIGGER trg_product_insert BEFORE INSERT ON products
    FOR EACH ROW EXECUTE FUNCTION fn_product_insert();
CREATE TRIGGER trg_product_quantity_guard BEFORE UPDATE OF quantity ON products
    FOR EACH ROW WHEN (OLD.quantity IS DISTINCT FROM NEW.quantity)
    EXECUTE FUNCTION fn_product_quantity_guard();
CREATE TRIGGER trg_price_audit AFTER UPDATE OF price ON products
    FOR EACH ROW WHEN (OLD.price IS DISTINCT FROM NEW.price)
    EXECUTE FUNCTION fn_price_audit();

-- ============ Хранимая процедура оформления движения ============
-- Операторы не имеют права вставки в таблицы напрямую, только через эту процедуру
CREATE PROCEDURE register_movement(
    p_product_id  INTEGER,
    p_type        VARCHAR,
    p_qty         INTEGER,
    p_supplier_id INTEGER       DEFAULT NULL,
    p_price       NUMERIC       DEFAULT NULL,
    p_comment     VARCHAR       DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
    v_price NUMERIC(12,2);
BEGIN
    IF p_type NOT IN ('IN', 'OUT') THEN
        RAISE EXCEPTION 'Недопустимый тип операции: %. Допустимо IN или OUT', p_type;
    END IF;
    IF p_qty IS NULL OR p_qty <= 0 THEN
        RAISE EXCEPTION 'Количество должно быть положительным';
    END IF;
    -- цена по умолчанию - текущая цена товара
    SELECT COALESCE(p_price, price) INTO v_price FROM products WHERE id = p_product_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Товар с кодом % не найден', p_product_id;
    END IF;
    INSERT INTO stock_movements (product_id, supplier_id, move_type, qty, unit_price, comment)
    VALUES (p_product_id,
            CASE WHEN p_type = 'IN' THEN p_supplier_id END,
            p_type, p_qty, v_price, p_comment);
END $$;

-- ============ Функции отчётов ============

-- Стоимость всех запасов
CREATE FUNCTION fn_stock_value() RETURNS NUMERIC
LANGUAGE sql STABLE AS $$
    SELECT COALESCE(SUM(quantity * price), 0) FROM products;
$$;

-- Товары, остаток которых не выше минимального
CREATE FUNCTION fn_low_stock()
RETURNS TABLE (sku VARCHAR, name VARCHAR, category VARCHAR, quantity INTEGER, min_stock INTEGER, shortage INTEGER)
LANGUAGE sql STABLE AS $$
    SELECT p.sku, p.name, c.name, p.quantity, p.min_stock, (p.min_stock - p.quantity)
    FROM products p
    JOIN categories c ON c.id = p.category_id
    WHERE p.quantity <= p.min_stock
    ORDER BY (p.min_stock - p.quantity) DESC, p.name;
$$;

-- Сводка по категориям
CREATE FUNCTION rpt_stock_by_category()
RETURNS TABLE (category VARCHAR, products_cnt BIGINT, total_qty BIGINT, total_value NUMERIC)
LANGUAGE sql STABLE AS $$
    SELECT c.name, COUNT(p.id), COALESCE(SUM(p.quantity), 0), COALESCE(SUM(p.quantity * p.price), 0)
    FROM categories c
    LEFT JOIN products p ON p.category_id = c.id
    GROUP BY c.id, c.name
    ORDER BY c.name;
$$;

-- Движения за период [p_from, p_to] включительно
CREATE FUNCTION rpt_movements(p_from DATE, p_to DATE)
RETURNS TABLE (moved_at TIMESTAMPTZ, sku VARCHAR, product VARCHAR, move_type VARCHAR,
               qty INTEGER, unit_price NUMERIC, amount NUMERIC, supplier VARCHAR, performed_by VARCHAR)
LANGUAGE sql STABLE AS $$
    SELECT m.moved_at, p.sku, p.name, m.move_type, m.qty, m.unit_price,
           (m.qty * m.unit_price), s.name, m.performed_by
    FROM stock_movements m
    JOIN products p ON p.id = m.product_id
    LEFT JOIN suppliers s ON s.id = m.supplier_id
    WHERE m.moved_at >= p_from AND m.moved_at < (p_to + 1)
    ORDER BY m.moved_at, m.id;
$$;

-- Оборот по поставщикам (приходы) за период
CREATE FUNCTION rpt_supplier_turnover(p_from DATE, p_to DATE)
RETURNS TABLE (supplier VARCHAR, receipts_cnt BIGINT, total_qty BIGINT, total_amount NUMERIC)
LANGUAGE sql STABLE AS $$
    SELECT s.name, COUNT(m.id), COALESCE(SUM(m.qty), 0), COALESCE(SUM(m.qty * m.unit_price), 0)
    FROM suppliers s
    LEFT JOIN stock_movements m
           ON m.supplier_id = s.id AND m.move_type = 'IN'
          AND m.moved_at >= p_from AND m.moved_at < (p_to + 1)
    GROUP BY s.id, s.name
    ORDER BY COALESCE(SUM(m.qty * m.unit_price), 0) DESC, s.name;
$$;
