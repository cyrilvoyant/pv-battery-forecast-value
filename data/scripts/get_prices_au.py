"""Downloads the spot prices of the Australian market (New South Wales and South Australia, 5-min steps, AUD/MWh).

Source: AEMO, Aggregated price and demand data. SETTLEMENTDATE is the end of the interval in market time (UTC+10, no
daylight saving). The tariffs need New South Wales, 2025; the figure on the prices needs both regions, 2022 to 2026
(January to September); the trainings on the prices of 2024 need New South Wales, 2024.

Output: data/raw/prices/aemo_<region>_<year>/ (files already there are skipped)
"""
from pathlib import Path

import requests

RAW = Path(__file__).resolve().parents[1] / 'raw' / 'prices'
URL = 'https://aemo.com.au/aemo/data/nem/priceanddemand/{}'

if __name__ == '__main__':
    for region in ('NSW1', 'SA1'):
        for year in range(2022, 2027):
            for month in range(1, 13 if year < 2026 else 10):
                name = f'PRICE_AND_DEMAND_{year}{month:02d}_{region}.csv'
                f = RAW / f'aemo_{region.lower()}_{year}' / name
                if f.exists():
                    continue
                f.parent.mkdir(parents=True, exist_ok=True)
                r = requests.get(URL.format(name), headers={'User-Agent': 'Mozilla/5.0'}, timeout=120)
                r.raise_for_status()
                f.write_bytes(r.content)
                print(name, len(r.content))
