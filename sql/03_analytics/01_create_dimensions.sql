-- ---------------------------------------------------------------------
-- 1. analytics.dim_date
-- Grão: 1 linha por dia (2016-01-01 a 2018-12-31 -> 1.096 linhas)
-- Regra aplicada: DEC-005 (flag is_complete_period)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS analytics.dim_date;

CREATE TABLE analytics.dim_date AS
SELECT
    d::DATE AS date_key,
    EXTRACT(YEAR FROM d)::INT AS year,
    EXTRACT(QUARTER FROM d)::INT AS quarter,
    EXTRACT(MONTH FROM d)::INT AS month,
    CASE EXTRACT(MONTH FROM d)::INT
        WHEN 1  THEN 'Jan'
        WHEN 2  THEN 'Fev'
        WHEN 3  THEN 'Mar'
        WHEN 4  THEN 'Abr'
        WHEN 5  THEN 'Mai'
        WHEN 6  THEN 'Jun'
        WHEN 7  THEN 'Jul'
        WHEN 8  THEN 'Ago'
        WHEN 9  THEN 'Set'
        WHEN 10 THEN 'Out'
        WHEN 11 THEN 'Nov'
        WHEN 12 THEN 'Dez'
    END AS month_name,
    TO_CHAR(d, 'YYYY-MM') AS year_month,
    EXTRACT(DAY FROM d)::INT AS day,
    EXTRACT(ISODOW FROM d)::INT  AS day_of_week, 
    (EXTRACT(ISODOW FROM d) IN (6, 7)) AS is_weekend,
    (d::DATE BETWEEN DATE '2017-01-01' AND DATE '2018-08-31') AS is_complete_period
FROM generate_series(TIMESTAMP '2016-01-01', TIMESTAMP '2018-12-31', INTERVAL '1 day') AS d;

ALTER TABLE analytics.dim_date
    ADD PRIMARY KEY (date_key);


-- ---------------------------------------------------------------------
-- 2. analytics.dim_products
-- Grão: 1 linha por product_id (32.951 linhas)
-- Regra aplicada: DEC-008 (strings vazias e fallback de tradução)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS analytics.dim_products;

CREATE TABLE analytics.dim_products AS
SELECT
    p.product_id,
    COALESCE(NULLIF(TRIM(p.product_category_name), ''), 'nao_informado') AS category_name_pt,
    CASE
        WHEN NULLIF(TRIM(p.product_category_name), '') IS NULL
            THEN 'not_informed'
        ELSE COALESCE(
            NULLIF(TRIM(t.product_category_name_english), ''),
            TRIM(p.product_category_name)
        )
    END AS category_name_en,
    p.product_name_lenght AS product_name_length,
    p.product_description_lenght AS product_description_length,
    p.product_photos_qty,
    p.product_weight_g,
    p.product_length_cm,
    p.product_height_cm,
    p.product_width_cm,
    (p.product_length_cm * p.product_height_cm * p.product_width_cm) AS product_volume_cm3
FROM raw.products AS p
LEFT JOIN raw.product_category_name_translation AS t
    ON TRIM(p.product_category_name) = TRIM(t.product_category_name);

ALTER TABLE analytics.dim_products
    ADD PRIMARY KEY (product_id);


-- ---------------------------------------------------------------------
-- 3. analytics.dim_sellers
-- Grão: 1 linha por seller_id (3.095 linhas)
-- Regra aplicada: DEC-007 (geolocation agregada por CEP para evitar fan-out)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS analytics.dim_sellers;

CREATE TABLE analytics.dim_sellers AS
WITH geo_dedup AS (
    SELECT
        geolocation_zip_code_prefix,
        ROUND(AVG(geolocation_lat)::NUMERIC, 6) AS avg_lat,
        ROUND(AVG(geolocation_lng)::NUMERIC, 6) AS avg_lng
    FROM raw.geolocation
    GROUP BY geolocation_zip_code_prefix
)
SELECT
    s.seller_id,
    s.seller_zip_code_prefix,
    LOWER(TRIM(s.seller_city))  AS seller_city,
    UPPER(TRIM(s.seller_state)) AS seller_state,
    g.avg_lat AS seller_lat,
    g.avg_lng AS seller_lng
FROM raw.sellers AS s
LEFT JOIN geo_dedup AS g
    ON s.seller_zip_code_prefix = g.geolocation_zip_code_prefix;

ALTER TABLE analytics.dim_sellers
    ADD PRIMARY KEY (seller_id);


-- ---------------------------------------------------------------------
-- 4. analytics.dim_customers
-- Grão: 1 linha por customer_unique_id (96.096 linhas)
-- Regra aplicada: DEC-007 (deduplicação pelo pedido mais recente + geo)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS analytics.dim_customers;

CREATE TABLE analytics.dim_customers AS
WITH geo_dedup AS (
    SELECT
        geolocation_zip_code_prefix,
        ROUND(AVG(geolocation_lat)::NUMERIC, 6) AS avg_lat,
        ROUND(AVG(geolocation_lng)::NUMERIC, 6) AS avg_lng
    FROM raw.geolocation
    GROUP BY geolocation_zip_code_prefix
),
customer_latest_order AS (
    SELECT
        c.customer_unique_id,
        c.customer_zip_code_prefix,
        LOWER(TRIM(c.customer_city))  AS customer_city,
        UPPER(TRIM(c.customer_state)) AS customer_state,
        ROW_NUMBER() OVER (
            PARTITION BY c.customer_unique_id
            ORDER BY o.order_purchase_timestamp DESC, o.order_id DESC
        ) AS rn
    FROM raw.customers AS c
    INNER JOIN raw.orders AS o
        ON c.customer_id = o.customer_id
)
SELECT
    cl.customer_unique_id,
    cl.customer_zip_code_prefix,
    cl.customer_city,
    cl.customer_state,
    g.avg_lat AS customer_lat,
    g.avg_lng AS customer_lng
FROM customer_latest_order AS cl
LEFT JOIN geo_dedup AS g
    ON cl.customer_zip_code_prefix = g.geolocation_zip_code_prefix
WHERE cl.rn = 1;

ALTER TABLE analytics.dim_customers
    ADD PRIMARY KEY (customer_unique_id);