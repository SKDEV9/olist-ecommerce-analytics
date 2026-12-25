SELECT
    COUNT(*) AS total_linhas,
    COUNT(DISTINCT  order_id) AS order_ids_unicos,
    COUNT(*) - COUNT(DISTINCT order_id) AS duplicates
FROM raw.orders;

SELECT
    COUNT(*) AS total_linhas,
    COUNT(DISTINCT  customer_id) AS customers_ids_unicos,
    COUNT(DISTINCT customer_unique_id) AS clientes_reais_unicos
    COUNT(*) - COUNT(DISTINCT customer_unique_id) AS pedidos_recorrentes
FROM raw.customers;

SELECT
    COUNT(*) AS total_linhas,
    COUNT(DISTINCT (order_id, order_item_id)) AS order_items_ids_unicos,
    COUNT(*) - COUNT(DISTINCT (order_id, order_item_id)) AS duplicates
FROM raw.order_items;

SELECT
    COUNT(*) AS total_linhas,
    COUNT(DISTINCT review_id) AS review_ids_unicos,
    COUNT(*) - COUNT(DISTINCT review_id) duplicatas_review_id,
    COUNT(DISTINCT order_id) AS duplicatas_order_id,
    COUNT(*) - COUNT(DISTINCT order_id) order_ids_unicos,
    COUNT(DISTINCT (review_id, order_id)) AS pares_unicos,
    COUNT(*) - COUNT(DISTINCT(review_id, order_id)) AS duplicatas_par
FROM raw.order_reviews;

SELECT
    COUNT(*) AS total_linhas,
    COUNT(DISTINCT product_id) AS products_ids_unicos,
    COUNT(*) - COUNT(DISTINCT product_id) AS duplicates
FROM raw.products;

SELECT
    COUNT(*) AS total_linhas,
    COUNT(DISTINCT seller_id) AS sellers_ids_unicos,
    COUNT(*) - COUNT(DISTINCT seller_id) AS duplicates
FROM raw.sellers;

SELECT
    COUNT(*) AS total_linhas,
    COUNT(DISTINCT (order_id, payment_sequential)) AS payment_sequential_unicos,
    COUNT(*) - COUNT(DISTINCT (order_id, payment_sequential)) AS duplicatas_chave_composta
FROM raw.order_payments;

SELECT
    COUNT(*) AS total_linhas,
    COUNT(DISTINCT geolocation_zip_code_prefix) AS ceps_unicos,
    COUNT(*) - COUNT(DISTINCT geolocation_zip_code_prefix) AS duplicatas_cep
FROM raw.geolocation;

-- 2.1 Pedidos em raw.orders sem registro em raw.customers
SELECT
    COUNT(*) AS pedidos_sem_cliente
FROM raw.orders AS o
LEFT JOIN raw.customers AS c
    ON o.customer_id = c.customer_id
WHERE c.customer_id IS NULL;

-- 2.2 Pedidos em raw.orders sem nenhum item em raw.order_items (por status)
SELECT
    o.order_status,
    COUNT(*) AS pedidos_sem_item
FROM raw.orders AS o
LEFT JOIN raw.order_items AS i
    ON o.order_id = i.order_id
WHERE i.order_id IS NULL
GROUP BY o.order_status
ORDER BY pedidos_sem_item DESC;

-- 2.3 Pedidos em raw.orders sem registro de pagamento em raw.order_payments (por status)
SELECT
    o.order_status,
    COUNT(*) AS pedidos_sem_pagamento
FROM raw.orders AS o
LEFT JOIN raw.order_payments AS p
    ON o.order_id = p.order_id
WHERE p.order_id IS NULL
GROUP BY o.order_status
ORDER BY pedidos_sem_pagamento DESC;

-- 2.4 Categorias preenchidas em raw.products sem tradução em raw.product_category_name_translation
SELECT
    p.product_category_name,
    COUNT(*) AS total_produtos
FROM raw.products AS p
LEFT JOIN raw.product_category_name_translation AS t
    ON p.product_category_name = t.product_category_name
