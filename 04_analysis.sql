-- 04_analysis.sql  |  Project 06 Retail Store SQL (PostgreSQL 16)
-- The guide's 16 numbered questions plus the advanced SQL items. Every question is a view (q01 ... q26),
-- so every number is a live query; the last section prints them all.
--   psql -d retail -f 04_analysis.sql
-- Conventions: "revenue" = total_amt (tax included). Sales are qty > 0, returns qty < 0, net = sales + returns.
-- "Today" for the time-window questions is MAX(tran_date) = 28 Feb 2014.
-- Needs 02_clean.sql (tables + v_sales) first.

CREATE OR REPLACE VIEW v_asof AS SELECT MAX(tran_date) AS as_of FROM transactions;

-- ============================ DATA-PREP QUESTIONS ============================
-- Q1  Rows in each table, and the number of return transactions
CREATE OR REPLACE VIEW q01_row_counts AS
SELECT 'customer' AS item, COUNT(*) AS n FROM customer
UNION ALL SELECT 'transactions (after dedup)', COUNT(*) FROM transactions
UNION ALL SELECT 'prod_cat_info', COUNT(*) FROM prod_cat_info
UNION ALL SELECT 'return transactions (qty < 0)', COUNT(*) FROM transactions WHERE qty < 0;

-- Q2  Time range in days, months and years
CREATE OR REPLACE VIEW q02_time_range AS
SELECT MIN(tran_date) AS first_date, MAX(tran_date) AS last_date,
       MAX(tran_date) - MIN(tran_date) AS span_days,
       EXTRACT(year FROM AGE(MAX(tran_date), MIN(tran_date))) * 12 + EXTRACT(month FROM AGE(MAX(tran_date), MIN(tran_date))) AS span_full_months,
       ROUND((MAX(tran_date) - MIN(tran_date)) / 365.25, 2) AS span_years
FROM transactions;

-- Q3  Which category does "DIY" belong to?
CREATE OR REPLACE VIEW q03_diy_category AS
SELECT prod_cat, prod_cat_code, prod_subcat, prod_sub_cat_code FROM prod_cat_info WHERE prod_subcat = 'DIY';

-- ============================ BUSINESS QUESTIONS ============================
-- Q4  Most used channel (Store_type): by number of sale transactions
CREATE OR REPLACE VIEW q04_channel_usage AS
SELECT store_type, COUNT(*) FILTER (WHERE qty > 0) AS sale_transactions, COUNT(*) AS all_rows,
       RANK() OVER (ORDER BY COUNT(*) FILTER (WHERE qty > 0) DESC) AS rank_by_sales
FROM transactions GROUP BY store_type ORDER BY sale_transactions DESC;

-- Q5  Male vs female customer count, and the city with the most customers
CREATE OR REPLACE VIEW q05a_gender_count AS
SELECT COALESCE(gender, 'Unknown') AS gender, COUNT(*) AS customers FROM customer GROUP BY 1 ORDER BY 2 DESC;
CREATE OR REPLACE VIEW q05b_city_count AS
SELECT COALESCE(city_code::TEXT, 'Unknown') AS city_code, COUNT(*) AS customers,
       RANK() OVER (ORDER BY COUNT(*) DESC) AS rnk
FROM customer GROUP BY city_code ORDER BY customers DESC, city_code;

-- Q6  Subcategories under Books; maximum quantity ever ordered
CREATE OR REPLACE VIEW q06a_books_subcategories AS
SELECT prod_subcat, prod_sub_cat_code FROM prod_cat_info WHERE prod_cat = 'Books' ORDER BY prod_sub_cat_code;
CREATE OR REPLACE VIEW q06b_max_quantity AS
SELECT MAX(qty) AS max_qty_in_one_row, MIN(qty) AS most_negative_qty_return FROM transactions;

-- Q7  Net revenue from Electronics + Books
CREATE OR REPLACE VIEW q07_electronics_books_net AS
SELECT COALESCE(prod_cat, 'Electronics + Books') AS prod_cat, ROUND(SUM(total_amt), 2) AS net_revenue
FROM v_sales WHERE prod_cat IN ('Electronics', 'Books') GROUP BY ROLLUP (prod_cat) ORDER BY 1;

-- Q8  Customers with more than 10 (non-return) transactions
CREATE OR REPLACE VIEW q08_customers_over_10 AS
SELECT cust_id, COUNT(*) AS purchase_transactions, ROUND(SUM(total_amt), 2) AS net_spend
FROM transactions WHERE qty > 0 GROUP BY cust_id HAVING COUNT(*) > 10 ORDER BY purchase_transactions DESC, cust_id;

