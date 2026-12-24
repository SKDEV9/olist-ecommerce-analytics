-- 1. Clientes (olist_customers_dataset.csv)
DROP TABLE IF EXISTS raw.customers;
CREATE TABLE raw.customers(
    customer_id TEXT,
    customer_unique_id TEXT,
    customer_zip_code_prefix TEXT,
    customer_city TEXT,
    customer_state TEXT
); 

-- 2. Geolocalizacao (olist_geolocation_dataset.csv)
DROP TABLE IF EXISTS raw.geolocation;
CREATE TABLE raw.geolocation(
    geolocation_zip_code_prefix TEXT,
    geolocation_lat NUMERIC,
    geolocation_lng NUMERIC,
    geolocation_city TEXT,
    geolocation_state TEXT
);

-- 3. Items do Pedido (olist_order_items_dataset.csv)
DROP TABLE IF EXISTS raw.order_items;
CREATE TABLE raw.order_items(
    order_id TEXT,
    order_item_id INTEGER,
    product_id TEXT,
    seller_id TEXT,
    shipping_limit_date TIMESTAMP,
    price NUMERIC(10, 2),
    freight_value NUMERIC(10, 2)
); 

-- 4. Pagamento dos Pedidos (olist_order_payments_dataset.csv)
DROP TABLE IF EXISTS raw.order_payments;
CREATE TABLE raw.order_payments(
    order_id TEXT,
    payment_sequential INTEGER,
    payment_type TEXT,
    payment_installments INTEGER,
    payment_value NUMERIC(10, 2)
);

-- 5. Review Pedidos (olist_order_reviews_dataset.csv)
DROP TABLE IF EXISTS raw.order_reviews;
CREATE TABLE raw.order_reviews(
    review_id TEXT,
    order_id TEXT,
    review_score INTEGER,
    review_comment_title TEXT,
    review_comment_message TEXT,
    review_creation_date TIMESTAMP,
    review_answer_timestamp TIMESTAMP
);

-- 6. Pedidos (olist_orders_dataset.csv)
DROP TABLE IF EXISTS raw.orders;
CREATE TABLE raw.orders(
    order_id TEXT,
    customer_id TEXT,
    order_status TEXT, 
    order_purchase_timestamp TIMESTAMP,
    order_approved_at TIMESTAMP,
    order_delivered_carrier_date TIMESTAMP, 
    order_delivered_customer_date TIMESTAMP, 
    order_estimated_delivery_date TIMESTAMP
);

-- 7. Produtos (olist_products_dataset.csv)
DROP TABLE IF EXISTS raw.products;
CREATE TABLE raw.products(
    product_id TEXT,
    product_category_name TEXT,
    product_name_lenght INTEGER,
    product_description_lenght INTEGER,
    product_photos_qty INTEGER,
    product_weight_g INTEGER,
    product_length_cm INTEGER, 
    product_height_cm INTEGER,
    product_width_cm INTEGER
);

-- 8. Vendedores (olist_sellers_dataset.csv)
DROP TABLE IF EXISTS raw.sellers;
CREATE TABLE raw.sellers(
    seller_id TEXT, 
    seller_zip_code_prefix TEXT,
    seller_city TEXT,
    seller_state TEXT
);

-- 9. Nome da Categoria do Produto (product_category_name_translation_dataset.csv)
DROP TABLE IF EXISTS raw.product_category_name_translation;
CREATE TABLE raw.product_category_name_translation(
    product_category_name TEXT,
    product_category_name_english TEXT
);