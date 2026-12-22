"""Builds the gallery pictures in images/ from the exported SQL results (results/*.csv).
Run from the repository root after checks/export_results.sh:  python3 checks/make_charts.py"""
import numpy as np, pandas as pd, matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter

BLUE, ORANGE, GREY, DARK, GREEN, LIGHT = '#2F6DB5', '#E8833A', '#9AA5B1', '#1F2933', '#3A9D6B', '#EEF2F6'
plt.rcParams.update({'font.family': 'DejaVu Sans', 'axes.spines.top': False, 'axes.spines.right': False,
                     'axes.edgecolor': '#B8C0C8', 'axes.titleweight': 'bold', 'axes.titlesize': 12,
                     'axes.titlelocation': 'left', 'axes.labelcolor': '#52606D', 'xtick.color': '#52606D', 'ytick.color': '#52606D'})
def read(n): return pd.read_csv(f'results/{n}.csv')
def save(fig, name):
    fig.savefig(f'images/{name}', dpi=110, facecolor='white', metadata={'Author': 'KyRo7777', 'Software': None})
    plt.close(fig)
mfmt = FuncFormatter(lambda x, _: f'{x/1e6:.0f}M')
def lab(ax, bars, fmt, pad=0.01, horizontal=False):
    for b in bars:
        if horizontal:
            ax.text(b.get_width() * (1 + pad), b.get_y() + b.get_height() / 2, fmt(b.get_width()), va='center', fontsize=9, color=DARK)
        else:
            ax.text(b.get_x() + b.get_width() / 2, b.get_height() * (1 + pad), fmt(b.get_height()), ha='center', va='bottom', fontsize=9, color=DARK)

yr, mo, ch, cat = read('q22_yearly_revenue'), read('q18_monthly_revenue_growth'), read('q23_channel_category_net'), read('q20_return_rate_by_category')
rfm, coh, age, city = read('q19_rfm_segments'), read('q21_cohort_retention'), read('q24_age_bands'), read('q05b_city_count')
rows, tests = read('q01_row_counts').set_index('item')['n'], read('v_test_results')
gross, ret = yr.gross_sales.sum(), yr.returns_value.sum()
net = gross - ret
ncust = int(read('q05a_gender_count').customers.sum())

# ------------------------------------------------------------------ 1. overview
fig = plt.figure(figsize=(16, 9.2))
fig.text(0.03, 0.955, 'Retail Store SQL: sales, returns and customers, Jan 2011 to Feb 2014', fontsize=19, fontweight='bold', color=DARK)
fig.text(0.03, 0.918, 'PostgreSQL analysis of 23,040 transactions, 5,647 customers and 23 product subcategories (amounts in rupees, tax included)', fontsize=11, color='#52606D')
tiles = [('Gross sales', f'₹{gross/1e6:.2f} M'), ('Returns', f'₹{ret/1e6:.2f} M'), ('Net revenue', f'₹{net/1e6:.2f} M'),
         ('Return rate (value)', f'{100*ret/gross:.1f}%'), ('Transactions', f"{int(rows['transactions (after dedup)']):,}"), ('Customers', f'{ncust:,}')]
for i, (k, v) in enumerate(tiles):
    ax = fig.add_axes([0.03 + i * 0.1595, 0.80, 0.150, 0.095]); ax.axis('off')
    ax.add_patch(plt.Rectangle((0, 0), 1, 1, transform=ax.transAxes, color=LIGHT))
    ax.text(0.06, 0.66, k, fontsize=10, color='#52606D', transform=ax.transAxes)
    ax.text(0.06, 0.16, v, fontsize=18, fontweight='bold', color=BLUE if i != 1 else ORANGE, transform=ax.transAxes)