-- Q9  Electronics + Clothing revenue at Flagship stores
CREATE OR REPLACE VIEW q09_flagship_electronics_clothing AS
SELECT COALESCE(prod_cat, 'Electronics + Clothing') AS prod_cat, ROUND(SUM(total_amt), 2) AS net_revenue
FROM v_sales WHERE store_type = 'Flagship store' AND prod_cat IN ('Electronics', 'Clothing')
GROUP BY ROLLUP (prod_cat) ORDER BY 1;

-- Q10  Revenue from male customers in Electronics, by subcategory
CREATE OR REPLACE VIEW q10_male_electronics_by_subcat AS
SELECT COALESCE(prod_subcat, 'Total') AS prod_subcat, ROUND(SUM(total_amt), 2) AS net_revenue
FROM v_sales WHERE gender = 'M' AND prod_cat = 'Electronics' GROUP BY ROLLUP (prod_subcat) ORDER BY net_revenue DESC;

-- Q11  % of sales and % of returns by subcategory, top 5 by sales
--      (subcategory = the category + subcategory pair, because names like Mens, Women, Kids repeat across categories)
CREATE OR REPLACE VIEW q11_subcat_sales_returns_share AS
WITH s AS (
  SELECT prod_cat, prod_subcat,
         SUM(total_amt) FILTER (WHERE qty > 0)  AS sales_value,
         -SUM(total_amt) FILTER (WHERE qty < 0) AS return_value
  FROM v_sales GROUP BY prod_cat, prod_subcat)
SELECT prod_cat, prod_subcat, ROUND(sales_value, 2) AS sales_value, ROUND(return_value, 2) AS return_value,
       ROUND(100 * sales_value  / SUM(sales_value)  OVER (), 2) AS pct_of_all_sales,
       ROUND(100 * return_value / SUM(return_value) OVER (), 2) AS pct_of_all_returns
FROM s ORDER BY sales_value DESC LIMIT 5;

-- Q12  Net revenue from customers aged 25-35 in the last 30 days of data (age as at the last date, completed years)
CREATE OR REPLACE VIEW q12_age_25_35_last_30_days AS
SELECT ROUND(SUM(v.total_amt), 2) AS net_revenue, COUNT(*) AS rows, COUNT(DISTINCT v.cust_id) AS customers,
       MIN(v.tran_date) AS window_from, MAX(v.tran_date) AS window_to
FROM v_sales v, v_asof a
WHERE v.tran_date > a.as_of - 30 AND EXTRACT(year FROM AGE(a.as_of, v.dob)) BETWEEN 25 AND 35;

-- Q13  Category with the highest return value in the last 3 months of data
CREATE OR REPLACE VIEW q13_top_return_category_last_3_months AS
SELECT v.prod_cat, ROUND(-SUM(v.total_amt), 2) AS return_value, COUNT(*) AS return_rows,
       RANK() OVER (ORDER BY SUM(v.total_amt)) AS rnk
FROM v_sales v, v_asof a
WHERE v.qty < 0 AND v.tran_date > a.as_of - INTERVAL '3 months'
GROUP BY v.prod_cat ORDER BY return_value DESC;

-- Q14  Store type with the highest sales value and the highest quantity
CREATE OR REPLACE VIEW q14_store_sales_value_qty AS
SELECT store_type, ROUND(SUM(total_amt) FILTER (WHERE qty > 0), 2) AS sales_value, SUM(qty) FILTER (WHERE qty > 0) AS sales_qty,
       RANK() OVER (ORDER BY SUM(total_amt) FILTER (WHERE qty > 0) DESC) AS rank_value,
       RANK() OVER (ORDER BY SUM(qty) FILTER (WHERE qty > 0) DESC)       AS rank_qty
FROM transactions GROUP BY store_type ORDER BY sales_value DESC;

-- Q15  Categories whose average revenue per sale row is above the overall average
CREATE OR REPLACE VIEW q15_categories_above_average AS
WITH c AS (SELECT prod_cat, AVG(total_amt) AS avg_rev FROM v_sales WHERE qty > 0 GROUP BY prod_cat),
     o AS (SELECT AVG(total_amt) AS overall FROM v_sales WHERE qty > 0)
