"""Shared tools of the analysis: paths, tariff families, share of the attainable saving, paired test.

The tables read here are written by collect.py from the outputs of the MATLAB campaign (results/campaign), and by
australia_2024.py for the Australian tariffs.
"""
from pathlib import Path

import numpy as np
import pandas as pd
from scipy.stats import wilcoxon

ROOT = Path(__file__).resolve().parents[1]
RESULTS, CAMPAIGN = ROOT / 'results', ROOT / 'results' / 'campaign'
FIGURES, TABLES = ROOT / 'figures', ROOT / 'tables'
PRICES = ROOT / 'data' / 'processed' / 'prices' / 'ausgrid_30min.csv.gz'

TARIFFS = ['dyn_DE/spot_DE', 'dyn_FR/spot_FR', 'dyn_ES/spot_ES', 'dyn_AU/spot_AU',
           'spot_DE/brut_DE', 'spot_FR/brut_FR', 'spot_ES/brut_ES', 'spot_AU/brut_AU']
FAMILIES = {'DynEU': 'Dynamic tariffs, Europe', 'SpotEU': 'Spot-only tariffs, Europe',
            'DynAU': 'Dynamic tariff, Australia', 'SpotAU': 'Spot-only tariff, Australia'}
SIZES = [30, 100, 300, 1000, 3000, 5000, 8000, 10000, 20000]
LEARNED = ['ELMQ', 'ELM-pred*', 'ELM-pred', 'ELM-perfect', 'ELMQ-ahead']


def family(tariff):
    """'dyn_DE/spot_DE' -> 'DynEU'."""
    return ('Dyn' if tariff.startswith('dyn') else 'Spot') + ('AU' if 'AU' in tariff else 'EU')


def runs(campaign=False):
    """One row per home (or group of homes), tariff, network size and controller.

    On the Australian tariffs, the campaign trained on the prices of the test year. ELM^Q (3k neurons) and LP-pred are
    replaced by the same controllers trained on the prices of 2024 (australia_2024.py), except with campaign=True.
    """
    R = pd.read_csv(CAMPAIGN / 'runs.csv.gz')
    if not campaign:
        key = ['home', 'tariff', 'controller']
        A = pd.read_csv(RESULTS / 'australia_2024.csv')
        A = A[A.controller.isin(['ELMQ', 'LP-pred'])].set_index(key)
        rows = R.index[(R.homes != 'group') & (R.neurons == 3000)]
        rows = rows[pd.MultiIndex.from_frame(R.loc[rows, key]).isin(A.index)]
        assert len(rows) == len(A)
        R.loc[rows, ['cost_eur', 'cycles']] = A.loc[pd.MultiIndex.from_frame(R.loc[rows, key]), ['cost_eur', 'cycles']].values
        R.loc[rows, 'cost_without_stored_energy_eur'] = np.nan
    return R


def shares(homes, neurons=3000, campaign=False):
    """Share eta of the attainable saving (Eq. 3), one row per home and tariff, one column per controller.

    homes: 'panel', 'new' (12 homes each) or 'group' (49 groups of homes). The controllers without learning do not
    depend on the network size: they are read at the reference size. Cases with less than 1 EUR to gain are left out.
    campaign: see runs().
    """
    R = runs(campaign)
    R = R[R.homes == homes]
    ref = 5000 if homes == 'group' else 3000
    keep = np.where(R.controller.isin(LEARNED), R.neurons == neurons, R.neurons == ref)
    C = R[keep].pivot(index=['home', 'tariff'], columns='controller', values='cost_eur')
    gain = C['no battery'] - C['LP-perfect']
    T = C.drop(columns=['no battery', 'LP-perfect']).rsub(C['no battery'], axis=0).div(gain, axis=0)
    T['attainable'] = gain
    T = T[gain >= 1.].reset_index()
    T['family'] = T.tariff.map(family)
    return T


def paired_p(T, a, b):
    """Two-sided paired Wilcoxon test of controller a against b, one pair per home (mean over its tariffs)."""
    d = (T[a] - T[b]).groupby(T.home).mean()
    return wilcoxon(d).pvalue if len(d) >= 6 and (d != 0).any() else np.nan


def groups():
    """Groups of the pooling experiment: identifier -> list of homes."""
    G = pd.read_csv(ROOT / 'data' / 'qc' / 'agregats.csv')
    return {i: [int(h) for h in str(m).split(';')] for i, m in zip(G.id, G.membres)}


def pooled():
    """eta of single homes (n_homes = 1) and of groups, ELM^Q with 5k neurons (campaign: read the European tariffs only)."""
    G = groups()
    T = pd.concat([shares(s, 5000, campaign=True) for s in ('panel', 'new', 'group')], ignore_index=True)
    T['n_homes'] = [len(G.get(h, [h])) for h in T.home]
    return T
