"""Figures of the paper, from the tables of results/ only (no price or home data needed).

Usage: python analysis/figures.py [prices results errors day predictability size graphical_abstract]
"""
import sys

import numpy as np
import pandas as pd
from matplotlib.lines import Line2D
from matplotlib.patches import Patch

from common import FAMILIES, FIGURES, RESULTS, SIZES, pooled, shares
from paper_numbers import error_cost, predictability_table
from style import AXIS, COLOR, GREY, GRID, INK, INK2, NAME, STYLE, WIDTH, grid, plt, save, title

# same 2 x 2 grid everywhere: columns = export price below or equal to the purchase price; rows = prices published a day
# ahead (Europe) or known after each step (Australia)
PANELS = [['DynEU', 'SpotEU'], ['DynAU', 'SpotAU']]
SUBTITLE = {'DynEU': 'export below purchase, published a day ahead', 'SpotEU': 'equal prices, published a day ahead',
            'DynAU': 'export below purchase, known after each step', 'SpotAU': 'equal prices, known after each step'}
QUARTERS = [0, .25, .5, .75, 1], ['0', '0.25', '0.50', '0.75', '1']


def note(ax, text, xy, dx=0, dy=0, **k):
    ax.annotate(text, xy, xytext=(dx, dy), textcoords='offset points', **{'fontsize': 7.5, 'annotation_clip': False, **k})


def prices():
    """Mean Australian spot price over the day, January to September."""
    C = pd.read_csv(RESULTS / 'spot_profiles_AU.csv')
    line = {2022: (GREY, .9), 2023: (GREY, .9), 2025: (GREY, .9), 2024: ('#6b7178', 1.4), 2026: (INK, 1.8)}
    fig, axs = plt.subplots(1, 2, figsize=(WIDTH, 2.35), sharey=True)
    for ax, region, name, letter in zip(axs, ['NSW1', 'SA1'], ['New South Wales', 'South Australia'], 'ab'):
        for year in [2022, 2023, 2025, 2024, 2026]:
            p = C[(C.region == region) & (C.year == year)].sort_values('half_hour')
            y, (c, lw) = p.price_aud_mwh.values, line[year]
            ax.plot((p.half_hour.values + .5) / 2, y, color=c, lw=lw, zorder=3 if year in (2024, 2026) else 2)
            if year in (2024, 2026):                         # gap between the evening peak and the midday low
                x = 25.1 if year == 2024 else 27.9
                ax.plot([x, x], [y.min(), y.max()], color=c, lw=lw, clip_on=False, solid_capstyle='butt')
                for v in (y.min(), y.max()):
                    ax.plot([x - .35, x + .35], [v, v], color=c, lw=lw, clip_on=False, solid_capstyle='butt')
                note(ax, f'{y.max() - y.min():.0f}', (x, y.max()), dy=3, ha='center', va='bottom', fontweight='bold', color=INK)
                note(ax, str(year), (x, -12), ha='center', va='top', fontsize=6.5, color=INK2)
        ax.axhline(0, color=AXIS, lw=.6, zorder=1)
        ax.set_xlim(0, 24)
        ax.set_xticks([0, 6, 12, 18, 24])
        ax.set_xlabel('hour of day')
        grid(ax)
        title(ax, letter, name)
    axs[0].set_ylabel('mean spot price (AUD/MWh)')
    lo, hi = axs[0].get_ylim()
    axs[0].set_ylim(lo - 25, hi)
    axs[0].legend(handles=[Line2D([], [], color=INK, lw=1.8, label='2026'), Line2D([], [], color='#6b7178', lw=1.4, label='2024'),
                           Line2D([], [], color=GREY, lw=.9, label='2022, 2023, 2025')],
                  loc='upper left', handlelength=1.6, borderaxespad=.2, labelspacing=.3)
    fig.subplots_adjust(left=.085, right=.91, top=.88, bottom=.17, wspace=.27)
    save(fig, FIGURES, 'prices')