SELECT c.prod_cat, ROUND(c.avg_rev, 2) AS avg_revenue_per_sale, ROUND(o.overall, 2) AS overall_avg,
       (c.avg_rev > o.overall) AS above_average
FROM c, o ORDER BY c.avg_rev DESC;

-- Q16  Average and total revenue by subcategory for the top 5 categories by quantity (net quantity)
CREATE OR REPLACE VIEW q16_top5_categories_subcat_revenue AS
WITH top5 AS (SELECT prod_cat FROM v_sales GROUP BY prod_cat ORDER BY SUM(qty) DESC LIMIT 5)
SELECT v.prod_cat, v.prod_subcat, SUM(v.qty) AS net_qty, ROUND(AVG(v.total_amt), 2) AS avg_revenue, ROUND(SUM(v.total_amt), 2) AS total_revenue
FROM v_sales v JOIN top5 USING (prod_cat)
GROUP BY v.prod_cat, v.prod_subcat ORDER BY v.prod_cat, total_revenue DESC;

-- ============================ ADVANCED SQL ============================
-- Q17  Top 3 customers per city by net spend: RANK() OVER (PARTITION BY city ORDER BY net_spend DESC)
CREATE OR REPLACE VIEW q17_top_customers_per_city AS
WITH spend AS (SELECT city, cust_id, ROUND(SUM(total_amt), 2) AS net_spend FROM v_sales GROUP BY city, cust_id),
     r AS (SELECT *, RANK() OVER (PARTITION BY city ORDER BY net_spend DESC) AS rnk FROM spend)
SELECT city, rnk, cust_id, net_spend FROM r WHERE rnk <= 3 ORDER BY city::TEXT, rnk, cust_id;

-- Q18  Month-on-month net revenue growth with LAG()
CREATE OR REPLACE VIEW q18_monthly_revenue_growth AS
WITH m AS (SELECT DATE_TRUNC('month', tran_date)::DATE AS month, SUM(total_amt) AS net_revenue FROM transactions GROUP BY 1)
SELECT month, ROUND(net_revenue, 2) AS net_revenue, ROUND(LAG(net_revenue) OVER (ORDER BY month), 2) AS previous_month,
       ROUND(100 * (net_revenue / LAG(net_revenue) OVER (ORDER BY month) - 1), 2) AS mom_growth_pct
FROM m ORDER BY month;

-- Q19  RFM: NTILE(5) on recency, frequency and monetary, then segments
--      recency = days since the customer's last purchase (as at 28 Feb 2014), frequency = purchase transactions,
--      monetary = net spend. Ties are broken by customer id so the scores are repeatable.
CREATE OR REPLACE VIEW q19_rfm_customers AS
WITH c AS (
  SELECT t.cust_id, (SELECT as_of FROM v_asof) - MAX(t.tran_date) FILTER (WHERE t.qty > 0) AS recency_days,
         COUNT(*) FILTER (WHERE t.qty > 0) AS frequency, SUM(t.total_amt) AS monetary
  FROM transactions t GROUP BY t.cust_id HAVING COUNT(*) FILTER (WHERE t.qty > 0) > 0),
s AS (
  SELECT *, NTILE(5) OVER (ORDER BY recency_days DESC, cust_id) AS r_score,
            NTILE(5) OVER (ORDER BY frequency, cust_id)         AS f_score,
            NTILE(5) OVER (ORDER BY monetary, cust_id)          AS m_score
  FROM c)
SELECT *, CASE WHEN r_score >= 4 AND f_score >= 4 THEN 'Champions'
               WHEN f_score >= 4 AND r_score >= 3 THEN 'Loyal'
               WHEN f_score >= 3 AND r_score <= 2 THEN 'At-risk'
               WHEN r_score <= 2 AND f_score <= 2 THEN 'Lost'
               ELSE 'Potential' END AS segment
FROM s;
CREATE OR REPLACE VIEW q19_rfm_segments AS
SELECT segment, COUNT(*) AS customers, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_customers,
       ROUND(AVG(recency_days), 0) AS avg_recency_days, ROUND(AVG(frequency), 2) AS avg_frequency,
       ROUND(AVG(monetary), 0) AS avg_net_spend, ROUND(SUM(monetary), 0) AS total_net_spend,
       ROUND(100.0 * SUM(monetary) / SUM(SUM(monetary)) OVER (), 1) AS pct_of_revenue
FROM q19_rfm_customers GROUP BY segment ORDER BY total_net_spend DESC;

