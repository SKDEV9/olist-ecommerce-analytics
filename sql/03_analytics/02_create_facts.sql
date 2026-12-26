-- =====================================================================
-- FASE 3B: CONSTRUÇÃO DAS TABELAS FATO (SCHEMA ANALYTICS)
-- Regras aplicadas: DEC-004, DEC-005, DEC-006, DEC-007 e DEC-008
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. analytics.fct_orders
-- Grão: 1 linha por order_id (99.441 linhas)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS analytics.fct_orders;

CREATE TABLE analytics.fct_orders AS
WITH items_agg AS (
    -- Pré-agrega itens para 1 linha por order_id (DEC-004 e DEC-007)
    SELECT
        order_id,
        COUNT(*) AS items_qty,
        SUM(price) AS items_price,
        SUM(freight_value) AS freight_value,
        SUM(price + freight_value) AS order_gmv
    FROM raw.order_items
    GROUP BY order_id
),
payments_agg AS (
    -- Pré-agrega pagamentos para 1 linha por order_id (DEC-007 e DEC-008)
    SELECT
        order_id,
        COUNT(*) AS payments_qty,
        SUM(payment_value) AS payment_value,
        MAX(NULLIF(payment_installments, 0)) AS max_installments
    FROM raw.order_payments
    GROUP BY order_id
),
primary_payment AS (
    -- Identifica o meio de pagamento principal (maior valor), ignorando 'not_defined' (DEC-008)
    SELECT
        order_id,
        payment_type AS primary_payment_type
    FROM (
        SELECT
            order_id,
            payment_type,
            ROW_NUMBER() OVER (
                PARTITION BY order_id
                ORDER BY payment_value DESC, payment_sequential ASC
            ) AS rn
        FROM raw.order_payments
        WHERE payment_type <> 'not_defined'
          AND payment_value > 0
    ) AS ranked_payments
    WHERE rn = 1
),
reviews_dedup AS (
    -- Deduplica os 551 pedidos com múltiplos reviews mantendo o mais recente (DEC-007)
    SELECT
        order_id,
        review_id,
        review_score,
        review_creation_date,
        review_answer_timestamp
    FROM (
        SELECT
            order_id,
            review_id,
            review_score,
            review_creation_date,
            review_answer_timestamp,
            ROW_NUMBER() OVER (
                PARTITION BY order_id
                ORDER BY review_answer_timestamp DESC NULLS LAST,
                         review_creation_date DESC,
                         review_id DESC
            ) AS rn
        FROM raw.order_reviews
    ) AS ranked_reviews
    WHERE rn = 1
),
orders_base AS (
    -- Junta pedidos com customer_unique_id e calcula sequência de compra (cohort/recompra)
    SELECT
        o.order_id,
        o.customer_id,
        c.customer_unique_id,
        o.order_status,
        o.order_purchase_timestamp,
        o.order_purchase_timestamp::DATE AS order_purchase_date,
        o.order_approved_at,
        o.order_delivered_carrier_date,
        o.order_delivered_customer_date,
        o.order_estimated_delivery_date,
        MIN(o.order_purchase_timestamp::DATE) OVER (
            PARTITION BY c.customer_unique_id
        )          AS customer_first_purchase_date,
        ROW_NUMBER() OVER (
            PARTITION BY c.customer_unique_id
            ORDER BY o.order_purchase_timestamp ASC, o.order_id ASC
        )          AS customer_order_number
    FROM raw.orders AS o
    INNER JOIN raw.customers AS c
        ON o.customer_id = c.customer_id
)
SELECT
    -- Chaves
    ob.order_id,
    ob.customer_id,
    ob.customer_unique_id,
    ob.order_purchase_date,

    -- Status e Flags de Negócio (DEC-004, DEC-005)
    ob.order_status,
    (ob.order_status = 'delivered') AS is_valid_revenue,
    (ob.order_purchase_date BETWEEN DATE '2017-01-01' AND DATE '2018-08-31') AS is_complete_period,

    -- Cohort e Retenção
    ob.customer_first_purchase_date,
    ob.customer_order_number,
    (ob.customer_order_number > 1) AS is_repeat_order,

    -- Timestamps originais
    ob.order_purchase_timestamp,
    ob.order_approved_at,
    ob.order_delivered_carrier_date,
    ob.order_delivered_customer_date,
    ob.order_estimated_delivery_date,

    -- Métricas de SLA e Qualidade Temporal (DEC-006)
    CASE
        WHEN ob.order_status = 'delivered' AND ob.order_delivered_customer_date IS NOT NULL
            THEN (ob.order_delivered_customer_date::DATE > ob.order_estimated_delivery_date::DATE)
        ELSE NULL
    END AS is_late,
    CASE
        WHEN ob.order_delivered_customer_date IS NOT NULL
            THEN (ob.order_delivered_customer_date::DATE - ob.order_purchase_date)
        ELSE NULL
    END AS delivery_days,
    (ob.order_estimated_delivery_date::DATE - ob.order_purchase_date) AS estimated_delivery_days,
    CASE
        WHEN ob.order_delivered_customer_date IS NOT NULL
            THEN (ob.order_delivered_customer_date::DATE - ob.order_estimated_delivery_date::DATE)
        ELSE NULL
    END AS delay_days,
    (
        COALESCE(ob.order_delivered_carrier_date < ob.order_approved_at, FALSE)
        OR COALESCE(ob.order_delivered_customer_date < ob.order_delivered_carrier_date, FALSE)
    )   AS has_date_anomaly,

    -- Métricas Financeiras de Itens (Fonte oficial de GMV - DEC-004)
    COALESCE(i.items_qty, 0) AS items_qty,
    COALESCE(i.items_price, 0.00) AS items_price,
    COALESCE(i.freight_value, 0.00) AS freight_value,
    COALESCE(i.order_gmv, 0.00) AS order_gmv,

    -- Métricas de Pagamento (Pré-agregadas - DEC-007 e DEC-008)
    COALESCE(p.payments_qty, 0) AS payments_qty,
    COALESCE(p.payment_value, 0.00) AS payment_value,
    pp.primary_payment_type,
    p.max_installments,

    -- Avaliação do Cliente (Deduplicada - DEC-007)
    r.review_id,
    r.review_score,
    r.review_creation_date,
    r.review_answer_timestamp
