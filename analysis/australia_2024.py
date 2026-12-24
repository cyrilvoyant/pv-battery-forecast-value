"""Australian tariffs without repeated prices: training on the prices of 2024, test on those of 2025.

In the campaign, both years have the prices of 2025 (data/scripts/build_prices.py): a model trained on the first year has
already met the prices of the test year. In Europe this matters little, because prices are published a day ahead. In
Australia they must be forecast, and the repetition favors the controller that forecasts them
(checks/repeated_prices_forecasts.py). For the two Australian tariffs, the two controllers that learn from prices are thus
trained again on the prices of 2024, with the settings of the campaign:
  ELM^Q    code/australia_2024.m, to run first; its results are gathered here;
  LP-pred  price forecast (one ELM for the price alone, for all homes) trained here, ridge parameters of the campaign;
           demand and PV forecasts of the campaign.
Check: with ridge parameters chosen again on the prices of 2024 (code/australia_2024.m), LP-pred does worse
('LP-pred, new ridge').

Outputs: results/australia_2024.csv            home, tariff, controller, cost and cycles; read by common.py
         results/australia_2024_forecast.csv   errors of the price forecast of LP-pred at the 48 horizons
Usage:   python analysis/australia_2024.py     (about 8 minutes with 4 processes)
         needs the files of checks/reference_days.py, checks/draw_hidden_layer.m and code/australia_2024.m
"""
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
import pandas as pd
from scipy.io import loadmat

import exact_plan as x
from common import PRICES, RESULTS, ROOT

sys.path.insert(0, str(ROOT / 'analysis' / 'checks'))
from rebuild_forecasts import campaign_ridge, elm, forecast, keep, origins, published, window

FOLDER = RESULTS / 'runs' / 'australia_2024'
TARIFFS = 'dyn_AU/spot_AU', 'spot_AU/brut_AU'


def spot():
    p = pd.read_csv(PRICES, usecols=['time', 'spot_AU'], parse_dates=['time'])
    return p.time, p.spot_AU.values


def price_forecast():
    """Spot price forecasts of the test year (N x 48; row = origin, column = horizon)."""
    f = FOLDER / 'prices.npy'
    if not f.exists():
        t, s = spot()
        train, test = origins(t)
        first = np.arange(len(s)) < test[0]
        s24 = np.where(first, pd.read_csv(RESULTS / 'runs' / 'reference_days.csv').spot_AU_2024.values, s)
        ridge, gap = campaign_ridge(elm([s], [s], s, t, train, test), s, test, published(0, 'spot_AU')[1])
        print(f'ridge parameters of the campaign: published nRMSE given back within {gap:.1e}', flush=True)
        np.save(f, keep(elm([s24], [s], s24, t, train, test), ridge))
    return np.load(f).astype(float)


def lp_pred(home, tariff, controller):
    """Cost and cycles of LP-pred."""
    D = x.load(home, tariff.split('/')[0])
    prices = price_forecast() if controller == 'LP-pred' else loadmat(FOLDER / 'prices_new_ridge.mat')['P'].astype(float)
    r = x.lp_pred(D, forecast(home, 'demand'), forecast(home, 'pv'), prices, spot()[1])
    return home, tariff, controller, r.cost, np.abs(np.diff(r.energy)).sum() / (2 * (x.E_MAX - x.E_MIN))


def forecast_errors():
    """nRMSE and NICE^Sigma (error relative to persistence, mean of the L1, L2 and L3 norms) at each horizon."""
    (t, s), P = spot(), price_forecast()
    o = origins(t)[1]
    o = o[o + x.H <= len(s) - 1]
    truth, norm = window(s, o), lambda e, k: np.mean(np.abs(e) ** k, 0) ** (1 / k)
    e, e0 = P[o] - truth, s[o, None] - truth
    T = pd.DataFrame({'step': np.arange(1, x.H + 1), 'nRMSE': norm(e, 2) / truth.mean(0),
                      'NICE_Sigma': np.mean([norm(e, k) / norm(e0, k) for k in (1, 2, 3)], 0)})
    T.to_csv(RESULTS / 'australia_2024_forecast.csv', index=False, float_format='%.5f')
    return T


if __name__ == '__main__':
    print(forecast_errors().iloc[[0, 1, 2, 3, 11, 47]].round(3).to_string(index=False), flush=True)
    homes = sorted(pd.read_csv(RESULTS / 'homes.csv').home)
    f = FOLDER / 'lp_pred.csv'
    if not f.exists():
        todo = [(h, t, c) for c in ('LP-pred', 'LP-pred, new ridge') for t in TARIFFS for h in homes]
        with ProcessPoolExecutor(4) as ex:
            L = list(ex.map(lp_pred, *zip(*todo)))
        pd.DataFrame(L, columns=['home', 'tariff', 'controller', 'cost_eur', 'cycles']).to_csv(f, index=False)
    Q = pd.concat([pd.read_csv(FOLDER / f'elmq_{h:03d}.csv') for h in homes]).assign(controller='ELMQ')
    T = pd.concat([Q, pd.read_csv(f)])
    T = T[['home', 'tariff', 'controller', 'cost_eur', 'cycles']].sort_values(['controller', 'tariff', 'home'])
    T.to_csv(RESULTS / 'australia_2024.csv', index=False, float_format='%.6f')
    print(len(T), 'rows written in', RESULTS / 'australia_2024.csv')