def results():
    """Share of the attainable saving, one point per home and tariff."""
    S = {'panel': shares('panel'), 'new': shares('new')}
    controllers = ['RBS', 'ELMQ', 'LP-pred*', 'LP-pred']
    fig, axs = plt.subplots(2, 2, figsize=(WIDTH, 4.25), sharex=True, sharey=True)
    for i in range(2):
        for j in range(2):
            ax, f = axs[i, j], PANELS[i][j]
            med = {(s, c): T[T.family == f][c].median() for s, T in S.items() for c in controllers}
            best = {s: max(round(med[s, c], 2) for c in controllers) for s in S}
            for r, c in enumerate(controllers):
                for (s, T), dy, x in zip(S.items(), (-.19, .19), (1.07, 1.195)):
                    v = T[T.family == f][c].values
                    jitter = np.resize([0, .055, -.055], len(v))[np.argsort(np.argsort(v, kind='stable'))]
                    ax.scatter(v, r + dy + jitter, s=9, lw=.7, zorder=3, clip_on=False, alpha=.75,
                               facecolor=COLOR[c] if s == 'panel' else 'white', edgecolor=COLOR[c])
                    m = med[s, c]
                    ax.plot([m, m], [r + dy - .17, r + dy + .17], color=INK, lw=2, zorder=4, solid_capstyle='butt')
                    bold = round(m, 2) == best[s]
                    ax.annotate(f'{m:.2f}', (x, r), xycoords=('axes fraction', 'data'), ha='center', va='center', fontsize=7.2,
                                annotation_clip=False, color=INK if bold else INK2, fontweight='bold' if bold else 'normal')
            for x, t in ((1.07, 'panel'), (1.195, 'new')):
                ax.annotate(t, (x, -.62), xycoords=('axes fraction', 'data'), ha='center', va='center', fontsize=6.3, color=INK2,
                            annotation_clip=False)
            title(ax, 'abcd'[2 * i + j], FAMILIES[f], SUBTITLE[f])
            ax.set_ylim(3.55, -.55)
            ax.set_xlim(-.1, 1.02)
            ax.set_yticks(range(4), [NAME[c] for c in controllers])
            ax.tick_params(axis='y', labelcolor=INK, labelsize=7.5)
            ax.set_xticks(*QUARTERS)
            ax.spines['left'].set_visible(False)
            grid(ax, 'x')
            for y in (.5, 1.5, 2.5):
                ax.axhline(y, color=GRID, lw=.6, zorder=0)
            ax.axvline(0, color=AXIS, lw=.6, zorder=1)
            if i == 1:
                ax.set_xlabel(r'share $\eta$ of the attainable saving')
    fig.legend(handles=[Line2D([], [], ls='', marker='o', ms=3.6, mfc=INK2, mec=INK2, label='12 panel homes'),
                        Line2D([], [], ls='', marker='o', ms=3.6, mfc='white', mec=INK2, label='12 new homes'),
                        Line2D([], [], ls='', marker='|', ms=7, mew=2, color=INK, label='median')],
               loc='lower center', ncol=3, bbox_to_anchor=(.5, 0), handletextpad=.3, columnspacing=2)
    fig.subplots_adjust(left=.092, right=.915, top=.915, bottom=.14, wspace=.40, hspace=.42)
    save(fig, FIGURES, 'results')


