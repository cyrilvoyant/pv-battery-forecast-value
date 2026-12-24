"""LP-live: the rolling plan of LP-pred without any trained forecast (diagnostic variant of the paper).

It tells whether the loss of LP-pred comes from the error on the current half-hour or from the horizon. For each case, the
cost without battery and the cost of LP-perfect are compared with those of the MATLAB campaign.

Output: results/lp_live.csv
Usage:  python analysis/lp_live.py [home ...]      (needs data/processed; about 3 minutes with 4 processes for the 24 homes)
"""
import sys
import time
from concurrent.futures import ProcessPoolExecutor, as_completed

import pandas as pd

import exact_plan as x
from common import RESULTS, TARIFFS, family, runs


def one_case(home, tariff):
    D = x.load(home, tariff.split('/')[0])
    return home, tariff, x.no_battery(D), x.lp_perfect(D).cost, x.lp_live(D).cost


if __name__ == '__main__':
    R = runs()
    R = R[(R.neurons == 3000) & R.homes.isin(['panel', 'new']) & R.controller.isin(['no battery', 'LP-perfect'])]
    A = R.pivot(index=['homes', 'home', 'tariff'], columns='controller', values='cost_eur')
    homes = [int(h) for h in sys.argv[1:]] or [h for s in ('panel', 'new') for h in sorted(set(A.loc[s].index.get_level_values(0)))]
    which = {h: s for s, h, _ in A.index}
    # equal prices: the decision depends on prices only (Eq. 1), so one home gives the result of all; checked on home 198
    todo = [(h, t) for t in TARIFFS for h in homes if t.startswith('dyn') or h in (homes[0], 198)]
    start, out = time.time(), []
    with ProcessPoolExecutor(4) as ex:
        for f in as_completed([ex.submit(one_case, *c) for c in todo]):
            home, tariff, j0, jp, j = f.result()
            a = A.loc[which[home], home, tariff]
            assert abs(j0 - a['no battery']) < 1e-3 and abs(jp - a['LP-perfect']) < 1e-2, (home, tariff, j0, jp, dict(a))
            out.append((which[home], home, tariff, j0, jp, j, (j0 - j) / (j0 - jp)))
            print(f'{len(out)}/{len(todo)}  home {home:3d}  {tariff:15s} eta {out[-1][-1]:.3f}  {time.time() - start:.0f} s', flush=True)
    T = pd.DataFrame(out, columns=['homes', 'home', 'tariff', 'cost_no_battery', 'cost_LP_perfect', 'cost_LP_live', 'eta'])
    for t in [t for t in TARIFFS if t.startswith('spot')]:
        e = T[T.tariff == t].eta
        assert e.max() - e.min() < 1e-3, (t, e.tolist())
        T = pd.concat([T, pd.DataFrame([dict(homes=which[h], home=h, tariff=t, eta=e.iloc[0])
                                        for h in homes if h not in set(T[T.tariff == t].home)])])
    T = T.sort_values(['tariff', 'homes', 'home'])
    if len(sys.argv) < 2:
        T.to_csv(RESULTS / 'lp_live.csv', index=False, float_format='%.8g')
    print(T.groupby([T.tariff.map(family), 'homes']).eta.median().unstack().round(3).to_string())
