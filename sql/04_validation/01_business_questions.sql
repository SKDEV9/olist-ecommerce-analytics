-- ---------------------------------------------------------------------
-- PERGUNTA 1A: KPIs GERAIS (BASELINE OFICIAL DE RECEITA VÁLIDA)
-- Regra: DEC-004 (apenas pedidos delivered)
-- ---------------------------------------------------------------------
SELECT
    COUNT(*) AS pedidos_entregues,
    ROUND(SUM(order_gmv)::NUMERIC, 2) AS gmv_total,
    ROUND(SUM(items_price)::NUMERIC, 2) AS receita_produtos,
    ROUND(SUM(freight_value)::NUMERIC, 2) AS receita_frete,
    ROUND((SUM(order_gmv) / NULLIF(COUNT(*), 0))::NUMERIC, 2) AS ticket_medio,
    ROUND((100.0 * SUM(freight_value) / NULLIF(SUM(order_gmv), 0))::NUMERIC, 2) AS frete_pct_gmv
FROM analytics.fct_orders
WHERE is_valid_revenue IS TRUE;


-- ---------------------------------------------------------------------
-- PERGUNTA 1B: EVOLUÇÃO MENSAL E CRESCIMENTO MoM (20 MESES COMPLETOS)
-- Regras: DEC-004 (delivered) + DEC-005 (is_complete_period = TRUE)
-- ---------------------------------------------------------------------
WITH mensal AS (
    SELECT
        d.year_month,
        COUNT(*) AS pedidos,
        ROUND(SUM(f.order_gmv)::NUMERIC, 2) AS gmv_total,
        ROUND((SUM(f.order_gmv) / COUNT(*))::NUMERIC, 2)  AS ticket_medio
    FROM analytics.fct_orders AS f
    INNER JOIN analytics.dim_date AS d
        ON f.order_purchase_date = d.date_key
    WHERE f.is_valid_revenue IS TRUE
      AND f.is_complete_period IS TRUE
    GROUP BY d.year_month
),
mensal_com_lag AS (
    SELECT
        year_month,
        pedidos,
        gmv_total,
        ticket_medio,
        LAG(gmv_total) OVER (ORDER BY year_month) AS gmv_mes_anterior
    FROM mensal
)
SELECT
    year_month,
    pedidos,
    gmv_total,
    ticket_medio,
    ROUND(
        100.0 * (gmv_total - gmv_mes_anterior) / NULLIF(gmv_mes_anterior, 0),
        2
    ) AS mom_gmv_pct
FROM mensal_com_lag
ORDER BY year_month;


-- ---------------------------------------------------------------------
-- PERGUNTA 2: TOP 10 CATEGORIAS POR GMV VÁLIDO E PESO DO FRETE
-- Regras: DEC-004 (delivered) + DEC-008 (categorias higienizadas)
-- ---------------------------------------------------------------------
WITH gmv_por_categoria AS (
    SELECT
        p.category_name_pt,
        COUNT(DISTINCT f.order_id) AS total_pedidos,
        COUNT(*) AS total_itens,
        ROUND(SUM(f.price)::NUMERIC, 2) AS receita_produtos,
        ROUND(SUM(f.freight_value)::NUMERIC, 2) AS receita_frete,
        ROUND(SUM(f.item_total_value)::NUMERIC, 2) AS gmv_total
    FROM analytics.fct_order_items AS f
    INNER JOIN analytics.dim_products AS p
        ON f.product_id = p.product_id
    WHERE f.is_valid_revenue IS TRUE
    GROUP BY p.category_name_pt
)
SELECT
    category_name_pt,
    total_pedidos,
    total_itens,
    gmv_total,
    ROUND(100.0 * gmv_total / SUM(gmv_total) OVER (), 2) AS pct_gmv_total,
    ROUND(100.0 * receita_frete / NULLIF(gmv_total, 0), 2) AS frete_pct_gmv
FROM gmv_por_categoria
ORDER BY gmv_total DESC
LIMIT 10;


-- ---------------------------------------------------------------------
-- PERGUNTA 3: EFICIÊNCIA LOGÍSTICA E SLA POR ESTADO DO CLIENTE (UF)
-- Regras: DEC-004 (delivered) + DEC-006 (is_late por ::DATE, excluindo NULLs)
-- ---------------------------------------------------------------------
SELECT
    c.customer_state,
    COUNT(*) AS pedidos_entregues,
    COUNT(*) FILTER (WHERE f.is_late IS TRUE) AS pedidos_atrasados,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE f.is_late IS TRUE)
        / NULLIF(COUNT(*) FILTER (WHERE f.is_late IS NOT NULL), 0),
        2
    ) AS pct_atraso_sla,
    ROUND(AVG(f.delivery_days)::NUMERIC, 1) AS prazo_medio_dias,
    ROUND(AVG(f.freight_value)::NUMERIC, 2) AS frete_medio,
    ROUND(
        (100.0 * SUM(f.freight_value) / NULLIF(SUM(f.order_gmv), 0))::NUMERIC,
        2
    ) AS frete_pct_gmv
FROM analytics.fct_orders AS f
INNER JOIN analytics.dim_customers AS c
    ON f.customer_unique_id = c.customer_unique_id