a1 = fig.add_axes([0.05, 0.45, 0.26, 0.29]); a2 = fig.add_axes([0.39, 0.45, 0.26, 0.29]); a3 = fig.add_axes([0.745, 0.45, 0.23, 0.29])
a4 = fig.add_axes([0.05, 0.07, 0.60, 0.29]); a5 = fig.add_axes([0.745, 0.07, 0.23, 0.29])
b = a1.bar(yr.year.astype(str), yr.net_revenue, color=[BLUE, BLUE, BLUE, GREY]); lab(a1, b, lambda v: f'{v/1e6:.1f}M')
a1.set_ylim(0, 19e6); a1.set_title('Net revenue by year (2014 = Jan-Feb only)'); a1.yaxis.set_major_formatter(mfmt)
cn = ch.groupby('store_type').net_revenue.sum().sort_values()
b = a2.barh(cn.index, cn.values, color=[GREY, GREY, GREY, BLUE]); lab(a2, b, lambda v: f'{v/1e6:.1f}M', horizontal=True)
a2.set_title('Net revenue by channel'); a2.xaxis.set_major_formatter(mfmt); a2.set_xlim(0, cn.max() * 1.18)
cn = (cat.set_index('prod_cat').gross_sales - cat.set_index('prod_cat').returns_value).sort_values()
b = a3.barh(cn.index, cn.values, color=BLUE); lab(a3, b, lambda v: f'{v/1e6:.1f}M', horizontal=True)
a3.set_title('Net revenue by category'); a3.xaxis.set_major_formatter(mfmt); a3.set_xlim(0, cn.max() * 1.2)
m = pd.to_datetime(mo.month)
a4.plot(m, mo.net_revenue, color=BLUE, lw=2); a4.scatter(m.iloc[-1], mo.net_revenue.iloc[-1], color=ORANGE, zorder=3)
a4.annotate('Feb 2014: 0.74 M, about half a normal month', (m.iloc[-1], mo.net_revenue.iloc[-1]), xytext=(-170, 8), textcoords='offset points', fontsize=9, color=ORANGE)
a4.set_title('Monthly net revenue: flat at about 1.3 M a month since mid 2011'); a4.yaxis.set_major_formatter(FuncFormatter(lambda x, _: f'{x/1e6:.1f}M'))
a4.set_ylim(0, 1.8e6)
seg = rfm.sort_values('total_net_spend')
b = a5.barh(seg.segment, seg.pct_of_revenue, color=[GREY, GREY, GREY, BLUE, BLUE]); lab(a5, b, lambda v: f'{v:.0f}%', horizontal=True)
a5.set_title('Share of net revenue by RFM segment'); a5.set_xlim(0, seg.pct_of_revenue.max() * 1.2)
save(fig, '1_overview.png')

# ------------------------------------------------------------------ 2. trend and channels
fig, (a, b2) = plt.subplots(1, 2, figsize=(16, 6.4), gridspec_kw={'width_ratios': [1.25, 1]})
g = mo.dropna(subset=['mom_growth_pct']).iloc[1:-1]
gm = pd.to_datetime(g.month)
a.bar(gm, g.mom_growth_pct, width=22, color=np.where(g.mom_growth_pct >= 0, BLUE, ORANGE))
a.axhline(0, color='#888', lw=0.8); a.set_title('Month-on-month net revenue growth, % (Feb 2011 and Feb 2014 left out)'); a.set_ylabel('% vs previous month')
pv = ch.pivot(index='store_type', columns='prod_cat', values='net_revenue') / 1e6
im = b2.imshow(pv.values, cmap='Blues', aspect='auto')
b2.set_xticks(range(len(pv.columns)), pv.columns, rotation=30, ha='right'); b2.set_yticks(range(len(pv.index)), pv.index)
for i in range(pv.shape[0]):
    for j in range(pv.shape[1]):
        b2.text(j, i, f'{pv.values[i, j]:.1f}', ha='center', va='center', fontsize=10, color='white' if pv.values[i, j] > pv.values.max() * 0.6 else DARK)
b2.set_title('Net revenue, million rupees: channel x category'); b2.spines[:].set_visible(False)
fig.tight_layout(); save(fig, '2_trend_channels.png')

# ------------------------------------------------------------------ 3. returns and RFM
fig, (a, b2, c2) = plt.subplots(1, 3, figsize=(16, 6), gridspec_kw={'width_ratios': [1.2, 1, 1]})
cc = cat.sort_values('return_rate_rows_pct'); y = np.arange(len(cc))
a.barh(y - 0.2, cc.return_rate_rows_pct, 0.4, color=BLUE, label='return rows / sale rows (guide formula)')
a.barh(y + 0.2, cc.return_rate_value_pct, 0.4, color=ORANGE, label='returned value / sales value')
a.set_yticks(y, cc.prod_cat); a.set_xlim(0, 14); a.set_title('Return rate by category, %'); a.legend(loc='upper center', bbox_to_anchor=(0.5, -0.08), fontsize=8, frameon=False)
for i, (r1, r2) in enumerate(zip(cc.return_rate_rows_pct, cc.return_rate_value_pct)):
    a.text(r1 + 0.1, i - 0.2, f'{r1:.1f}', va='center', fontsize=8); a.text(r2 + 0.1, i + 0.2, f'{r2:.1f}', va='center', fontsize=8)
s2 = rfm.sort_values('customers')
bb = b2.barh(s2.segment, s2.pct_customers, color=BLUE); lab(b2, bb, lambda v: f'{v:.1f}%', horizontal=True)
b2.set_title('RFM segments: % of customers'); b2.set_xlim(0, s2.pct_customers.max() * 1.2)
bb = c2.barh(s2.segment, s2.avg_net_spend, color=GREEN); lab(c2, bb, lambda v: f'{v:,.0f}', horizontal=True)
c2.set_title('RFM segments: average spend, rupees'); c2.xaxis.set_major_formatter(FuncFormatter(lambda x, _: f'{x/1000:.0f}k')); c2.set_xlim(0, s2.avg_net_spend.max() * 1.2)
fig.tight_layout(); save(fig, '3_returns_rfm.png')

