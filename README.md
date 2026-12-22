# Retail Store SQL: sales, returns and customers

![Overview of the retail analysis](images/1_overview.png)

PostgreSQL analysis of a multi-channel retailer (Flagship stores, MBR outlets, TeleShop and e-Shop): **23,040 transactions** (Jan 2011 to Feb 2014), **5,647 customers** and 23 product subcategories. Three CSV files are loaded, cleaned in SQL and turned into 26 live queries, 58 tests of the project guide's own numbers and an independent pandas cross-check.

## Gallery

| | |
|---|---|
| ![Trend and channels](images/2_trend_channels.png) | ![Returns and RFM](images/3_returns_rfm.png) |
| Month-on-month growth and the channel x category heat map | Return rate by category and the RFM segments |
| ![Customers and cohorts](images/4_customers_cohort.png) | ![Guide checks](images/5_guide_checks.png) |
| Cities, age bands and cohort retention | The 58 guide check values against the live data |

## Key findings

All numbers come from the SQL views in `04_analysis.sql` (rupees, tax included; net = sales + returns).

1. **Revenue:** gross sales **₹54.45 M**, returns **₹5.84 M (10.7% of gross)**, net **₹48.61 M**.
2. **No growth:** net revenue was ₹14.74 M (2011), ₹15.92 M (2012) and ₹15.71 M (2013, down 1.3%). Monthly revenue sits at about ₹1.3 M from mid 2011 on. 2014 has only January (₹1.50 M) and February (₹0.74 M).
3. **e-Shop is the biggest channel:** ₹19.84 M, 41% of net revenue and about twice each other channel (Flagship ₹9.72 M, MBR ₹9.67 M, TeleShop ₹9.37 M). It is 69% of the three physical channels together, not "as much as" them.
4. **Books lead** (₹12.83 M), then Electronics (₹10.73 M) and Home and kitchen (₹8.44 M). Bags are last (₹4.13 M). Top subcategories: Electronics-Mobiles ₹2.25 M, Books-Fiction ₹2.23 M, Books-Children ₹2.21 M.
5. **Returns are 9.4% to 11.9% of sales value in every category.** Bags (11.9%) and Clothing (11.6%) are highest, Electronics (9.4%) lowest. Footwear (10.7%) is mid-table. One percentage point of return rate is worth about ₹0.54 M.
6. **Every channel sells the same mix:** chi-square 8.68 on 15 degrees of freedom, p = 0.894. Men and women spend the same per purchase (₹2,604 vs ₹2,613, Welch t = -0.32, p = 0.749).
7. **Low loyalty:** only 6 customers made more than 10 purchases, and about 10% of a monthly cohort buys again in any later month.
8. **RFM:** Champions are 22% of customers but 34% of net revenue. "At-risk" customers (17% of customers, 20% of revenue) last bought on average 440 days before the end of the data. "Lost" customers are 23% of customers and 12% of revenue.
9. **The 25-35 age group is 48% of customers and 48% of revenue** (completed years on 28 Feb 2014): the core of the base, but not a higher spender than the other bands. In the last 30 days they brought in ₹385,940.
10. **Books had the highest return value in the last 3 months** (₹134,409, 48 return rows).

## Where the project guide is wrong or imprecise

The guide's numbers were compared one by one with the live data (`03_tests.sql`): **45 of 58 match**, **9 match only when the 13 duplicate rows are left in**, **4 are wrong**:

