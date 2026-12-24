% TEST_ELM_FORECAST  MIMO forecast over 48 steps for one Ausgrid home (home 1).
%   Checks: no NaN where a forecast is needed, forecasts >= 0,
%   first-year forecasts obtained out of block; prints the scores.

clearvars;
addpath(fullfile(fileparts(mfilename('fullpath')), '..'));
site = charger_test(1);

cfg.Nlag = 48;  cfg.H = 48;  cfg.purge = 48;
cfg.Nh_grid = [30 100];
cfg.lambda_grid = [1e-3 1e-1];
cfg.seeds = 1;

for nom = {'pv', 'load'}
    x = site.(nom{1});
    F = elm_forecast(x, site.t, site.idx1, site.idx2, site.fold, cfg);

    o2 = find(site.idx2);  o2 = o2(o2 <= numel(x) - cfg.H);
    assert(~any(isnan(F.P(o2, :)), 'all'), 'NaN in the test forecasts');
    assert(all(F.P(~isnan(F.P)) >= 0), 'negative forecast');
    o1 = find(site.fold > 0);  o1 = o1(o1 >= 48 & o1 <= find(site.idx1, 1, 'last') - cfg.H);
    couvert = mean(~isnan(F.P(o1, 1)));

    s1 = F.score(1).m;
    fprintf(['%-4s  Nh=%d lambda=%g  |  h=30min : nRMSE %.3f  nMBE %+.3f  NICE1 %.3f  NICE2 %.3f  NICE3 %.3f  NICEs %.3f\n', ...
             '      all horizons: nRMSE %.3f  NICEs %.3f  |  first year covered %.0f %%  |  ' ...
             'parameters stored %d, fitted %d  |  training %.1f s, forecast %.2e s\n'], ...
        nom{1}, F.best.Nh, F.best.lambda, s1.nRMSE, s1.nMBE, s1.NICE1, s1.NICE2, s1.NICE3, s1.NICES, ...
        F.score_all.nRMSE, F.score_all.NICES, 100*couvert, F.n_stored, F.n_fitted, F.t_train, F.t_pred);
end
fprintf('test_elm_forecast: OK\n');