def errors():
    """Loss of eta caused by the error of each forecast, one at a time, then all together."""
    m = error_cost()[0].groupby(['family', 'perturbed', 'alpha']).loss.median()
    P = shares('panel')
    real = {f: 1 - P[P.family == f]['LP-pred'].median() for f in FAMILIES}
    rows = [('demand', 'demand'), ('pv', 'PV'), ('prices', 'prices'), ('all', 'all three')]
    why = {('DynEU', 'prices'): 'published', ('SpotEU', 'prices'): 'published',
           **{(f, c): 'no effect: equal prices' for f in ('SpotEU', 'SpotAU') for c in ('demand', 'pv')}}
    fig, axs = plt.subplots(2, 2, figsize=(WIDTH, 3.3), sharex=True, sharey=True)
    for i in range(2):
        for j in range(2):
            ax, f = axs[i, j], PANELS[i][j]
            for r, (c, _) in enumerate(rows):
                a, b, color = m[f, c, 1.], m[f, c, 2.], COLOR['LP-pred'] if c != 'all' else '#7d848b'
                if a >= .005:
                    ax.barh(r, b, height=.5, color=color, alpha=.25, lw=0, zorder=2)
                    ax.barh(r, a, height=.5, color=color, lw=0, zorder=3)
                    end = max(b, real[f] + .012 if c == 'all' else 0)
                    note(ax, f'{a:.2f}', (end, r), 5, ha='left', va='center', fontweight='bold')
                    note(ax, f'{b:.2f}', (end, r), 23, ha='left', va='center', fontsize=7, color=INK2)
                else:
                    note(ax, '0' + (f'  {why[f, c]}' if (f, c) in why else ''), (0, r), 5, ha='left', va='center', fontsize=7.2, color=INK2)
            if real[f] > .02:
                ax.plot(real[f], 3, marker='D', ms=4, mfc='white', mec=INK, mew=1, zorder=5, ls='')
            title(ax, 'abcd'[2 * i + j], FAMILIES[f], SUBTITLE[f])
            ax.set_ylim(3.6, -.6)
            ax.set_xlim(0, 1)
            ax.set_yticks(range(4), [n for _, n in rows])
            ax.tick_params(axis='y', labelcolor=INK, labelsize=7.5)
            ax.set_xticks(*QUARTERS)
            grid(ax, 'x')
            if i == 1:
                ax.set_xlabel(r'loss of $\eta$')
    fig.legend(handles=[Patch(fc=COLOR['LP-pred'], label='errors drawn from the first year (bold)'),
                        Patch(fc=COLOR['LP-pred'], alpha=.25, label='the same errors, doubled'),
                        Line2D([], [], ls='', marker='D', ms=4, mfc='white', mec=INK, mew=1, label='loss with the real forecasts')],
               loc='lower center', ncol=3, bbox_to_anchor=(.5, 0), handlelength=1.1, handleheight=.8, handletextpad=.5, columnspacing=2)
    fig.subplots_adjust(left=.092, right=.95, top=.895, bottom=.18, wspace=.24, hspace=.55)
    save(fig, FIGURES, 'errors')


def day():
    """A real day: home 261 (closest to the medians of the 24 homes), 15 May 2013 (loss of LP-pred closest to its mean)."""
    C = pd.read_csv(RESULTS / 'example_day.csv')
    mean_price = pd.read_csv(RESULTS / 'price_summary.csv').set_index('quantity').value['mean purchase price']
    edges, net = np.arange(49) / 2, C.net_demand.values
    cost = {}
    for c in ('RBS', 'LP-pred', 'LP-perfect'):
        b, g = C[f'battery_{c}'].values, C[f'grid_{c}'].values
        stored = np.where(b > 0, -b / .95, -b * .95).sum()
        cost[c] = np.sum(C.purchase_price * np.maximum(g, 0) - C.export_price * np.maximum(-g, 0)) - .95 * mean_price * stored
    up = lambda v: np.r_[v, v[-1]]
    fig, axs = plt.subplots(1, 2, figsize=(WIDTH, 2.6), sharey=True)
    for ax, c, letter, text in zip(axs, ('LP-pred', 'RBS'), 'ab',
                                   ('LP-pred supplies the forecast demand', 'RBS supplies the measured demand')):
        b = C[f'battery_{c}'].values
        high, low = np.maximum(b, 0), np.maximum(net, 0)
        sold, bought = high > low + 1e-9, low > high + 1e-9
        ax.fill_between(edges, up(low), up(np.where(sold, high, low)), step='post', color='#dc3c3d', alpha=.38, lw=0, zorder=1)
        ax.fill_between(edges, up(np.where(bought, high, low)), up(low), step='post', color='#d3d7db', lw=0, zorder=1)
        ax.axhline(0, color=AXIS, lw=.6, zorder=2)
        ax.stairs(b, edges, color=COLOR[c], lw=2.4, zorder=3, baseline=None)
        ax.stairs(net, edges, color=INK, lw=1, zorder=4, baseline=None)
        ax.set_xlim(0, 24)
        ax.set_xticks([0, 6, 12, 18, 24])
        ax.set_ylim(-.3, .345)
        ax.set_yticks([-.2, 0, .2], ['\N{MINUS SIGN}0.2', '0', '0.2'])
        ax.set_xlabel('hour of day')
        grid(ax)
        title(ax, letter, text, f'cost of the day {cost[c]:.2f} € (perfect foresight {cost["LP-perfect"]:.2f} €)')
        ax.annotate('PV surplus\nstored', (12.2, -.085), ha='center', va='center', fontsize=6.8, color=INK2, linespacing=1.2)
        ax.annotate('bought from the grid', (4, .15), ha='center', va='bottom', fontsize=6.8, color=INK2)
    v = np.maximum(np.maximum(C['battery_LP-pred'], 0) - np.maximum(net, 0), 0)
    axs[0].annotate(f'{v.sum():.1f} kWh sold back at {np.average(C.export_price, weights=v):.2f} €/kWh,\n'
                    f'worth {np.average(C.purchase_price, weights=v):.2f} €/kWh at home', (23.8, .335), fontsize=6.8, color=INK,
                    ha='right', va='top', linespacing=1.2)
    axs[0].annotate('empty', (23, .125), fontsize=6.8, color=INK2, ha='center', va='bottom')
    axs[0].set_ylabel('energy per half-hour (kWh)')
    fig.legend(handles=[Line2D([], [], color=INK, lw=1, label='measured demand minus PV'),
                        Line2D([], [], color=COLOR['LP-pred'], lw=2.4, label='battery, LP-pred'),
                        Line2D([], [], color=COLOR['RBS'], lw=2.4, label='battery, RBS')],
               loc='lower center', ncol=3, bbox_to_anchor=(.5, 0), handlelength=1.8, columnspacing=2)
    fig.subplots_adjust(left=.085, right=.985, top=.835, bottom=.265, wspace=.08)
    save(fig, FIGURES, 'day')