| Guide claim | Live result |
|---|---|
| 2,175 `transaction_id`s appear twice (sale + return) | 2,175 is the number of return rows that have a sale in the raw file. 1,953 ids appear twice, 104 appear three or more times (up to 4), so ids are not simply sale + return pairs |
| Median age 33 | 32 in completed years; 33 only as exact fractional age |
| Recommendation 1: e-Shop "does as much business as the three physical channels together" | It does 69% of what they do together |
| Recommendation 2: reduce returns "starting with Bags and Footwear" | Bags and Clothing have the highest return rates; Footwear is mid-table |
| Returns -₹5.9 M (10.8%), e-Shop 9,311 transactions, Bags 11.7% / Electronics 9.2% return rate, 23,053 joined rows, 57,166 one-column join rows, 2,177 return rows | These are the raw file's figures. After removing the 13 duplicate rows they are -₹5.84 M (10.7%), 9,304, 11.6% / 9.1%, 23,040, 57,132 and 2,164 |

Everything else the guide states (row counts, date formats 13,929 / 9,124, 2 orphan returns, tax and amount rules with 0 violations, 2 blank genders and cities, yearly, channel, category and subcategory revenue, 6 loyal customers, spend per purchase, the p-values 0.90 and 0.75) reproduces.

## Deliverables

