# pv-battery-forecast-value

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.25632871.svg)](https://doi.org/10.5281/zenodo.25632871) (all versions; v1.0.0: [10.5281/zenodo.25632872](https://doi.org/10.5281/zenodo.25632872))

**Question.** A home has solar panels and a battery. Does it need forecasts of demand, PV and prices to use the battery well?

**Short answer.** It depends on the tariff and on how predictable the demand is.

- *Purchase and export prices equal, published a day ahead*: no demand or PV forecast is needed. A plan made with the published prices matches perfect foresight.
- *Export paid much less than purchase, as on European dynamic tariffs*: demand errors cost most. A single home does better with a simple rule; with 24 homes behind one meter, demand becomes predictable and forecasts win.
- *Prices known only after each interval, as in Australia*: a policy learned offline needs no explicit forecast. It does better than the plan made with forecasts, or about as well when purchase and export prices are equal.

This repository holds the code, the settings and the results behind the article:

> Voyant C., Despotovic M., Agoundedemba M., Fousseni A. *When Does Forecasting Pay Off For Residential PV-Battery Systems?* Manuscript in preparation, 2026.

![Median share of the attainable saving by tariff family, and effect of pooling homes](figures/graphical_abstract.png)

## The study in one minute

The same 10-kWh battery is run every half-hour, for one year, by controllers that do not know the same things:

| Controller | What it knows | How it decides |
|---|---|---|
| **RBS**, a rule | the current surplus | stores the PV surplus, uses it later |
| **ELM^Q**, a learned policy | the past 24 h and the calendar, no explicit forecast | best of four actions, learned offline (fitted Q-iteration, one random hidden layer) |
| **LP-pred**, predictive control | forecasts of the next 24 h | a linear program every half-hour |
| **LP-perfect**, the reference | the whole year in advance | one linear program over the year |

The score is **η, the share of the attainable saving**: 0 means no better than a home without battery, 1 means perfect foresight.

Median η over 12 homes near Sydney (eight tariffs, four families):

| Tariff family | RBS | ELM^Q | LP-pred |
|---|---:|---:|---:|
| Dynamic, Europe: export paid less than purchase, prices published a day ahead | **0.66** | 0.56 | 0.45 |
| Spot only, Europe: equal prices, published a day ahead | 0.06 | 0.68 | **1.00** |
| Dynamic, Australia: export paid less than purchase, prices known after each step | 0.12 | **0.64** | 0.54 |
| Spot only, Australia: equal prices, known after each step | 0.05 | **0.56** | **0.56** |

With 24 homes behind one meter, LP-pred reaches 0.82 on the dynamic European tariffs. Every home, on the 12 panel homes and on 12 homes never used before:

![Share of the attainable saving, one point per home and tariff](figures/results.png)

All medians and tests are in [`tables/`](tables), all costs in [`results/`](results).

## Redo the numbers, tables and figures (one minute, no download)

```bash
pip install -r requirements.txt
python analysis/paper_numbers.py     # every number quoted in the text  -> results/numbers.csv
python analysis/tables.py            # tables of results and forecasts  -> tables/
python analysis/figures.py           # figures                          -> figures/
```

## Run the controllers on one home (MATLAB, about five minutes)

Get the data first ([`data/README.md`](data/README.md)), then in MATLAB:

```matlab
home = 4;  tariff = 'dyn_DE/spot_DE';
run code/example_home
```

MATLAB R2025a or R2025b with the Optimization Toolbox and the Statistics and Machine Learning Toolbox; the Parallel Computing Toolbox is needed for the campaign only.

## Where is each result?

| In the paper | Script | Data |
|---|---|---|
| Australian spot prices over the day | `analysis/figures.py prices` | `results/spot_profiles_AU.csv` |
| η by tariff family (figure and table), homes never used before | `analysis/figures.py results`, `analysis/tables.py` | `results/campaign/runs.csv.gz` |
| Cost of each forecast error | `analysis/figures.py errors` | `results/campaign/forecast_errors.csv.gz` |
| A real day | `analysis/figures.py day` | `results/example_day.csv` |
| Pooled homes and predictability | `analysis/figures.py predictability` | `runs.csv.gz`, `forecast_scores.csv.gz`, `results/homes.csv` |
| Australian tariffs: training on the prices of 2024, test on those of 2025 | `code/australia_2024.m`, then `analysis/australia_2024.py` | `results/australia_2024.csv` |
| Size of the learned policy | `analysis/figures.py size` | `runs.csv.gz` |
| LP-live: measured current step, then the day before | `analysis/lp_live.py` | `results/lp_live.csv` |
| Forecast errors at 0.5, 6 and 24 h | `analysis/tables.py` | `forecast_scores.csv.gz` |
| Choice of the settings of ELM^Q | `code/campaign/agreger2.m` | `results/campaign/selection.csv.gz`, `settings.csv` |
| Battery energy sold back, full battery, four times more PV | `analysis/checks/german_dynamic_tariff.py` | `results/checks/` |
| Effect of prices repeated between training and test | `analysis/checks/repeated_prices.m` (ELM^Q), `repeated_prices_forecasts.py` (LP-pred) | `results/checks/repeated_prices.csv`, `repeated_prices_forecasts.csv` |

## Files

| Folder | Content |
|---|---|
| `code/` | MATLAB: battery, tariffs, forecasts (ELM), learned policy (ELM^Q), linear programs, simulation |
| `code/campaign/` | MATLAB: the full campaign on a compute node (scheduler, tasks, tests run before the start) |
| `code/tests/` | MATLAB unit tests |
| `analysis/` | Python: tidy tables, numbers, tables and figures of the paper; exact plan of the battery without a solver |
| `analysis/checks/` | checks behind side results of the paper |
| `data/` | download and preparation scripts, quality control, list of homes and groups |
| `results/` | costs, cycles and scores of every home, tariff, controller and network size |

Main functions of `code/`:

| Function | Role |
|---|---|
| `bat_params`, `bat_step` | battery: limits and losses |
| `charger_site`, `tarif_paire` | reads a home; builds a pair of purchase and export prices, with the time at which each price is published |
| `elm_forecast` | direct forecast of the next 48 half-hours; no model sees the block it forecasts |
| `previsions_contrat` | what LP-pred may know at each step: published prices are exact, the others are forecast |
| `qelm_train`, `qelm_cv`, `qelm_policy` | ELM^Q: training, validation by seasonal blocks, use |
| `storage_plan`, `lp_pred`, `lp_perfect` | linear program (integer program when prices are negative), rolling plan, perfect foresight |
| `simulate_policy`, `trajectory_summary` | the same simulation and the same measures for every controller |

The MATLAB code keeps some French names: *foyer* = home, *tarif* = tariff, *achat* / *revente* = purchase / export, *coût* = cost, *graine* = seed, *prévision* = forecast, *sans stockage* = no battery, *agrégat* = group of homes, *confirmation* = the 12 new homes, *futur* = ELM^Q-ahead, *tâche* = task, *lancer* = start. In the tariff names, `dyn_DE/spot_DE` is the dynamic German tariff and `spot_DE/brut_DE` the spot-only one.

## Run the whole campaign

In MATLAB, on a node with 64 cores, 256 GB of memory and one GPU: `code/campaign/lancer.m` (forecasts, choice of the settings, main experiment), then `lancer_futur.m` (ELM^Q-ahead, new homes), then `lancer_tout.m` (pooled homes, forecast errors). Each launcher first deletes the old jobs of the local cluster profile. An interrupted campaign restarts where it stopped. Then:

```bash
python analysis/collect.py           # results/runs/ -> results/campaign/
```

For a quick trial of the whole chain on a laptop: `mode_essai = true; run code/campaign/lancer_campagne2`.

## What was checked

- **Same plan, two ways.** The linear programs solved in MATLAB and the exact method in Python (`analysis/exact_plan.py`, no solver) give the same yearly cost of perfect foresight for the 24 homes and 8 tariffs, within 0.002 EUR.
- **No leakage.** Changing the measurements of a block changes none of its forecasts; changing future values changes no current decision (`code/tests`).
- **Homes drawn at random.** `data/scripts/draw_panel.py` draws the 12 panel homes again; `code/choisir_panel_confirmation.m` draws the 12 new ones with the same rule.
- **Settings frozen.** The settings were chosen on two other homes, first year only. The 12 new homes were added after all settings had been fixed.
- **Repeated prices.** The campaign uses the prices of 2025 in both years, so a model may have met the prices of the test during its training. In Australia, this favored LP-pred: its η on the spot-only tariff falls from 0.63 to 0.52 once these prices are hidden. For the two Australian tariffs, ELM^Q and the price forecasts were therefore trained again on the prices of 2024 (`results/australia_2024.csv`, used instead of the campaign values). Only the other network sizes and the diagnostic variants of ELM^Q keep the prices of 2025. LP-pred keeps the ridge parameters of the campaign: chosen again on the prices of 2024, they give a lower η (0.47 on the spot-only tariff). In Europe, prices are published and the effect is small: ELM^Q loses a median 0.01, at most 0.02.
- **Same results on another machine.** Home 4 trained again on a PC (R2025b, Windows) gives the costs of the campaign (R2025a, Linux) for the eight tariffs, within 1e-6 EUR. `code/campaign/tests_serveur.m` compares reference values of both machines before any campaign.
- **Same rule for all.** No controller may discharge when the price known at the decision is negative.

## What is not here, and why

- **Price series.** The Spanish day-ahead prices may not be redistributed; the scripts download all prices from their sources.
- **Measurements of the homes.** They are downloaded from the archive copy of the Ausgrid data set.
- **Two selection runs with 20k neurons.** 48 of the 50 runs were completed; two ran out of GPU memory (home 131, spot-only Australian tariff, seeds 4 and 5) and are left out of the choice of the setting.
- **Trained networks and forecasts.** They are large and can be trained again with the same random draws; `analysis/checks/rebuild_forecasts.py` rebuilds any forecast used by LP-pred (nRMSE within 0.2%).

## Citation and license

Please cite the article above ([`CITATION.cff`](CITATION.cff)). The code and the results are archived on Zenodo: [doi:10.5281/zenodo.25632871](https://doi.org/10.5281/zenodo.25632871). Code under the [MIT license](LICENSE), © 2026 Cyril Voyant. The results derived from the data sources follow the licenses listed in [`data/README.md`](data/README.md).

The large-scale computations were performed on the National Platform for Artificial Intelligence of the Republic of Serbia, operated by the Office for Information Technologies and e-Government.
