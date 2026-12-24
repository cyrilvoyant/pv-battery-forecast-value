function australia_2024(homes)
% AUSTRALIA_2024  Australian tariffs without repeated prices: training on the prices of 2024, test on those of 2025.
% The campaign uses the prices of 2025 in both years (data/scripts/build_prices.py). In Europe, prices are published a day
% ahead, so nobody has to guess them. In Australia they must be forecast, and a model that has already met the prices of
% the test year has an unfair advantage. For the two Australian tariffs, ELM^Q is therefore trained again here with the
% settings of the campaign (3k neurons, one policy per home and tariff) -> results/runs/australia_2024/elmq_<home>.csv.
% analysis/australia_2024.py does the same for the price forecast of LP-pred, runs LP-pred and gathers the results.
% As a check, that price forecast is also trained here by elm_forecast, which chooses the ridge parameters again on the
% prices of 2024 -> results/runs/australia_2024/prices_new_ridge.mat.
% Run analysis/checks/reference_days.py first: it places the prices of 2024 on the dates of the measurements.
%
%   australia_2024()       the check and the 24 homes (about 1 h on a PC); what is already done is skipped
%   australia_2024([])     the check only
%   australia_2024(4)      ELM^Q of one home only
root = fileparts(fileparts(mfilename('fullpath')));  addpath(fullfile(root, 'code'));
out = fullfile(root, 'results', 'runs', 'australia_2024');  if ~isfolder(out), mkdir(out); end
A = readtable(fullfile(root, 'results', 'runs', 'reference_days.csv'));

if (nargin < 1 || isempty(homes)) && ~isfile(fullfile(out, 'prices_new_ridge.mat'))
    site = charger_site('ausgrid', 4);                       % every home has the same prices
    x = site.price.spot_AU;  x(site.idx1) = A.spot_AU_2024(site.idx1);
    c = struct('Nlag', 48, 'H', 48, 'purge', 48, 'Nh_grid', 5000, 'lambda_grid', [1e-2 1e-1 1 10 100 1e3 1e4], ...
               'seeds', 1, 'echelle_type', true, 'sorties_centrees', true, 'sans_pcv1', true, 'mode', 'siso', 'positif', false);
    F = elm_forecast(x, site.t, site.idx1, site.idx2, site.fold, c);
    P = single(F.P);  lambda = F.best.lambda;  errc = F.best.errc; %#ok<NASGU>
    save(fullfile(out, 'prices_new_ridge.mat'), 'P', 'lambda', 'errc', '-v7');       % P: row = origin, column = horizon
end

if nargin < 1, H = readtable(fullfile(root, 'results', 'homes.csv'));  homes = unique(H.home)'; end
cfg = struct('Nh', 3000, 'lambda', 30, 'K', 48, 'seed', 5, 'n_ech', 2 * 8760, 'nSOC', 5, 'info', 'embedded', ...
             'mem_max', 2e9, 'actions', 4, 'ecretage', [1 99], 'entrees', 'minmax_p');
opts = struct('soc_rep', 48);
for home = homes
    f = fullfile(out, sprintf('elmq_%03d.csv', home));
    if isfile(f), continue; end
    site = charger_site('ausgrid', home);  bat = bat_params(10, 0.5);
    I = find(site.idx1);  s = A.spot_AU_2024(I);  W = table();
    for tariff = ["dyn_AU/spot_AU", "spot_AU/brut_AU"]
        T = tarif_paire(site, char(tariff));  D = qelm_data(site, T, [], [], opts);
        T.buy(I) = T.buy(I) + T.a_achat * (s - site.price.spot_AU(I));       % same tariff, spot price of 2024
        if contains(tariff, 'brut'), T.sell(I) = s; else, T.sell(I) = max(s, 0); end
        Q = qelm_train(qelm_data(site, T, [], [], opts), bat, I, cfg);
        R = simulate_policy(D, bat, find(site.idx2), qelm_policy(Q, D, bat));
        W = [W; table(home, tariff, R.cout, R.summary.cycles_stock, 'VariableNames', {'home', 'tariff', 'cost_eur', 'cycles'})]; %#ok<AGROW>
        fprintf('%s  home %d  %s: %.4f EUR\n', datetime('now'), home, tariff, R.cout);
    end
    writetable(W, f);
end
end
