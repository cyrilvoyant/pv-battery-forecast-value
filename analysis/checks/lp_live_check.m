function lp_live_check(cases)
% LP_LIVE_CHECK  LP-live computed with the solver of the paper (lp_pred.m), against analysis/lp_live.py.
% Inputs of LP-live: current step measured; rest of the horizon = same half-hour of the day before; published prices exact.
%   lp_live_check()                         four cases (about 6 min)
%   lp_live_check({4, 'dyn_DE/spot_DE'})    one case
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(fullfile(root, 'code'));
if nargin < 1, cases = {4, 'dyn_DE/spot_DE'; 261, 'dyn_FR/spot_FR'; 4, 'dyn_AU/spot_AU'; 4, 'spot_AU/brut_AU'}; end
L = readtable(fullfile(root, 'results', 'lp_live.csv'), 'TextType', 'string');
for c = cases'
    [home, tariff] = c{:};
    site = charger_site('ausgrid', home);  bat = bat_params(10, 0.5);  J = find(site.idx2);
    before = max((1:numel(site.pv))' + (1:48) - 48, 1);
    T = tarif_paire(site, tariff);  D = qelm_data(site, T, [], [], struct('soc_rep', 48));
    P = struct('pv', site.pv(before), 'load', site.load(before), 'spot', site.price.(['spot_' T.zone])(before));
    F = previsions_contrat(site, T, 'elm', P);  F.pv(:, 1) = site.pv;  F.load(:, 1) = site.load;
    R = lp_pred(D, bat, J, F);
    k = L.home == home & L.tariff == tariff;
    fprintf('home %d  %s: lp_pred.m %.4f EUR, lp_live.py %.4f EUR\n', home, tariff, R.cout, L.cost_LP_live(k));
end
end
