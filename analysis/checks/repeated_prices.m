function repeated_prices(cases, output)
% REPEATED_PRICES  Do the prices repeated between training and test help ELM^Q?
% The prices of both years come from 2025 (data/scripts/build_prices.py), so ELM^Q may have met the prices of the test
% week during training. Two crossed models are trained here: for the weeks of parity q, model q + 1 has never seen the
% prices of any week of this parity (they are replaced by those of a neighboring week). Variants:
%   'prices never seen' : each week is decided by the model that has not seen its prices;
%   'prices seen'       : same two models, exchanged (same amount of data, prices seen);
%   'same training'     : setting of the paper, to compare with the campaign (home 4 only).
% Setting of the paper: 3k neurons, lambda 30, K = 48, seed 5. Run reference_days.py first.
%
%   repeated_prices()                                    all cases of the paper (about 1 h)
%   repeated_prices({4, 'spot_AU/brut_AU'}, 'try.csv')   one case: home, tariff
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(fullfile(root, 'code'));
if nargin < 1 || isempty(cases)
    cases = {};
    for f = [4 54 191 240]
        for t = {'spot_AU/brut_AU', 'dyn_AU/spot_AU', 'spot_DE/brut_DE', 'dyn_DE/spot_DE'}, cases(end+1, :) = {f, t{1}}; end %#ok<AGROW>
    end
    for t = {'spot_FR/brut_FR', 'spot_ES/brut_ES', 'dyn_FR/spot_FR', 'dyn_ES/spot_ES'}, cases(end+1, :) = {4, t{1}}; end %#ok<AGROW>
end
if nargin < 2, output = fullfile(root, 'results', 'checks', 'repeated_prices.csv'); end
A = readtable(fullfile(root, 'results', 'runs', 'reference_days.csv'));
cfg = struct('Nh', 3000, 'lambda', 30, 'K', 48, 'seed', 5, 'n_ech', 2 * 8760, 'nSOC', 5, 'info', 'embedded', ...
             'mem_max', 2e9, 'actions', 4, 'ecretage', [1 99], 'entrees', 'minmax_p');
opts = struct('soc_rep', 48);
for e = 1:size(cases, 1)
    [home, tariff] = cases{e, :};
    site = charger_site('ausgrid', home);  bat = bat_params(10, 0.5);
    I = find(site.idx1);  J = find(site.idx2);
    T = tarif_paire(site, tariff);  D = qelm_data(site, T, [], [], opts);
    if contains(tariff, 'AU'), day = A.day_AU; else, day = A.day_EU; end
    parity = mod(floor(day / 7), 2);
    if home == 4
        Q = qelm_train(D, bat, I, cfg);
        R = simulate_policy(D, bat, J, qelm_policy(Q, D, bat));  write(output, home, tariff, 'same training', R.cout);
    end
    pol = cell(1, 2);
    for q = 0:1
        from = (1:numel(site.pv))';                              % step that gives its price to each step
        for i = I(parity(I) == q)'
            for d = [336 -336 672 -672 1008 -1008]               % 1 to 3 weeks away
                k = i + d;
                if k >= I(1) && k <= I(end) && parity(k) ~= q, from(i) = k; break; end
            end
        end
        assert(all(parity(from(I)) ~= q));
        Tq = T;  Tq.buy = T.buy(from);  Tq.sell = T.sell(from);
        pol{q + 1} = qelm_policy(qelm_train(qelm_data(site, Tq, [], [], opts), bat, I, cfg), D, bat);
    end
    R = simulate_policy(D, bat, J, @(i, E) pol{parity(i) + 1}(i, E));  write(output, home, tariff, 'prices never seen', R.cout);
    R = simulate_policy(D, bat, J, @(i, E) pol{2 - parity(i)}(i, E));  write(output, home, tariff, 'prices seen', R.cout);
end
end

function write(output, home, tariff, variant, c)
T = table(home, string(tariff), string(variant), c, 'VariableNames', {'home', 'tariff', 'variant', 'cost_eur'});
if isfile(output), writetable(T, output, 'WriteMode', 'append'); else, writetable(T, output); end
fprintf('%s  home %d  %s  %s: %.4f EUR\n', datetime('now'), home, tariff, variant, c);
end