WHERE p.product_category_name IS NOT NULL
  AND t.product_category_name IS NULL
GROUP BY p.product_category_name
ORDER BY total_produtos DESC;

-- 3.1 Distribuição de pedidos por order_status (quantidade e percentual)
SELECT
    order_status,
    COUNT(*) AS total_pedidos,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_total
FROM raw.orders
GROUP BY order_status
ORDER BY total_pedidos DESC;

-- 3.2 Datas nulas em raw.orders quebradas por order_status
SELECT
    order_status,
    COUNT(*) AS total_pedidos,
    COUNT(*) FILTER (WHERE order_purchase_timestamp IS NULL) AS sem_compra,
    COUNT(*) FILTER (WHERE order_approved_at IS NULL) AS sem_aprovacao,
    COUNT(*) FILTER (WHERE order_delivered_carrier_date IS NULL) AS sem_postagem_transportadora,
    COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL) AS sem_entrega_cliente,
    COUNT(*) FILTER (WHERE order_estimated_delivery_date IS NULL) AS sem_previsao_entrega
FROM raw.orders
GROUP BY order_status
ORDER BY total_pedidos DESC;

-- 3.3 Categorias ausentes (NULL vs. string vazia) e nulos em raw.products
SELECT
    COUNT(*) AS total_produtos,
    COUNT(*) FILTER (WHERE product_category_name IS NULL) AS categoria_nula,
    COUNT(*) FILTER (
        WHERE product_category_name IS NOT NULL
          AND TRIM(product_category_name) = ''
    ) AS categoria_vazia,
    COUNT(*) FILTER (WHERE product_name_lenght IS NULL) AS sem_tam_nome,
    COUNT(*) FILTER (WHERE product_description_lenght IS NULL) AS sem_tam_descricao,
    COUNT(*) FILTER (WHERE product_photos_qty IS NULL) AS sem_qtd_fotos,
    COUNT(*) FILTER (WHERE product_weight_g IS NULL) AS sem_peso,
    COUNT(*) FILTER (WHERE product_length_cm IS NULL) AS sem_comprimento,
    COUNT(*) FILTER (WHERE product_height_cm IS NULL) AS sem_altura,
    COUNT(*) FILTER (WHERE product_width_cm IS NULL) AS sem_largura
FROM raw.products;


-- 4.1a Janela temporal total em raw.orders
SELECT
    MIN(order_purchase_timestamp) AS primeira_compra,
    MAX(order_purchase_timestamp) AS ultima_compra
FROM raw.orders;

-- 4.1b Série mensal de pedidos em raw.orders (detecção de meses incompletos)
SELECT
    DATE_TRUNC('month', order_purchase_timestamp)::DATE AS mes,
    COUNT(*) AS total_pedidos
FROM raw.orders
GROUP BY mes
ORDER BY mes;

-- 4.2 Cronologia impossível / datas invertidas em raw.orders
SELECT
    COUNT(*) AS total_pedidos,
    COUNT(*) FILTER (WHERE order_approved_at < order_purchase_timestamp) AS aprovado_antes_compra,
    COUNT(*) FILTER (WHERE order_delivered_carrier_date < order_approved_at) AS postado_antes_aprovacao,
    COUNT(*) FILTER (WHERE order_delivered_customer_date < order_delivered_carrier_date) AS entregue_antes_postagem,
    COUNT(*) FILTER (WHERE order_delivered_customer_date < order_purchase_timestamp) AS entregue_antes_compra
FROM raw.orders;

-- 4.3 Sanidade de preços e fretes em raw.order_items
SELECT
    COUNT(*) AS total_itens,
    COUNT(*) FILTER (WHERE price <= 0) AS preco_zero_ou_negativo,
    COUNT(*) FILTER (WHERE freight_value < 0) AS frete_negativo,
    COUNT(*) FILTER (WHERE freight_value = 0) AS frete_gratis,
    MIN(price) AS menor_preco,
    MAX(price) AS maior_preco,
    MIN(freight_value) AS menor_frete,
    MAX(freight_value) AS maior_frete
