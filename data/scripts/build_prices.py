"""Purchase and export prices, aligned with the two years of measurements of the homes (EUR/kWh).

Reference year of the prices: 2025, local clock. Each day of the measurements takes the prices of the same day of 2025
(29 February -> 28 February), moved by at most 3 days to fall on the same weekday. The homes are in the southern hemisphere:
European prices are shifted by six months, Australian prices are not.

Purchase prices, taxes included:
  buy_flat_{DE,FR,ES}  mean price paid by households in 2025 (Eurostat nrg_pc_204, band DC)
  buy_dyn_{DE,FR,ES}   day-ahead spot price + constant; the constant gives the same annual mean as buy_flat
  buy_hphc_FR          regulated French peak / off-peak tariff of 1 February 2026 (off-peak 22:00 to 6:00)
  buy_tempo_FR         regulated French Tempo tariff of 1 February 2026, colors of 2025 (a Tempo day runs from 6:00 to 6:00)
  buy_dyn_AU           (network charge EA025 of Ausgrid + spot price) x 1.10 (GST)
  buy_tou_AU           (network charge EA025 + mean spot price) x 1.10
Export prices:
  sell_spot_*          spot price, floored at zero
  sell_fr2026          0.011 EUR/kWh when the French spot price is not negative, otherwise 0 (order S21, 1 June 2026)
  sell_fit_AU          middle of the range recommended by IPART for 2025-26
Spot prices without tax or charge: spot_{DE,FR,ES,AU}. The paper uses buy_dyn_*, sell_spot_* and spot_*; the others served
the development phase.

Output: data/processed/prices/ausgrid_30min.csv.gz
"""
import json
from pathlib import Path

import numpy as np
import pandas as pd

DATA = Path(__file__).resolve().parents[1]
RAW, OUT = DATA / 'raw' / 'prices', DATA / 'processed' / 'prices'

FLAT = {'DE': (.3835 + .3869) / 2, 'FR': (.2671 + .2561) / 2, 'ES': (.2612 + .2669) / 2}   # mean of the two halves of 2025
EXCISE, VAT = .03085, 1.20
FRANCE = {'HP': .1412, 'HC': .1007, ('Bleu', 'HC'): .0796, ('Bleu', 'HP'): .1035, ('Blanc', 'HC'): .0941,
          ('Blanc', 'HP'): .1251, ('Rouge', 'HC'): .1004, ('Rouge', 'HP'): .5575}          # before tax; HP peak, HC off-peak
FRENCH_EXPORT = .011
AUD_PER_EUR, GST = 1.75176, 1.10                             # ECB, mean of 2025; goods and services tax
EA025_PEAK, EA025_OFF_PEAK = .292450, .051535                # AUD/kWh before tax, network charge 2025-26
IPART = (.048 + .073) / 2                                    # AUD/kWh


def with_tax(x):
    return round((x + EXCISE) * VAT, 5)


def slots(year, per_day):
    return pd.MultiIndex.from_product([pd.date_range(f'{year}-01-01', f'{year}-12-31').date, range(per_day)], names=['date', 'slot'])


def day_ahead(zone):
    """Hourly price on the local clock: repeated hour of October averaged, missing hour of March filled."""
    d = json.load(open(RAW / f'dayahead_{zone}_2025.json'))
    s = pd.Series(d['price'], index=pd.to_datetime(d['unix_seconds'], unit='s', utc=True).tz_convert('Europe/Paris')) / 1000
    return s.groupby([s.index.date, s.index.hour]).mean().reindex(slots(2025, 24)).ffill().bfill().values


