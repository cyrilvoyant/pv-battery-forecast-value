function reg = agreger2(dossier, Nh, foyers, tarifs, graines, lambdas, Ks, incomplet)
% AGREGER2  Setting of ELM^Q kept at Nh neurons (one setting for all tariffs). Rule in two steps:
%   1) (lambda, K): rank of each setting in each (development case, seed), normalized in [0, 1],
%      averaged over the cases AND the seeds; the best mean rank is kept;
%   2) seed: for this (lambda, K), the one with the best mean rank over the cases.
% Refuses an incomplete grid (exact Cartesian product, no duplicate, finite costs), except with incomplet = true:
% only the COMPLETE pairs (case, seed) are then kept, (lambda, K) is chosen on them and the seed on the cases
% shared by all seeds; the missing ones are reported. Writes rang_moyen_Nh<N>.csv (lambda, K),
% rang_graines_Nh<N>.csv and reglage_Nh<N>.csv in dossier.
if nargin < 8, incomplet = false; end
f = dir(fullfile(dossier, sprintf('sel_Nh%d_*.csv', Nh)));
assert(~isempty(f), 'agreger2: no task at Nh = %d', Nh);
T = [];
for k = 1:numel(f)
    Tk = readtable(fullfile(dossier, f(k).name), 'TextType', 'string');
    T = [T; Tk(:, {'foyer', 'tarif', 'graine', 'lambda', 'K', 'cout_validation', 'Nh'})]; %#ok<AGROW>
end
[F, TA, G0, L, KK] = ndgrid(foyers, 1:numel(tarifs), graines, lambdas, Ks);
tar = string(tarifs);
att = strcat(string(F(:)), '|', tar(TA(:))', '|', string(G0(:)), '|', string(L(:)), '|', string(KK(:)));
cle = strcat(string(T.foyer), '|', T.tarif, '|', string(T.graine), '|', string(T.lambda), '|', string(T.K));
assert(numel(unique(cle)) == height(T), 'agreger2: duplicates');
manque = setdiff(att, cle);  trop = setdiff(cle, att);
groupes_manquants = strings(0);
if incomplet && ~isempty(manque) && isempty(trop)
    % incomplete groups (home|tariff|seed) removed as a whole
    gm = unique(extractBefore(manque, regexpPattern('\|[^|]+\|[^|]+$')));
    T = T(~ismember(strcat(string(T.foyer), '|', T.tarif, '|', string(T.graine)), gm), :);
    groupes_manquants = gm(:)';
    fprintf('agreger2 Nh %d: %d incomplete group(s) (case, seed) removed: %s\n', Nh, numel(gm), strjoin(gm, ', '));
else
    assert(isempty(manque) && isempty(trop), 'agreger2 Nh %d: %d missing keys, %d extra', Nh, numel(manque), numel(trop));
end
assert(all(isfinite(T.cout_validation)), 'agreger2: non-finite costs');
T.groupe = strcat(string(T.foyer), '|', T.tarif, '|', string(T.graine));
T.cas = strcat(string(T.foyer), '|', T.tarif);
grp = unique(T.groupe);
T.rang = zeros(height(T), 1);
for c = 1:numel(grp)
    m = T.groupe == grp(c);
    [~, ~, r] = unique(T.cout_validation(m));
    T.rang(m) = (r - 1) / max(1, max(r) - 1);
end
G = sortrows(groupsummary(T, {'lambda', 'K'}, 'mean', 'rang'), 'mean_rang');
writetable(G, fullfile(dossier, sprintf('rang_moyen_Nh%d.csv', Nh)));
lam = G.lambda(1);  K = G.K(1);
Tg = T(T.lambda == lam & T.K == K, :);
if ~isempty(groupes_manquants)   % seed chosen on the cases present for ALL seeds
    nb = groupcounts(Tg, 'cas');
    Tg = Tg(ismember(Tg.cas, nb.cas(nb.GroupCount == numel(graines))), :);
end
S = sortrows(groupsummary(Tg, 'graine', 'mean', 'rang'), 'mean_rang');
writetable(S, fullfile(dossier, sprintf('rang_graines_Nh%d.csv', Nh)));
reg = struct('Nh', Nh, 'lambda', lam, 'K', K, 'seed', S.graine(1), 'rang', G.mean_rang(1), ...
             'rang_second', G.mean_rang(min(2, height(G))), 'groupes_manquants', strjoin(groupes_manquants, ' ; '));
reg.bord_lambda = any(reg.lambda == [min(lambdas) max(lambdas)]);
reg.bord_K = any(reg.K == [min(Ks) max(Ks)]);
writetable(struct2table(reg), fullfile(dossier, sprintf('reglage_Nh%d.csv', Nh)));
fprintf('Nh %d: SETTING KEPT lambda = %g, K = %d, seed = %d (mean rank %.4f); at the edge: lambda %d, K %d\n', ...
    Nh, reg.lambda, reg.K, reg.seed, reg.rang, reg.bord_lambda, reg.bord_K);
end
