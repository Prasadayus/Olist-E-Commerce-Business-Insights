-- -- Product Category Name Translation
-- CREATE TABLE product_category_name_translation (
--     product_category_name TEXT PRIMARY KEY,
--     product_category_name_english TEXT
-- );

-- -- Customers
-- CREATE TABLE olist_customers_dataset (
--     customer_id UUID PRIMARY KEY,
--     customer_unique_id UUID,
--     customer_zip_code_prefix INT,
--     customer_city TEXT,
--     customer_state CHAR(2)
-- );

-- -- Sellers
-- CREATE TABLE olist_sellers_dataset (
--     seller_id UUID PRIMARY KEY,
--     seller_zip_code_prefix INT,
--     seller_city TEXT,
--     seller_state CHAR(2)
-- );

-- -- Products
-- CREATE TABLE olist_products_dataset (
--     product_id UUID PRIMARY KEY,
--     product_category_name TEXT REFERENCES product_category_name_translation(product_category_name),
--     product_name_length INT,
--     product_description_length INT,
--     product_photos_qty INT,
--     product_weight_g INT,
--     product_length_cm INT,
--     product_height_cm INT,
--     product_width_cm INT
-- );

-- -- Orders
-- CREATE TABLE olist_orders_dataset (
--     order_id UUID PRIMARY KEY,
--     customer_id UUID REFERENCES olist_customers_dataset(customer_id),
--     order_status TEXT,
--     order_purchase_timestamp TIMESTAMP,
--     order_approved_at TIMESTAMP,
--     order_delivered_carrier_date TIMESTAMP,
--     order_delivered_customer_date TIMESTAMP,
--     order_estimated_delivery_date TIMESTAMP
-- );

-- -- Order Items
-- CREATE TABLE olist_order_items_dataset (
--     order_id UUID REFERENCES olist_orders_dataset(order_id),
--     order_item_id INT,
--     product_id UUID REFERENCES olist_products_dataset(product_id),
--     seller_id UUID REFERENCES olist_sellers_dataset(seller_id),
--     shipping_limit_date TIMESTAMP,
--     price NUMERIC(10,2),
--     freight_value NUMERIC(10,2),
--     PRIMARY KEY (order_id, order_item_id)
-- );

-- -- Order Payments
-- CREATE TABLE olist_order_payments_dataset (
--     order_id UUID REFERENCES olist_orders_dataset(order_id),
--     payment_sequential INT,
--     payment_type TEXT,
--     payment_installments INT,
--     payment_value NUMERIC(10,2),
--     PRIMARY KEY (order_id, payment_sequential)
-- );

-- -- Order Reviews
-- CREATE TABLE olist_order_reviews_dataset (
--     review_id UUID PRIMARY KEY,
--     order_id UUID REFERENCES olist_orders_dataset(order_id),
--     review_score INT,
--     review_comment_title TEXT,
--     review_comment_message TEXT,
--     review_creation_date TIMESTAMP,
--     review_answer_timestamp TIMESTAMP
-- );

-- -- Geolocation
-- CREATE TABLE geolocation_dataset (
--     geolocation_zip_code_prefix INT,
--     geolocation_lat NUMERIC(9,6),
--     geolocation_lng NUMERIC(9,6),
--     geolocation_city TEXT,
--     geolocation_state CHAR(2)
-- );


-- Q1: How much revenue did we make each month?
SELECT
    TO_CHAR(o.order_purchase_timestamp, 'YYYY-MM') AS sales_month,
    SUM(p.payment_value) AS total_revenue
FROM
    olist_order_payments_dataset AS p
JOIN
    olist_orders_dataset AS o ON p.order_id = o.order_id
WHERE
    o.order_status = 'delivered' 
GROUP BY
    sales_month
ORDER BY
    sales_month;

-- Q2: Which product categories bring the most revenue?

SELECT
    t.product_category_name_english,
    SUM(oi.price) AS total_revenue
FROM
    olist_order_items_dataset AS oi
JOIN
    olist_products_dataset AS p ON oi.product_id = p.product_id
JOIN
    product_category_name_translation AS t ON p.product_category_name = t.product_category_name
JOIN
    olist_orders_dataset AS o ON oi.order_id = o.order_id
WHERE
    o.order_status = 'delivered'
GROUP BY
    t.product_category_name_english
ORDER BY
    total_revenue DESC
LIMIT 10;


