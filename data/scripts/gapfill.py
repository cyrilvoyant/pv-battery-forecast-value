"""Filling of the flagged values.

A flagged value takes the value of the same date and time in the other year of the two-year window (29 February -> 28
February). If that value is flagged too, the nearest valid day of the same year is used (same time, up to 14 days away).
Code kept for every value: 0 measured, 1 other year, 2 neighboring day, 3 not filled.
"""
import numpy as np
import pandas as pd


def fill_other_year(s, bad, t0):
    """s, bad: regular series over [t0, t0 + 2 years). Returns the filled series and the codes."""
    s = s.copy()
    bad = bad.reindex(s.index, fill_value=True) | s.isna()
    code = pd.Series(np.where(bad, 3, 0), index=s.index, dtype='int8')
    year2 = t0 + pd.DateOffset(years=1)
    idx = s.index[bad.values]
    other = pd.DatetimeIndex([t + pd.DateOffset(years=1) if t < year2 else t - pd.DateOffset(years=1) for t in idx])
    ok = other.isin(s.index)
    ok[ok] = ~bad.reindex(other[ok]).values
    s.loc[idx[ok]] = s.reindex(other[ok]).values
    code.loc[idx[ok]] = 1
    for t in idx[~ok]:
        for u in (t + pd.Timedelta(days=sign * k) for k in range(1, 15) for sign in (-1, 1)):
            if u in s.index and not bad.loc[u] and (u < year2) == (t < year2):
                s.loc[t] = s.loc[u]
                code.loc[t] = 2
                break
    return s, code
