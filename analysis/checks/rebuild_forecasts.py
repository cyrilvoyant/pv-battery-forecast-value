"""Rebuilds a forecast of the campaign in Python (ELM with 5k neurons, code/elm_forecast.m) for the checks below.

The forecasts of the campaign are too large to be published. They can be rebuilt: the hidden layer is exported from MATLAB
(draw_hidden_layer.m) and the ridge parameter of each horizon is the one that gives back the published nRMSE
(results/campaign/forecast_scores.csv.gz), so the cross-validation is not run again. Agreement on the 24 homes: nRMSE
within 0.2%, eta of LP-pred within 0.013 (dynamic German tariff).

Output: results/runs/rebuilt/<home>_<series>.npy (N x 48; row = origin, column = horizon), second year only
Usage:  python analysis/checks/rebuild_forecasts.py <home> <pv|demand>      home of the panel or new home
        python analysis/checks/rebuild_forecasts.py 0 spot_DE               spot price
"""
import sys
from pathlib import Path

import numpy as np
import pandas as pd
import scipy.io as sio
from scipy.linalg import cho_factor, cho_solve

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from common import CAMPAIGN, PRICES, ROOT

LAGS = H = 48
RIDGE = [1e-2, 1e-1, 1., 10., 100., 1e3, 1e4]
FOLDER = ROOT / 'results' / 'runs' / 'rebuilt'
COLUMN = {'pv': 'pv_kw', 'demand': 'load_kw'}


def calendar(t):
    """Sine and cosine of the hour, weekday and day of year."""
    c = [2 * np.pi * (t.dt.hour + t.dt.minute / 60) / 24, 2 * np.pi * ((t.dt.day_of_week + 1) % 7 + 1) / 7,
         2 * np.pi * t.dt.day_of_year / 365.25]
    return np.column_stack([f(x) for x in c for f in (np.sin, np.cos)])


def bounds(x):
    """1st and 99th percentiles, as elm_forecast.m."""
    u, rank = np.sort(x), lambda v: max(1, int(np.floor(v + .5))) - 1
    lo, hi = u[rank(.01 * len(u))], u[rank(.99 * len(u))]
    return (lo, hi) if hi - lo >= 2e-16 else (lo, lo + 1)


def elm(learn, use, target, t, train, test):
    """Forecasts at the origins test, for each ridge parameter: array (ridge, step, horizon).

    learn, target: input series and forecast series read for the training (origins train); use: input series read at the
    forecast. The campaign has learn = use; repeated_prices_forecasts.py trains on other prices.
    """
    def scale(v):
        lo, hi = bounds(v[train])
        return (hi + lo) / 2, (hi - lo) / 2
    cal, (mid, half) = calendar(t), scale(target)
    scales = [scale(v) for v in learn]
    learn, use = ([np.clip((v - a) / b, -1, 1) for v, (a, b) in zip(s, scales)] for s in (learn, use))
    D = sio.loadmat(FOLDER / f'hidden_layer_{54 if len(learn) == 1 else 150}.mat')
    W, b = D['W'], D['b']

    def hidden(series, o):
        return np.tanh(np.column_stack([v[o[:, None] - np.arange(LAGS)] for v in series] + [cal[o]]) @ W + b)

    # ridge regression with a constant term; H'H and H'Y accumulated over blocks
    k = W.shape[1]
    G, C, s, Y = np.zeros((k, k)), np.zeros((k, H)), np.zeros(k), (window(target, train) - mid) / half
    for q in np.array_split(np.arange(len(train)), max(1, len(train) // 1500)):
        h = hidden(learn, train[q])
        G += h.T @ h
        C += h.T @ Y[q]
        s += h.sum(0)
    hm, ym = s / len(train), Y.mean(0)
    G -= len(train) * np.outer(hm, hm)
    C -= len(train) * np.outer(hm, ym)
    beta = []
    for r in RIDGE:
        A = G.copy()
        A[np.diag_indices(k)] += r
        w = cho_solve(cho_factor(A, overwrite_a=True, check_finite=False), C, check_finite=False)
        beta.append(np.vstack([w, ym - hm @ w]))
    P = np.full((len(RIDGE), len(t), H), np.nan, dtype=np.float32)
    for o in np.array_split(test, max(1, len(test) // 1500)):
        h = np.column_stack([hidden(use, o), np.ones(len(o))])
        for j, w in enumerate(beta):
            P[j, o] = h @ w * half + mid
    return P


def window(x, o):
    """The 48 values after each origin."""
    return x[o[:, None] + np.arange(1, H + 1)]


def origins(t):
    """Training origins (first year) and test origins (second year)."""
    n, n1 = len(t), int((t < t[0] + pd.DateOffset(years=1)).sum())
    o = np.arange(LAGS - 1, n)
    return o[o + H <= n1 - 1], o[o >= n1]


def nrmse(P, x, test):
    full = test[test + H <= len(x) - 1]
    return np.sqrt(np.mean((P[full] - window(x, full)) ** 2, 0)) / window(x, full).mean(0)


def campaign_ridge(P, x, test, score):
    """Ridge parameter of the campaign at each horizon (index): the one that gives back the published nRMSE; largest gap."""
    gap = np.abs(np.array([nrmse(p, x, test) for p in P]) / score - 1)
    return gap.argmin(0), gap.min(0).max()


def keep(P, ridge):
    """Forecast with one ridge parameter per horizon (N x 48)."""
    return np.stack([P[ridge[h], :, h] for h in range(H)], 1)


def published(home, series):
    """Model used by the controllers (lowest validation error) and its nRMSE at the 48 horizons."""
    S = pd.read_csv(CAMPAIGN / 'forecast_scores.csv.gz')
    S = S[(S.home == home) & (S.series == series) & S.model.isin(['SISO', 'MIMO'])]
    model = S.groupby('model').validation_error.first().idxmin()
    return model, S[S.model == model].sort_values('step').nRMSE.values


def rebuild(home, series):
    model, score = published(home, series)
    m = pd.read_csv(ROOT / f'data/processed/ausgrid/cust_{max(home, 4):03d}.csv.gz', parse_dates=['time'])
    price = lambda c: pd.read_csv(PRICES, usecols=[c])[c].values
    x = m[COLUMN[series]].values if series in COLUMN else price(series)
    inputs = [m.pv_kw.values, m.load_kw.values, price('spot_AU')] if model == 'MIMO' else [x]
    train, test = origins(m.time)
    P = elm(inputs, inputs, x, m.time, train, test)
    if series in COLUMN:
        P = np.maximum(P, 0)
    ridge, gap = campaign_ridge(P, x, test, score)
    print(f'home {home} {series} ({model}): largest relative gap with the published nRMSE {gap:.1e}', flush=True)
    return keep(P, ridge)


def forecast(home, series):
    """Forecast read from the folder, rebuilt if it is missing."""
    f = FOLDER / f'{home:03d}_{series}.npy'
    if not f.exists():
        FOLDER.mkdir(parents=True, exist_ok=True)
        np.save(f, rebuild(home, series))
    return np.load(f).astype(float)


if __name__ == '__main__':
    forecast(int(sys.argv[1]), sys.argv[2])
