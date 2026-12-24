"""Tables of results of the paper (LaTeX) and the medians tariff by tariff (CSV).

Output: tables/results.tex, tables/forecasts.tex, tables/medians_by_tariff.csv
Usage:  python analysis/tables.py
"""
import numpy as np
import pandas as pd

from common import CAMPAIGN, RESULTS, TABLES, TARIFFS, paired_p, shares

COMPARED = ['RBS', 'RBS-causal', 'ELMQ', 'LP-pred', 'LP-pred*']
VARIANTS = ['LP-live', 'ELM-pred*', 'ELM-pred', 'ELM-perfect', 'ELMQ-ahead']
LATEX = {'RBS-causal': r'\texttt{RBS}-causal', 'RBS': r'\texttt{RBS}', 'ELMQ': r'\texttt{ELM}$^{Q}$',
         'ELMQ-ahead': r'\texttt{ELM}$^{Q}$-ahead', 'ELM-pred*': r'\texttt{ELM}-pred$^{*}$', 'ELM-pred': r'\texttt{ELM}-pred',
         'ELM-perfect': r'\texttt{ELM}-perfect', 'LP-pred*': r'\texttt{LP}-pred$^{*}$', 'LP-pred': r'\texttt{LP}-pred',
         'LP-live': r'\texttt{LP}-live'}
COLUMNS = {'DynEU': [t for t in TARIFFS if t.startswith('dyn') and 'AU' not in t],
           'SpotEU': [t for t in TARIFFS if t.startswith('spot') and 'AU' not in t],
           'DynAU': ['dyn_AU/spot_AU'], 'SpotAU': ['spot_AU/brut_AU'], 'All': TARIFFS}


def table_with_live(homes):
    T = shares(homes)
    L = pd.read_csv(RESULTS / 'lp_live.csv').set_index(['home', 'tariff']).eta
    T['LP-live'] = L.reindex(pd.MultiIndex.from_frame(T[['home', 'tariff']])).values
    assert T['LP-live'].notna().all()
    return T


def p_text(p):
    return '--' if not np.isfinite(p) else r'$<$0.001' if p < 1e-3 else f'{p:.2f}' if p >= .01 else f'{p:.3f}'


def results():
    S = {'P': table_with_live('panel'), 'N': table_with_live('new')}
    cut = lambda j, k: S[j][S[j].tariff.isin(COLUMNS[k])]
    cells = [(k, j) for k in COLUMNS for j in 'PN']
    line = [r'\begin{table}[t]', r'\centering', r'\footnotesize', r'\setlength{\tabcolsep}{6pt}',
            r'\caption{Median $\eta$ on the 12 panel homes (P) and on the 12 new homes (N). Bold: best of the five compared '
            r'controllers. Attainable: median saving of \texttt{LP}-perfect. $p$: two-sided paired Wilcoxon test of '
            r'\texttt{ELM}$^{Q}$ against the named controller, one pair per home; not given for spot-only tariffs, where all homes '
            r'face the same prices. $^{\dagger}$Trained on the prices of 2025 for the Australian tariffs too '
            r'(Section~\ref{sec:protocol}).}',
            r'\label{tab:resultats}', r'\begin{tabular}{@{}l' + 'rr' * len(COLUMNS) + '@{}}', r'\toprule',
            r' & \multicolumn{4}{c}{Europe} & \multicolumn{4}{c}{Australia} & \multicolumn{2}{c}{All tariffs} \\',
            r'\cmidrule(lr){2-5}\cmidrule(lr){6-9}\cmidrule(l){10-11}',
            r' & \multicolumn{2}{c}{Dynamic} & \multicolumn{2}{c}{Spot only} & \multicolumn{2}{c}{Dynamic} & \multicolumn{2}{c}{Spot only} & & \\',
            r'\cmidrule(lr){2-3}\cmidrule(lr){4-5}\cmidrule(lr){6-7}\cmidrule(lr){8-9}',
            'Controller' + ' & P & N' * len(COLUMNS) + r' \\', r'\midrule']
    for block in (COMPARED, VARIANTS):
        if block is VARIANTS:
            line += [r'\midrule', rf'\multicolumn{{{1 + len(cells)}}}{{@{{}}l}}{{\textit{{Diagnostic variants}}}} \\']
        for c in block:
            row = []
            for k, j in cells:
                m = f'{cut(j, k)[c].median():.2f}'
                best = block is COMPARED and m == max(f'{cut(j, k)[o].median():.2f}' for o in COMPARED)
                row.append(r'\textbf{' + m + '}' if best else m)
            dagger = r'$^{\dagger}$' if block is VARIANTS and c != 'LP-live' else ''
            line.append(LATEX[c] + dagger + ' & ' + ' & '.join(row) + r' \\')
    line += [r'\midrule', r'Attainable, \texteuro{} a year & ' + ' & '.join(f'{cut(j, k).attainable.median():.0f}' for k, j in cells) + r' \\']
    for o in ('RBS', 'LP-pred'):
        p = [paired_p(cut(j, k), 'ELMQ', o) if k.startswith('Dyn') else np.nan for k, j in cells]
        line.append(r'$p$, against ' + LATEX[o] + ' & ' + ' & '.join(map(p_text, p)) + r' \\')
    line += [r'\bottomrule', r'\end{tabular}', r'\end{table}']
    (TABLES / 'results.tex').write_text('\n'.join(line) + '\n', encoding='utf-8')

    rows = {**{t.split('/')[0].replace('dyn', 'dynamic'): [t] for t in TARIFFS},
            'dynamic_Europe': COLUMNS['DynEU'], 'spot_Europe': COLUMNS['SpotEU'], 'all': TARIFFS}
    order = ['dynamic_DE', 'dynamic_FR', 'dynamic_ES', 'dynamic_Europe', 'dynamic_AU', 'spot_DE', 'spot_FR', 'spot_ES', 'spot_Europe', 'spot_AU', 'all']
    out = []
    for j, T in S.items():
        for c in COMPARED + VARIANTS + ['attainable']:
            out.append({'homes': {'P': 'panel', 'N': 'new'}[j], 'controller': 'attainable (EUR a year)' if c == 'attainable' else c,
                        **{k: round(T[T.tariff.isin(rows[k])][c].median(), 4 if c != 'attainable' else 1) for k in order}})
    pd.DataFrame(out).to_csv(TABLES / 'medians_by_tariff.csv', index=False)


