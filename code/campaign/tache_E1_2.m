function r = tache_E1_2(foyer, tarif_nom, Nh, reglage, sortie, seulement_elmq, coeurs, opt_elmq, dprev, capacite)
% TACHE_E1_2  One configuration of the main experiment: Ausgrid home, tariff, 10 kWh, ELM^Q (opt_elmq) with the
% setting selected at Nh neurons. Forecasts: for each series, the model (SISO or MIMO) with the lower validation
% error on the first year (chosen without the test year). seulement_elmq: variants of ELM^Q only (RBS and LP, which
% do not depend on the size, are computed at the reference size).
maxNumCompThreads(coeurs);
if isfield(opt_elmq, 'gpu') && opt_elmq.gpu, fin_gpu = onCleanup(@liberer_gpu); end %#ok<NASGU>
tdeb = tic;
lire = @(f, m) load(fullfile(dprev, sprintf('%03d_%s.mat', f, m)));
S = lire(foyer, 'siso_pv');  Ld = lire(foyer, 'siso_load');  Mi = lire(foyer, 'mimo');  Au = lire(0, 'siso_spot_AU');
v = @(e, k) mean(e((k - 1) * 48 + (1:48)));
choix = strings(1, 3);
cand = {S, 1, Mi, 1; Ld, 1, Mi, 2; Au, 1, Mi, 3};
Px = struct();
noms = {'pv', 'load', 'spot_AU'};
for s = 1:3
    [A, ka, B, kb] = cand{s, :};
    if v(A.errc, ka) <= v(B.errc, kb)
        Px.(noms{s}) = double(A.P(:, :, ka));  choix(s) = "SISO";
    else
        Px.(noms{s}) = double(B.P(:, :, kb));  choix(s) = "MIMO";
    end
end
for z = {'DE', 'FR', 'ES'}
    Z = lire(0, ['siso_spot_' z{1}]);  Px.(['spot_' z{1}]) = double(Z.P);
end
Px.version = sprintf('prev2_%s', strjoin(choix, '-'));
Px.scores = {'choice (pv, demand, spot AU)', char(strjoin(choix, ' ')), ''};
Px_impose = Px;   % (variables read by the script campagne_E1) %#ok<NASGU>
sites_E1 = {{'ausgrid', foyer}}; %#ok<NASGU>
tarifs_E1 = {tarif_nom}; %#ok<NASGU>
if nargin < 10, capacite = 10; end   % groups of k homes (pooling) -> 10 k kWh, 5 k kW
capacite_E1 = capacite; %#ok<NASGU>
Nh_campagne = Nh; %#ok<NASGU>
Nh_prev = 5000; %#ok<NASGU>
actions_E1 = 4; %#ok<NASGU>
reglage_E1 = reglage; %#ok<NASGU>
mem_max_E1 = 24e9; %#ok<NASGU>
sortie_E1 = sortie; %#ok<NASGU>
seulement_elmq_E1 = seulement_elmq; %#ok<NASGU>
suffixe = sprintf('_Nh%d_%03d_%s', Nh, foyer, regexprep(tarif_nom, '/', '-')); %#ok<NASGU>
campagne_E1;
r = sprintf('ok (%.0f s, forecasts %s)', toc(tdeb), Px_impose.version);   % Px is reused by campagne_E1
end