WHERE f.is_valid_revenue IS TRUE
GROUP BY c.customer_state
ORDER BY pedidos_entregues DESC;

-- ---------------------------------------------------------------------
-- PERGUNTA 4: IMPACTO DO ATRASO (SLA) NA SATISFAÇÃO DO CLIENTE
-- Regras: DEC-004 (delivered) + DEC-006 (is_late IS NOT NULL) + DEC-007 (review deduplicado)
-- ---------------------------------------------------------------------
SELECT
    CASE
        WHEN is_late IS FALSE THEN 'No Prazo'
        WHEN is_late IS TRUE  THEN 'Atrasado'
    END AS status_sla,
    COUNT(*) AS total_pedidos_avaliados,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_pedidos,
    ROUND(AVG(review_score)::NUMERIC, 2) AS nota_media,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE review_score IN (1, 2)) / COUNT(*),
        2
    ) AS pct_notas_1_e_2,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE review_score = 5) / COUNT(*),
        2
    ) AS pct_nota_5
FROM analytics.fct_orders
WHERE is_valid_revenue IS TRUE
  AND is_late IS NOT NULL
  AND review_score IS NOT NULL
GROUP BY is_late
ORDER BY is_late ASC;


-- ---------------------------------------------------------------------
-- PERGUNTA 5: RETENÇÃO E TAXA DE RECOMPRA (CLIENTES ÚNICOS E GMV)
-- Regra: DEC-004 (apenas pedidos delivered)
-- ---------------------------------------------------------------------
WITH pedidos_validos_seq AS (
    SELECT
        customer_unique_id,
        order_id,
        order_gmv,
        ROW_NUMBER() OVER (
            PARTITION BY customer_unique_id
            ORDER BY order_purchase_timestamp ASC, order_id ASC
        ) AS valid_order_number
    FROM analytics.fct_orders
    WHERE is_valid_revenue IS TRUE
),
resumo_clientes AS (
    SELECT
        customer_unique_id,
        COUNT(*) AS qtd_pedidos_validos
    FROM pedidos_validos_seq
    GROUP BY customer_unique_id
)
SELECT
    (SELECT COUNT(*) FROM resumo_clientes) AS clientes_unicos,
    (SELECT COUNT(*) FROM resumo_clientes WHERE qtd_pedidos_validos > 1) AS clientes_recorrentes,
    ROUND(
        100.0 * (SELECT COUNT(*) FROM resumo_clientes WHERE qtd_pedidos_validos > 1)
        / NULLIF((SELECT COUNT(*) FROM resumo_clientes), 0),
        2
    ) AS taxa_recompra_pct,
    COUNT(*) FILTER (WHERE valid_order_number > 1) AS pedidos_recompra,
    ROUND(SUM(order_gmv) FILTER (WHERE valid_order_number > 1)::NUMERIC, 2) AS gmv_recompra,
    ROUND(
        (100.0 * SUM(order_gmv) FILTER (WHERE valid_order_number > 1)
        / NULLIF(SUM(order_gmv), 0))::NUMERIC,
        2
    ) AS pct_gmv_recompra
FROM pedidos_validos_seq;


-- ---------------------------------------------------------------------
-- PERGUNTA 6A: CURVA DE PARETO (80/20) DE VENDEDORES (SELLERS)
-- Regra: DEC-004 (apenas itens de pedidos delivered)
-- ---------------------------------------------------------------------
WITH gmv_por_seller AS (
    SELECT
        seller_id,
        COUNT(DISTINCT order_id) AS total_pedidos,
        COUNT(*) AS total_itens,
        ROUND(SUM(item_total_value)::NUMERIC, 2)   AS gmv_seller
    FROM analytics.fct_order_items
    WHERE is_valid_revenue IS TRUE
    GROUP BY seller_id
),
pareto_sellers AS (
    SELECT
        seller_id,
        gmv_seller,
        ROW_NUMBER() OVER (ORDER BY gmv_seller DESC, seller_id ASC) AS rank_seller,
        COUNT(*) OVER () AS total_sellers_ativos,
        SUM(gmv_seller) OVER () AS gmv_total,
        SUM(gmv_seller) OVER (
            ORDER BY gmv_seller DESC, seller_id ASC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS gmv_acumulado
    FROM gmv_por_seller
),
pareto_pct AS (
    SELECT
        *,
        100.0 * gmv_acumulado / NULLIF(gmv_total, 0) AS pct_gmv_acumulado
    FROM pareto_sellers
)
SELECT
    MAX(total_sellers_ativos) AS total_sellers_ativos,
    MIN(rank_seller) FILTER (WHERE pct_gmv_acumulado >= 80.0) AS sellers_para_80_pct_gmv,
    ROUND(
        100.0 * MIN(rank_seller) FILTER (WHERE pct_gmv_acumulado >= 80.0)
        / NULLIF(MAX(total_sellers_ativos), 0),
        2
    )  AS pct_sellers_para_80_pct_gmv,
    ROUND(
        (SUM(gmv_seller) FILTER (WHERE rank_seller <= 10) / NULLIF(MAX(gmv_total), 0) * 100.0)::NUMERIC,
        2
    ) AS pct_gmv_top_10_sellers
FROM pareto_pct;