def forecasts():
    D = pd.read_csv(CAMPAIGN / 'forecast_scores.csv.gz')
    AU = pd.read_csv(RESULTS / 'australia_2024_forecast.csv').set_index('step').NICE_Sigma       # trained on the prices of 2024
    homes = sorted(shares('panel').home.unique())
    m = D[D.home.isin([0] + homes)].groupby(['series', 'model', 'step'])[['nRMSE', 'NICE_Sigma']].median()
    v = D[(D.step == 1) & D.model.isin(['SISO', 'MIMO'])].set_index(['home', 'series', 'model']).validation_error
    names = {'pv': r'\texttt{PV}', 'demand': 'Demand', **{f'spot_{z}': f'Spot price {z}' for z in ('AU', 'DE', 'FR', 'ES')}}
    steps = {1: '0.5', 12: '6', 48: '24'}
    line = [r'\begin{table}[!ht]', r'\centering', r'\footnotesize', r'\setlength{\tabcolsep}{5pt}',
            rf'\caption{{Forecast errors over the test year at three horizons: \texttt{{nRMSE}} of the \texttt{{ELM}} and of persistence '
            r'(Pers.), and $\texttt{NICE}^{\Sigma}$ (below 1: better than persistence). One model per series (\texttt{SISO}), '
            rf'median over the {len(homes)} panel homes. Retained: homes for which \texttt{{SISO}} feeds the controllers. '
            r'Spot price AU: trained on the prices of 2024.}',
            r'\label{tab:forecasts}', r'\begin{tabular}{@{}l' + 'rrr' * len(steps) + 'r@{}}', r'\toprule',
            ' & ' + ' & '.join(rf'\multicolumn{{3}}{{c}}{{{h}~h ahead}}' for h in steps.values()) + r' & \\',
            ''.join(rf'\cmidrule(lr){{{2 + 3 * i}-{4 + 3 * i}}}' for i in range(len(steps))),
            r'Series' + r' & \texttt{ELM} & Pers. & $\texttt{NICE}^{\Sigma}$' * len(steps) + r' & Retained \\', r'\midrule']
    for s, name in names.items():
        row = []
        for h in steps:
            row += ['--', '--'] if s.startswith('spot') else [f'{m.nRMSE[s, "SISO", h]:.2f}', f'{m.nRMSE[s, "persistence", h]:.2f}']
            row.append(f'{(AU[h] if s == "spot_AU" else m.NICE_Sigma[s, "SISO", h]):.2f}')
        if s in ('pv', 'demand'):                             # SISO kept unless MIMO has the lower validation error
            siso = sum(v[h, s, 'MIMO'] >= v[h, s, 'SISO'] for h in homes)
            row.append(f'{siso} of {len(homes)}')
        else:
            row.append('all')
        line.append(name + ' & ' + ' & '.join(row) + r' \\')
    line += [r'\bottomrule', r'\end{tabular}', r'\end{table}']
    (TABLES / 'forecasts.tex').write_text('\n'.join(line) + '\n', encoding='utf-8')


if __name__ == '__main__':
    TABLES.mkdir(exist_ok=True)
    results()
    forecasts()
    print('tables written in', TABLES)