-- Q3: What’s the average delivery time per state?
SELECT
    c.customer_state,
    -- The fix is to CAST the result of AVG() to NUMERIC before rounding.
    ROUND(
        CAST(AVG(DATE_PART('day', o.order_delivered_customer_date - o.order_purchase_timestamp)) AS numeric),
        2
    ) AS average_delivery_days
FROM
    olist_orders_dataset AS o
JOIN
    olist_customers_dataset AS c ON o.customer_id = c.customer_id
WHERE
    o.order_status = 'delivered'
    AND o.order_delivered_customer_date IS NOT NULL
GROUP BY
    c.customer_state
ORDER BY
    average_delivery_days ASC;


-- Q4: How many customers are repeat buyers?
WITH customer_orders AS (
    SELECT customer_unique_id, COUNT(*) AS total_orders
    FROM olist_customers_dataset c
    JOIN olist_orders_dataset o
        ON c.customer_id = o.customer_id
    GROUP BY customer_unique_id
)
SELECT 
    ROUND(100.0 * SUM(CASE WHEN total_orders > 1 THEN 1 ELSE 0 END) / COUNT(*), 2) AS repeat_customer_percentage
FROM customer_orders;

-- Q5: Who are our best-performing sellers?

SELECT
    oi.seller_id,
    ROUND(CAST(AVG(r.review_score) AS numeric), 2) AS average_review_score,
    COUNT(r.review_id) AS review_count
FROM
    olist_order_items_dataset AS oi
JOIN
    olist_order_reviews_dataset AS r ON oi.order_id = r.order_id
GROUP BY
    oi.seller_id
HAVING
    COUNT(r.review_id) >= 10
ORDER BY
    average_review_score DESC
LIMIT 10;

-- Q6: Which orders had the biggest delivery delays?

SELECT 
    o.order_id,
    o.order_estimated_delivery_date,
    o.order_delivered_customer_date,
    (o.order_delivered_customer_date - o.order_estimated_delivery_date) AS delay_days
FROM olist_orders_dataset o
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date > o.order_estimated_delivery_date
ORDER BY delay_days DESC;


-- Q7: What is the most popular payment method?

SELECT 
    payment_type,
    COUNT(*) AS usage_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER(), 2) AS percentage_usage
FROM olist_order_payments_dataset
GROUP BY payment_type
ORDER BY usage_count DESC;

-- Q8: Which states generate the most revenue for us?

SELECT 
    c.customer_state,
    ROUND(SUM(oi.price + oi.freight_value), 2) AS total_revenue
FROM olist_orders_dataset o
JOIN olist_customers_dataset c 
    ON o.customer_id = c.customer_id
JOIN olist_order_items_dataset oi 
    ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state
ORDER BY total_revenue DESC;

-- Q9: Average review score by product category

SELECT 
    p.product_category_name,
    ROUND(AVG(r.review_score), 2) AS avg_review_score,
    COUNT(*) AS total_reviews
FROM olist_order_items_dataset oi
JOIN olist_products_dataset p 
    ON oi.product_id = p.product_id
JOIN olist_orders_dataset o
    ON oi.order_id = o.order_id
JOIN olist_order_reviews_dataset r
    ON o.order_id = r.order_id
GROUP BY p.product_category_name
ORDER BY avg_review_score DESC;

-- Q10: Which sellers deliver fastest on average?

SELECT 
    s.seller_id,
    ROUND(AVG(DATE_PART('day', o.order_delivered_customer_date - o.order_purchase_timestamp))::numeric, 2) AS avg_delivery_days
FROM olist_sellers_dataset s
JOIN olist_order_items_dataset oi 
    ON s.seller_id = oi.seller_id
JOIN olist_orders_dataset o
    ON oi.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY s.seller_id
ORDER BY avg_delivery_days ASC
LIMIT 10;

-- Q11: What is the revenue trend by weekday?

SELECT 
    TO_CHAR(o.order_purchase_timestamp, 'Day') AS weekday,
    ROUND(SUM(oi.price + oi.freight_value), 2) AS total_revenue
FROM olist_orders_dataset o
JOIN olist_order_items_dataset oi 
    ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY weekday, EXTRACT(DOW FROM o.order_purchase_timestamp)
ORDER BY EXTRACT(DOW FROM o.order_purchase_timestamp);

-- Q12: Which months have the highest cancellation rates?