-- Q20  Return rate by category: the guide's formula (return rows / sale rows) and the value-based rate
CREATE OR REPLACE VIEW q20_return_rate_by_category AS
SELECT prod_cat,
       ROUND(100.0 * SUM(CASE WHEN qty < 0 THEN 1 END)::NUMERIC / SUM(CASE WHEN qty > 0 THEN 1 END), 2) AS return_rate_rows_pct,
       ROUND(-100.0 * SUM(total_amt) FILTER (WHERE qty < 0) / SUM(total_amt) FILTER (WHERE qty > 0), 2) AS return_rate_value_pct,
       ROUND(SUM(total_amt) FILTER (WHERE qty > 0), 0) AS gross_sales, ROUND(-SUM(total_amt) FILTER (WHERE qty < 0), 0) AS returns_value
FROM v_sales GROUP BY prod_cat ORDER BY return_rate_rows_pct DESC;

-- Q21  Cohort: first-purchase month x months since (customers active in that month)
CREATE OR REPLACE VIEW q21_cohort_retention AS
WITH f AS (SELECT cust_id, DATE_TRUNC('month', MIN(tran_date))::DATE AS cohort FROM transactions WHERE qty > 0 GROUP BY cust_id),
     a AS (SELECT DISTINCT cust_id, DATE_TRUNC('month', tran_date)::DATE AS m FROM transactions WHERE qty > 0),
     g AS (SELECT f.cohort,
                  (EXTRACT(year FROM AGE(a.m, f.cohort)) * 12 + EXTRACT(month FROM AGE(a.m, f.cohort)))::INT AS months_since,
                  COUNT(*) AS active_customers
           FROM f JOIN a USING (cust_id) GROUP BY 1, 2)
SELECT g.cohort, g.months_since, g.active_customers, s.active_customers AS cohort_size,
       ROUND(100.0 * g.active_customers / s.active_customers, 1) AS retention_pct
FROM g JOIN g s ON s.cohort = g.cohort AND s.months_since = 0 ORDER BY g.cohort, g.months_since;

-- Q22  Revenue by year and quarter
CREATE OR REPLACE VIEW q22_yearly_revenue AS
SELECT EXTRACT(year FROM tran_date)::INT AS year, ROUND(SUM(total_amt) FILTER (WHERE qty > 0), 0) AS gross_sales,
       ROUND(-SUM(total_amt) FILTER (WHERE qty < 0), 0) AS returns_value, ROUND(SUM(total_amt), 0) AS net_revenue,
       COUNT(DISTINCT DATE_TRUNC('month', tran_date)) AS months_in_data
FROM transactions GROUP BY 1 ORDER BY 1;

-- Q23  Revenue by channel and category (net)
CREATE OR REPLACE VIEW q23_channel_category_net AS
SELECT store_type, prod_cat, COUNT(*) AS rows, ROUND(SUM(total_amt), 0) AS net_revenue FROM v_sales GROUP BY 1, 2 ORDER BY 1, 2;

-- Q24  Age bands of customers and of revenue (age in completed years on 28 Feb 2014)
CREATE OR REPLACE VIEW q24_age_bands AS
WITH c AS (SELECT customer_id, EXTRACT(year FROM AGE((SELECT as_of FROM v_asof), dob))::INT AS age FROM customer),
     b AS (SELECT customer_id, CASE WHEN age < 25 THEN '21-24' WHEN age <= 35 THEN '25-35' ELSE '36-44' END AS age_band FROM c),
     r AS (SELECT cust_id, SUM(total_amt) AS net FROM transactions GROUP BY 1)
SELECT b.age_band, COUNT(*) AS customers, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_customers,
       ROUND(COALESCE(SUM(r.net), 0), 0) AS net_revenue, ROUND(100.0 * SUM(r.net) / SUM(SUM(r.net)) OVER (), 1) AS pct_revenue
FROM b LEFT JOIN r ON r.cust_id = b.customer_id GROUP BY b.age_band ORDER BY b.age_band;

-- ============================ STATISTICAL TEST INPUTS (guide section 5B) ============================
-- Q25  Chi-square statistic for Store x Category independence (all rows) - the p-value is computed in checks/
CREATE OR REPLACE VIEW q25_chi_square_store_category AS
WITH o AS (SELECT store_type, prod_cat, COUNT(*)::NUMERIC AS obs FROM v_sales GROUP BY 1, 2),
     e AS (SELECT store_type, prod_cat, obs,
                  SUM(obs) OVER (PARTITION BY store_type) * SUM(obs) OVER (PARTITION BY prod_cat) / SUM(obs) OVER () AS exp FROM o)
