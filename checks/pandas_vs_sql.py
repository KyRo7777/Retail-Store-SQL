"""Independent check: recompute the project's numbers with pandas straight from the three CSV files
and compare each one with the live PostgreSQL result (tables/views built by 01-04_*.sql).
Run from the repository root:  python3 checks/pandas_vs_sql.py"""
import io, subprocess
import numpy as np
import pandas as pd
from scipy import stats

def sql(q):
    out = subprocess.run(['psql', '-d', 'retail', '--csv', '-c', q], capture_output=True, text=True, check=True).stdout
    return pd.read_csv(io.StringIO(out))

def one(q):
    return sql(q).iloc[0, 0]

# ---------------------------------------------------------------- pandas side: CSV files only
raw = pd.read_csv('data/Transactions.csv')
raw.columns = [c.lower() for c in raw.columns]
raw['tran_date'] = pd.to_datetime(raw['tran_date'].str.replace('/', '-'), format='%d-%m-%Y')
tx = raw.drop_duplicates().copy()
cu = pd.read_csv('data/Customer.csv').rename(columns={'customer_Id': 'cust_id', 'DOB': 'dob', 'Gender': 'gender'})
cu['dob'] = pd.to_datetime(cu['dob'], format='%d-%m-%Y')
pc = pd.read_csv('data/prod_cat_info.csv')
asof = tx['tran_date'].max()
tx['is_return'] = tx['qty'] < 0
v = (tx.merge(pc, left_on=['prod_cat_code', 'prod_subcat_code'], right_on=['prod_cat_code', 'prod_sub_cat_code'], how='inner')
       .merge(cu, on='cust_id', how='inner'))
v['gender'] = v['gender'].fillna('Unknown')
def age_on(d, dob):
    return d.year - dob.dt.year - ((dob.dt.month > d.month) | ((dob.dt.month == d.month) & (dob.dt.day > d.day))).astype(int)
v['age'] = age_on(asof, v['dob'])
cu['age'] = age_on(asof, cu['dob'])

rows = []
def add(name, p, s, tol=0.006):
    p, s = float(p), float(s)
    rows.append(dict(check=name, pandas=p, sql=s, abs_diff=abs(p - s), ok=abs(p - s) <= tol))
def add_series(name, p, s, tol=0.006):
    p, s = p.sort_index(), s.sort_index()
    assert list(p.index) == list(s.index), (name, list(p.index), list(s.index))
    for k in p.index:
        add(f'{name} [{k}]', p[k], s[k], tol)

# row counts, duplicates, returns
add('raw rows', len(raw), one('select count(*) from transactions_stg'), 0)
add('rows after dedup', len(tx), one('select count(*) from transactions'), 0)
add('duplicates removed', len(raw) - len(tx), one('select (select count(*) from transactions_stg)-(select count(*) from transactions)'), 0)
add('return rows', int(tx.is_return.sum()), one('select count(*) from transactions where qty<0'), 0)
sale_ids = set(tx.loc[~tx.is_return, 'transaction_id'])
add('orphan returns', int((tx.is_return & ~tx.transaction_id.isin(sale_ids)).sum()),
    one('select count(*) from transactions r where qty<0 and not exists (select 1 from transactions s where s.transaction_id=r.transaction_id and s.qty>0)'), 0)
add('one-column join rows (raw)', len(raw.merge(pc, left_on='prod_subcat_code', right_on='prod_sub_cat_code')),
    one('select count(*) from raw_tx t join prod_cat_info p on p.prod_sub_cat_code=t.prod_subcat_code'), 0)
add('tax rule violations', int((abs(tx.tax - 0.105 * tx.qty * tx.rate) > 0.01).sum()), one('select count(*) from transactions where abs(tax-0.105*qty*rate)>0.01'), 0)
add('amount rule violations', int((abs(abs(tx.total_amt) - (abs(tx.qty * tx.rate) + tx.tax)) > 0.01).sum()),
    one('select count(*) from transactions where abs(abs(total_amt)-(abs(qty*rate)+tax))>0.01'), 0)
