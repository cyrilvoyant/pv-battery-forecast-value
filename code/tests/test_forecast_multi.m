% TEST_FORECAST_MULTI  One ELM for PV + demand + spot price AU (48 steps).
%   1. a single series: shapes and floor at zero
%   2. three series: shapes, no NaN at the decision steps, spot price not floored
%   3. NICE at 30 min per series (printed)
%   4. link with previsions_contrat (source 'elm')

clearvars;
addpath(fullfile(fileparts(mfilename('fullpath')), '..'));
site = charger_site('ausgrid', 3);
cfg.Nlag = 48;  cfg.H = 48;  cfg.purge = 48;
cfg.Nh_grid = 100;  cfg.lambda_grid = 1e-1;  cfg.seeds = 1;
N = numel(site.pv);

% ---- 1: a single series ----
F1 = elm_forecast(site.pv, site.t, site.idx1, site.idx2, site.fold, cfg);
assert(isequal(size(F1.P), [N 48]) && isequal(size(F1.Pcv1), [N 4]), 'shapes, one series');
assert(all(F1.P(~isnan(F1.P)) >= 0));

% ---- 2: three series ----
x = [site.pv, site.load, site.price.spot_AU];
cfg.positif = [true true false];
F = elm_forecast(x, site.t, site.idx1, site.idx2, site.fold, cfg);
assert(isequal(size(F.P), [N 48 3]) && isequal(size(F.Pcv1), [N 4 3]), 'shapes, three series');
dec = (49:N)';
assert(~any(isnan(F.P(dec - 1, 1, :)), 'all'), 'decision without forecast');
assert(any(F.P(:, :, 3) < 0, 'all'), 'the spot price must be able to be negative');
assert(all(F.P(~isnan(F.P(:, :, 1:2))) >= 0), 'PV and demand floored');

% ---- 3: scores ----
noms = {'PV', 'demand', 'spot AU'};
for v = 1:3
    m = F.scores{v}(1).m;
    fprintf('%-8s h=30 min: nRMSE %.3f  NICE_S %.3f\n', noms{v}, m.nRMSE, m.NICES);
end
fprintf('parameters: %d stored, %d fitted\n', F.n_stored, F.n_fitted);

% ---- 4: previsions_contrat ----
T = tarif_paire(site, 'dyn_AU/spot_AU');
Px = struct('pv', F.P(:, :, 1), 'load', F.P(:, :, 2), 'spot', F.P(:, :, 3));
Fc = previsions_contrat(site, T, 'elm', Px);
i = find(site.idx2, 1) + 100;
assert(Fc.pv(i, 1) == F.P(i-1, 1, 1), 'previsions_contrat: row i = origin i-1');
assert(abs(Fc.sell(i, 1) - max(F.P(i-1, 1, 3), 0)) < 1e-12, 'previsions_contrat: AU export at the forecast spot price, floored');
fprintf('test_forecast_multi: OK\n');
