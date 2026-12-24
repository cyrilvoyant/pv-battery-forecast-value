"""Exact optimal plan of a home battery, without a solver, and the controllers built on it.

The cost of a step is convex and piecewise linear in the stored energy; so is the value of the stored energy at the end
of the step. Going back one step in time therefore amounts to merging two sorted lists of slopes. The result is the exact
optimum of the linear program of the paper (Eqs. 1-2). It was compared with the MATLAB programs (lp_perfect.m, lp_pred.m).

Units: kWh and EUR per kWh. Battery of the paper: 10 kWh, of which 8 kWh usable, 5 kW, 95% each way (bat_params.m).
"""
import bisect
from types import SimpleNamespace

import numpy as np
import pandas as pd

from common import PRICES, ROOT

DT, ETA_C, ETA_D, P_MAX, E_MIN, E_MAX, E_0 = .5, .95, .95, 5., 1., 9., 5.
FALL, RISE = P_MAX * DT / ETA_D, P_MAX * DT * ETA_C          # largest changes of the stored energy in one step
H = 48                                                       # horizon of the rolling plans: 48 half-hours
EPS = 1e-12


# ---------------------------------------------------------------- one step, and the way back in time
def slopes(net, buy, sell, blocked=False):
    """Cost of a step against the decrease of the stored energy, counted from the largest charge: (slope, length).

    Slopes in increasing order. blocked: discharge forbidden (rule on negative prices, same for all controllers).
    """
    sell, fall = min(buy, sell), 0. if blocked else FALL
    if net >= 0:                                             # the home needs energy
        a = min(net / ETA_D, fall)
        return (-buy / ETA_C, RISE), (-buy * ETA_D, a), (-sell * ETA_D, fall - a)
    a = min(-net * ETA_C, RISE)                              # PV surplus
    return (-buy / ETA_C, RISE - a), (-sell / ETA_C, a), (-sell * ETA_D, fall)


def back_one_step(value, step):
    """Value of the stored energy one step earlier; value: sorted list of (slope, length) over [E_MIN, E_MAX]."""
    merged = value[:]
    for s in step:
        if s[1] > EPS:
            bisect.insort(merged, s)
    out, skip, room = [], RISE, E_MAX - E_MIN
    for p, length in merged:
        if skip > 0:
            if length <= skip:
                skip -= length
                continue
            length -= skip
            skip = 0
        if length >= room:
            out.append((p, room))
            break
        out.append((p, length))
        room -= length
    return out


def best_change(value, energy, net, step):
    """Change of the stored energy that minimizes the cost of the step plus the value of what is left."""
    pieces, e = [], E_MIN
    for p, length in value:
        pieces.append((e, e + length, p))
        e += length
    here = 0
    while here < len(pieces) - 1 and pieces[here][1] <= energy + EPS:
        here += 1
    # charge as long as a stored kWh is worth more than it costs
    x, limit, j = 0., min(RISE, E_MAX - energy), here
    for p, length in (step[:1] if net >= 0 else step[1::-1]):
        while length > EPS and limit - x > EPS:
            if -p + pieces[j][2] >= -EPS:
                limit = x
                break
            move = min(length, limit - x, pieces[j][1] - (energy + x))
            x += move
            length -= move
            if pieces[j][1] - (energy + x) <= EPS and j < len(pieces) - 1:
                j += 1
    if x > 0:
        return x
    # otherwise discharge as long as a delivered kWh saves more than it is worth in the battery
    y, limit, j = 0., min(FALL, energy - E_MIN), here
    while j > 0 and pieces[j][0] >= energy - EPS:
        j -= 1
    for p, length in (step[1:] if net >= 0 else step[2:]):
        while length > EPS and limit - y > EPS:
            if -p + pieces[j][2] <= EPS:
                return -y
            move = min(length, limit - y, (energy - y) - pieces[j][0])
            y += move
            length -= move
            if (energy - y) - pieces[j][0] <= EPS and j > 0:
                j -= 1
    return -y


