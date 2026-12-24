"""Downloads the day-ahead prices of 2025 (Germany-Luxembourg, France, Spain) and the French Tempo colors.

Prices: Energy-Charts (Fraunhofer ISE), EUR/MWh; hourly until 30 September 2025, then every 15 minutes. Read the license
given for each zone before any reuse: the German and French prices are under CC BY 4.0 (Bundesnetzagentur | SMARD.de), the
Spanish ones are for private and internal use only.
Tempo colors: api-couleur-tempo.fr (calendar published by RTE), used by one tariff of the development phase.

Output: data/raw/prices/
"""
from pathlib import Path

import requests

OUT = Path(__file__).resolve().parents[1] / 'raw' / 'prices'
PRICE = 'https://api.energy-charts.info/price?bzn={}&start=2025-01-01T00:00Z&end=2026-01-01T00:00Z'
TEMPO = 'https://www.api-couleur-tempo.fr/api/joursTempo?periode={}'

if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    files = {**{f'dayahead_{z}_2025.json': PRICE.format(z) for z in ('DE-LU', 'FR', 'ES')},
             **{f'tempo_{p}.json': TEMPO.format(p) for p in ('2024-2025', '2025-2026')}}
    for name, url in files.items():
        r = requests.get(url, timeout=60)
        r.raise_for_status()
        (OUT / name).write_bytes(r.content)
        print(name, len(r.content))
