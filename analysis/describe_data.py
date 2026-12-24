"""Small tables that describe the data, so that the figures and numbers can be redone without the price files.

Input:  data/processed (see data/README.md); AEMO monthly files for the profiles
Output: results/homes.csv               annual demand of the 24 homes, test year
        results/price_summary.csv       dynamic German tariff, test year
        results/spot_profiles_AU.csv    mean Australian spot price per half-hour, January to September, 2022 to 2026
Usage:  python analysis/describe_data.py
"""
import pandas as pd

from common import PRICES, RESULTS, ROOT


def homes():
    out = []
    for s, f in (('panel', 'panel_propose.csv'), ('new', 'panel_confirmation.csv')):
        for h in pd.read_csv(ROOT / 'data/qc' / f).customer:
            m = pd.read_csv(ROOT / f'data/processed/ausgrid/cust_{h:03d}.csv.gz', parse_dates=['time'])
            m = m[m.time >= m.time[0] + pd.DateOffset(years=1)]
            out.append((s, h, .5 * m.load_kw.sum(), .5 * m.pv_kw.sum(), m.load_kw.std() / m.load_kw.mean()))
    pd.DataFrame(out, columns=['homes', 'home', 'demand_kwh', 'pv_kwh', 'demand_coefficient_of_variation']
                 ).to_csv(RESULTS / 'homes.csv', index=False, float_format='%.6g')


def german_tariff():
    p = pd.read_csv(PRICES, parse_dates=['time'], usecols=['time', 'spot_DE', 'buy_dyn_DE', 'sell_spot_DE'])
    p = p[p.time >= p.time[0] + pd.DateOffset(years=1)]
    gap = (p.buy_dyn_DE - p.sell_spot_DE)[p.spot_DE >= 0]
    assert gap.max() - gap.min() < 1e-4                      # constant part of the purchase price: network, taxes, margin
    pd.DataFrame([('mean purchase price', p.buy_dyn_DE.mean()), ('mean export price', p.sell_spot_DE.mean()),
                  ('purchase minus export price', gap.mean())], columns=['quantity', 'value']
                 ).to_csv(RESULTS / 'price_summary.csv', index=False, float_format='%.6g')


def australian_profiles():
    out = []
    for region in ('NSW1', 'SA1'):
        for year in range(2022, 2027):
            f = [ROOT / 'data/raw/prices' / f'aemo_{region.lower()}_{year}' / f'PRICE_AND_DEMAND_{year}{m:02d}_{region}.csv'
                 for m in range(1, 10)]
            d = pd.concat([pd.read_csv(x, usecols=['SETTLEMENTDATE', 'RRP']) for x in f], ignore_index=True)
            t = pd.to_datetime(d.SETTLEMENTDATE, format='%Y/%m/%d %H:%M:%S') - pd.Timedelta(minutes=5)
            ok = (t.dt.year == year) & (t.dt.month <= 9)
            g = d.RRP[ok].groupby(t[ok].dt.hour * 2 + t[ok].dt.minute // 30).mean()
            out += [(region, year, k, v) for k, v in g.items()]
    pd.DataFrame(out, columns=['region', 'year', 'half_hour', 'price_aud_mwh']
                 ).to_csv(RESULTS / 'spot_profiles_AU.csv', index=False, float_format='%.6g')


if __name__ == '__main__':
    homes()
    german_tariff()
    australian_profiles()