SELECT
    TO_CHAR(order_purchase_timestamp, 'YYYY-MM') AS order_month,
    COUNT(CASE WHEN order_status = 'canceled' THEN order_id END) AS canceled_orders,
    COUNT(order_id) AS total_orders,
    ROUND(
        CAST(COUNT(CASE WHEN order_status = 'canceled' THEN order_id END) AS numeric) * 100
        / COUNT(order_id),
        2
    ) AS cancellation_rate_percent
FROM
    olist_orders_dataset
GROUP BY
    order_month
HAVING
    COUNT(order_id) > 100
ORDER BY
    cancellation_rate_percent DESC;

-- Q13: Sellers with the highest return rates

SELECT 
    s.seller_id,
    COUNT(*) FILTER (WHERE o.order_status = 'canceled') AS canceled_orders,
    COUNT(*) FILTER (WHERE o.order_status = 'delivered') AS delivered_orders,
    ROUND(100.0 * COUNT(*) FILTER (WHERE o.order_status = 'canceled') / COUNT(*), 2) AS cancel_rate
FROM olist_sellers_dataset s
JOIN olist_order_items_dataset oi 
    ON s.seller_id = oi.seller_id
JOIN olist_orders_dataset o
    ON oi.order_id = o.order_id
GROUP BY s.seller_id
HAVING COUNT(*) > 50
ORDER BY cancel_rate DESC
LIMIT 10;

-- Q14: Which product categories have the highest shipping costs (freight_value) as a percentage of their item price?

WITH category_costs AS (
    SELECT
        pt.product_category_name_english AS category,
        oi.price,
        oi.freight_value
    FROM
        olist_order_items_dataset AS oi
    JOIN
        olist_products_dataset AS p ON oi.product_id = p.product_id
    JOIN
        product_category_name_translation AS pt ON p.product_category_name = pt.product_category_name
)

SELECT
    category,
    COUNT(*) AS number_of_items_sold,
    ROUND(AVG(price), 2) AS avg_item_price,
    ROUND(AVG(freight_value), 2) AS avg_freight_cost,
    -- Calculate what percentage of the average item price is spent on shipping.
    ROUND((AVG(freight_value) / AVG(price)) * 100, 2) AS freight_as_percent_of_price
FROM
    category_costs
GROUP BY
    category
-- Only include categories with more than 50 sales for a more reliable average.
HAVING
    COUNT(*) > 50
ORDER BY
    freight_as_percent_of_price DESC;

-- Q15: What is the average number of days between a customer's first and second purchase?

WITH ranked_purchases AS (
    SELECT
        c.customer_unique_id,
        o.order_purchase_timestamp,
        ROW_NUMBER() OVER(PARTITION BY c.customer_unique_id ORDER BY o.order_purchase_timestamp) AS purchase_rank
    FROM
        olist_customers_dataset AS c
    JOIN
        olist_orders_dataset AS o ON c.customer_id = o.customer_id
),
purchase_pairs AS (
    SELECT
        first.customer_unique_id,
        DATE_PART('day', second.order_purchase_timestamp - first.order_purchase_timestamp) AS days_between
    FROM
        ranked_purchases AS first
    JOIN
        ranked_purchases AS second ON first.customer_unique_id = second.customer_unique_id
    WHERE
        first.purchase_rank = 1 AND second.purchase_rank = 2
)
SELECT
    ROUND(
        CAST(AVG(days_between) AS numeric),
        2
    ) AS avg_days_between_first_and_second_purchase
FROM
    purchase_pairs;

-- Q16: Which products are most frequently purchased together in the same order?

WITH product_pairs AS (
    SELECT
        a.order_id,
        a.product_id AS product_a_id,
        b.product_id AS product_b_id
    FROM
        olist_order_items_dataset AS a
    JOIN
        olist_order_items_dataset AS b ON a.order_id = b.order_id AND a.product_id < b.product_id
)
SELECT
    t_a.product_category_name_english AS product_a,
    t_b.product_category_name_english AS product_b,
    COUNT(*) AS times_purchased_together
FROM
    product_pairs pp
JOIN
    olist_products_dataset p_a ON pp.product_a_id = p_a.product_id
JOIN
    product_category_name_translation t_a ON p_a.product_category_name = t_a.product_category_name
JOIN
    olist_products_dataset p_b ON pp.product_b_id = p_b.product_id
JOIN
    product_category_name_translation t_b ON p_b.product_category_name = t_b.product_category_name
GROUP BY
    product_a, product_b
ORDER BY
    times_purchased_together DESC
LIMIT 10;