def predictability():
    """Pooled homes: demand gets easier to forecast, and LP-pred follows."""
    T = predictability_table()
    one, many = T[T.n_homes == 1], T[T.n_homes > 1]
    sizes = sorted(T.n_homes.unique())
    x = np.log(T.demand_1)
    fig = plt.figure(figsize=(WIDTH, 4.75))
    g1 = fig.add_gridspec(1, 2, left=.085, right=.92, top=.95, bottom=.61, wspace=.36)
    g2 = fig.add_gridspec(1, 3, left=.085, right=.985, top=.42, bottom=.085, wspace=.12)
    # (a) the larger the demand, the easier the forecast; line: error proportional to 1 / sqrt(demand)
    ax = fig.add_subplot(g1[0])
    b, u = np.exp(np.mean(x + .5 * np.log(T.demand_mwh))), np.array([2.6, 185.])
    ax.plot(u, b * u ** -.5, color=GREY, lw=1.2, zorder=1)
    note(ax, '4 times more demand,\nerror divided by 2', (24, b * 24 ** -.5), 12, 15, fontsize=6.8, color=INK2, ha='left', va='bottom', linespacing=1.2)
    ax.scatter(one.demand_mwh, one.demand_1, s=14, fc='white', ec=INK, lw=.8, zorder=3)
    ax.scatter(many.demand_mwh, many.demand_1, s=18, fc=INK, ec='white', lw=.5, zorder=3)
    q = T[T.n_homes == 24].iloc[0]
    note(ax, '24 homes', (q.demand_mwh, q.demand_1), 4, 5, ha='center', va='bottom', fontsize=6.8, color=INK2)
    ax.set_xscale('log'), ax.set_yscale('log')
    ax.set_xticks([3, 10, 30, 100], ['3', '10', '30', '100'])
    ax.set_yticks([.2, .5, 1], ['0.2', '0.5', '1.0'])
    ax.minorticks_off()
    ax.set_xlabel('annual demand (MWh)')
    ax.set_ylabel('nRMSE of the demand forecast')
    grid(ax, 'both')
    title(ax, 'a', 'A larger demand is easier to forecast')
    ax.legend(handles=[Line2D([], [], ls='', marker='o', ms=3.8, mfc='white', mec=INK, mew=.8, label='24 single homes'),
                       Line2D([], [], ls='', marker='o', ms=4.4, mfc=INK, mec='white', label='49 pooled groups')],
              loc='lower left', handletextpad=.2, labelspacing=.3, borderaxespad=.1)
    # (b) errors 24 h ahead against the number of pooled homes
    ax = fig.add_subplot(g1[1])
    for c, name, color, dy in (('pv_48', 'PV', '#a3700a', -11), ('demand_48', 'demand', INK, 7)):
        v = T.groupby('n_homes')[c].median()
        ax.plot(sizes, v, color=color, marker='o', ms=4.4, mec='white', mew=.7)
        note(ax, name, (24, v.iloc[-1]), 6, 4, va='center', fontsize=7.2)
        note(ax, f'{v.iloc[-1]:.2f}', (24, v.iloc[-1]), 6, -5, va='center', fontsize=7.2)
        note(ax, f'{v.iloc[0]:.2f}', (1, v.iloc[0]), 0, dy, va='center', ha='center', fontsize=7.2)
    ax.set_ylim(0, 1)
    ax.set_yticks(*QUARTERS)
    ax.set_xscale('log')
    ax.set_xlim(.8, 26)
    ax.set_xticks(sizes, [f'{k:.0f}' for k in sizes])
    ax.minorticks_off()
    ax.set_xlabel('number of pooled homes, $n_g$')
    ax.set_ylabel('nRMSE, 24 h ahead')
    grid(ax)
    title(ax, 'b', 'Pooling smooths demand, not the weather')
    # (c)-(e) eta against the error, dynamic European tariffs
    for r, c in enumerate(['RBS', 'ELMQ', 'LP-pred']):
        ax = fig.add_subplot(g2[r])
        p, u = np.polyfit(x, T[c], 1), np.array([1.5, .145])
        ax.plot(u, np.polyval(p, np.log(u)), color=GREY, lw=1.2, zorder=1)
        ax.scatter(one.demand_1, one[c], s=14, fc='white', ec=COLOR[c], lw=.9, zorder=3)
        ax.scatter(many.demand_1, many[c], s=18, fc=COLOR[c], ec='white', lw=.5, zorder=4)
        ax.set_xscale('log')
        ax.set_xlim(1.62, .135)                              # reversed axis: more predictable to the right
        ax.set_xticks([1, .5, .2], ['1.0', '0.5', '0.2'])
        ax.minorticks_off()
        ax.set_ylim(0, 1)
        ax.set_yticks(QUARTERS[0], QUARTERS[1] if r == 0 else [''] * 5)
        ax.set_xlabel(r'nRMSE (more predictable $\rightarrow$)')
        if r == 0:
            ax.set_ylabel(r'$\eta$, dynamic tariffs, Europe')
        if c == 'LP-pred':
            note(ax, '24 homes', (q.demand_1, q[c]), 4, 7, ha='right', va='bottom', fontsize=6.8, color=INK2)
        grid(ax, 'both')
        title(ax, 'cde'[r], NAME[c], f'+{-p[0] * np.log(2):.2f} when the error is halved')
    save(fig, FIGURES, 'predictability')