# ------------------------------------------------------------------ 4. customers and cohorts
fig = plt.figure(figsize=(16, 6.6))
a = fig.add_axes([0.05, 0.12, 0.17, 0.74]); b2 = fig.add_axes([0.29, 0.12, 0.17, 0.74]); c2 = fig.add_axes([0.56, 0.12, 0.40, 0.74])
cs = city[city.city_code != 'Unknown'].sort_values('customers')
bb = a.barh(cs.city_code.astype(str), cs.customers, color=[BLUE if c == cs.customers.max() else GREY for c in cs.customers]); lab(a, bb, lambda v: f'{v:.0f}', horizontal=True)
a.set_title('Customers by city code'); a.set_xlabel('customers'); a.set_ylabel('city code'); a.set_xlim(0, 700)
x = np.arange(len(age)); b2.bar(x - 0.2, age.pct_customers, 0.4, color=BLUE, label='% of customers'); b2.bar(x + 0.2, age.pct_revenue, 0.4, color=ORANGE, label='% of net revenue')
b2.set_xticks(x, age.age_band); b2.set_title('Age band (on 28 Feb 2014)'); b2.legend(frameon=False, fontsize=8, loc='upper right'); b2.set_ylim(0, 64)
for i, (p, q) in enumerate(zip(age.pct_customers, age.pct_revenue)):
    b2.text(i - 0.2, p + 0.6, f'{p:.0f}', ha='center', fontsize=9); b2.text(i + 0.2, q + 0.6, f'{q:.0f}', ha='center', fontsize=9)
cp = coh[(coh.months_since >= 1) & (coh.months_since <= 12)].pivot(index='cohort', columns='months_since', values='retention_pct')
cp = cp[cp.index <= '2013-01-01']
im = c2.imshow(cp.values, cmap='YlGnBu', aspect='auto', vmin=0, vmax=16)
c2.set_xticks(range(cp.shape[1]), cp.columns); c2.set_yticks(range(0, len(cp), 3), [str(d)[:7] for d in cp.index[::3]])
c2.set_title('Cohort retention: % of first-purchase cohort buying again in month n'); c2.set_xlabel('months since first purchase'); c2.spines[:].set_visible(False)
fig.colorbar(im, ax=c2, fraction=0.03, pad=0.02, label='% of cohort')
save(fig, '4_customers_cohort.png')

# ------------------------------------------------------------------ 5. guide checks
fig = plt.figure(figsize=(16, 8.4))
fig.text(0.03, 0.955, f'Guide check values against the live data: {len(tests)} checks', fontsize=18, fontweight='bold', color=DARK)
cnt = tests.status.value_counts()
order = ['MATCH', 'DIFFERS (guide used the raw file)', 'DIFFERS']
a = fig.add_axes([0.12, 0.62, 0.21, 0.25]); vals = [int(cnt.get(k, 0)) for k in order]
bb = a.barh(['match', 'raw file only', 'differ'], vals, color=[GREEN, ORANGE, '#C0392B']); lab(a, bb, lambda v: f'{v:.0f}', horizontal=True)
a.set_title('Status'); a.invert_yaxis(); a.set_xlim(0, max(vals) * 1.15)
bad = tests[tests.status != 'MATCH']
ax = fig.add_axes([0.36, 0.05, 0.62, 0.86]); ax.axis('off')
hdr = ['id', 'check', 'guide', 'live (clean)', 'live (raw file)', 'status']; xs = [0.0, 0.05, 0.60, 0.70, 0.82, 0.93]
ax.text(0, 1.0, 'Checks that are not an exact MATCH', fontsize=12, fontweight='bold', color=DARK, va='top')
for h, x in zip(hdr, xs): ax.text(x, 0.955, h, fontsize=9, fontweight='bold', color='#52606D', va='top')
for i, r in enumerate(bad.itertuples()):
    yv = 0.915 - i * 0.063
    ax.add_patch(plt.Rectangle((0, yv - 0.045), 1, 0.058, color=LIGHT if i % 2 == 0 else 'white', transform=ax.transAxes))
    st = 'raw file' if 'raw' in r.status else 'DIFFERS'
    txt = [r.id, (r.check_name[:66] + '...') if len(r.check_name) > 66 else r.check_name, f'{r.guide_value:g}', f'{r.live_clean:,.3f}'.rstrip('0').rstrip('.'),
           'n/a' if pd.isna(r.live_raw) else f'{r.live_raw:,.3f}'.rstrip('0').rstrip('.'), st]
    for t, x in zip(txt, xs): ax.text(x, yv, t, fontsize=8.5, color=ORANGE if (x == xs[-1] and st == 'raw file') else ('#C0392B' if (x == xs[-1]) else DARK), va='top')
fig.text(0.03, 0.50, 'MATCH = the live value on the cleaned data lies inside the\nrounding of the number written in the guide.\n\nraw file = the guide number is reproduced only when the\n13 duplicate rows are left in.\n\nDIFFERS = neither version reproduces the guide number.', fontsize=10, color='#52606D', va='top')
save(fig, '5_guide_checks.png')
print('charts done')
