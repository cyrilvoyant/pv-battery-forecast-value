"""Reference day of 2025 used for the prices of each step, and the Australian prices of 2024 aligned in the same way.

The prices of the two years come from the same year (2025), so a price week can appear in training and in test. This table
is read by code/australia_2024.m, which trains on the prices of 2024, and by the two checks on repeated prices.

Output: results/runs/reference_days.csv (day_EU, day_AU: day of 2025, 0 to 364; spot_AU_2024: EUR/kWh)
Usage:  python analysis/checks/reference_days.py      (needs the AEMO files of 2024, data/scripts/get_prices_au.py)
"""
import sys
from pathlib import Path

import numpy as np
import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from common import PRICES, ROOT

sys.path.insert(0, str(ROOT / 'data' / 'scripts'))
from build_prices import align, ref_dates, reference_au

if __name__ == '__main__':
    p = pd.read_csv(PRICES, parse_dates=['time'], usecols=['time', 'spot_DE', 'spot_AU'])
    days = pd.DatetimeIndex(p.time.dt.normalize().unique())
    out = pd.DataFrame(index=p.index)
    for zone, shift in (('EU', 6), ('AU', 0)):
        d = (pd.DatetimeIndex(ref_dates(days, shift)) - pd.Timestamp('2025-01-01')).days
        out[f'day_{zone}'] = pd.Series(d, index=days).reindex(p.time.dt.normalize()).values
    for year in (2025, 2024):
        s = align(p.time, reference_au(year), year=year).spot_AU.values
        if year == 2025:
            assert np.nanmax(np.abs(s - p.spot_AU)) < 1e-4   # same rule as build_prices.py
    out['spot_AU_2024'] = s
    slot = p.time.dt.hour * 2 + p.time.dt.minute // 30
    same = p.spot_DE.groupby([out.day_EU, slot]).agg(['min', 'max'])
    assert (same['max'] - same['min']).max() < 1e-9          # one price per reference day and half-hour
    f = ROOT / 'results' / 'runs' / 'reference_days.csv'
    f.parent.mkdir(parents=True, exist_ok=True)
    out.to_csv(f, index=False)
    print(f, len(out), 'rows')
