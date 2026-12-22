-- 02_clean.sql  |  Project 06 Retail Store SQL (PostgreSQL 16)
-- Builds the clean tables from the staging tables, exactly as the guide's section 3 describes.
--   psql -d retail -f 02_clean.sql
DROP VIEW  IF EXISTS v_sales CASCADE;
DROP TABLE IF EXISTS transactions, customer, prod_cat_info CASCADE;

-- Product dimension: key is the PAIR (category, subcategory)
CREATE TABLE prod_cat_info AS
SELECT prod_cat_code::INT, prod_cat, prod_sub_cat_code::INT, prod_subcat
FROM prod_cat_info_stg;

-- Customer: DOB to a date, blank gender / city_code become NULL
CREATE TABLE customer AS
SELECT customer_id::INT,
       TO_DATE(REPLACE(dob, '/', '-'), 'DD-MM-YYYY') AS dob,
       NULLIF(gender, '')                            AS gender,
       NULLIF(city_code, '')::INT                    AS city_code
FROM customer_stg;

-- Transactions: two day-first date formats ('dd-mm-yyyy' and 'd/m/yyyy'), 13 exact duplicates dropped,
-- returns are the negative-quantity rows
CREATE TABLE transactions AS
SELECT DISTINCT
       transaction_id::BIGINT, cust_id::INT,
       TO_DATE(REPLACE(tran_date, '/', '-'), 'DD-MM-YYYY') AS tran_date,
       prod_subcat_code::INT, prod_cat_code::INT,
       qty::INT, rate::NUMERIC, tax::NUMERIC, total_amt::NUMERIC, store_type,
       (qty::INT < 0) AS is_return
FROM transactions_stg;

-- Keys and indexes (transaction_id is NOT unique: a return reuses the sale's id)
ALTER TABLE customer      ADD PRIMARY KEY (customer_id);
ALTER TABLE prod_cat_info ADD PRIMARY KEY (prod_cat_code, prod_sub_cat_code);
ALTER TABLE transactions  ADD FOREIGN KEY (cust_id) REFERENCES customer (customer_id);
ALTER TABLE transactions  ADD FOREIGN KEY (prod_cat_code, prod_subcat_code)
                              REFERENCES prod_cat_info (prod_cat_code, prod_sub_cat_code);
CREATE INDEX ON transactions (cust_id);
CREATE INDEX ON transactions (tran_date);

-- One reporting view: every sale/return row joined to customer and product, 'Unknown' labels for NULLs
CREATE VIEW v_sales AS
SELECT t.transaction_id, t.cust_id, t.tran_date, t.qty, t.rate, t.tax, t.total_amt, t.store_type, t.is_return,
       p.prod_cat_code, p.prod_cat, p.prod_sub_cat_code, p.prod_subcat,
       COALESCE(c.gender, 'Unknown')          AS gender,
       COALESCE(c.city_code::TEXT, 'Unknown') AS city,
       c.dob
FROM transactions t
JOIN prod_cat_info p ON p.prod_cat_code = t.prod_cat_code AND p.prod_sub_cat_code = t.prod_subcat_code
JOIN customer      c ON c.customer_id   = t.cust_id;

SELECT 'customer' AS table_name, COUNT(*) AS rows FROM customer
UNION ALL SELECT 'transactions', COUNT(*) FROM transactions
UNION ALL SELECT 'prod_cat_info', COUNT(*) FROM prod_cat_info
UNION ALL SELECT 'v_sales', COUNT(*) FROM v_sales;
