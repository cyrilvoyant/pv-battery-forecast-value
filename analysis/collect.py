"""Gathers the outputs of the MATLAB campaign (one CSV per task) into four tidy tables.

Input:  results/runs/, written by code/campaign (E1_Nh*, E1conf_Nh*, E1futur_Nh*, E1futurconf_Nh*, E1agreg_Nh5000,
        E2x, selection, selection_futur, scores_previsions.csv)
Output: results/campaign/runs.csv.gz              cost and cycles of every controller, home and tariff
        results/campaign/forecast_errors.csv.gz   LP-pred with perturbed forecasts, one forecast at a time
        results/campaign/selection.csv.gz         validation cost of every setting of ELM^Q
        results/campaign/settings.csv             setting kept for each network size
        results/campaign/forecast_scores.csv.gz   scores of the forecasts at the 48 horizons

Usage: python analysis/collect.py [folder of the campaign]
"""
import re
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import pandas as pd

from common import CAMPAIGN, ROOT

SOURCE = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'results' / 'runs'
CONTROLLER = {'sans_stockage': 'no battery', 'ELMQ-futur': 'ELMQ-ahead'}
SERIES = {'load': 'demand', 'pv': 'pv'}
FACTOR = {'sans_stockage': 'no battery', 'parfait': 'perfect forecasts', 'persistance': 'persistence', 'load': 'demand',
          'pv': 'pv', 'prix': 'prices', 'achat': 'purchase price', 'vente': 'export price', 'tout': 'all'}


def read(files):
    with ThreadPoolExecutor(8) as ex:
        return pd.concat(ex.map(pd.read_csv, sorted(files)), ignore_index=True)


def write(T, name):
    CAMPAIGN.mkdir(parents=True, exist_ok=True)
    T.to_csv(CAMPAIGN / name, index=False, float_format='%.8g',
             **({'compression': {'method': 'gzip', 'mtime': 0}} if name.endswith('.gz') else {}))
    print(f'{name}: {len(T)} rows')


def runs():
    out = []
    for d in sorted(SOURCE.glob('E1*_Nh*')):
        kind, neurons = re.fullmatch(r'E1(agreg|conf|futur|futurconf|)_Nh(\d+)', d.name).groups()
        T = read(d.glob('*.csv'))
        T['homes'] = {'agreg': 'group', 'conf': 'new', 'futurconf': 'new'}.get(kind, 'panel')
        T['neurons'] = int(neurons)
        out.append(T)
    T = pd.concat(out, ignore_index=True)
    T['home'] = T.config.str.extract(r'ausgrid_(\d+)')[0].astype(int)
    T['controller'] = T.controleur.replace(CONTROLLER)
    T['decision_ms'] = 1000 * T.t_decision_median_s
    T = T.rename(columns={'tarif': 'tariff', 'cout': 'cost_eur', 'cout_brut': 'cost_without_stored_energy_eur',
                          'cycles_stock': 'cycles', 't_apprentissage_s': 'training_s', 'solveur': 'solver',
                          'param_stockes': 'parameters_stored', 'param_ajustables': 'parameters_fitted'})
    key = ['homes', 'home', 'tariff', 'neurons', 'controller']
    assert not T.duplicated(key).any()
    write(T.sort_values(key)[key + ['cost_eur', 'cost_without_stored_energy_eur', 'cycles', 'training_s', 'decision_ms',
                                    'parameters_stored', 'parameters_fitted', 'solver']], 'runs.csv.gz')


def forecast_errors():
    T = read((SOURCE / 'E2x').glob('e2_*.csv')).drop_duplicates(['config', 'facteur', 'niveau_s'])
    # spot-only tariffs: purchase price = export price, never perturbed separately
    T = T[~(T.tarif.str.startswith('spot_') & T.facteur.isin(['achat', 'vente']))]
    T['home'] = T.config.str.extract(r'ausgrid_(\d+)')[0].astype(int)
    T['perturbed'] = T.facteur.replace(FACTOR)
    T = T.rename(columns={'tarif': 'tariff', 'niveau_s': 'alpha', 'cout': 'cost_eur', 'nRMSE_pv_moy': 'nRMSE_pv',
                          'nRMSE_load_moy': 'nRMSE_demand', 'NICE_achat': 'NICE_purchase', 'NICE_vente': 'NICE_export'})
    key = ['home', 'tariff', 'perturbed', 'alpha']
    write(T.sort_values(key)[key + ['cost_eur', 'nRMSE_pv', 'nRMSE_demand', 'NICE_purchase', 'NICE_export']],
          'forecast_errors.csv.gz')


def selection():
    S, K = [], []
    for d, c in (('selection', 'ELMQ'), ('selection_futur', 'ELMQ-ahead')):
        S.append(read((SOURCE / d).glob('sel_Nh*.csv')).assign(controller=c))
        K.append(read((SOURCE / d).glob('reglage_Nh*.csv')).assign(controller=c))
    names = {'Nh': 'neurons', 'foyer': 'home', 'tarif': 'tariff', 'graine': 'seed', 'cout_validation': 'validation_cost_eur',
             'rang': 'mean_rank', 'rang_second': 'second_mean_rank'}
    S = pd.concat(S).rename(columns=names)
    key = ['controller', 'neurons', 'home', 'tariff', 'seed', 'lambda', 'K']
    assert not S.duplicated(key).any()
    write(S.sort_values(key)[key + ['validation_cost_eur']], 'selection.csv.gz')
    K = pd.concat(K).rename(columns=names)
    write(K.sort_values(['controller', 'neurons'])[['controller', 'neurons', 'lambda', 'K', 'seed', 'mean_rank', 'second_mean_rank']],
          'settings.csv')


def forecast_scores():
    T = pd.read_csv(SOURCE / 'scores_previsions.csv')
    T['serie'] = T.serie.replace(SERIES)
    T['modele'] = T.modele.replace({'persistance': 'persistence'})
    T = T.rename(columns={'foyer': 'home', 'serie': 'series', 'modele': 'model', 'horizon_pas': 'step',
                          'err_validation': 'validation_error'})
    for c in ('nRMSE', 'nMAE', 'nMBE', 'NICE_Sigma', 'validation_error'):
        T[c] = T[c].map(lambda x: float(f'{x:.6g}'))
    write(T[['home', 'series', 'model', 'step', 'nRMSE', 'nMAE', 'nMBE', 'NICE_Sigma', 'validation_error']],
          'forecast_scores.csv.gz')


if __name__ == '__main__':
    runs()
    forecast_errors()
    selection()
    forecast_scores()
