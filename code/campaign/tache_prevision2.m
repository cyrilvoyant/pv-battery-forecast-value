function r = tache_prevision2(foyer, modele, dossier, cfg_prev, coeurs)
% TACHE_PREVISION2  Forecasts of the campaign: ELM with 5k neurons, inputs per series in [-1, 1], standardized
% outputs, 48 steps. One task = one model:
%   'siso_pv', 'siso_load'     : one series, one lambda per horizon (home)
%   'mimo'                     : PV, demand and AU spot price as inputs and outputs, one lambda per series (home)
%   'siso_spot_DE' ... '_AU'   : spot price, shared by all homes (home = 0: series read with home 4)
% Writes <dossier>/<home>_<model>.mat: P (N x 48 x V), errc (validation error per output, first year),
% lambda, scores (second year), series. RESUME: task skipped if the file exists.
maxNumCompThreads(coeurs);
nom = sprintf('%03d_%s', foyer, modele);
fichier = fullfile(dossier, [nom '.mat']);
% spot prices: nested forecasts over 48 horizons (used by the selection of ELM^Q-ahead);
% resume only if the saved configuration is identical
c = cfg_prev;
if startsWith(modele, 'siso_spot_'), c.cv_complet = true; end
signature = jsonencode(struct('cfg', c, 'modele', modele, 'foyer', foyer));
if isfile(fichier)
    A = load(fichier, 'signature');
    if isfield(A, 'signature') && strcmp(A.signature, signature), r = 'already done'; return; end
end
tdeb = tic;
site = charger_site('ausgrid', max(foyer, 4));
switch modele
    case 'siso_pv',   x = site.pv;    series = {'pv'};    c.mode = 'siso';  c.positif = true;
    case 'siso_load', x = site.load;  series = {'load'};  c.mode = 'siso';  c.positif = true;
    case 'mimo'
        x = [site.pv, site.load, site.price.spot_AU];  series = {'pv', 'load', 'spot_AU'};
        c.mode = 'serie';  c.positif = [true true false];
    otherwise   % siso_spot_<zone>
        z = regexprep(modele, '^siso_spot_', '');
        x = site.price.(['spot_' z]);  series = {['spot_' z]};  c.mode = 'siso';  c.positif = false;
end
F = elm_forecast(x, site.t, site.idx1, site.idx2, site.fold, c);
S = struct('P', single(F.P), 'errc', F.best.errc, 'lambda', F.best.lambda, 'series', {series}, ...
           'scores', {F.scores}, 'modele', modele, 'foyer', foyer, 'Nh', F.best.Nh, 't_s', toc(tdeb), ...
           'signature', signature);
if isfield(F, 'Pcv'), S.Pcv = single(squeeze(F.Pcv)); end   % N x 48 x 4 for one series
save(fichier, '-struct', 'S', '-v7.3');
r = sprintf('ok (%.0f s, validation %s)', toc(tdeb), mat2str(round(cellfun(@(k) mean(F.best.errc((k - 1) * 48 + (1:48))), ...
            num2cell(1:numel(series))), 3)));
end