| Deliverable (the guide's section 8) | File |
|---|---|
| Schema and load | [01_schema.sql](01_schema.sql) |
| Cleaning (types, dates, duplicates, keys, reporting view) | [02_clean.sql](02_clean.sql) |
| Tests: every guide check value against the live data (view `v_test_results`) | [03_tests.sql](03_tests.sql), output in [results/03_tests_output.txt](results/03_tests_output.txt) |
| Analysis: 16 numbered questions and the advanced SQL (views `q01` to `q26`) | [04_analysis.sql](04_analysis.sql), output in [results/04_analysis_output.txt](results/04_analysis_output.txt) |
| README with results and insights | this file |
| Every query result as CSV | [results/](results) |
| pandas check, chart code, exporter | [checks/](checks) |
| Original guide, data profile, licence, data | [PROJECT_GUIDE.md](PROJECT_GUIDE.md), [DATA_PROFILE.md](DATA_PROFILE.md), [LICENSE](LICENSE), [data/](data) |

### Answers to the guide's numbered questions

| # | Question | Result |
|---|---|---|
| 1 | Rows; return transactions | 5,647 customers, 23,040 transactions, 23 product rows; 2,164 return rows |
| 2 | Time range | 25 Jan 2011 to 28 Feb 2014: 1,130 days, 37 full months, 3.09 years |
| 3 | DIY belongs to | Books (subcategory code 6) |
| 4 | Most used channel | e-Shop (8,429 sale transactions, next MBR 4,210) |
| 5 | Gender; city | 2,892 M, 2,753 F, 2 unknown; city 3 has the most (595) |
| 6 | Books subcategories; max quantity | Comics, DIY, Fiction, Non-Fiction, Children, Academic; maximum quantity 5 |
| 7 | Net revenue Electronics + Books | ₹23,563,298.46 |
| 8 | Customers with more than 10 purchases | 6 (each has 11) |
| 9 | Flagship Electronics + Clothing | ₹3,409,559.27 (Electronics 2,215,136.04, Clothing 1,194,423.23) |
| 10 | Male customers, Electronics | ₹5,711,351.62; Mobiles is the largest subcategory (₹1,197,531.60) |
| 11 | Share of sales and returns, top 5 subcategories | Mobiles 4.61% / 4.36%, Fiction 4.58% / 4.46%, Children 4.54% / 4.50%, Footwear-Kids 4.46% / 4.86%, Tools 4.40% / 4.16% |
| 12 | Net revenue, age 25-35, last 30 days | ₹385,940.04 (197 rows, 177 customers) |
| 13 | Highest return value, last 3 months | Books, ₹134,408.89 |
| 14 | Store type with the highest value and quantity | e-Shop on both (₹22.19 M, 25,435 units) |
| 15 | Categories above the overall average (₹2,608.44 per sale row) | Clothing, Electronics, Books, Bags |
| 16 | Top 5 categories by quantity | Books, Home and kitchen, Electronics, Footwear and Clothing, with subcategory average and total revenue in `q16_top5_categories_subcat_revenue` |
| 17-21 | Rank per city, LAG growth, RFM, return rate, cohorts | `q17` to `q21` |

## Pipeline

```mermaid
flowchart LR
  A[3 CSV files in data/] -->|01_schema.sql: text staging| B[(PostgreSQL staging tables)]
  B -->|02_clean.sql: dates, dedup, keys| C[(customer, transactions, prod_cat_info, v_sales)]
  C -->|03_tests.sql| D[v_test_results: 58 guide checks]
  C -->|04_analysis.sql| E[views q01 to q26]
  D --> F[results/*.csv]
  E --> F
  A -->|checks/pandas_vs_sql.py| G[pandas recomputation]
  F --> G
  F -->|checks/make_charts.py| H[images/*.png]
```

## Checks

- **Guide checks (SQL):** 45 of 58 MATCH, 9 match the raw file only, 4 differ (listed above, with the picture in the gallery).
- **pandas against SQL:** `checks/pandas_vs_sql.py` recomputes the numbers from the CSV files alone (row counts, duplicates, integrity rules, revenue by year, channel, category and subcategory, return rates, all 38 monthly figures and growth rates, customer counts, ages, the time-window, ranking and average results of Q12, Q13, Q15 and Q17, the RFM segments with a hand-written NTILE, every cohort cell, chi-square and Welch). **206 of 206 comparisons are equal** (money to the cent; largest gap 0.048 on figures that are rounded to whole rupees). Output: [results/pandas_vs_sql_summary.txt](results/pandas_vs_sql_summary.txt), details in [checks/results/](checks/results).
- **Statistical tests:** chi-square 8.676 (15 df) gives p = 0.894 (guide 0.90); Welch t = -0.320 (20,807.5 df) gives p = 0.749 (guide 0.75). The statistics are computed in SQL (`q25`, `q26`); the p-values come from scipy.
- **Data fingerprint:** the three CSV files are byte-identical to the copies in the guide repository (SHA-256 compared).

## Choices where the guide leaves room

- "Revenue" is `total_amt` (tax included). Returns are the negative-quantity rows, so net revenue is simply the sum.
- "Last 30 days" is `tran_date > MAX(tran_date) - 30`; "last 3 months" is `tran_date > MAX(tran_date) - 3 months`; age is in completed years on 28 Feb 2014.
- Subcategory names such as Mens, Women and Kids repeat across categories, so subcategory means the category + subcategory pair.
- RFM: recency in days since the last purchase, frequency = purchase transactions, monetary = net spend; scores are `NTILE(5)` with ties broken by customer id. Segments: Champions (R>=4, F>=4), Loyal (F>=4, R>=3), At-risk (F>=3, R<=2), Lost (R<=2, F<=2), the rest "Potential". These cut-offs are my choice, not the guide's.
- 141 of the 5,647 customers never bought anything, so RFM covers 5,506 customers.

## How to open it

```bash
createdb retail            # PostgreSQL 16, empty database
./run_all.sh               # loads data/, builds tables and views, runs the tests, exports CSVs, checks, charts
psql -d retail -c "select * from v_test_results where status <> 'MATCH'"
psql -d retail -c "select * from q19_rfm_segments"
```

It also runs in a GitHub Codespace (install `postgresql`, start it, create the database). Python 3 with pandas, scipy and matplotlib is only needed for the checks and the charts.

Tested end to end: on 22 December 2026 `run_all.sh` was run in one go on a fresh PostgreSQL 16 database in a GitHub Codespace. It finished without errors in about 35 seconds, with 206 of 206 pandas-vs-SQL comparisons equal and every chart and result file rebuilt.

## Data

Retail Shop Case Study (three tables: customers, transactions, product categories), originally published on Kaggle by amark720. The files are the public copy named in the guide; they are redistributed here for teaching and all rights stay with the original owners. See [LICENSE](LICENSE) and [DATA_PROFILE.md](DATA_PROFILE.md).