def reference_europe():
    idx = slots(2025, 24)
    ref = pd.DataFrame(index=idx)
    for zone, c in (('DE-LU', 'DE'), ('FR', 'FR'), ('ES', 'ES')):
        s = day_ahead(zone)
        ref[f'spot_{c}'], ref[f'buy_flat_{c}'] = s, FLAT[c]
        ref[f'buy_dyn_{c}'], ref[f'sell_spot_{c}'] = s + (FLAT[c] - s.mean()), np.maximum(s, 0)
    hour = idx.get_level_values('slot')
    off_peak = (hour >= 22) | (hour < 6)
    ref['buy_hphc_FR'] = np.where(off_peak, with_tax(FRANCE['HC']), with_tax(FRANCE['HP']))
    color = {pd.Timestamp(x['dateJour']).date(): x['libCouleur'] for p in ('2024-2025', '2025-2026')
             for x in json.load(open(RAW / f'tempo_{p}.json', encoding='utf-8'))}
    tempo_day = (pd.to_datetime(idx.get_level_values('date')) - pd.to_timedelta((hour < 6).astype(int), unit='D')).date
    ref['buy_tempo_FR'] = [with_tax(FRANCE[color[d], 'HC' if o else 'HP']) for d, o in zip(tempo_day, off_peak)]
    ref['sell_fr2026'] = np.where(ref.spot_FR >= 0, FRENCH_EXPORT, 0.)
    return ref


def reference_au(year=2025):
    """New South Wales, 30-min means of the 5-min prices, local clock of Sydney."""
    d = pd.concat([pd.read_csv(x, usecols=['SETTLEMENTDATE', 'RRP']) for x in sorted((RAW / f'aemo_nsw1_{year}').glob('*.csv'))])
    t = pd.DatetimeIndex(pd.to_datetime(d.SETTLEMENTDATE, format='%Y/%m/%d %H:%M:%S') - pd.Timedelta(minutes=5))
    t = t.tz_localize('Etc/GMT-10').tz_convert('Australia/Sydney')
    s = pd.Series(d.RRP.values / 1000, index=t)
    idx = slots(year, 48)
    s = s.groupby([t.date, t.hour * 2 + t.minute // 30]).mean().reindex(idx).ffill().bfill().values
    slot, month = idx.get_level_values('slot'), pd.to_datetime(idx.get_level_values('date')).month
    peak = (slot >= 30) & (slot < 42) & month.isin([6, 7, 8, 11, 12, 1, 2, 3])     # 15:00 to 21:00, summer and winter
    network = np.where(peak, EA025_PEAK, EA025_OFF_PEAK)
    return pd.DataFrame({'spot_AU': s, 'buy_tou_AU': (network + s.mean()) * GST, 'buy_dyn_AU': (network + s) * GST,
                         'sell_fit_AU': IPART, 'sell_spot_AU': np.maximum(s, 0)}, index=idx) / AUD_PER_EUR


def ref_dates(days, shift_months=0, year=2025):
    """Day of the reference year for each day: same day of the year, same weekday (at most 3 days away)."""
    days = pd.DatetimeIndex(days)
    d = days + pd.DateOffset(months=shift_months) if shift_months else days
    if year == 2024:                                         # leap year: same month and day
        r = pd.DatetimeIndex([pd.Timestamp(year, x.month, x.day) for x in d])
    else:
        r = pd.Timestamp(year, 1, 1) + pd.to_timedelta(np.minimum(d.day_of_year - (d.is_leap_year & (d.day_of_year > 59)), 365) - 1, unit='D')
    r = r + pd.to_timedelta((days.weekday - r.weekday + 3) % 7 - 3, unit='D')
    return r + pd.to_timedelta(7 * ((r.year < year).astype(int) - (r.year > year).astype(int)), unit='D')


def align(times, ref, shift_months=0, year=2025):
    """Prices of the reference year for the times of the measurements (hourly or 30-min reference)."""
    t = pd.DatetimeIndex(times)
    days = pd.DatetimeIndex(t.normalize().unique())
    m = dict(zip(days, ref_dates(days, shift_months, year).date))
    per_day = ref.index.get_level_values('slot').max() + 1
    out = ref.reindex(pd.MultiIndex.from_arrays([[m[x] for x in t.normalize()], (t.hour * 60 + t.minute) * per_day // 1440]))
    out.index = t
    return out


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    t = pd.read_csv(DATA / 'processed' / 'ausgrid' / 'cust_001.csv.gz', usecols=['time'], parse_dates=['time']).time
    P = pd.concat([align(t, reference_europe(), shift_months=6), align(t, reference_au())], axis=1)
    P.index.name = 'time'
    P.round(5).to_csv(OUT / 'ausgrid_30min.csv.gz')
    print(P.describe().T[['mean', 'min', 'max']].round(4).to_string())
