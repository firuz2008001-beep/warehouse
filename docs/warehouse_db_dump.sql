--
-- PostgreSQL database dump
--

\restrict 6QUPxMLjnWcr7Ra8rlG0QBQN4fX1mBj77fdgI3tWVIxkJ0dqDJsnG0ljwB9458E

-- Dumped from database version 16.15 (Ubuntu 16.15-0ubuntu0.24.04.1)
-- Dumped by pg_dump version 16.15 (Ubuntu 16.15-0ubuntu0.24.04.1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: fn_low_stock(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_low_stock() RETURNS TABLE(sku character varying, name character varying, category character varying, quantity integer, min_stock integer, shortage integer)
    LANGUAGE sql STABLE
    AS $$
    SELECT p.sku, p.name, c.name, p.quantity, p.min_stock, (p.min_stock - p.quantity)
    FROM products p
    JOIN categories c ON c.id = p.category_id
    WHERE p.quantity <= p.min_stock
    ORDER BY (p.min_stock - p.quantity) DESC, p.name;
$$;


--
-- Name: fn_movement_before(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_movement_before() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


--
-- Name: fn_movement_immutable(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_movement_immutable() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    RAISE EXCEPTION 'Записи журнала движений нельзя изменять или удалять';
END $$;


--
-- Name: fn_price_audit(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_price_audit() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
BEGIN
    INSERT INTO price_audit (product_id, old_price, new_price)
    VALUES (NEW.id, OLD.price, NEW.price);
    RETURN NEW;
END $$;


--
-- Name: fn_product_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_product_insert() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    NEW.quantity := 0;
    RETURN NEW;
END $$;


--
-- Name: fn_product_quantity_guard(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_product_quantity_guard() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF pg_trigger_depth() < 2 THEN
        RAISE EXCEPTION 'Остаток изменяется только оформлением прихода или расхода';
    END IF;
    RETURN NEW;
END $$;


--
-- Name: fn_stock_value(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_stock_value() RETURNS numeric
    LANGUAGE sql STABLE
    AS $$
    SELECT COALESCE(SUM(quantity * price), 0) FROM products;
$$;


--
-- Name: register_movement(integer, character varying, integer, integer, numeric, character varying); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.register_movement(IN p_product_id integer, IN p_type character varying, IN p_qty integer, IN p_supplier_id integer DEFAULT NULL::integer, IN p_price numeric DEFAULT NULL::numeric, IN p_comment character varying DEFAULT NULL::character varying)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


--
-- Name: rpt_movements(date, date); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rpt_movements(p_from date, p_to date) RETURNS TABLE(moved_at timestamp with time zone, sku character varying, product character varying, move_type character varying, qty integer, unit_price numeric, amount numeric, supplier character varying, performed_by character varying)
    LANGUAGE sql STABLE
    AS $$
    SELECT m.moved_at, p.sku, p.name, m.move_type, m.qty, m.unit_price,
           (m.qty * m.unit_price), s.name, m.performed_by
    FROM stock_movements m
    JOIN products p ON p.id = m.product_id
    LEFT JOIN suppliers s ON s.id = m.supplier_id
    WHERE m.moved_at >= p_from AND m.moved_at < (p_to + 1)
    ORDER BY m.moved_at, m.id;
$$;


--
-- Name: rpt_stock_by_category(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rpt_stock_by_category() RETURNS TABLE(category character varying, products_cnt bigint, total_qty bigint, total_value numeric)
    LANGUAGE sql STABLE
    AS $$
    SELECT c.name, COUNT(p.id), COALESCE(SUM(p.quantity), 0), COALESCE(SUM(p.quantity * p.price), 0)
    FROM categories c
    LEFT JOIN products p ON p.category_id = c.id
    GROUP BY c.id, c.name
    ORDER BY c.name;
$$;


--
-- Name: rpt_supplier_turnover(date, date); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rpt_supplier_turnover(p_from date, p_to date) RETURNS TABLE(supplier character varying, receipts_cnt bigint, total_qty bigint, total_amount numeric)
    LANGUAGE sql STABLE
    AS $$
    SELECT s.name, COUNT(m.id), COALESCE(SUM(m.qty), 0), COALESCE(SUM(m.qty * m.unit_price), 0)
    FROM suppliers s
    LEFT JOIN stock_movements m
           ON m.supplier_id = s.id AND m.move_type = 'IN'
          AND m.moved_at >= p_from AND m.moved_at < (p_to + 1)
    GROUP BY s.id, s.name
    ORDER BY COALESCE(SUM(m.qty * m.unit_price), 0) DESC, s.name;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: categories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.categories (
    id integer NOT NULL,
    name character varying(100) NOT NULL
);


--
-- Name: categories_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.categories_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: categories_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.categories_id_seq OWNED BY public.categories.id;


--
-- Name: price_audit; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.price_audit (
    id bigint NOT NULL,
    product_id integer NOT NULL,
    old_price numeric(12,2) NOT NULL,
    new_price numeric(12,2) NOT NULL,
    changed_at timestamp with time zone DEFAULT now() NOT NULL,
    changed_by character varying(63) DEFAULT SESSION_USER NOT NULL
);


--
-- Name: price_audit_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.price_audit_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: price_audit_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.price_audit_id_seq OWNED BY public.price_audit.id;


--
-- Name: products; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.products (
    id integer NOT NULL,
    sku character varying(30) NOT NULL,
    name character varying(150) NOT NULL,
    category_id integer NOT NULL,
    unit character varying(20) DEFAULT 'шт'::character varying NOT NULL,
    price numeric(12,2) NOT NULL,
    min_stock integer DEFAULT 0 NOT NULL,
    quantity integer DEFAULT 0 NOT NULL,
    CONSTRAINT products_min_stock_check CHECK ((min_stock >= 0)),
    CONSTRAINT products_price_check CHECK ((price >= (0)::numeric)),
    CONSTRAINT products_quantity_check CHECK ((quantity >= 0))
);


--
-- Name: products_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.products_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: products_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.products_id_seq OWNED BY public.products.id;


--
-- Name: stock_movements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_movements (
    id bigint NOT NULL,
    product_id integer NOT NULL,
    supplier_id integer,
    move_type character varying(3) NOT NULL,
    qty integer NOT NULL,
    unit_price numeric(12,2) NOT NULL,
    moved_at timestamp with time zone DEFAULT now() NOT NULL,
    comment character varying(200),
    performed_by character varying(63) DEFAULT SESSION_USER NOT NULL,
    CONSTRAINT stock_movements_check CHECK ((((move_type)::text = 'IN'::text) OR (supplier_id IS NULL))),
    CONSTRAINT stock_movements_move_type_check CHECK (((move_type)::text = ANY ((ARRAY['IN'::character varying, 'OUT'::character varying])::text[]))),
    CONSTRAINT stock_movements_qty_check CHECK ((qty > 0)),
    CONSTRAINT stock_movements_unit_price_check CHECK ((unit_price >= (0)::numeric))
);


--
-- Name: stock_movements_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.stock_movements_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: stock_movements_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.stock_movements_id_seq OWNED BY public.stock_movements.id;


--
-- Name: suppliers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.suppliers (
    id integer NOT NULL,
    name character varying(150) NOT NULL,
    phone character varying(30),
    email character varying(100)
);


--
-- Name: suppliers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.suppliers_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: suppliers_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.suppliers_id_seq OWNED BY public.suppliers.id;


--
-- Name: v_stock; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_stock AS
 SELECT p.id,
    p.sku,
    p.name,
    c.name AS category,
    p.unit,
    p.price,
    p.min_stock,
    p.quantity,
    ((p.quantity)::numeric * p.price) AS total_value,
        CASE
            WHEN (p.quantity <= p.min_stock) THEN 'Мало'::text
            ELSE 'Норма'::text
        END AS state
   FROM (public.products p
     JOIN public.categories c ON ((c.id = p.category_id)));


--
-- Name: categories id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories ALTER COLUMN id SET DEFAULT nextval('public.categories_id_seq'::regclass);


--
-- Name: price_audit id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.price_audit ALTER COLUMN id SET DEFAULT nextval('public.price_audit_id_seq'::regclass);


--
-- Name: products id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products ALTER COLUMN id SET DEFAULT nextval('public.products_id_seq'::regclass);


--
-- Name: stock_movements id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements ALTER COLUMN id SET DEFAULT nextval('public.stock_movements_id_seq'::regclass);


--
-- Name: suppliers id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.suppliers ALTER COLUMN id SET DEFAULT nextval('public.suppliers_id_seq'::regclass);


--
-- Data for Name: categories; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.categories (id, name) FROM stdin;
1	Канцелярия
2	Бытовая химия
3	Электроника
4	Продукты питания
5	Хозтовары
\.


--
-- Data for Name: price_audit; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.price_audit (id, product_id, old_price, new_price, changed_at, changed_by) FROM stdin;
\.


--
-- Data for Name: products; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.products (id, sku, name, category_id, unit, price, min_stock, quantity) FROM stdin;
5	BKH-001	Средство для мытья посуды, 5 л	2	шт	310.00	15	20
6	ELK-003	Флеш-накопитель 64 ГБ	3	шт	540.00	15	18
10	PRD-001	Чай чёрный, 100 пакетиков	4	уп	210.00	25	30
11	HZT-002	Перчатки хозяйственные	5	пар	60.00	50	60
2	KNC-002	Ручка шариковая синяя	1	шт	25.00	100	70
9	PRD-002	Кофе растворимый, 190 г	4	шт	470.00	20	15
4	BKH-002	Мыло жидкое, 1 л	2	шт	95.00	30	25
7	ELK-002	Клавиатура USB	3	шт	890.00	10	7
3	KNC-001	Бумага офисная А4, 500 л	1	пач	380.00	40	145
12	HZT-001	Мешки для мусора 120 л, 10 шт	5	уп	85.00	40	45
8	ELK-001	Мышь компьютерная USB	3	шт	620.00	10	33
1	KNC-003	Папка-регистратор А4	1	шт	145.00	20	15
\.


--
-- Data for Name: stock_movements; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.stock_movements (id, product_id, supplier_id, move_type, qty, unit_price, moved_at, comment, performed_by) FROM stdin;
1	3	1	IN	200	350.00	2026-11-02 10:15:00+07	Накладная 101	operator1
2	2	1	IN	500	20.00	2026-11-02 10:20:00+07	Накладная 101	operator1
3	1	1	IN	60	130.00	2026-11-02 10:25:00+07	Накладная 101	operator1
4	5	2	IN	40	280.00	2026-11-05 12:00:00+07	Накладная 102	operator1
5	4	2	IN	120	80.00	2026-11-05 12:05:00+07	Накладная 102	operator1
6	8	3	IN	30	560.00	2026-11-09 14:30:00+07	Накладная 103	operator1
7	7	3	IN	25	800.00	2026-11-09 14:35:00+07	Накладная 103	operator1
8	6	3	IN	40	480.00	2026-11-09 14:40:00+07	Накладная 103	operator1
9	3	\N	OUT	60	380.00	2026-11-10 16:00:00+07	Выдача отделу продаж	operator1
10	2	\N	OUT	200	25.00	2026-11-11 10:30:00+07	Выдача в офис	operator1
11	10	4	IN	80	185.00	2026-11-12 09:10:00+07	Накладная 104	operator1
12	9	4	IN	50	420.00	2026-11-12 09:15:00+07	Накладная 104	operator1
13	5	\N	OUT	20	310.00	2026-11-14 13:15:00+07	Хозяйственные нужды	operator1
14	12	2	IN	100	70.00	2026-11-16 11:00:00+07	Накладная 105	operator1
15	11	2	IN	150	48.00	2026-11-16 11:05:00+07	Накладная 105	operator1
16	8	\N	OUT	12	620.00	2026-11-18 15:00:00+07	Выдача сотрудникам	operator1
17	6	\N	OUT	22	540.00	2026-11-19 12:40:00+07	Выдача на конференцию	operator1
18	10	\N	OUT	50	210.00	2026-11-20 09:50:00+07	Буфет	operator1
19	11	\N	OUT	90	60.00	2026-11-23 10:10:00+07	Уборка	operator1
20	3	\N	OUT	95	380.00	2026-11-24 16:20:00+07	Выдача отделу продаж	operator1
21	2	\N	OUT	230	25.00	2026-11-25 11:00:00+07	Выдача в офис	operator1
22	9	\N	OUT	35	470.00	2026-11-26 09:30:00+07	Буфет	operator1
23	4	\N	OUT	95	95.00	2026-11-27 14:00:00+07	Хозяйственные нужды	operator1
24	7	\N	OUT	18	890.00	2026-11-30 12:00:00+07	Выдача сотрудникам	operator1
25	3	1	IN	100	360.00	2026-12-02 10:00:00+07	Накладная 106	operator1
26	12	\N	OUT	55	85.00	2026-12-03 15:40:00+07	Уборка	operator1
27	8	3	IN	15	570.00	2026-12-04 13:00:00+07	Накладная 107	operator1
28	1	\N	OUT	45	145.00	2026-12-05 10:25:00+07	Выдача отделам	operator1
\.


--
-- Data for Name: suppliers; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.suppliers (id, name, phone, email) FROM stdin;
1	ООО «Сибирь-Опт»	+7 383 200-11-22	opt@sibopt.example
2	ИП Кузнецов А.В.	+7 913 400-55-66	kuznetsov@example.org
3	ООО «ТехноМир»	+7 383 310-77-88	sales@technomir.example
4	АО «Продторг»	+7 383 220-33-44	zakaz@prodtorg.example
\.


--
-- Name: categories_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.categories_id_seq', 5, true);


--
-- Name: price_audit_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.price_audit_id_seq', 1, false);


--
-- Name: products_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.products_id_seq', 12, true);


--
-- Name: stock_movements_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.stock_movements_id_seq', 28, true);


--
-- Name: suppliers_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.suppliers_id_seq', 4, true);


--
-- Name: categories categories_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT categories_name_key UNIQUE (name);


--
-- Name: categories categories_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT categories_pkey PRIMARY KEY (id);


--
-- Name: price_audit price_audit_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.price_audit
    ADD CONSTRAINT price_audit_pkey PRIMARY KEY (id);


--
-- Name: products products_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_pkey PRIMARY KEY (id);


--
-- Name: products products_sku_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_sku_key UNIQUE (sku);


--
-- Name: stock_movements stock_movements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT stock_movements_pkey PRIMARY KEY (id);


--
-- Name: suppliers suppliers_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.suppliers
    ADD CONSTRAINT suppliers_name_key UNIQUE (name);


--
-- Name: suppliers suppliers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.suppliers
    ADD CONSTRAINT suppliers_pkey PRIMARY KEY (id);


--
-- Name: idx_movements_product_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_movements_product_time ON public.stock_movements USING btree (product_id, moved_at DESC);


--
-- Name: idx_movements_supplier; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_movements_supplier ON public.stock_movements USING btree (supplier_id) WHERE (supplier_id IS NOT NULL);


--
-- Name: idx_movements_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_movements_time ON public.stock_movements USING btree (moved_at);


--
-- Name: idx_products_category; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_products_category ON public.products USING btree (category_id);


--
-- Name: idx_products_low; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_products_low ON public.products USING btree (category_id) WHERE (quantity <= min_stock);


--
-- Name: idx_products_name_lower; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_products_name_lower ON public.products USING btree (lower((name)::text) text_pattern_ops);


--
-- Name: stock_movements trg_movement_before; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_movement_before BEFORE INSERT ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION public.fn_movement_before();


--
-- Name: stock_movements trg_movement_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_movement_immutable BEFORE DELETE OR UPDATE ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION public.fn_movement_immutable();


--
-- Name: products trg_price_audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_price_audit AFTER UPDATE OF price ON public.products FOR EACH ROW WHEN ((old.price IS DISTINCT FROM new.price)) EXECUTE FUNCTION public.fn_price_audit();


--
-- Name: products trg_product_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_product_insert BEFORE INSERT ON public.products FOR EACH ROW EXECUTE FUNCTION public.fn_product_insert();


--
-- Name: products trg_product_quantity_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_product_quantity_guard BEFORE UPDATE OF quantity ON public.products FOR EACH ROW WHEN ((old.quantity IS DISTINCT FROM new.quantity)) EXECUTE FUNCTION public.fn_product_quantity_guard();


--
-- Name: price_audit price_audit_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.price_audit
    ADD CONSTRAINT price_audit_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: products products_category_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_category_id_fkey FOREIGN KEY (category_id) REFERENCES public.categories(id);


--
-- Name: stock_movements stock_movements_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT stock_movements_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: stock_movements stock_movements_supplier_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT stock_movements_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES public.suppliers(id);


--
-- Name: FUNCTION fn_low_stock(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.fn_low_stock() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fn_low_stock() TO wh_admin;
GRANT ALL ON FUNCTION public.fn_low_stock() TO wh_operator;
GRANT ALL ON FUNCTION public.fn_low_stock() TO wh_guest;


--
-- Name: FUNCTION fn_movement_before(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.fn_movement_before() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fn_movement_before() TO wh_admin;


--
-- Name: FUNCTION fn_movement_immutable(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.fn_movement_immutable() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fn_movement_immutable() TO wh_admin;


--
-- Name: FUNCTION fn_price_audit(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.fn_price_audit() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fn_price_audit() TO wh_admin;


--
-- Name: FUNCTION fn_product_insert(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.fn_product_insert() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fn_product_insert() TO wh_admin;


--
-- Name: FUNCTION fn_product_quantity_guard(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.fn_product_quantity_guard() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fn_product_quantity_guard() TO wh_admin;


--
-- Name: FUNCTION fn_stock_value(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.fn_stock_value() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fn_stock_value() TO wh_admin;
GRANT ALL ON FUNCTION public.fn_stock_value() TO wh_operator;


--
-- Name: PROCEDURE register_movement(IN p_product_id integer, IN p_type character varying, IN p_qty integer, IN p_supplier_id integer, IN p_price numeric, IN p_comment character varying); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON PROCEDURE public.register_movement(IN p_product_id integer, IN p_type character varying, IN p_qty integer, IN p_supplier_id integer, IN p_price numeric, IN p_comment character varying) FROM PUBLIC;
GRANT ALL ON PROCEDURE public.register_movement(IN p_product_id integer, IN p_type character varying, IN p_qty integer, IN p_supplier_id integer, IN p_price numeric, IN p_comment character varying) TO wh_admin;
GRANT ALL ON PROCEDURE public.register_movement(IN p_product_id integer, IN p_type character varying, IN p_qty integer, IN p_supplier_id integer, IN p_price numeric, IN p_comment character varying) TO wh_operator;


--
-- Name: FUNCTION rpt_movements(p_from date, p_to date); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.rpt_movements(p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.rpt_movements(p_from date, p_to date) TO wh_admin;
GRANT ALL ON FUNCTION public.rpt_movements(p_from date, p_to date) TO wh_operator;


--
-- Name: FUNCTION rpt_stock_by_category(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.rpt_stock_by_category() FROM PUBLIC;
GRANT ALL ON FUNCTION public.rpt_stock_by_category() TO wh_admin;
GRANT ALL ON FUNCTION public.rpt_stock_by_category() TO wh_operator;
GRANT ALL ON FUNCTION public.rpt_stock_by_category() TO wh_guest;


--
-- Name: FUNCTION rpt_supplier_turnover(p_from date, p_to date); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.rpt_supplier_turnover(p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.rpt_supplier_turnover(p_from date, p_to date) TO wh_admin;
GRANT ALL ON FUNCTION public.rpt_supplier_turnover(p_from date, p_to date) TO wh_operator;


--
-- Name: TABLE categories; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.categories TO wh_admin;
GRANT SELECT ON TABLE public.categories TO wh_operator;
GRANT SELECT ON TABLE public.categories TO wh_guest;


--
-- Name: SEQUENCE categories_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.categories_id_seq TO wh_admin;


--
-- Name: TABLE price_audit; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.price_audit TO wh_admin;


--
-- Name: SEQUENCE price_audit_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.price_audit_id_seq TO wh_admin;


--
-- Name: TABLE products; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.products TO wh_admin;
GRANT SELECT ON TABLE public.products TO wh_operator;
GRANT SELECT ON TABLE public.products TO wh_guest;


--
-- Name: SEQUENCE products_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.products_id_seq TO wh_admin;


--
-- Name: TABLE stock_movements; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.stock_movements TO wh_admin;
GRANT SELECT ON TABLE public.stock_movements TO wh_operator;


--
-- Name: SEQUENCE stock_movements_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.stock_movements_id_seq TO wh_admin;


--
-- Name: TABLE suppliers; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.suppliers TO wh_admin;
GRANT SELECT,INSERT ON TABLE public.suppliers TO wh_operator;


--
-- Name: SEQUENCE suppliers_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.suppliers_id_seq TO wh_admin;
GRANT USAGE ON SEQUENCE public.suppliers_id_seq TO wh_operator;


--
-- Name: TABLE v_stock; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.v_stock TO wh_admin;
GRANT SELECT ON TABLE public.v_stock TO wh_operator;
GRANT SELECT ON TABLE public.v_stock TO wh_guest;


--
-- PostgreSQL database dump complete
--

\unrestrict 6QUPxMLjnWcr7Ra8rlG0QBQN4fX1mBj77fdgI3tWVIxkJ0dqDJsnG0ljwB9458E