def size():
    """Median eta against the number of hidden neurons."""
    S = {(n, s): shares(s, n, campaign=True) for n in SIZES for s in ('panel', 'new')}         # all sizes: prices of 2025
    P = shares('panel')
    med = lambda T, c, f: (T if f == 'All' else T[T.family == f])[c].median()
    fig, axs = plt.subplots(1, 3, figsize=(WIDTH, 2.45), sharey=True)
    for k, (ax, f, name) in enumerate(zip(axs, ['All', 'SpotEU', 'SpotAU'], ['All tariffs', FAMILIES['SpotEU'], FAMILIES['SpotAU']])):
        ax.axvline(3000, color=GRID, lw=5, zorder=0)
        for c in ('LP-pred', 'RBS'):
            v, left = med(P, c, f), c == 'LP-pred'
            ax.axhline(v, color=COLOR[c], lw=1.2, ls=(0, (5, 3)), zorder=1)
            ax.annotate(c, (21 if left else 26000, v), xytext=(1, 2.5), textcoords='offset points', va='bottom',
                        ha='left' if left else 'right', fontsize=6.8, color=INK2)
        for c in ('ELMQ-ahead', 'ELMQ'):
            for s, face in (('panel', COLOR[c]), ('new', 'white')):
                ax.plot(SIZES, [med(S[n, s], c, f) for n in SIZES], color=COLOR[c], lw=1.4, marker='o', ms=4, mec=COLOR[c], mew=.9,
                        mfc=face, zorder=3 if c == 'ELMQ' else 2)
        ax.set_xscale('log')
        ax.set_xlim(19, 27000)
        ax.set_xticks([30, 300, 3000, 20000], ['30', '300', '3k', '20k'])
        ax.minorticks_off()
        ax.set_ylim(0, 1.08)
        ax.set_yticks(*QUARTERS)
        ax.set_xlabel('hidden neurons, $N_h$')
        grid(ax)
        title(ax, 'abc'[k], name)
    axs[0].set_ylabel(r'median $\eta$')
    fig.legend(handles=[Line2D([], [], color=COLOR[c], lw=1.4, marker='o', ms=4, mec=COLOR[c], mew=.9, mfc=face, label=f'{NAME[c]}, {n}')
                        for c in ('ELMQ', 'ELMQ-ahead') for n, face in (('panel', COLOR[c]), ('new homes', 'white'))],
               loc='lower center', ncol=4, bbox_to_anchor=(.5, 0), handlelength=2, columnspacing=1.6)
    fig.subplots_adjust(left=.085, right=.985, top=.89, bottom=.27, wspace=.12)
    save(fig, FIGURES, 'size')


