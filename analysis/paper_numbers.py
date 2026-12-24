"""Recomputes every number quoted in the text of the paper from the tables of results/.

Output: results/numbers.csv (where, what, value)
Usage:  python analysis/paper_numbers.py
"""
import numpy as np
import pandas as pd
from scipy.stats import spearmanr

from common import CAMPAIGN, RESULTS, SIZES, FAMILIES, family, groups, paired_p, pooled, runs, shares

OUT = []


def add(where, what, value, fmt='.2f'):
    OUT.append((where, what, value if isinstance(value, str) else format(value, fmt)))


def p_text(p):
    return '<0.001' if p < 1e-3 else f'{p:.2f}' if p >= .01 else f'{p:.3f}'


def med(T, controller, fam=None):
    return (T if fam is None else T[T.family == fam])[controller].median()


P, N = shares('panel'), shares('new')
R, CAMPAIGN_RUNS = runs(), runs(campaign=True)              # Australian tariffs: trained on the prices of 2024, of 2025
SCORES = pd.read_csv(CAMPAIGN / 'forecast_scores.csv.gz')
PANEL = sorted(P.home.unique())


def main_experiment():
    w = 'Main experiment, 12 panel homes'
    for c in ('ELMQ', 'RBS', 'LP-pred'):
        add(w, f'median eta over all tariffs, {c}', med(P, c))
    stored = R[(R.homes == 'panel') & (R.neurons == 3000) & (R.controller == 'ELMQ')].parameters_stored.median()
    add(w, 'stored parameters of ELM^Q, 3k neurons (thousands)', stored / 1e3, '.0f')
    for f, c in (('DynEU', 'RBS'), ('DynEU', 'ELMQ'), ('DynEU', 'LP-pred'), ('SpotEU', 'ELMQ')):
        add(w, f'median eta, {f}, {c}', med(P, c, f))
    v = [med(T, 'ELMQ', f) for T in (P, N) for f in FAMILIES]
    add('Both sets of homes', 'lowest median eta of ELM^Q over the four families', min(v))
    add('Both sets of homes', 'highest median eta of ELM^Q over the four families', max(v))
    # the rule against the plan, dynamic European tariffs: one pair per home (mean of the three countries)
    for T, s in ((P, 'panel'), (N, 'new')):
        x = T[T.family == 'DynEU']
        m = x.groupby('home')[['RBS', 'LP-pred']].mean()
        add('Rule against plan, DynEU', f'homes (of 12) where RBS is ahead of LP-pred, {s} homes', int((m.RBS > m['LP-pred']).sum()), 'd')
        add('Rule against plan, DynEU', f'p of the paired Wilcoxon test, {s} homes', p_text(paired_p(x, 'RBS', 'LP-pred')))
    g = [T[T.family == f].attainable.median() for T in (P, N) for f in FAMILIES]
    add('Attainable saving', 'lowest median over families and sets of homes (EUR a year)', min(g), '.0f')
    add('Attainable saving', 'highest median over families and sets of homes (EUR a year)', max(g), '.0f')


def australia():
    """Tariffs whose prices are known only after the step: models trained on the prices of 2024."""
    for T, s in ((P, 'panel'), (N, 'new')):
        w = f'Australian tariffs, {s} homes'
        for f in ('DynAU', 'SpotAU'):
            for c in ('ELMQ', 'LP-pred'):
                add(w, f'median eta, {f}, {c}', med(T, c, f))
        x = T[T.family == 'DynAU']
        add(w, 'DynAU: homes (of 12) where ELM^Q is ahead of LP-pred', int((x.ELMQ > x['LP-pred']).sum()), 'd')
        add(w, 'DynAU: p of ELM^Q against LP-pred', p_text(paired_p(x, 'ELMQ', 'LP-pred')))
    # LP-pred when the ridge parameters of the price forecast are chosen again on the prices of 2024
    A = pd.read_csv(RESULTS / 'australia_2024.csv').pivot(index=['tariff', 'home'], columns='controller', values='cost_eur')
    for f, t in (('DynAU', 'dyn_AU/spot_AU'), ('SpotAU', 'spot_AU/brut_AU')):
        x = P[P.tariff == t].set_index('home')
        a = A.loc[t].reindex(x.index)
        add('Australian tariffs, panel homes', f'median eta, {f}, LP-pred with ridge parameters chosen on the prices of 2024',
            (x['LP-pred'] - (a['LP-pred, new ridge'] - a['LP-pred']) / x.attainable).median())
    # same training for both policies (prices of 2025): what knowing the price of the current step brings
    x = shares('panel', campaign=True)
    x = x[x.family == 'SpotAU']
    add('Australian tariffs, panel homes', 'SpotAU: median gain of eta when the current price is known', (x['ELM-perfect'] - x.ELMQ).median())


