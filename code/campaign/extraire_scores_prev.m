% EXTRAIRE_SCORES_PREV  Scores of the forecasts of the campaign per horizon (nRMSE and NICE; SISO, MIMO and
% persistence). Reads only: can be run during the campaign.
% Reads <dossier>/previsions/*.mat (P: N x 48 x V), computes for each home, series and horizon 1..48 the scores
% at the test origins (second year, complete horizon) against simple persistence, as in elm_forecast,
% and checks horizon 1 against the scores saved by the task.
% Writes <dossier>/scores_previsions.csv.
racine = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(fullfile(racine, 'code'));
if ~exist('dossier', 'var'), dossier = fullfile(racine, 'results', 'runs'); end
if ~isfolder(dossier), dossier = fullfile(racine, dossier); end
fic = dir(fullfile(dossier, 'previsions', '*.mat'));
assert(~isempty(fic), 'No forecast in %s', fullfile(dossier, 'previsions'));
lignes = {};  vus = strings(0);  ecart = 0;  sites = containers.Map('KeyType', 'double', 'ValueType', 'any');
for k = 1:numel(fic)
    S = load(fullfile(fic(k).folder, fic(k).name), 'P', 'series', 'modele', 'foyer', 'errc', 'Nh', 'scores');
    f0 = max(double(S.foyer), 4);
    if ~isKey(sites, f0), sites(f0) = charger_site('ausgrid', f0); end
    site = sites(f0);
    [N, H, V] = size(S.P);
    assert(H == 48 && V == numel(S.series), '%s: unexpected size', fic(k).name);
    o = find(site.idx2);  o = o(o + H <= N);
    if startsWith(S.modele, 'siso'), modele = 'SISO'; else, modele = 'MIMO'; end
    for v = 1:V
        s = S.series{v};
        if startsWith(s, 'spot_'), x = site.price.(s); else, x = site.(s); end
        assert(numel(x) == N, '%s: length of the series', fic(k).name);
        ev = mean(S.errc((v - 1) * H + (1:H)));   % validation error (first year), choice between SISO and MIMO
        cle = sprintf('%d/%s', S.foyer, s);
        pers = ~any(vus == cle);  vus(end+1) = cle; %#ok<SAGROW>
        for h = 1:H
            m = metrics_forecast(x(o + h), double(S.P(o, h, v)), x(o));
            lignes(end+1, :) = {double(S.foyer), s, modele, h, h / 2, m.n, m.nRMSE, m.nMAE, m.nMBE, m.NICE1, ...
                                m.NICE2, m.NICE3, m.NICES, ev, double(S.Nh)}; %#ok<SAGROW>
            if pers
                m = metrics_forecast(x(o + h), x(o), x(o));
                lignes(end+1, :) = {double(S.foyer), s, 'persistance', h, h / 2, m.n, m.nRMSE, m.nMAE, m.nMBE, ...
                                    1, 1, 1, 1, NaN, 0}; %#ok<SAGROW>
            end
        end
        % check: horizon 1 against the score computed by the task (P in double precision on the node)
        m1 = metrics_forecast(x(o + 1), double(S.P(o, 1, v)), x(o));
        ecart = max(ecart, abs(m1.nRMSE / S.scores{v}(1).m.nRMSE - 1));
    end
    fprintf('%s: %s\n', fic(k).name, strjoin(S.series, ', '));
end
T = cell2table(lignes, 'VariableNames', {'foyer', 'serie', 'modele', 'horizon_pas', 'horizon_h', 'n', 'nRMSE', ...
    'nMAE', 'nMBE', 'NICE1', 'NICE2', 'NICE3', 'NICE_Sigma', 'err_validation', 'Nh'});
writetable(T, fullfile(dossier, 'scores_previsions.csv'));
fprintf('scores_previsions.csv: %d rows, %d files; largest relative difference at h = 1 with the task: %.1e\n', ...
        height(T), numel(fic), ecart);
if ecart > 1e-3, warning('Unexpected difference with the scores of the tasks: check before use.'); end