def graphical_abstract():
    P, A = shares('panel'), pooled()
    answer = {'DynEU': 'No: a simple rule does better', 'SpotEU': 'Not needed: prices are published',
              'DynAU': 'No: a learned policy does better', 'SpotAU': 'Optional: learning does about as well'}
    plt.rcParams['font.size'] = 8
    fig = plt.figure(figsize=(WIDTH, 3.05))
    fig.text(.012, .972, 'When does forecasting pay off for a home PV-battery system?', fontsize=11.5, fontweight='bold', va='top')
    fig.text(.012, .872, 'Median share of the attainable saving, 12 homes near Sydney, one test year', fontsize=7.5, color=INK2, va='top')
    x0, w, y0, h = [.125, .435], .275, [.445, .085], .235
    for j, t in enumerate(('Export paid less than purchase', 'Equal purchase and export prices')):
        fig.text(x0[j] - .067, .775, t, fontsize=8, fontweight='bold', va='bottom')
    for i, t in enumerate(('Prices published\na day ahead', 'Prices known\nafter each step')):
        fig.text(.012, y0[i] + h / 2, t, fontsize=7.5, fontweight='bold', va='center', ha='left', rotation=90, multialignment='center', linespacing=1.15)
    for i in range(2):
        for j in range(2):
            f, ax = PANELS[i][j], fig.add_axes([x0[j], y0[i], w, h])
            v = {c: P[P.family == f][c].median() for c in ('RBS', 'ELMQ', 'LP-pred')}
            for r, (c, m) in enumerate(v.items()):
                ax.barh(r, m, height=.62, color=COLOR[c], lw=0)
                note(ax, f'{m:.2f}', (m, r), 3, va='center', fontweight='bold' if m == max(v.values()) else 'normal')
                note(ax, NAME[c], (0, r), -4, va='center', ha='right')
            ax.set_xlim(0, 1.12)
            ax.set_ylim(2.5, -.5)
            ax.set_xticks([]), ax.set_yticks([])
            ax.spines['bottom'].set_visible(False)
            ax.annotate(answer[f], (0, 1), xycoords='axes fraction', xytext=(-31, 4), textcoords='offset points', fontsize=7.5, va='bottom', color=INK)
    ax = fig.add_axes([.795, .19, .115, .49])
    m = A[A.family == 'DynEU'].groupby('n_homes')[['RBS', 'LP-pred']].median()
    fig.text(.765, .775, 'Pooled homes', fontsize=8, fontweight='bold', va='bottom')
    fig.text(.765, .70, 'Yes: demand is predictable', fontsize=7.5, va='bottom', color=INK)
    for c in m:
        ax.plot([0, 1], [m[c][1], m[c][24]], color=COLOR[c], lw=2, marker='o', ms=5.5, mec='white', mew=.8)
        note(ax, f'{m[c][24]:.2f}', (1, m[c][24]), 6, va='center', fontweight='bold' if c == 'LP-pred' else 'normal')
        note(ax, f'{m[c][1]:.2f}', (0, m[c][1]), -6, va='center', ha='right')
    note(ax, 'RBS', (0, m['RBS'][1]), 0, 6, ha='center')
    note(ax, 'LP-pred', (0, m['LP-pred'][1]), 2, -11, ha='center')
    ax.set_xlim(-.12, 1.12)
    ax.set_ylim(.38, .88)
    ax.set_yticks([])
    ax.spines['left'].set_visible(False)
    ax.set_xticks([0, 1], ['1 home', '24 homes'])
    ax.tick_params(axis='x', labelcolor=INK, labelsize=7.5)
    fig.text(.765, .085, 'dynamic tariffs, Europe', fontsize=7, va='top', color=INK2)
    save(fig, FIGURES, 'graphical_abstract')


if __name__ == '__main__':
    for f in sys.argv[1:] or ['prices', 'results', 'errors', 'day', 'predictability', 'size', 'graphical_abstract']:
        with plt.rc_context(STYLE):
            globals()[f]()