def apply(energy, x, net):
    """Applies a change of the stored energy within the limits; returns the new energy and the grid exchange (kWh)."""
    x = max(min(x, RISE, E_MAX - energy), -FALL, E_MIN - energy)
    return energy + x, net + (x / ETA_C if x > 0 else x * ETA_D)


# ---------------------------------------------------------------- data of a home and a tariff
def load(home, tariff, pv_factor=1.):
    """Home (Ausgrid customer) and tariff 'dyn_DE', 'spot_AU'...; the test year starts at step n1."""
    m = pd.read_csv(ROOT / f'data/processed/ausgrid/cust_{home:03d}.csv.gz', parse_dates=['time'])
    kind, zone = tariff.split('_')
    cb, cs = (f'buy_dyn_{zone}', f'sell_spot_{zone}') if kind == 'dyn' else (f'spot_{zone}', f'spot_{zone}')
    p = pd.read_csv(PRICES, usecols=lambda c: c in (cb, cs))
    buy, sell = p[cb].values, p[cs].values
    known = (lambda c: np.r_[c[0], c[:-1]]) if zone == 'AU' else (lambda c: c)     # Australia: price known after the step
    pv, demand = m.pv_kw.values * pv_factor * DT, m.load_kw.values * DT
    return SimpleNamespace(home=home, zone=zone, kind=kind, pv=pv, demand=demand, net=demand - pv, buy=buy, sell=sell,
                           n1=int((m.time < m.time[0] + pd.DateOffset(years=1)).sum()), n=len(m), time=m.time,
                           blocked=(known(buy) < 0) | (known(sell) < 0),
                           day=(m.time.dt.normalize() - m.time[0].normalize()).dt.days.values,
                           hour=(m.time.dt.hour + m.time.dt.minute / 60).values)


def cost(D, grid, energy):
    """Cost of the test year (EUR), with the value of the change in stored energy (Eq. 2)."""
    b, s = D.buy[D.n1:], D.sell[D.n1:]
    return float(np.sum(b * np.maximum(grid, 0) - s * np.maximum(-grid, 0)) - (energy - E_0) * ETA_D * b.mean())


def run(D, decide):
    """Runs a controller over the test year; decide(q, i, energy) = change of the stored energy at step i."""
    energy, grid = np.zeros(D.n - D.n1 + 1), np.zeros(D.n - D.n1)
    energy[0] = E_0
    for q, i in enumerate(range(D.n1, D.n)):
        energy[q + 1], grid[q] = apply(energy[q], decide(q, i, energy[q]), D.net[i])
    return SimpleNamespace(energy=energy, grid=grid, cost=cost(D, grid, energy[-1]))


# ---------------------------------------------------------------- controllers
def no_battery(D):
    return cost(D, D.net[D.n1:], E_0)


def rbs(D):
    """RBS: the battery absorbs the PV surplus and supplies the demand."""
    return run(D, lambda q, i, e: 0. if D.net[i] > 0 and D.blocked[i] else
               -D.net[i] / ETA_D if D.net[i] > 0 else -D.net[i] * ETA_C)


def lp_perfect(D):
    """LP-perfect: exact optimum of the test year."""
    J = range(D.n1, D.n)
    S = [slopes(D.net[i], D.buy[i], D.sell[i], D.blocked[i]) for i in J]
    value, V = [(-ETA_D * D.buy[D.n1:].mean(), E_MAX - E_MIN)], [None] * len(J)
    for q in range(len(J) - 1, -1, -1):
        V[q] = value
        value = back_one_step(value, S[q])
    return run(D, lambda q, i, e: best_change(V[q], e, D.net[i], S[q]))