add('ids with 3+ rows', int((tx.groupby('transaction_id').size() >= 3).sum()), one('select count(*) from (select 1 from transactions group by transaction_id having count(*)>=3) q'), 0)
# money
add('gross sales', tx.loc[~tx.is_return, 'total_amt'].sum(), one('select sum(total_amt) from transactions where qty>0'))
add('returns', tx.loc[tx.is_return, 'total_amt'].sum(), one('select sum(total_amt) from transactions where qty<0'))
add('net revenue', tx.total_amt.sum(), one('select sum(total_amt) from transactions'))
s = sql("select year, net_revenue from q22_yearly_revenue").set_index('year')['net_revenue']
add_series('net by year', tx.groupby(tx.tran_date.dt.year).total_amt.sum().round(0), s, 0.51)
s = sql('select store_type, sum(total_amt) as x from transactions group by 1').set_index('store_type')['x']
add_series('net by channel', tx.groupby('store_type').total_amt.sum(), s)
s = sql('select prod_cat, sum(total_amt) as x from v_sales group by 1').set_index('prod_cat')['x']
add_series('net by category', v.groupby('prod_cat').total_amt.sum(), s)
s = sql("select prod_cat||' / '||prod_subcat as k, sum(total_amt) as x from v_sales group by 1").set_index('k')['x']
add_series('net by subcategory', v.groupby(v.prod_cat + ' / ' + v.prod_subcat).total_amt.sum(), s)
s = sql('select store_type, sales_qty from q14_store_sales_value_qty').set_index('store_type')['sales_qty']
add_series('sales qty by channel', v[v.qty > 0].groupby('store_type').qty.sum(), s, 0)
s = sql('select store_type, sale_transactions from q04_channel_usage').set_index('store_type')['sale_transactions']
add_series('sale transactions by channel', v[v.qty > 0].groupby('store_type').size(), s, 0)
# return rates
g = v.groupby('prod_cat')
rr = 100 * g.apply(lambda d: (d.qty < 0).sum() / (d.qty > 0).sum())
rv = -100 * g.apply(lambda d: d.loc[d.qty < 0, 'total_amt'].sum() / d.loc[d.qty > 0, 'total_amt'].sum())
q = sql('select * from q20_return_rate_by_category').set_index('prod_cat')
add_series('return rate rows %', rr, q['return_rate_rows_pct'])
add_series('return rate value %', rv, q['return_rate_value_pct'])
# monthly growth
mo = tx.groupby(tx.tran_date.dt.to_period('M')).total_amt.sum()
q = sql('select month, net_revenue, mom_growth_pct from q18_monthly_revenue_growth')
q['m'] = pd.to_datetime(q.month).dt.to_period('M')
add_series('monthly net revenue', mo.round(2).rename_axis('m'), q.set_index('m')['net_revenue'], 0.011)
add_series('month-on-month growth %', (100 * mo.pct_change().dropna()).round(2).rename_axis('m'), q.set_index('m')['mom_growth_pct'].dropna())
# customers
q = sql('select * from q05a_gender_count').set_index('gender')['customers']
add_series('customers by gender', cu.gender.fillna('Unknown').value_counts(), q, 0)
q = sql('select * from q05b_city_count').set_index('city_code')['customers']
add_series('customers by city', cu.city_code.fillna(-1).astype(int).astype(str).replace('-1', 'Unknown').value_counts(), q, 0)
add('age min', cu.age.min(), one("select min(extract(year from age(date '2014-02-28', dob))) from customer"), 0)
add('age max', cu.age.max(), one("select max(extract(year from age(date '2014-02-28', dob))) from customer"), 0)
add('age median (completed years)', cu.age.median(), one("select percentile_cont(0.5) within group (order by extract(year from age(date '2014-02-28', dob))) from customer"), 0)
add('customers with more than 10 purchases', int((tx[~tx.is_return].groupby('cust_id').size() > 10).sum()), one('select count(*) from q08_customers_over_10'), 0)
q = sql('select * from q24_age_bands').set_index('age_band')['customers']
band = pd.cut(cu.age, [0, 24, 35, 200], labels=['21-24', '25-35', '36-44']).value_counts()
add_series('customers by age band', band, q, 0)
# time-window questions
w12 = v[(v.tran_date > asof - pd.Timedelta(days=30)) & v.age.between(25, 35)]
add('Q12 net revenue, age 25-35, last 30 days', w12.total_amt.sum(), one('select net_revenue from q12_age_25_35_last_30_days'))
w13 = v[v.is_return & (v.tran_date > asof - pd.DateOffset(months=3))]
q = sql('select prod_cat, return_value from q13_top_return_category_last_3_months').set_index('prod_cat')['return_value']
add_series('Q13 return value by category, last 3 months', -w13.groupby('prod_cat').total_amt.sum(), q)
a = v[v.qty > 0]
q = sql('select prod_cat, avg_revenue_per_sale from q15_categories_above_average').set_index('prod_cat')['avg_revenue_per_sale']
add_series('Q15 average revenue per sale row', a.groupby('prod_cat').total_amt.mean(), q)
q = sql('select city, net_spend from q17_top_customers_per_city where rnk=1').groupby('city')['net_spend'].max()
add_series('Q17 best customer net spend per city', v.groupby(['city_code', 'cust_id']).total_amt.sum().groupby('city_code').max().rename(index=lambda x: str(int(x))), q.drop('Unknown'))
# RFM (NTILE(5) replicated, ties broken by customer id as in the SQL)
c = tx.groupby('cust_id').apply(lambda d: pd.Series(dict(
    recency=(asof - d.loc[~d.is_return, 'tran_date'].max()).days if (~d.is_return).any() else np.nan,
    freq=(~d.is_return).sum(), monetary=d.total_amt.sum()))).dropna(subset=['recency']).reset_index()
