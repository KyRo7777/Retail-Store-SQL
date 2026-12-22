-- 03_tests.sql  |  Project 06 Retail Store SQL (PostgreSQL 16)
-- Every "Check value" the guide states, recomputed live from the loaded tables.
--   guide_value : the number written in PROJECT_GUIDE.md
--   live_clean  : the same measure on the cleaned tables (13 exact duplicates removed)
--   live_raw    : the same measure on the raw file (staging, duplicates kept)
--   status      : MATCH = clean value inside the guide's rounding; "DIFFERS (guide used the raw file)" = the
--                 guide number is only reproduced by the raw file; DIFFERS = neither reproduces it.
--   psql -d retail -f 03_tests.sql

-- Typed view over the raw staging rows (duplicates kept) and its fully joined twin
CREATE OR REPLACE VIEW raw_tx AS
SELECT transaction_id::BIGINT AS transaction_id, cust_id::INT AS cust_id,
       TO_DATE(REPLACE(tran_date, '/', '-'), 'DD-MM-YYYY') AS tran_date,
       prod_subcat_code::INT AS prod_subcat_code, prod_cat_code::INT AS prod_cat_code,
       qty::INT AS qty, rate::NUMERIC AS rate, tax::NUMERIC AS tax, total_amt::NUMERIC AS total_amt, store_type
FROM transactions_stg;

CREATE OR REPLACE VIEW v_sales_raw AS
SELECT r.*, p.prod_cat, p.prod_subcat, COALESCE(c.gender, 'Unknown') AS gender, c.city_code, c.dob
FROM raw_tx r
JOIN prod_cat_info p ON p.prod_cat_code = r.prod_cat_code AND p.prod_sub_cat_code = r.prod_subcat_code
JOIN customer c ON c.customer_id = r.cust_id;

