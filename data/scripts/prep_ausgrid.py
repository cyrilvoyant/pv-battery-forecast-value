"""Ausgrid homes: two years (1 July 2011 to 30 June 2013), 30-min steps, quality control and gap filling.

Input:  data/raw/ausgrid/Solar home 2011-2012.csv, Solar home 2012-2013.csv
Output: data/processed/ausgrid/cust_XXX.csv.gz   time (local clock of New South Wales, start of the interval), pv_kw,
                                                 load_kw, pv_code, load_code (see gapfill.py)
        data/qc/ausgrid_qc.csv                   one row per home

Demand = general consumption + controlled off-peak load, when there is one. A day is flagged if a row is missing, if PV
exceeds 0.02 kWh between 22:00 and 04:00, if the PV energy of a half-hour exceeds 0.6 x capacity, or if the daily PV or
the daily consumption is zero. Homes with more than 5% of flagged days are left out.
"""
from pathlib import Path

import numpy as np
import pandas as pd

from gapfill import fill_other_year

DATA = Path(__file__).resolve().parents[1]
RAW, OUT, QC = DATA / 'raw' / 'ausgrid', DATA / 'processed' / 'ausgrid', DATA / 'qc'
T0 = pd.Timestamp('2011-07-01')
MAX_BAD = .05


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    QC.mkdir(parents=True, exist_ok=True)
    d = pd.concat([pd.read_csv(RAW / f'Solar home {y}.csv', skiprows=1) for y in ('2011-2012', '2012-2013')])
    d['date'] = pd.to_datetime(d['date'], dayfirst=True)
    half = list(d.columns[5:53])
    days = pd.date_range(T0, T0 + pd.DateOffset(years=2), freq='D', inclusive='left')
    steps = pd.DatetimeIndex(np.repeat(days.values, 48) + np.tile(np.arange(48) * np.timedelta64(30, 'm'), len(days)))
    night = [h for h in half if h in ('22:30', '23:00', '23:30', '0:00') or int(h.split(':')[0]) < 4 and h != '0:00']
    flat = lambda table: pd.Series(table.values.ravel(), index=steps)
    spread = lambda flags: pd.Series(np.repeat(flags.values, 48), index=steps)
    rows = []
    for home, g in d.groupby('Customer'):
        capacity = g['Generator Capacity'].iloc[0]
        pv, general, controlled = (g[g['Consumption Category'] == k].set_index('date')[half].reindex(days) for k in ('GG', 'GC', 'CL'))
        has_cl = controlled.notna().any().any()
        bad_pv = (pv.isna().any(axis=1) | (pv[night] > .02).any(axis=1) | (pv > .6 * capacity).any(axis=1) | (pv.sum(axis=1) == 0))
        bad_load = general.isna().any(axis=1) | (general.sum(axis=1) == 0)
        if has_cl:
            bad_load |= controlled.isna().any(axis=1) & controlled.notna().any(axis=1)
        row = dict(customer=home, capacity_kwp=capacity, postcode=g['Postcode'].iloc[0], has_cl=has_cl,
                   bad_pv_days=int(bad_pv.sum()), bad_load_days=int(bad_load.sum()))
        rows.append(row)
        row['kept'] = max(bad_pv.mean(), bad_load.mean()) <= MAX_BAD
        if not row['kept']:
            continue
        load = general + (controlled.fillna(0.) if has_cl else 0.)
        p, pc = fill_other_year(2 * flat(pv), spread(bad_pv), T0)                   # kWh per half-hour -> kW
        c, cc = fill_other_year(2 * flat(load), spread(bad_load), T0)
        out = pd.DataFrame({'pv_kw': p.round(4), 'load_kw': c.round(4), 'pv_code': pc, 'load_code': cc})
        out.index.name = 'time'
        out.to_csv(OUT / f'cust_{home:03d}.csv.gz')
        row.update(pv_filled_frac=round((pc > 0).mean(), 4), load_filled_frac=round((cc > 0).mean(), 4),
                   unfilled=int(((pc == 3) | (cc == 3)).sum()), pv_kwh_y=round(p.sum() / 4, 0), load_kwh_y=round(c.sum() / 4, 0))
    q = pd.DataFrame(rows)
    q.to_csv(QC / 'ausgrid_qc.csv', index=False)
    print(q.kept.value_counts().to_string())


if __name__ == '__main__':
    main()
