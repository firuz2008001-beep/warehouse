-- Схема базы данных «Учёт складских запасов»

CREATE TABLE categories (
    id   SERIAL       PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE suppliers (
    id    SERIAL       PRIMARY KEY,
    name  VARCHAR(150) NOT NULL UNIQUE,
    phone VARCHAR(30),
    email VARCHAR(100)
);

CREATE TABLE products (
    id          SERIAL        PRIMARY KEY,
    sku         VARCHAR(30)   NOT NULL UNIQUE,
    name        VARCHAR(150)  NOT NULL,
    category_id INTEGER       NOT NULL REFERENCES categories (id),
    unit        VARCHAR(20)   NOT NULL DEFAULT 'шт',
    price       NUMERIC(12,2) NOT NULL CHECK (price >= 0),
    min_stock   INTEGER       NOT NULL DEFAULT 0 CHECK (min_stock >= 0),
    quantity    INTEGER       NOT NULL DEFAULT 0 CHECK (quantity >= 0)
);

CREATE TABLE stock_movements (
    id           BIGSERIAL     PRIMARY KEY,
    product_id   INTEGER       NOT NULL REFERENCES products (id),
    supplier_id  INTEGER       REFERENCES suppliers (id),
    move_type    VARCHAR(3)    NOT NULL CHECK (move_type IN ('IN', 'OUT')),
    qty          INTEGER       NOT NULL CHECK (qty > 0),
    unit_price   NUMERIC(12,2) NOT NULL CHECK (unit_price >= 0),
    moved_at     TIMESTAMPTZ   NOT NULL DEFAULT now(),
    comment      VARCHAR(200),
    performed_by VARCHAR(63)   NOT NULL DEFAULT session_user,
    -- поставщик указывается только для прихода
    CHECK (move_type = 'IN' OR supplier_id IS NULL)
);

CREATE TABLE price_audit (
    id         BIGSERIAL     PRIMARY KEY,
    product_id INTEGER       NOT NULL REFERENCES products (id),
    old_price  NUMERIC(12,2) NOT NULL,
    new_price  NUMERIC(12,2) NOT NULL,
    changed_at TIMESTAMPTZ   NOT NULL DEFAULT now(),
    changed_by VARCHAR(63)   NOT NULL DEFAULT session_user
);

-- Индексы
-- 1. Внешний ключ товара: выборка и соединение по категории
CREATE INDEX idx_products_category ON products (category_id);
-- 2. Регистронезависимый поиск товара по началу названия
CREATE INDEX idx_products_name_lower ON products (lower(name) text_pattern_ops);
-- 3. История движений конкретного товара по времени
CREATE INDEX idx_movements_product_time ON stock_movements (product_id, moved_at DESC);
-- 4. Отчёты по периоду
CREATE INDEX idx_movements_time ON stock_movements (moved_at);
-- 5. Частичный индекс: только товары, остаток которых не выше минимального
CREATE INDEX idx_products_low ON products (category_id) WHERE quantity <= min_stock;
-- 6. Оборот по поставщикам
CREATE INDEX idx_movements_supplier ON stock_movements (supplier_id) WHERE supplier_id IS NOT NULL;