def cycles():
    C = R[(R.homes == 'panel') & (R.neurons == 3000)]
    y, J = (C.pivot(index=['home', 'tariff'], columns='controller', values=v) for v in ('cycles', 'cost_eur'))
    fam = y.index.get_level_values('tariff').map(family)
    for f, c in (('DynEU', 'RBS'), ('DynEU', 'ELMQ'), ('DynEU', 'LP-perfect'), ('SpotAU', 'LP-pred'), ('SpotAU', 'LP-perfect')):
        add('Battery use', f'equivalent full cycles a year, median, {f}, {c}', y[c][fam == f].median(), '.0f')
    for f, c in (('DynEU', 'RBS'), ('SpotAU', 'LP-perfect')):
        add('Battery use', f'saving per cycle (EUR), median, {f}, {c}', ((J['no battery'] - J[c]) / y[c])[fam == f].median())


def new_homes():
    w = '12 new homes, frozen settings'
    add(w, 'median eta, DynEU, RBS', med(N, 'RBS', 'DynEU'))
    add(w, 'median eta over all tariffs, ELM^Q', med(N, 'ELMQ'))
    add(w, 'p of ELM^Q against RBS, DynEU', p_text(paired_p(N[N.family == 'DynEU'], 'ELMQ', 'RBS')))


def network_size():
    """All sizes trained on the prices of 2025."""
    w = 'Network size, all tariffs'
    m = {(n, s): med(shares(s, n, campaign=True), 'ELMQ') for n in SIZES for s in ('panel', 'new')}
    for n in (3000, 20000):
        add(w, f'median eta of ELM^Q, panel, {n} neurons', m[n, 'panel'])
    gap = max(abs(m[n, 'panel'] - m[n, 'new']) for n in SIZES if n >= 300)
    add(w, 'largest gap between panel and new homes, 300 to 20k neurons (rounded up)', np.ceil(100 * gap) / 100)


def future_prices():
    w = 'ELM^Q-ahead, same price forecasts as LP-pred, panel'
    for f, c in (('SpotEU', 'ELMQ'), ('SpotEU', 'ELMQ-ahead'), ('SpotAU', 'ELMQ-ahead')):
        add(w, f'median eta, {f}, {c}', med(P, c, f))


def forecasts():
    S = SCORES[SCORES.home.isin([0] + PANEL)]
    m = S.groupby(['series', 'model', 'step'])[['nRMSE', 'NICE_Sigma']].median()
    gap = [abs(m.NICE_Sigma[s, 'MIMO', h] - m.NICE_Sigma[s, 'SISO', h]) for s in ('pv', 'demand', 'spot_AU') for h in (1, 12, 48)]
    gap += [abs(m.nRMSE[s, 'MIMO', h] - m.nRMSE[s, 'SISO', h]) for s in ('pv', 'demand') for h in (1, 12, 48)]
    add('Forecasts', 'largest gap between SISO and MIMO scores (rounded up)', np.ceil(100 * max(gap) - 1e-9) / 100)
    a = pd.read_csv(RESULTS / 'australia_2024_forecast.csv')
    a = a[a.NICE_Sigma < 1]
    add('Forecasts', 'first horizon where the Australian price forecast beats persistence (h)', a.step.min() / 2, 'g')


def forecast_error_cost():
    """Loss of eta of LP-pred when one forecast carries errors drawn from the first year (alpha = 1)."""
    C, _ = error_cost()
    m = C.groupby(['family', 'perturbed', 'alpha']).loss.median()
    w = 'Cost of the forecast errors, alpha = 1'
    for f, c in (('DynEU', 'demand'), ('DynEU', 'pv'), ('DynEU', 'all'), ('DynAU', 'prices'), ('DynAU', 'all'), ('SpotAU', 'prices'), ('SpotAU', 'all')):
        add(w, f'median loss of eta, {f}, {c}', m[f, c, 1.])
    add(w, 'median eta with perfect forecasts over 24 h, lowest family', error_cost()[1])
    for f in ('DynAU', 'SpotAU', 'DynEU'):
        add(w, f'loss with the real forecasts, {f}', 1 - med(P, 'LP-pred', f))
    # degraded errors against real errors: nRMSE averaged over the 48 steps, model chosen by validation as for the controllers
    E = pd.read_csv(CAMPAIGN / 'forecast_errors.csv.gz')
    Z = SCORES[SCORES.home.isin(PANEL) & SCORES.model.isin(['SISO', 'MIMO'])]
    for s, c in (('demand', 'nRMSE_demand'), ('pv', 'nRMSE_pv')):
        z = Z[Z.series == s].groupby(['home', 'model']).agg(e=('nRMSE', 'mean'), v=('validation_error', 'mean')).reset_index()
        add(w, f'nRMSE of the real forecasts, {s}', z.loc[z.groupby('home').v.idxmin()].e.median())
        add(w, f'nRMSE of the drawn errors, {s}', E[(E.perturbed == s) & (E.alpha == 1)][c].median())
    add(w, 'NICE_Sigma of the real forecasts, Australian spot price', pd.read_csv(RESULTS / 'australia_2024_forecast.csv').NICE_Sigma.mean())
    x = E[(E.perturbed == 'prices') & (E.alpha == 1) & (E.tariff == 'spot_AU/brut_AU')]
    add(w, 'NICE_Sigma of the drawn errors, Australian spot price', x.NICE_purchase.median())