def rolling(D, view):
    """Plan over the next 48 steps at every step; only the first change is applied.

    view(i, end) gives what the plan sees for the steps i to end - 1: net demand (kWh), purchase price, export price and
    steps without discharge (None: no such step). If view returns None, nothing is known and the battery waits.
    """
    def decide(q, i, energy):
        seen = view(i, min(i + H, D.n))
        if seen is None:
            return 0.
        net, buy, sell, blocked = seen
        blocked = blocked or [False] * len(buy)
        value = [(-ETA_D * sum(buy) / len(buy), E_MAX - E_MIN)]
        for k in range(len(buy) - 1, 0, -1):
            value = back_one_step(value, slopes(net[k], buy[k], sell[k], blocked[k]))
        return best_change(value, energy, net[0], slopes(net[0], buy[0], sell[0], blocked[0]))
    return run(D, decide)


def published(D, i, end, replace):
    """Prices over the horizon: published ones are exact; those of tomorrow before 13:00 are given by replace(k)."""
    buy, sell = D.buy[i:end].tolist(), D.sell[i:end].tolist()
    if D.hour[i] < 13:
        for k in range(i + 1, end):
            if D.day[k] > D.day[i]:
                buy[k - i], sell[k - i] = replace(k)
    return buy, sell


def lp_live(D):
    """LP-live: the plan of LP-pred without any trained forecast.

    Current step: measured demand and PV, as for RBS. Rest of the horizon: same half-hour of the day before (demand, PV
    and prices not published yet). European prices are exact once published; the Australian spot price is known only
    after the step, so the current one is also replaced.
    """
    before = D.net[np.maximum(np.arange(D.n) - H, 0)]

    def view(i, end):
        net = before[i:end].tolist()
        net[0] = D.net[i]
        if D.zone == 'AU':
            buy, sell = D.buy[i - H:end - H].tolist(), D.sell[i - H:end - H].tolist()
            late = [False] + [b < 0 or s < 0 for b, s in zip(buy[:-1], sell[:-1])]
        else:
            buy, sell = published(D, i, end, lambda k: (D.buy[k - H], D.sell[k - H]))
            late = [b < 0 or s < 0 for b, s in zip(buy, sell)]
        late[0] = bool(D.blocked[i])
        return net, buy, sell, late
    return rolling(D, view)


def lp_pred(D, demand, pv, spot, spot_true):
    """LP-pred with the forecasts issued at the previous step (N x 48, kW and EUR/kWh).

    An unpublished price is given by the formula of the tariff applied to the forecast spot price: the purchase price moves
    with the spot price (by 1.10 on the dynamic Australian tariff, tax included), the export price is floored at zero on the
    dynamic tariffs only. The forecasts rebuilt in checks/ start with the test year: its very first step has none.
    """
    a = 1.1 if (D.kind, D.zone) == ('dyn', 'AU') else 1.
    floor = 0. if D.kind == 'dyn' else -np.inf

    def view(i, end):
        if np.isnan(demand[i - 1, 0]):
            return None
        price = lambda k: (D.buy[k] + a * (spot[i - 1, k - i] - spot_true[k]), max(spot[i - 1, k - i], floor))
        late = None
        if D.zone == 'AU':
            buy, sell = map(list, zip(*map(price, range(i, end))))
            late = [bool(D.blocked[i])] + [b < 0 or s < 0 for b, s in zip(buy[:-1], sell[:-1])]
        else:
            buy, sell = published(D, i, end, price)
        return ((demand[i - 1, :end - i] - pv[i - 1, :end - i]) * DT).tolist(), buy, sell, late
    return rolling(D, view)


def lp_yesterday(D, pv=False, demand=False):
    """Exact prices; PV and/or demand replaced by the same half-hour of the day before, the other one exact."""
    k = np.maximum(np.arange(D.n) - H, 0)
    net = (D.demand[k] if demand else D.demand) - (D.pv[k] if pv else D.pv)
    return rolling(D, lambda i, end: (net[i:end].tolist(), D.buy[i:end].tolist(), D.sell[i:end].tolist(), None))
