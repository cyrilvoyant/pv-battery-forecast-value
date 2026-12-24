"""Dynamic German tariff, 24 homes: where does LP-pred lose, and does more PV change the ranking?

Exact plans (analysis/exact_plan.py) with the forecasts of the campaign (rebuild_forecasts.py), test year.

Output: results/checks/sold_back_energy.csv   battery energy sold back to the grid, and what it costs
        results/checks/full_battery.csv       days when the battery is full with RBS
        results/checks/more_pv.csv            eta with the measured PV and with 4 times more
        results/example_day.csv               home 261, 15 May 2013 (day shown in the paper)
Usage:  python analysis/checks/german_dynamic_tariff.py [home ...]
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
from rebuild_forecasts import forecast

EXAMPLE = 261, '2013-05-15'


def one_home(home, factor):
    D = x.load(home, 'dyn_DE', factor)
    spot = pd.read_csv(PRICES, usecols=['spot_DE']).spot_DE.values
    # the ELM works on scaled series: PV multiplied by k gives a forecast multiplied by k
    F = forecast(home, 'demand'), factor * forecast(home, 'pv'), forecast(0, 'spot_DE')
    R = {'RBS': x.rbs(D), 'LP-pred': x.lp_pred(D, *F, spot), 'LP-live': x.lp_live(D), 'LP-perfect': x.lp_perfect(D)}
    j0 = x.no_battery(D)
    gain = j0 - R['LP-perfect'].cost
    eta = lambda r: (j0 - r.cost) / gain
    pv = dict(home=home, pv_factor=factor, attainable=gain, **{c: eta(R[c]) for c in ('RBS', 'LP-pred', 'LP-live')},
              PV_of_yesterday=eta(x.lp_yesterday(D, pv=True)), demand_of_yesterday=eta(x.lp_yesterday(D, demand=True)))
    if factor > 1:
        return pv, None, None, None
    test = slice(D.n1, D.n)
    net, buy, sell = D.net[test], D.buy[test], D.sell[test]
    sold, battery = dict(home=home, attainable=gain), {}
    for c, r in R.items():
        dE = np.diff(r.energy)
        battery[c] = np.where(dE < 0, -dE * x.ETA_D, -dE / x.ETA_C)                 # home side, positive = discharge
        extra = np.maximum(np.maximum(battery[c], 0) - np.maximum(net, 0), 0)       # discharge beyond the needs of the home
        sold |= {f'{c}_eta': eta(r), f'{c}_sold_back_kwh': extra.sum(), f'{c}_lost_eur': ((buy - sell) * extra).sum()}
    days = D.n - D.n1 - (D.n - D.n1) % 48
    full = dict(home=home, share_of_days_full=(R['RBS'].energy[1:days + 1].reshape(-1, 48).max(1) > x.E_MAX - .01).mean(),
                pv_kwh_per_day=D.pv[test].sum() / (days / 48), surplus_kwh_per_day=np.maximum(-net, 0).sum() / (days / 48))
    day = None
    if home == EXAMPLE[0]:
        i = np.flatnonzero(D.time.dt.strftime('%Y-%m-%d') == EXAMPLE[1])
        q = i - D.n1
        day = pd.DataFrame({'hour': D.hour[i], 'net_demand': net[q], 'net_demand_forecast': (F[0] - F[1])[i - 1, 0] * x.DT,
                            'purchase_price': buy[q], 'export_price': sell[q],
                            **{f'{k}_{c}': v for c, r in R.items() for k, v in
                               (('battery', battery[c][q]), ('energy', r.energy[q]), ('grid', r.grid[q]))}})
    return pv, sold, full, day


if __name__ == '__main__':
    A = runs()
    A = A[(A.neurons == 3000) & A.homes.isin(['panel', 'new']) & (A.tariff == 'dyn_DE/spot_DE')]
    which = A.drop_duplicates('home').set_index('home').homes
    C = A.pivot(index='home', columns='controller', values='cost_eur')
    homes = [int(h) for h in sys.argv[1:]] or list(which.index)
    start, out = time.time(), []
    with ProcessPoolExecutor(4) as ex:
        for f in as_completed([ex.submit(one_home, h, k) for h in homes for k in (1, 4)]):
            out.append(f.result())
            print({k: round(float(v), 3) for k, v in out[-1][0].items()}, f'{time.time() - start:.0f} s', flush=True)
    folder = RESULTS / ('checks' if len(sys.argv) < 2 else 'runs')
    folder.mkdir(parents=True, exist_ok=True)
    pd.DataFrame([o[0] for o in out]).sort_values(['pv_factor', 'home']).to_csv(folder / 'more_pv.csv', index=False, float_format='%.6g')
    for k, name in ((1, 'sold_back_energy'), (2, 'full_battery')):
        T = pd.DataFrame([o[k] for o in out if o[k]]).sort_values('home')
        T.insert(0, 'homes', T.home.map(which))
        if k == 1:
            T['LP-pred_eta_campaign'] = ((C['no battery'] - C['LP-pred']) / (C['no battery'] - C['LP-perfect']))[T.home].values
            print('largest gap with LP-pred of the campaign:', (T['LP-pred_eta'] - T['LP-pred_eta_campaign']).abs().max())
        T.to_csv(folder / f'{name}.csv', index=False, float_format='%.6g')
    for o in out:
        if o[3] is not None:
            o[3].to_csv((RESULTS if len(sys.argv) < 2 else folder) / 'example_day.csv', index=False, float_format='%.6g')
