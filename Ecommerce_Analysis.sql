/* Olist E-commerce Sales Analysis | Microsoft SQL Server
   Reconstructed portfolio script based on the completed project workflow.
   Prerequisite: eight CSV tables imported into ECommerce_Analytics, dbo schema.
   Read-only analysis. Sales = item price in BRL, excluding freight;
   all order statuses included unless explicitly filtered. */
USE ECommerce_Analytics;
GO

-- 01. Verify imported tables and row counts.
SELECT name AS table_name FROM sys.tables ORDER BY name;
SELECT 'customers' AS table_name, COUNT(*) AS rows_loaded FROM dbo.customers
UNION ALL SELECT 'orders', COUNT(*) FROM dbo.orders
UNION ALL SELECT 'order_items', COUNT(*) FROM dbo.order_items
UNION ALL SELECT 'products', COUNT(*) FROM dbo.products
UNION ALL SELECT 'payments', COUNT(*) FROM dbo.payments
UNION ALL SELECT 'reviews', COUNT(*) FROM dbo.reviews
UNION ALL SELECT 'sellers', COUNT(*) FROM dbo.sellers
UNION ALL SELECT 'category_translation', COUNT(*) FROM dbo.category_translation;

-- 02. Customer data quality: count missing values.
SELECT COUNT(*) AS total_customers,
 SUM(CASE WHEN customer_id IS NULL THEN 1 ELSE 0 END) AS missing_id,
 SUM(CASE WHEN customer_city IS NULL THEN 1 ELSE 0 END) AS missing_city,
 SUM(CASE WHEN customer_state IS NULL THEN 1 ELSE 0 END) AS missing_state
FROM dbo.customers;

-- 03. Missing order timestamps (may reflect unfinished orders).
SELECT SUM(CASE WHEN order_approved_at IS NULL THEN 1 ELSE 0 END) AS approval_missing,
 SUM(CASE WHEN order_delivered_carrier_date IS NULL THEN 1 ELSE 0 END) AS carrier_missing,
 SUM(CASE WHEN order_delivered_customer_date IS NULL THEN 1 ELSE 0 END) AS delivery_missing
FROM dbo.orders;

-- 04. Order status distribution and delivered-order percentage.
SELECT order_status, COUNT(*) AS order_count,
 CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS decimal(6,2)) AS percentage
FROM dbo.orders GROUP BY order_status ORDER BY order_count DESC;
SELECT COUNT(*) AS delivered_without_delivery_timestamp
FROM dbo.orders WHERE order_status = 'delivered' AND order_delivered_customer_date IS NULL;

-- 05. Duplicate checks: HAVING filters aggregated groups.
SELECT order_id, COUNT(*) AS occurrences FROM dbo.orders
GROUP BY order_id HAVING COUNT(*) > 1;
SELECT customer_id, COUNT(*) AS occurrences FROM dbo.customers
GROUP BY customer_id HAVING COUNT(*) > 1;
-- An order can contain multiple items; check the composite key instead.
SELECT order_id, order_item_id, COUNT(*) AS occurrences FROM dbo.order_items
GROUP BY order_id, order_item_id HAVING COUNT(*) > 1;

-- 06. Repeat customers: customer_unique_id identifies a person.
SELECT c.customer_unique_id, COUNT(DISTINCT o.order_id) AS order_count
FROM dbo.customers AS c JOIN dbo.orders AS o ON c.customer_id = o.customer_id
GROUP BY c.customer_unique_id HAVING COUNT(DISTINCT o.order_id) > 1
ORDER BY order_count DESC;

-- 07. Overall sales KPIs (expected sales: BRL 13,591,643.70).
SELECT COUNT(*) AS total_items, COUNT(DISTINCT order_id) AS orders_with_items,
 SUM(CAST(price AS decimal(18,2))) AS total_sales,
 SUM(CAST(freight_value AS decimal(18,2))) AS total_freight,
 AVG(CAST(price AS decimal(18,2))) AS avg_price
FROM dbo.order_items;

-- 08. Monthly sales by purchase date, not shipping deadline.
SELECT CONVERT(char(7), CAST(o.order_purchase_timestamp AS datetime2), 120) AS sales_month,
 SUM(CAST(i.price AS decimal(18,2))) AS total_sales,
 COUNT(DISTINCT i.order_id) AS orders_with_items
FROM dbo.orders AS o JOIN dbo.order_items AS i ON o.order_id = i.order_id
GROUP BY CONVERT(char(7), CAST(o.order_purchase_timestamp AS datetime2), 120)
ORDER BY sales_month;

-- 09. Top 10 products by item sales (product IDs, not product names).
SELECT TOP (10) product_id, SUM(CAST(price AS decimal(18,2))) AS total_sales
FROM dbo.order_items GROUP BY product_id ORDER BY total_sales DESC, product_id;

-- 10. Top categories: LEFT JOIN retains products with missing categories.
-- Verify translation keys are unique to avoid multiplying sales.
SELECT product_category_name, COUNT(*) AS occurrences
FROM dbo.category_translation GROUP BY product_category_name HAVING COUNT(*) > 1;
SELECT TOP (10) COALESCE(NULLIF(t.product_category_name_english,''),
 NULLIF(p.product_category_name,''), 'Unknown') AS category,
 SUM(CAST(i.price AS decimal(18,2))) AS total_sales
FROM dbo.order_items AS i
LEFT JOIN dbo.products AS p ON i.product_id = p.product_id
LEFT JOIN dbo.category_translation AS t ON p.product_category_name = t.product_category_name
GROUP BY COALESCE(NULLIF(t.product_category_name_english,''), NULLIF(p.product_category_name,''), 'Unknown')
ORDER BY total_sales DESC, category;

-- 11. Payment method analysis: payments can include freight and split payments.
SELECT payment_type, COUNT(*) AS payment_records,
 SUM(CAST(payment_value AS decimal(18,2))) AS total_payment
FROM dbo.payments GROUP BY payment_type ORDER BY total_payment DESC;

-- 12. Yearly sales using a Common Table Expression (CTE).
;WITH YearlySales AS (
 SELECT YEAR(CAST(o.order_purchase_timestamp AS datetime2)) AS sales_year,
 SUM(CAST(i.price AS decimal(18,2))) AS total_sales
 FROM dbo.orders AS o JOIN dbo.order_items AS i ON o.order_id = i.order_id
 GROUP BY YEAR(CAST(o.order_purchase_timestamp AS datetime2))
)
SELECT sales_year, total_sales FROM YearlySales ORDER BY sales_year;
