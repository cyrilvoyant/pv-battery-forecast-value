% TEST_CONTRAT  Checks previsions_contrat and the causality of the prices in the state.
%   1. 'parfait': column h = true value of interval i + h - 1
%   2. 'persistance': PV and demand = last completed measurement (i - 1)
%   3. published prices = true values; unpublished prices replaced
%      (day-ahead: tomorrow unknown before 13:00, known after)
%   4. spot price AU: forecast purchase price = same formula with the forecast spot price
%   5. sizes of the state: spot price AU -> prices up to i-1; 'forecast' adds only
%      the prices that are not published

clearvars;
addpath(fullfile(fileparts(mfilename('fullpath')), '..'));
site = charger_site('ausgrid', 3);
N = numel(site.pv);  H = 48;
i = 5000;   % any step

% ---- 1 and 2 ----
T = tarif_paire(site, 'tempo_FR/fr2026');
Fp = previsions_contrat(site, T, 'parfait');
assert(isequal(Fp.pv(i, :), site.pv(i:i+H-1)'), 'parfait: PV misaligned');
Fs = previsions_contrat(site, T, 'persistance');
assert(all(Fs.pv(i, :) == site.pv(i-1)) && all(Fs.load(i, :) == site.load(i-1)), 'persistance: wrong step');

% ---- 3: day-ahead ----
T = tarif_paire(site, 'dyn_DE/spot_DE');
Fs = previsions_contrat(site, T, 'persistance');
t = site.t;
i10 = find(hour(t) == 10 & minute(t) == 0 & site.idx2, 1);   % 10:00: tomorrow unknown
i14 = find(hour(t) == 14 & minute(t) == 0 & site.idx2, 1);   % 14:00: tomorrow known
j10 = i10 + (0:H-1);  demain10 = floor(datenum(t(j10))) > floor(datenum(t(i10)));
j14 = i14 + (0:H-1);
assert(isequal(Fs.buy(i10, ~demain10), T.buy(j10(~demain10))'), 'today must be known');
assert(~isequal(Fs.buy(i10, demain10), T.buy(j10(demain10))'), 'tomorrow must not be known before 13:00');
assert(isequal(Fs.buy(i14, :), T.buy(j14)'), 'at 14:00, the next 24 h are published');

% ---- 4: spot price AU ----
T = tarif_paire(site, 'dyn_AU/spot_AU');
Fs = previsions_contrat(site, T, 'persistance');
s = site.price.spot_AU;  j = i + (0:H-1);
attendu = T.buy(j)' - 1.10 * s(j)' + 1.10 * s(i-1);
assert(max(abs(Fs.buy(i, :) - attendu)) < 1e-12, 'forecast AU purchase price: wrong formula');
assert(isequal(Fs.sell(i, :), max(s(i-1), 0) * ones(1, H)), 'forecast AU export price: wrong floor');

% ---- 5: sizes of the state ----
Tt = tarif_paire(site, 'tempo_FR/fr2026');  Ta = tarif_paire(site, 'dyn_AU/spot_AU');
Dt = qelm_data(site, Tt, previsions_contrat(site, Tt, 'persistance'), []);
Da = qelm_data(site, Ta, previsions_contrat(site, Ta, 'persistance'), []);
assert(size(qelm_state(Dt, 100, 0.5, 'embedded'), 2) == 199);
assert(size(qelm_state(Da, 100, 0.5, 'embedded'), 2) == 199);
assert(size(qelm_state(Dt, 100, 0.5, 'forecast'), 2) == 201, 'Tempo: published prices, no forecast price');
assert(size(qelm_state(Da, 100, 0.5, 'forecast'), 2) == 203, 'spot AU: forecast purchase and export prices');
xa = qelm_state(Da, 100, 0.5, 'embedded');
assert(xa(1) == Da.buy(99), 'spot AU: the first lag must be i-1');
xt = qelm_state(Dt, 100, 0.5, 'embedded');
assert(xt(1) == Dt.buy(100), 'Tempo: the first lag must be i (published)');

fprintf('test_contrat: OK\n');
