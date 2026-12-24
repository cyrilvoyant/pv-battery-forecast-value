"""Do the prices repeated between training and test help the price forecasts of LP-pred? Australian tariffs.

The prices of both years come from 2025 (data/scripts/build_prices.py): the ELM that forecasts the spot price may have met
the prices of the test week during training. The same ELM is trained without these prices, with the ridge parameters of
the campaign, and LP-pred is run with each forecast (demand and PV forecasts unchanged). Variants, as in repeated_prices.m:
  'same training'     : training of the campaign (one model for the price alone, SISO, for all homes);
  'prices never seen' : two crossed models; each step is decided with the one that has not seen the prices of its week
                        (they are replaced by those of a neighboring week).
Yes: eta falls from 0.63 to 0.52 on the spot-only tariff. The paper thus trains on the prices of 2024 (../australia_2024.py).

Output: results/checks/repeated_prices_forecasts.csv
Usage:  python analysis/checks/repeated_prices_forecasts.py [home ...]      default: the 24 homes (about 3 minutes with 4
        processes, once the price forecasts are trained); needs the files of draw_hidden_layer.m and reference_days.py
"""
import sys
import time
from concurrent.futures import ProcessPoolExecutor, as_completed
from pathlib import Path

import numpy as np
import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import exact_plan as x
from common import PRICES, RESULTS, runs
from rebuild_forecasts import FOLDER, campaign_ridge, elm, forecast, keep, nrmse, origins, published

VARIANTS = 'same training', 'prices never seen'
WEEK = 336                                                   # half-hours


def price_forecasts():
    """Spot price forecasts of the test year for the two variants (N x 48)."""
    files = [FOLDER / f'spot_AU_{v.replace(" ", "_")}.npy' for v in VARIANTS]
    if not all(f.exists() for f in files):
        p = pd.read_csv(PRICES, usecols=['time', 'spot_AU'], parse_dates=['time'])
        A = pd.read_csv(RESULTS / 'runs' / 'reference_days.csv')
        s, t = p.spot_AU.values, p.time
        train, test = origins(t)
        n1 = test[0]
        fit = lambda learn: elm([learn], [s], learn, t, train, test)
        P = fit(s)
        ridge = campaign_ridge(P, s, test, published(0, 'spot_AU')[1])[0]
        out = [keep(P, ridge)]
        parity, crossed = A.day_AU.values // 7 % 2, []
        for q in (0, 1):
            source = np.arange(len(s))                       # step that gives its price to each step
            for i in np.flatnonzero(parity[:n1] == q):
                source[i] = next(k for k in (i + d * WEEK for d in (1, -1, 2, -2, 3, -3)) if 0 <= k < n1 and parity[k] != q)
            crossed.append(keep(fit(s[source]), ridge))
        week = parity[np.minimum(np.arange(len(s)) + 1, len(s) - 1)]                # week of the decision, one step after the origin
        out.append(np.where(week[:, None] == 0, *crossed))
        for f, P, v in zip(files, out, VARIANTS):
            np.save(f, P)
            print(f'{v}: nRMSE at 0.5, 6 and 24 h {nrmse(P, s, test)[[0, 11, 47]].round(3)}', flush=True)
    return [np.load(f).astype(float) for f in files]


def one_case(home, tariff, variant):
    D = x.load(home, tariff.split('/')[0])
    spot = pd.read_csv(PRICES, usecols=['spot_AU']).spot_AU.values
    r = x.lp_pred(D, forecast(home, 'demand'), forecast(home, 'pv'), price_forecasts()[VARIANTS.index(variant)], spot)
    return home, tariff, variant, r.cost


if __name__ == '__main__':
    R = runs()
    R = R[(R.neurons == 3000) & R.homes.isin(['panel', 'new'])].pivot(index=['home', 'tariff'], columns='controller', values='cost_eur')
    homes = [int(h) for h in sys.argv[1:]] or sorted(set(R.index.get_level_values(0)))
    price_forecasts()
    # spot-only tariff: the decision depends on prices only (Eq. 1), so one home gives the result of all
    todo = [(h, t, v) for t in ('spot_AU/brut_AU', 'dyn_AU/spot_AU') for h in (homes if 'dyn' in t else homes[:1]) for v in VARIANTS]
    start, out = time.time(), []
    with ProcessPoolExecutor(4) as ex:
        for f in as_completed([ex.submit(one_case, *c) for c in todo]):
            home, tariff, variant, c = f.result()
            a = R.loc[(home, tariff)]
            out.append((home, tariff, variant, c, (a['no battery'] - c) / (a['no battery'] - a['LP-perfect'])))
            print(f'{len(out)}/{len(todo)}  home {home:3d}  {tariff:15s} {variant:22s} eta {out[-1][-1]:.3f}  {time.time() - start:.0f} s', flush=True)
    T = pd.DataFrame(out, columns=['home', 'tariff', 'variant', 'cost_eur', 'eta']).sort_values(['tariff', 'home', 'variant'])
    T.to_csv(RESULTS / ('checks' if len(sys.argv) < 2 else 'runs') / 'repeated_prices_forecasts.csv', index=False, float_format='%.6g')
    print(T.pivot(index=['tariff', 'home'], columns='variant', values='eta').round(3))