FROM raw.order_items;

-- 4.4 Sanidade de pagamentos por payment_type em raw.order_payments
SELECT
    payment_type,
    COUNT(*) AS total_registros,
    COUNT(*) FILTER (WHERE payment_value <= 0) AS valor_zero_ou_negativo,
    COUNT(*) FILTER (WHERE payment_installments <= 0) AS parcelas_zero_ou_negativas,
    MIN(payment_value) AS menor_valor,
    MAX(payment_value) AS maior_valor
FROM raw.order_payments
GROUP BY payment_type
ORDER BY total_registros DESC;

-- 5.1 Pedidos com múltiplos itens em raw.order_items
WITH itens_por_pedido AS (
    SELECT
        order_id,
        COUNT(*) AS qtd_itens
    FROM raw.order_items
    GROUP BY order_id
)
SELECT
    COUNT(*) AS total_pedidos_com_itens,
    COUNT(*) FILTER (WHERE qtd_itens > 1) AS pedidos_multiplos_itens,
    ROUND(100.0 * COUNT(*) FILTER (WHERE qtd_itens > 1) / COUNT(*), 2) AS pct_multiplos_itens,
    MAX(qtd_itens) AS max_itens_por_pedido
FROM itens_por_pedido;

-- 5.2 Pedidos com múltiplos pagamentos em raw.order_payments
WITH pagamentos_por_pedido AS (
    SELECT
        order_id,
        COUNT(*) AS qtd_pagamentos
    FROM raw.order_payments
    GROUP BY order_id
)
SELECT
    COUNT(*) AS total_pedidos_com_pagamentos,
    COUNT(*) FILTER (WHERE qtd_pagamentos > 1) AS pedidos_multiplos_pagamentos,
    ROUND(100.0 * COUNT(*) FILTER (WHERE qtd_pagamentos > 1) / COUNT(*), 2) AS pct_multiplos_pagamentos,
    MAX(qtd_pagamentos) AS max_pagamentos_por_pedido
FROM pagamentos_por_pedido;

-- 5.3 Interseção (múltiplos itens E múltiplos pagamentos) + simulação do erro de fan-out
WITH itens_por_pedido AS (
    SELECT
        order_id,
        COUNT(*) AS qtd_itens,
        SUM(price + freight_value) AS valor_itens_correto
    FROM raw.order_items
    GROUP BY order_id
),
pagamentos_por_pedido AS (
    SELECT
        order_id,
        COUNT(*) AS qtd_pagamentos,
        SUM(payment_value) AS valor_pagamentos_correto
    FROM raw.order_payments
    GROUP BY order_id
),
join_direto_errado AS (
    SELECT
        SUM(i.price + i.freight_value) AS valor_itens_inflado,
        SUM(p.payment_value) AS valor_pagamentos_inflado
    FROM raw.order_items AS i
    INNER JOIN raw.order_payments AS p
        ON i.order_id = p.order_id
)
SELECT
    COUNT(*) FILTER (WHERE i.qtd_itens > 1 AND p.qtd_pagamentos > 1)  AS pedidos_multi_item_e_pagamento,
    SUM(i.valor_itens_correto) AS receita_itens_correta,
    MAX(j.valor_itens_inflado) AS receita_itens_com_fanout,
    MAX(j.valor_itens_inflado) - SUM(i.valor_itens_correto) AS erro_receita_itens,
    SUM(p.valor_pagamentos_correto) AS pagamentos_correto,
    MAX(j.valor_pagamentos_inflado) AS pagamentos_com_fanout,
    MAX(j.valor_pagamentos_inflado) - SUM(p.valor_pagamentos_correto) AS erro_pagamentos
FROM itens_por_pedido AS i
INNER JOIN pagamentos_por_pedido AS p
    ON i.order_id = p.order_id
CROSS JOIN join_direto_errado AS j;