"""Draws the 12 panel homes again and compares them with data/qc/panel_propose.csv.

Eligible homes: quality control passed, no value of the first year copied from the second one, home 1 excluded (early
trials). They are split into four classes at the medians of the PV-to-demand ratio and of the annual demand; three homes
are drawn in each class (seed 2026). The 12 new homes follow the same rule, see code/choisir_panel_confirmation.m.
Needs data/processed/ausgrid (prep_ausgrid.py).
"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
HOMES = ROOT / 'data' / 'processed' / 'ausgrid'


def measured_first_year(home):
    """True if no value of the first year was copied from the second one (code 1)."""
    d = pd.read_csv(HOMES / f'cust_{home:03d}.csv.gz', usecols=['time', 'pv_code', 'load_code'])
    d = d[d.time.str[:10] < '2012-07-01']
    return not ((d.pv_code == 1) | (d.load_code == 1)).any()


def draw(seed=2026, size=3):
    q = pd.read_csv(ROOT / 'data' / 'qc' / 'ausgrid_qc.csv').query('kept and customer != 1')
    with ThreadPoolExecutor(4) as pool:
        q = q[list(pool.map(measured_first_year, q.customer))]
    ratio = q.pv_kwh_y / q.load_kwh_y
    group = 2 * (ratio > ratio.median()) + (q.load_kwh_y > q.load_kwh_y.median())
    rng = np.random.default_rng(seed)
    return len(q), [int(c) for g in range(4) for c in rng.choice(q.customer[group == g].to_numpy(), size, replace=False)]


if __name__ == '__main__':
    eligible, drawn = draw()
    panel = pd.read_csv(ROOT / 'data' / 'qc' / 'panel_propose.csv').customer
    print(f'{eligible} eligible homes; drawn: {drawn}; same as panel_propose.csv: {set(drawn) == set(panel)}')