CREATE OR REPLACE VIEW v_test_results AS
WITH t (id, area, check_name, guide_value, live_clean, live_raw, tol, note) AS (
-- ---------------- A. Data cleaning and SQL data tests (guide sections 2, 3 and 5A) ----------------
SELECT 'A01', 'Rows', 'Transactions.csv rows loaded', 23053,
       (SELECT COUNT(*) FROM transactions_stg), (SELECT COUNT(*) FROM transactions_stg), 0, 'Raw file row count'
UNION ALL SELECT 'A02', 'Rows', 'Customer.csv rows loaded', 5647, (SELECT COUNT(*) FROM customer), (SELECT COUNT(*) FROM customer_stg), 0, ''
UNION ALL SELECT 'A03', 'Rows', 'prod_cat_info.csv rows loaded', 23, (SELECT COUNT(*) FROM prod_cat_info), (SELECT COUNT(*) FROM prod_cat_info_stg), 0, ''
UNION ALL SELECT 'A04', 'Dates', 'Rows with dd-mm-yyyy dates', 13929, (SELECT COUNT(*) FROM transactions_stg WHERE tran_date LIKE '%-%'), (SELECT COUNT(*) FROM transactions_stg WHERE tran_date LIKE '%-%'), 0, 'Counted on the raw text, duplicates included'
UNION ALL SELECT 'A05', 'Dates', 'Rows with d/m/yyyy dates', 9124, (SELECT COUNT(*) FROM transactions_stg WHERE tran_date LIKE '%/%'), (SELECT COUNT(*) FROM transactions_stg WHERE tran_date LIKE '%/%'), 0, 'Counted on the raw text, duplicates included'
UNION ALL SELECT 'A06', 'Dates', 'First transaction date (yyyymmdd)', 20110125, (SELECT TO_CHAR(MIN(tran_date), 'YYYYMMDD')::INT FROM transactions), (SELECT TO_CHAR(MIN(tran_date), 'YYYYMMDD')::INT FROM raw_tx), 0, '25 Jan 2011'
UNION ALL SELECT 'A07', 'Dates', 'Last transaction date (yyyymmdd)', 20140228, (SELECT TO_CHAR(MAX(tran_date), 'YYYYMMDD')::INT FROM transactions), (SELECT TO_CHAR(MAX(tran_date), 'YYYYMMDD')::INT FROM raw_tx), 0, '28 Feb 2014 (2014 has only Jan and Feb)'
UNION ALL SELECT 'A08', 'Duplicates', 'Exact duplicate rows removed', 13, (SELECT COUNT(*) FROM transactions_stg) - (SELECT COUNT(*) FROM transactions), NULL, 0, ''
UNION ALL SELECT 'A09', 'Duplicates', 'Row count after dedup (guide section 5A)', 23040, (SELECT COUNT(*) FROM transactions), NULL, 0, ''
UNION ALL SELECT 'A10', 'Returns', 'Negative-qty rows', 2177, (SELECT COUNT(*) FROM transactions WHERE qty < 0), (SELECT COUNT(*) FROM raw_tx WHERE qty < 0), 0, 'The guide counts the raw file; 13 duplicated rows were returns'
UNION ALL SELECT 'A11', 'Returns', 'Return rows that have a sale with the same transaction_id', 2175,
       (SELECT COUNT(*) FROM transactions r WHERE r.qty < 0 AND EXISTS (SELECT 1 FROM transactions s WHERE s.transaction_id = r.transaction_id AND s.qty > 0)),
       (SELECT COUNT(*) FROM raw_tx r WHERE r.qty < 0 AND EXISTS (SELECT 1 FROM raw_tx s WHERE s.transaction_id = r.transaction_id AND s.qty > 0)), 0,
       'Guide row 3 says "2,175 transaction_ids appear twice". It is really the number of return rows that have a sale (2,177 - 2 orphans); see A12'
UNION ALL SELECT 'A12', 'Returns', 'transaction_ids that appear in exactly 2 rows', 2175,
       (SELECT COUNT(*) FROM (SELECT transaction_id FROM transactions GROUP BY 1 HAVING COUNT(*) = 2) q),
       (SELECT COUNT(*) FROM (SELECT transaction_id FROM raw_tx GROUP BY 1 HAVING COUNT(*) = 2) q), 0,
       'Guide wording is wrong: ids repeat 2, 3 or even 4 times (see A13), so "appear twice" does not hold'
UNION ALL SELECT 'A13', 'Returns', 'transaction_ids that appear in 3 or more rows (guide: none)', 0,
       (SELECT COUNT(*) FROM (SELECT transaction_id FROM transactions GROUP BY 1 HAVING COUNT(*) >= 3) q),
       (SELECT COUNT(*) FROM (SELECT transaction_id FROM raw_tx GROUP BY 1 HAVING COUNT(*) >= 3) q), 0,
       'The guide implies an id is used at most twice (a sale and its return); several ids are reused by different sales'
UNION ALL SELECT 'A14', 'Returns', 'Orphan returns (return id with no positive row)', 2,
       (SELECT COUNT(*) FROM transactions r WHERE r.qty < 0 AND NOT EXISTS (SELECT 1 FROM transactions s WHERE s.transaction_id = r.transaction_id AND s.qty > 0)),
       (SELECT COUNT(*) FROM raw_tx r WHERE r.qty < 0 AND NOT EXISTS (SELECT 1 FROM raw_tx s WHERE s.transaction_id = r.transaction_id AND s.qty > 0)), 0, 'Both are February 2014 returns'
UNION ALL SELECT 'A15', 'Integrity', 'Tax rule violations: ABS(tax - 0.105*qty*rate) > 0.01', 0, (SELECT COUNT(*) FROM transactions WHERE ABS(tax - 0.105 * qty * rate) > 0.01), (SELECT COUNT(*) FROM raw_tx WHERE ABS(tax - 0.105 * qty * rate) > 0.01), 0, ''
UNION ALL SELECT 'A16', 'Integrity', 'Amount rule violations: ABS(ABS(total_amt) - (ABS(qty*rate) + tax)) > 0.01', 0, (SELECT COUNT(*) FROM transactions WHERE ABS(ABS(total_amt) - (ABS(qty * rate) + tax)) > 0.01), (SELECT COUNT(*) FROM raw_tx WHERE ABS(ABS(total_amt) - (ABS(qty * rate) + tax)) > 0.01), 0, ''
UNION ALL SELECT 'A17', 'Nulls', 'Customers with blank gender', 2, (SELECT COUNT(*) FROM customer WHERE gender IS NULL), (SELECT COUNT(*) FROM customer WHERE gender IS NULL), 0, ''
UNION ALL SELECT 'A18', 'Nulls', 'Customers with blank city_code', 2, (SELECT COUNT(*) FROM customer WHERE city_code IS NULL), (SELECT COUNT(*) FROM customer WHERE city_code IS NULL), 0, ''
UNION ALL SELECT 'A19', 'Joins', 'Orphan customers (transactions with no customer)', 0, (SELECT COUNT(*) FROM transactions t LEFT JOIN customer c ON c.customer_id = t.cust_id WHERE c.customer_id IS NULL), (SELECT COUNT(*) FROM raw_tx t LEFT JOIN customer c ON c.customer_id = t.cust_id WHERE c.customer_id IS NULL), 0, ''
UNION ALL SELECT 'A20', 'Joins', 'Orphan products (two-column join)', 0, (SELECT COUNT(*) FROM transactions t LEFT JOIN prod_cat_info p ON p.prod_cat_code = t.prod_cat_code AND p.prod_sub_cat_code = t.prod_subcat_code WHERE p.prod_cat_code IS NULL), (SELECT COUNT(*) FROM raw_tx t LEFT JOIN prod_cat_info p ON p.prod_cat_code = t.prod_cat_code AND p.prod_sub_cat_code = t.prod_subcat_code WHERE p.prod_cat_code IS NULL), 0, ''
UNION ALL SELECT 'A21', 'Joins', 'Rows kept by the two-column product join', 23053, (SELECT COUNT(*) FROM transactions t JOIN prod_cat_info p ON p.prod_cat_code = t.prod_cat_code AND p.prod_sub_cat_code = t.prod_subcat_code), (SELECT COUNT(*) FROM raw_tx t JOIN prod_cat_info p ON p.prod_cat_code = t.prod_cat_code AND p.prod_sub_cat_code = t.prod_subcat_code), 0, 'Every row survives the join; the guide count is the raw file'
UNION ALL SELECT 'A22', 'Joins', 'Rows produced by a one-column join (subcategory only)', 57166, (SELECT COUNT(*) FROM transactions t JOIN prod_cat_info p ON p.prod_sub_cat_code = t.prod_subcat_code), (SELECT COUNT(*) FROM raw_tx t JOIN prod_cat_info p ON p.prod_sub_cat_code = t.prod_subcat_code), 0, 'Fan-out: the row count more than doubles'
UNION ALL SELECT 'A23', 'Reconcile', 'Net - (gross + returns), rupees', 0,
       (SELECT SUM(total_amt) - (SUM(total_amt) FILTER (WHERE qty > 0) + SUM(total_amt) FILTER (WHERE qty < 0)) FROM transactions),
       (SELECT SUM(total_amt) - (SUM(total_amt) FILTER (WHERE qty > 0) + SUM(total_amt) FILTER (WHERE qty < 0)) FROM raw_tx), 0.001, ''
-- ---------------- B. Observations (guide section 6) and recommendation numbers (section 7) ----------------
UNION ALL SELECT 'B01', 'Revenue', 'Gross sales, million rupees', 54.5, (SELECT SUM(total_amt) FILTER (WHERE qty > 0) / 1e6 FROM transactions), (SELECT SUM(total_amt) FILTER (WHERE qty > 0) / 1e6 FROM raw_tx), 0.05, ''
UNION ALL SELECT 'B02', 'Revenue', 'Returns, million rupees', -5.9, (SELECT SUM(total_amt) FILTER (WHERE qty < 0) / 1e6 FROM transactions), (SELECT SUM(total_amt) FILTER (WHERE qty < 0) / 1e6 FROM raw_tx), 0.05, 'Guide figure includes the 13 duplicated rows'
UNION ALL SELECT 'B03', 'Revenue', 'Returns as % of gross', 10.8, (SELECT -100.0 * SUM(total_amt) FILTER (WHERE qty < 0) / SUM(total_amt) FILTER (WHERE qty > 0) FROM transactions), (SELECT -100.0 * SUM(total_amt) FILTER (WHERE qty < 0) / SUM(total_amt) FILTER (WHERE qty > 0) FROM raw_tx), 0.05, 'Guide figure includes the 13 duplicated rows'
UNION ALL SELECT 'B04', 'Revenue', 'Net revenue, million rupees', 48.6, (SELECT SUM(total_amt) / 1e6 FROM transactions), (SELECT SUM(total_amt) / 1e6 FROM raw_tx), 0.05, ''
UNION ALL SELECT 'B05', 'Trend', 'Net revenue 2011, million rupees', 14.7, (SELECT SUM(total_amt) / 1e6 FROM transactions WHERE EXTRACT(year FROM tran_date) = 2011), (SELECT SUM(total_amt) / 1e6 FROM raw_tx WHERE EXTRACT(year FROM tran_date) = 2011), 0.05, ''
UNION ALL SELECT 'B06', 'Trend', 'Net revenue 2012, million rupees', 15.9, (SELECT SUM(total_amt) / 1e6 FROM transactions WHERE EXTRACT(year FROM tran_date) = 2012), (SELECT SUM(total_amt) / 1e6 FROM raw_tx WHERE EXTRACT(year FROM tran_date) = 2012), 0.05, ''
UNION ALL SELECT 'B07', 'Trend', 'Net revenue 2013, million rupees', 15.7, (SELECT SUM(total_amt) / 1e6 FROM transactions WHERE EXTRACT(year FROM tran_date) = 2013), (SELECT SUM(total_amt) / 1e6 FROM raw_tx WHERE EXTRACT(year FROM tran_date) = 2013), 0.05, ''
UNION ALL SELECT 'B08', 'Channel', 'e-Shop transactions', 9311, (SELECT COUNT(*) FROM transactions WHERE store_type = 'e-Shop'), (SELECT COUNT(*) FROM raw_tx WHERE store_type = 'e-Shop'), 0, 'Guide figure includes duplicated rows'
UNION ALL SELECT 'B09', 'Channel', 'e-Shop net revenue, million rupees', 19.8, (SELECT SUM(total_amt) / 1e6 FROM transactions WHERE store_type = 'e-Shop'), (SELECT SUM(total_amt) / 1e6 FROM raw_tx WHERE store_type = 'e-Shop'), 0.05, ''
UNION ALL SELECT 'B10', 'Channel', 'Flagship store net revenue, million rupees', 9.7, (SELECT SUM(total_amt) / 1e6 FROM transactions WHERE store_type = 'Flagship store'), (SELECT SUM(total_amt) / 1e6 FROM raw_tx WHERE store_type = 'Flagship store'), 0.05, ''
UNION ALL SELECT 'B11', 'Channel', 'MBR net revenue, million rupees', 9.7, (SELECT SUM(total_amt) / 1e6 FROM transactions WHERE store_type = 'MBR'), (SELECT SUM(total_amt) / 1e6 FROM raw_tx WHERE store_type = 'MBR'), 0.05, ''
UNION ALL SELECT 'B12', 'Channel', 'TeleShop net revenue, million rupees', 9.4, (SELECT SUM(total_amt) / 1e6 FROM transactions WHERE store_type = 'TeleShop'), (SELECT SUM(total_amt) / 1e6 FROM raw_tx WHERE store_type = 'TeleShop'), 0.05, ''
UNION ALL SELECT 'B13', 'Category', 'Books net revenue, million rupees', 12.8, (SELECT SUM(total_amt) / 1e6 FROM v_sales WHERE prod_cat = 'Books'), (SELECT SUM(total_amt) / 1e6 FROM v_sales_raw WHERE prod_cat = 'Books'), 0.05, ''
UNION ALL SELECT 'B14', 'Category', 'Electronics net revenue, million rupees', 10.7, (SELECT SUM(total_amt) / 1e6 FROM v_sales WHERE prod_cat = 'Electronics'), (SELECT SUM(total_amt) / 1e6 FROM v_sales_raw WHERE prod_cat = 'Electronics'), 0.05, ''
UNION ALL SELECT 'B15', 'Category', 'Home and kitchen net revenue, million rupees', 8.4, (SELECT SUM(total_amt) / 1e6 FROM v_sales WHERE prod_cat = 'Home and kitchen'), (SELECT SUM(total_amt) / 1e6 FROM v_sales_raw WHERE prod_cat = 'Home and kitchen'), 0.05, ''
UNION ALL SELECT 'B16', 'Category', 'Bags net revenue, million rupees (lowest)', 4.1, (SELECT SUM(total_amt) / 1e6 FROM v_sales WHERE prod_cat = 'Bags'), (SELECT SUM(total_amt) / 1e6 FROM v_sales_raw WHERE prod_cat = 'Bags'), 0.05, 'Bags are indeed last of the six categories'
UNION ALL SELECT 'B17', 'Subcategory', 'Electronics - Mobiles net revenue, million rupees', 2.25, (SELECT SUM(total_amt) / 1e6 FROM v_sales WHERE prod_cat = 'Electronics' AND prod_subcat = 'Mobiles'), (SELECT SUM(total_amt) / 1e6 FROM v_sales_raw WHERE prod_cat = 'Electronics' AND prod_subcat = 'Mobiles'), 0.005, ''
UNION ALL SELECT 'B18', 'Subcategory', 'Books - Fiction net revenue, million rupees', 2.23, (SELECT SUM(total_amt) / 1e6 FROM v_sales WHERE prod_cat = 'Books' AND prod_subcat = 'Fiction'), (SELECT SUM(total_amt) / 1e6 FROM v_sales_raw WHERE prod_cat = 'Books' AND prod_subcat = 'Fiction'), 0.005, ''
UNION ALL SELECT 'B19', 'Subcategory', 'Books - Children net revenue, million rupees', 2.21, (SELECT SUM(total_amt) / 1e6 FROM v_sales WHERE prod_cat = 'Books' AND prod_subcat = 'Children'), (SELECT SUM(total_amt) / 1e6 FROM v_sales_raw WHERE prod_cat = 'Books' AND prod_subcat = 'Children'), 0.005, ''
UNION ALL SELECT 'B20', 'Subcategory', 'Home and kitchen - Tools net revenue, million rupees', 2.15, (SELECT SUM(total_amt) / 1e6 FROM v_sales WHERE prod_cat = 'Home and kitchen' AND prod_subcat = 'Tools'), (SELECT SUM(total_amt) / 1e6 FROM v_sales_raw WHERE prod_cat = 'Home and kitchen' AND prod_subcat = 'Tools'), 0.005, ''
UNION ALL SELECT 'B21', 'Subcategory', 'Footwear - Kids net revenue, million rupees', 2.15, (SELECT SUM(total_amt) / 1e6 FROM v_sales WHERE prod_cat = 'Footwear' AND prod_subcat = 'Kids'), (SELECT SUM(total_amt) / 1e6 FROM v_sales_raw WHERE prod_cat = 'Footwear' AND prod_subcat = 'Kids'), 0.005, ''
UNION ALL SELECT 'B22', 'Returns', 'Bags return rate (return rows / sale rows), %', 11.7, (SELECT 100.0 * COUNT(*) FILTER (WHERE qty < 0) / COUNT(*) FILTER (WHERE qty > 0) FROM v_sales WHERE prod_cat = 'Bags'), (SELECT 100.0 * COUNT(*) FILTER (WHERE qty < 0) / COUNT(*) FILTER (WHERE qty > 0) FROM v_sales_raw WHERE prod_cat = 'Bags'), 0.05, 'Formula from the guide: returns / sales, counted in rows'
UNION ALL SELECT 'B23', 'Returns', 'Electronics return rate (return rows / sale rows), %', 9.2, (SELECT 100.0 * COUNT(*) FILTER (WHERE qty < 0) / COUNT(*) FILTER (WHERE qty > 0) FROM v_sales WHERE prod_cat = 'Electronics'), (SELECT 100.0 * COUNT(*) FILTER (WHERE qty < 0) / COUNT(*) FILTER (WHERE qty > 0) FROM v_sales_raw WHERE prod_cat = 'Electronics'), 0.05, 'Formula from the guide: returns / sales, counted in rows'
UNION ALL SELECT 'B24', 'Customers', 'Male customers', 2892, (SELECT COUNT(*) FROM customer WHERE gender = 'M'), (SELECT COUNT(*) FROM customer WHERE gender = 'M'), 0, ''
UNION ALL SELECT 'B25', 'Customers', 'Female customers', 2753, (SELECT COUNT(*) FROM customer WHERE gender = 'F'), (SELECT COUNT(*) FROM customer WHERE gender = 'F'), 0, ''
UNION ALL SELECT 'B26', 'Customers', 'Customers in the biggest city (city_code 3)', 595, (SELECT COUNT(*) FROM customer WHERE city_code = 3), (SELECT COUNT(*) FROM customer WHERE city_code = 3), 0, 'City 3 is the largest of the 10'
UNION ALL SELECT 'B27', 'Customers', 'Youngest customer, age in completed years on 28 Feb 2014', 21, (SELECT MIN(EXTRACT(year FROM AGE(DATE '2014-02-28', dob))) FROM customer), (SELECT MIN(EXTRACT(year FROM AGE(DATE '2014-02-28', dob))) FROM customer), 0, ''
UNION ALL SELECT 'B28', 'Customers', 'Oldest customer, age in completed years on 28 Feb 2014', 44, (SELECT MAX(EXTRACT(year FROM AGE(DATE '2014-02-28', dob))) FROM customer), (SELECT MAX(EXTRACT(year FROM AGE(DATE '2014-02-28', dob))) FROM customer), 0, ''
UNION ALL SELECT 'B29', 'Customers', 'Median age, completed years', 33, (SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY EXTRACT(year FROM AGE(DATE '2014-02-28', dob))) FROM customer), (SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY EXTRACT(year FROM AGE(DATE '2014-02-28', dob))) FROM customer), 0, 'In completed years the median is 32; it only reaches 33 as exact (fractional) age, see B30'
UNION ALL SELECT 'B30', 'Customers', 'Median age, fractional years (days / 365.25), rounded to a whole year', 33, (SELECT ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY (DATE '2014-02-28' - dob) / 365.25)::NUMERIC, 0) FROM customer), (SELECT ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY (DATE '2014-02-28' - dob) / 365.25)::NUMERIC, 0) FROM customer), 0, ''
UNION ALL SELECT 'B31', 'Loyalty', 'Customers with more than 10 purchase transactions', 6, (SELECT COUNT(*) FROM (SELECT cust_id FROM transactions WHERE qty > 0 GROUP BY 1 HAVING COUNT(*) > 10) q), (SELECT COUNT(*) FROM (SELECT cust_id FROM raw_tx WHERE qty > 0 GROUP BY 1 HAVING COUNT(*) > 10) q), 0, ''
UNION ALL SELECT 'B32', 'Spend', 'Average male purchase value, rupees (sale rows)', 2604, (SELECT AVG(total_amt) FROM v_sales WHERE gender = 'M' AND qty > 0), (SELECT AVG(total_amt) FROM v_sales_raw WHERE gender = 'M' AND qty > 0), 0.5, ''
UNION ALL SELECT 'B33', 'Spend', 'Average female purchase value, rupees (sale rows)', 2613, (SELECT AVG(total_amt) FROM v_sales WHERE gender = 'F' AND qty > 0), (SELECT AVG(total_amt) FROM v_sales_raw WHERE gender = 'F' AND qty > 0), 0.5, ''
UNION ALL SELECT 'B34', 'Recommendation', 'e-Shop revenue as a share of the three other channels combined (guide: "as much as")', 1.0,
       (SELECT SUM(total_amt) FILTER (WHERE store_type = 'e-Shop') / SUM(total_amt) FILTER (WHERE store_type <> 'e-Shop') FROM transactions),
       (SELECT SUM(total_amt) FILTER (WHERE store_type = 'e-Shop') / SUM(total_amt) FILTER (WHERE store_type <> 'e-Shop') FROM raw_tx), 0.05,
       'The guide recommendation overstates it: e-Shop is about 2x each channel but only about 69 percent of the three together'