FROM orders_base AS ob
LEFT JOIN items_agg AS i
    ON ob.order_id = i.order_id
LEFT JOIN payments_agg AS p
    ON ob.order_id = p.order_id
LEFT JOIN primary_payment AS pp
    ON ob.order_id = pp.order_id
LEFT JOIN reviews_dedup AS r
    ON ob.order_id = r.order_id;

ALTER TABLE analytics.fct_orders
    ADD PRIMARY KEY (order_id);


-- ---------------------------------------------------------------------
-- 2. analytics.fct_order_items
-- Grão: 1 linha por (order_id, order_item_id) (112.650 linhas)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS analytics.fct_order_items;

CREATE TABLE analytics.fct_order_items AS
SELECT
    i.order_id,
    i.order_item_id,
    i.product_id,
    i.seller_id,
    c.customer_unique_id,
    o.order_purchase_timestamp::DATE AS order_purchase_date,
    o.order_status,
    (o.order_status = 'delivered')  AS is_valid_revenue,
    (o.order_purchase_timestamp::DATE BETWEEN DATE '2017-01-01' AND DATE '2018-08-31') AS is_complete_period,
    i.shipping_limit_date,
    i.price,
    i.freight_value,
    (i.price + i.freight_value) AS item_total_value,
    CASE
        WHEN (i.price + i.freight_value) > 0
            THEN ROUND(i.freight_value / (i.price + i.freight_value), 4)
        ELSE 0
    END AS freight_pct
FROM raw.order_items AS i
INNER JOIN raw.orders AS o
    ON i.order_id = o.order_id
INNER JOIN raw.customers AS c
    ON o.customer_id = c.customer_id;

ALTER TABLE analytics.fct_order_items
    ADD PRIMARY KEY (order_id, order_item_id);