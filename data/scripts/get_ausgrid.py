"""Downloads the Ausgrid Solar Home Electricity Data (300 homes near Sydney, 30-min steps, July 2010 to June 2013).

Original data by Ausgrid, described in Ratnam et al. (2017), doi:10.1080/14786451.2015.1100196. Ausgrid no longer serves
the files; this script reads the copy kept by P. Haessig (github.com/pierre-haessig/ausgrid-solar-data).

Output: data/raw/ausgrid/
"""
import zipfile
from pathlib import Path

import requests

URL = 'https://pierreh.eu/downloads/Ausgrid_solar_home_data.zip'
OUT = Path(__file__).resolve().parents[1] / 'raw' / 'ausgrid'

if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    f = OUT / 'Ausgrid_solar_home_data.zip'
    if not f.exists():
        with requests.get(URL, stream=True, timeout=60) as r:
            r.raise_for_status()
            with open(f, 'wb') as h:
                for chunk in r.iter_content(1 << 20):
                    h.write(chunk)
    with zipfile.ZipFile(f) as z:
        z.extractall(OUT)
        print('\n'.join(z.namelist()))