UNION ALL SELECT 'B35', 'Recommendation', 'Value of 1 percentage point of return rate, million rupees (guide: about 0.5)', 0.5, (SELECT SUM(total_amt) FILTER (WHERE qty > 0) * 0.01 / 1e6 FROM transactions), (SELECT SUM(total_amt) FILTER (WHERE qty > 0) * 0.01 / 1e6 FROM raw_tx), 0.05, '1 percent of gross sales'
)
SELECT id, area, check_name, guide_value,
       ROUND(live_clean::NUMERIC, 3) AS live_clean, ROUND(live_raw::NUMERIC, 3) AS live_raw,
       CASE WHEN ABS(live_clean - guide_value) <= tol + 1e-9 THEN 'MATCH'
            WHEN live_raw IS NOT NULL AND ABS(live_raw - guide_value) <= tol + 1e-9 THEN 'DIFFERS (guide used the raw file)'
            ELSE 'DIFFERS' END AS status,
       note
FROM t;

\echo
\echo === Summary ===
SELECT status, COUNT(*) AS checks FROM v_test_results GROUP BY status ORDER BY status;
\echo === Checks that do not match ===
SELECT id, check_name, guide_value, live_clean, live_raw, status FROM v_test_results WHERE status <> 'MATCH' ORDER BY id;