SELECT ROUND(SUM((obs - exp) ^ 2 / exp), 4) AS chi_square,
       (COUNT(DISTINCT store_type) - 1) * (COUNT(DISTINCT prod_cat) - 1) AS degrees_of_freedom, SUM(obs)::INT AS rows_used
FROM e;
-- Q26  Welch t statistic, male vs female purchase value (sale rows)
CREATE OR REPLACE VIEW q26_welch_gender AS
WITH g AS (SELECT gender, COUNT(*)::NUMERIC AS n, AVG(total_amt) AS mean, VAR_SAMP(total_amt) AS var
           FROM v_sales WHERE qty > 0 AND gender IN ('M', 'F') GROUP BY gender),
     m AS (SELECT MAX(n) FILTER (WHERE gender = 'M') AS n1, MAX(mean) FILTER (WHERE gender = 'M') AS m1, MAX(var) FILTER (WHERE gender = 'M') AS v1,
                  MAX(n) FILTER (WHERE gender = 'F') AS n2, MAX(mean) FILTER (WHERE gender = 'F') AS m2, MAX(var) FILTER (WHERE gender = 'F') AS v2 FROM g)
SELECT ROUND(m1, 2) AS male_mean, ROUND(m2, 2) AS female_mean, n1::INT AS male_rows, n2::INT AS female_rows,
       ROUND((m1 - m2) / SQRT(v1 / n1 + v2 / n2), 4) AS welch_t,
       ROUND(((v1 / n1 + v2 / n2) ^ 2) / ((v1 / n1) ^ 2 / (n1 - 1) + (v2 / n2) ^ 2 / (n2 - 1)), 1) AS welch_df
FROM m;

-- ============================ PRINT EVERYTHING ============================
\pset border 1
\echo Q1 row counts
SELECT * FROM q01_row_counts;
\echo Q2 time range
SELECT * FROM q02_time_range;
\echo Q3 DIY
SELECT * FROM q03_diy_category;
\echo Q4 channels
SELECT * FROM q04_channel_usage;
\echo Q5a gender
SELECT * FROM q05a_gender_count;
\echo Q5b city
SELECT * FROM q05b_city_count;
\echo Q6a Books subcategories
SELECT * FROM q06a_books_subcategories;
\echo Q6b max quantity
SELECT * FROM q06b_max_quantity;
\echo Q7 Electronics + Books
SELECT * FROM q07_electronics_books_net;
\echo Q8 customers with more than 10 purchases
SELECT * FROM q08_customers_over_10;
\echo Q9 Flagship Electronics + Clothing
SELECT * FROM q09_flagship_electronics_clothing;
\echo Q10 male Electronics by subcategory
SELECT * FROM q10_male_electronics_by_subcat;
\echo Q11 top 5 subcategories, share of sales and returns
SELECT * FROM q11_subcat_sales_returns_share;
\echo Q12 age 25-35, last 30 days
SELECT * FROM q12_age_25_35_last_30_days;
\echo Q13 category with highest return value, last 3 months
SELECT * FROM q13_top_return_category_last_3_months;
\echo Q14 store type by sales value and quantity
SELECT * FROM q14_store_sales_value_qty;
\echo Q15 categories above the overall average
SELECT * FROM q15_categories_above_average;
\echo Q16 top 5 categories by quantity, subcategory revenue
SELECT * FROM q16_top5_categories_subcat_revenue;
\echo Q17 top 3 customers per city
SELECT * FROM q17_top_customers_per_city;
\echo Q18 month on month growth
SELECT * FROM q18_monthly_revenue_growth;
\echo Q19 RFM segments
SELECT * FROM q19_rfm_segments;
\echo Q20 return rate by category
SELECT * FROM q20_return_rate_by_category;
\echo Q21 cohort retention (first 4 cohorts, months 0-3)
SELECT * FROM q21_cohort_retention WHERE months_since <= 3 AND cohort < '2011-05-01';
\echo Q22 yearly revenue
SELECT * FROM q22_yearly_revenue;
\echo Q24 age bands
SELECT * FROM q24_age_bands;
\echo Q25 chi-square
SELECT * FROM q25_chi_square_store_category;
\echo Q26 Welch
SELECT * FROM q26_welch_gender;
