-- 01_schema.sql  |  Project 06 Retail Store SQL (PostgreSQL 16)
-- Creates the three staging tables (every column is TEXT so that nothing can fail on load)
-- and loads the three CSV files. Run from the repository root:
--   psql -d retail -f 01_schema.sql
DROP TABLE IF EXISTS transactions_stg, customer_stg, prod_cat_info_stg CASCADE;

CREATE TABLE customer_stg (
  customer_id TEXT, dob TEXT, gender TEXT, city_code TEXT
);
CREATE TABLE transactions_stg (
  transaction_id TEXT, cust_id TEXT, tran_date TEXT, prod_subcat_code TEXT, prod_cat_code TEXT,
  qty TEXT, rate TEXT, tax TEXT, total_amt TEXT, store_type TEXT
);
CREATE TABLE prod_cat_info_stg (
  prod_cat_code TEXT, prod_cat TEXT, prod_sub_cat_code TEXT, prod_subcat TEXT
);

\copy customer_stg      FROM 'data/Customer.csv'      CSV HEADER
\copy transactions_stg  FROM 'data/Transactions.csv'  CSV HEADER
\copy prod_cat_info_stg FROM 'data/prod_cat_info.csv' CSV HEADER

SELECT 'customer_stg' AS table_name, COUNT(*) AS raw_rows FROM customer_stg
UNION ALL SELECT 'transactions_stg', COUNT(*) FROM transactions_stg
UNION ALL SELECT 'prod_cat_info_stg', COUNT(*) FROM prod_cat_info_stg;
