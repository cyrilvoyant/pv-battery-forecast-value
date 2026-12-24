% TEST_CORRECTIFS  Independence of the forecasts and robustness of the training.
%   1. elm_forecast: a forecast at every decision step (no NaN)
%   2. elm_forecast: F.Pcv1(:, f) does not depend on block f (the measurements of
%      block 2 are changed, the forecasts of block 4 for f = 2 do not move)
%   3. qelm_train: a NaN in a terminal successor does not contaminate beta
%   4. qelm_data: ordinal variables off by default (state = 199 inputs)

clearvars;
addpath(fullfile(fileparts(mfilename('fullpath')), '..'));
site = charger_test(3);   % home 3 (home 1 is exploratory)
cfg.Nlag = 48;  cfg.H = 48;  cfg.purge = 48;
cfg.Nh_grid = [10 30];  cfg.lambda_grid = [1e-3 1e-1];  cfg.seeds = [1 2];   % several candidates
N = numel(site.pv);

% ---- 1. coverage ----
F = elm_forecast(site.pv, site.t, site.idx1, site.idx2, site.fold, cfg);
dec = (49:N)';
manque_final = nnz(isnan(F.P(dec - 1, 1)));
an1 = dec(site.idx1(dec));
manque_cv = nnz(isnan(F.Pcv1(an1 - 1, :)));
assert(manque_final == 0, '%d decisions without forecast (P)', manque_final);
assert(manque_cv == 0, '%d decisions of the first year without forecast (Pcv1)', manque_cv);

% ---- 2. independence from block f ----
x2 = site.pv;
b2 = site.fold == 2;
x2(b2) = 2 * x2(b2) + 0.3;
F2 = elm_forecast(x2, site.t, site.idx1, site.idx2, site.fold, cfg);
b4 = find(site.fold == 4);  b4 = b4(b4 > find(b2, 1, 'last') + cfg.Nlag);
ecart = max(abs(F2.Pcv1(b4, 2) - F.Pcv1(b4, 2)));
assert(ecart < 1e-12, 'Pcv1(:,2) depends on block 2: difference %g', ecart);
ecart_ref = max(abs(F2.Pcv1(b4, 1) - F.Pcv1(b4, 1)));   % f = 1: must move

% ---- 3. terminal NaN ----
tarif = struct('buy', site.price.buy_tempo_FR, 'sell', site.price.sell_fr2026);
D = qelm_data(site, tarif, F.P, F.P);
bat = bat_params(5, 0.5);
I = (49:2000)';
D.pv_hat1(I(end) + 1) = NaN;   % successor of the last step, outside the pool
c.Nh = 30;  c.lambda = 1e-2;  c.seed = 1;  c.K = 4;  c.nSOC = 3;  c.info = 'forecast';  c.mem_max = 1e9;
Q = qelm_train(D, bat, I, c);
assert(all(isfinite(Q.B(:))), 'beta not finite: terminal NaN propagated');

% ---- 4. ordinal variables off by default ----
D0 = qelm_data(site, tarif);
assert(size(qelm_state(D0, 100, 0.5, 'embedded'), 2) == 199, 'state without 199 inputs');
D1 = qelm_data(site, tarif, [], [], struct('ordinal', true));
assert(size(qelm_state(D1, 100, 0.5, 'embedded'), 2) == 202);

fprintf(['test_correctifs: OK  (decisions without forecast: %d / %d; ' ...
         'difference in block 4 for f=2: %.1e, for f=1: %.1e)\n'], manque_final, manque_cv, ecart, ecart_ref);