def error_cost():
    """Loss of eta of every perturbed forecast, and lowest median eta of the perfect forecasts."""
    E = pd.read_csv(CAMPAIGN / 'forecast_errors.csv.gz')
    ref = E[E.perturbed.isin(['no battery', 'LP-perfect', 'perfect forecasts'])].pivot(index=['home', 'tariff'], columns='perturbed', values='cost_eur')
    gain = ref['no battery'] - ref['LP-perfect']
    ref, gain = ref[gain >= 1], gain[gain >= 1]
    C = E[~E.perturbed.isin(['no battery', 'LP-perfect', 'perfect forecasts', 'persistence'])].set_index(['home', 'tariff'])
    C = C.loc[C.index.isin(ref.index)]
    C['loss'] = (C.cost_eur - ref['perfect forecasts'].reindex(C.index)) / gain.reindex(C.index)
    C = C.reset_index()
    C['family'] = C.tariff.map(family)
    eta = (ref['no battery'] - ref['perfect forecasts']) / gain
    return C, eta.groupby(eta.index.get_level_values('tariff').map(family)).median().min()


def measured_step():
    L = pd.read_csv(RESULTS / 'lp_live.csv')
    L['family'] = L.tariff.map(family)
    for s in ('panel', 'new'):
        add('LP-live, measured demand and PV', f'median eta, DynEU, {s} homes', L[(L.family == 'DynEU') & (L.homes == s)].eta.median())
    add('LP-live, measured demand and PV', 'eta, SpotAU', L[L.family == 'SpotAU'].eta.median())
    d = pd.read_csv(RESULTS / 'price_summary.csv').set_index('quantity').value
    add('Dynamic German tariff', 'purchase price minus export price (EUR/kWh)', d['purchase minus export price'])
    S = pd.read_csv(RESULTS / 'checks' / 'sold_back_energy.csv')
    part = S['LP-pred_lost_eur'] / ((1 - S['LP-pred_eta']) * S.attainable)
    add('Dynamic German tariff, 24 homes', 'share of the loss of LP-pred due to battery energy sold back (%)', 100 * part.median(), '.0f')
    C = pd.read_csv(RESULTS / 'example_day.csv')
    v = np.maximum(np.maximum(C['battery_LP-pred'], 0) - np.maximum(C.net_demand, 0), 0)
    add('Example day, home 261', 'energy sold back by LP-pred (kWh)', v.sum(), '.1f')
    add('Example day, home 261', 'its export price (EUR/kWh)', np.average(C.export_price, weights=v))
    add('Example day, home 261', 'its value at home (EUR/kWh)', np.average(C.purchase_price, weights=v))


def pooling():
    T = pooled()
    G = groups()
    n = {h: len(G.get(h, [h])) for h in SCORES.home.unique() if h in G or h in set(T.home)}
    S = SCORES[SCORES.home.isin(n) & (SCORES.model == 'SISO') & (SCORES.step == 48)]
    e = S.groupby(['series', S.home.map(n)]).nRMSE.median()
    w = 'Pooled homes'
    add(w, 'number of groups', len(G), 'd')
    for s in ('demand', 'pv'):
        for k in (1, 24):
            add(w, f'median nRMSE 24 h ahead, {s}, {k} home{"s" * (k > 1)}', e[s, k])
    for c in ('RBS', 'LP-pred'):
        add(w, f'median eta, DynEU, {c}, 24 homes', med(T[T.n_homes == 24], c, 'DynEU'))