c = c[c.freq > 0]
def ntile(sorted_idx, n, k=5):
    size, extra = divmod(n, k)
    pos = np.empty(n, dtype=int); pos[sorted_idx] = np.arange(n)
    return np.where(pos < extra * (size + 1), pos // (size + 1) + 1, extra + (pos - extra * (size + 1)) // size + 1)
n = len(c)
c['r'] = ntile(np.lexsort((c.cust_id, -c.recency)), n)
c['f'] = ntile(np.lexsort((c.cust_id, c.freq)), n)
c['m'] = ntile(np.lexsort((c.cust_id, c.monetary)), n)
c['seg'] = np.select([(c.r >= 4) & (c.f >= 4), (c.f >= 4) & (c.r >= 3), (c.f >= 3) & (c.r <= 2), (c.r <= 2) & (c.f <= 2)],
                     ['Champions', 'Loyal', 'At-risk', 'Lost'], 'Potential')
q = sql('select segment, customers, total_net_spend from q19_rfm_segments').set_index('segment')
add_series('RFM customers per segment', c.seg.value_counts(), q['customers'], 0)
add_series('RFM net spend per segment', c.groupby('seg').monetary.sum().round(0), q['total_net_spend'], 0.51)
# cohorts
sales = tx[~tx.is_return].copy()
sales['m'] = sales.tran_date.dt.to_period('M')
first = sales.groupby('cust_id').m.min().rename('cohort')
sales = sales.join(first, on='cust_id')
sales['idx'] = (sales.m - sales.cohort).apply(lambda x: x.n)
act = sales.drop_duplicates(['cust_id', 'm']).groupby(['cohort', 'idx']).size()
q = sql('select cohort, months_since, active_customers from q21_cohort_retention')
q['cohort'] = pd.to_datetime(q.cohort).dt.to_period('M')
qs = q.set_index(['cohort', 'months_since'])['active_customers']
add('cohort cells compared', len(act), len(qs), 0)
add('cohort cells with different customer count', int((act.reindex(qs.index) != qs).sum()), 0, 0)
# statistical tests
ct = pd.crosstab(v.store_type, v.prod_cat)
chi2, p_chi, dof, _ = stats.chi2_contingency(ct)
q = sql('select * from q25_chi_square_store_category').iloc[0]
add('chi-square statistic', chi2, q.chi_square, 0.0001)
add('chi-square degrees of freedom', dof, q.degrees_of_freedom, 0)
sm = v[(v.qty > 0) & (v.gender == 'M')].total_amt; sf = v[(v.qty > 0) & (v.gender == 'F')].total_amt
t = stats.ttest_ind(sm, sf, equal_var=False)
q = sql('select * from q26_welch_gender').iloc[0]
add('Welch t', t.statistic, q.welch_t, 0.0001)
add('Welch df', t.df, q.welch_df, 0.06)
add('male mean purchase', sm.mean(), q.male_mean)
add('female mean purchase', sf.mean(), q.female_mean)

res = pd.DataFrame(rows)
res.to_csv('checks/results/pandas_vs_sql.csv', index=False)
stat = pd.DataFrame([
    dict(test='chi-square, store type x category (all rows)', statistic=chi2, dof=dof, p_value=p_chi, guide_p=0.90),
    dict(test='Welch t-test, male vs female purchase value (sale rows)', statistic=t.statistic, dof=t.df, p_value=t.pvalue, guide_p=0.75)])
stat.to_csv('checks/results/statistical_tests.csv', index=False)
pd.set_option('display.width', 200)
print(stat.to_string(index=False))
print(f'\n{int(res.ok.sum())} of {len(res)} pandas-vs-SQL comparisons equal; largest absolute difference {res.abs_diff.max():.6g}')
bad = res[~res.ok]
print("no mismatches" if bad.empty else bad.to_string(index=False))
