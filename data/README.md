# Data

Nothing here has to be downloaded to redo the numbers, tables and figures of the paper: they only need `results/`. To run the controllers, get the data in this order (about 100 MB to download, 350 MB on disk):

```bash
python data/scripts/get_ausgrid.py          # measurements of the homes
python data/scripts/prep_ausgrid.py         # quality control, gap filling -> data/processed/ausgrid
python data/scripts/get_prices_europe.py    # day-ahead prices 2025, Tempo colors
python data/scripts/get_prices_au.py        # Australian spot prices
python data/scripts/build_prices.py         # purchase and export prices -> data/processed/prices
```

## Homes

Solar Home Electricity Data of Ausgrid: 300 homes near Sydney, 30-min steps. The study uses two years, from 1 July 2011 (training) to 30 June 2013 (test). `qc/ausgrid_qc.csv` gives the quality control of every home: 276 homes are kept.

| File | Content |
|---|---|
| `qc/panel_propose.csv` | the 12 panel homes: 3 in each of 4 classes (PV-to-demand ratio and annual demand, split at their medians over the 233 eligible homes); seed 2026 (`scripts/draw_panel.py` draws them again) |
| `qc/panel_confirmation.csv` | the 12 new homes, same rule, seed 2027 (`code/choisir_panel_confirmation.m`) |
| `qc/agregats.csv` | the 49 groups of 2 to 24 homes (`code/choisir_agregats.m`); `membres` = homes of the group |

A home is eligible if it passes the quality control and if no value of its first year was copied from the second one. Home 1 was used for early trials; homes 70 and 131 were used to choose the settings of ELM^Q. None of them is in the two sets.

Processed files: `time` (local clock, start of the interval), `pv_kw`, `load_kw`, and a code for each value (0 measured, 1 copied from the other year, 2 copied from a neighboring day).

## Prices

All prices are those of 2025, placed on the dates of the measurements: same day of the year, same weekday (at most 3 days away), same hour. European prices are shifted by six months, because the homes are in the southern hemisphere. The rules and the constants are in `scripts/build_prices.py`. The processed prices are rounded at five decimals; another version of pandas may change the last digit of a few values.

Both years thus have the same prices. In Australia, where prices must be forecast, this would favor the controllers that learn from them: on the two Australian tariffs, they are trained on the prices of 2024, placed on the dates in the same way (`analysis/checks/reference_days.py`, `code/australia_2024.m`).

## Sources and licenses

| Data | Source | License |
|---|---|---|
| Homes | Ausgrid, Solar Home Electricity Data; described by Ratnam et al. (2017), doi:10.1080/14786451.2015.1100196; [archive copy by P. Haessig](https://github.com/pierre-haessig/ausgrid-solar-data) | CC BY 3.0 AU |
| Day-ahead prices, Germany and France | [Energy-Charts](https://www.energy-charts.info), Fraunhofer ISE; Bundesnetzagentur \| SMARD.de | CC BY 4.0 |
| Day-ahead prices, Spain | [Energy-Charts](https://www.energy-charts.info), Fraunhofer ISE | private and internal use only: neither the prices nor a series derived from them is included here |
| Spot prices, New South Wales and South Australia | [AEMO](https://aemo.com.au), Aggregated price and demand data | AEMO copyright permissions, with attribution |
| Household prices 2025 | Eurostat, table nrg_pc_204, band DC | Eurostat reuse policy |
| French regulated tariffs (development phase) | CRE, deliberation 2026-06; Tempo colors: RTE calendar, through [api-couleur-tempo.fr](https://www.api-couleur-tempo.fr) | public |
| Network tariff EA025 | Ausgrid, Network Price List 2025-26 | public |
| Reference export price, New South Wales | IPART, solar feed-in tariff benchmarks 2025-26 | public |
| Exchange rate | European Central Bank, mean of 2025: 1.75176 AUD for 1 EUR | public |

`results/spot_profiles_AU.csv` (mean AEMO price per half-hour) and `results/example_day.csv` (German prices of one day) are derived from these sources and keep their licenses.