def predictability():
    """eta against the error of the demand forecast (30 min ahead), 24 homes and 49 groups, dynamic European tariffs."""
    T = predictability_table()
    w = 'Predictability of the demand, DynEU'
    x = np.log(T.demand_1)
    for c in ('RBS', 'ELMQ', 'LP-pred'):
        add(w, f'Spearman correlation of eta with the error, {c}', spearmanr(T.demand_1, T[c]).statistic)
        add(w, f'gain of eta when the error is halved, {c}', -np.polyfit(x, T[c], 1)[0] * np.log(2))
    ahead = (T['LP-pred'] > T.RBS) & (T['LP-pred'] > T.ELMQ)
    for k in (1, 4):
        add(w, f'cases where LP-pred is ahead of both others, {k} home{"s" * (k > 1)}', f'{ahead[T.n_homes == k].sum()} of {(T.n_homes == k).sum()}')


def predictability_table():
    """One row per home or group: annual demand (MWh), forecast errors (SISO) and mean eta over the dynamic European tariffs."""
    H = pd.read_csv(RESULTS / 'homes.csv').set_index('home').demand_kwh / 1000
    G = groups()
    T = pooled()
    T = T[T.family == 'DynEU'].groupby('home')[['RBS', 'ELMQ', 'LP-pred', 'n_homes']].mean()
    T['demand_mwh'] = [sum(H[m] for m in G.get(h, [h])) for h in T.index]
    e = SCORES[SCORES.model == 'SISO'].pivot(index='home', columns=['series', 'step'], values='nRMSE')
    for s in ('demand', 'pv'):
        for k in (1, 48):
            T[f'{s}_{k}'] = e[s][k].reindex(T.index)
    return T


def other_checks():
    q = pd.read_csv(RESULTS / 'checks' / 'more_pv.csv')
    w = 'PV multiplied by 4, dynamic German tariff, 24 homes'
    x = q[q.pv_factor == 4]
    for c in ('RBS', 'LP-pred'):
        add(w, f'median eta, {c}', x[c].median())
    add(w, 'homes where RBS is ahead of LP-pred', f'{(x.RBS > x["LP-pred"]).sum()} of {len(x)}')
    for c in ('PV', 'demand'):
        add(w, f'median loss of eta when only the {c} forecast is wrong', 1 - x[f'{c}_of_yesterday'].median())
    b = pd.read_csv(RESULTS / 'checks' / 'full_battery.csv')
    b = b[b.homes == 'panel']
    add('RBS, 12 panel homes', 'days when the battery is full, median home (%)', 100 * b.share_of_days_full.median(), '.1f')
    add('RBS, 12 panel homes', 'PV generation, median home (kWh a day)', b.pv_kwh_per_day.median(), '.1f')
    # prices repeated between training and test: what the controllers lose when the prices of the test weeks are hidden
    F = pd.read_csv(RESULTS / 'checks' / 'repeated_prices.csv').pivot(index=['home', 'tariff'], columns='variant', values='cost_eur')
    A = CAMPAIGN_RUNS
    A = A[(A.homes == 'panel') & (A.neurons == 3000)].pivot(index=['home', 'tariff'], columns='controller', values='cost_eur').loc[F.index]
    d = (F['prices never seen'] - F['prices seen']) / (A['no battery'] - A['LP-perfect'])
    d = d[~d.index.get_level_values('tariff').str.contains('AU')]
    w = 'Repeated prices'
    add(w, 'ELM^Q, European tariffs: median loss of eta when they are hidden', d.median())
    add(w, 'ELM^Q, European tariffs: largest loss of eta', d.max())
    add(w, 'ELM^Q, European tariffs: number of cases', f'{len(d)} cases, {d.index.get_level_values(0).nunique()} homes')
    x = pd.read_csv(RESULTS / 'checks' / 'repeated_prices_forecasts.csv')
    x = x[x.tariff == 'spot_AU/brut_AU'].set_index('variant').eta
    add(w, 'LP-pred, SpotAU: eta with the repeated prices', x['same training'])
    add(w, 'LP-pred, SpotAU: eta when they are hidden', x['prices never seen'])
    add(w, 'home 4 trained again on a PC: largest cost difference with the campaign (EUR)', (F['same training'] - A.ELMQ).abs().max(), '.0e')


if __name__ == '__main__':
    for f in (main_experiment, australia, cycles, new_homes, network_size, future_prices, forecasts, forecast_error_cost,
              measured_step, pooling, predictability, other_checks):
        f()
    T = pd.DataFrame(OUT, columns=['where', 'what', 'value'])
    T.to_csv(RESULTS / 'numbers.csv', index=False)
    print(T.to_string(max_colwidth=95))
