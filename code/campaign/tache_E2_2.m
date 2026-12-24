function r = tache_E2_2(foyer, tarif_nom, sortie, dprev, coeurs, niveaux, groupe)
% TACHE_E2_2  Cost of the forecast errors, ONE FORECAST AT A TIME, for a home and a tariff.
%   - residuals of the forecasts of the campaign over the first year, forecast OUT OF BLOCK (each seasonal block
%     forecast by a model that has not seen it), SISO or MIMO chosen by validation as in tache_E1_2;
%   - for the second year, residuals redrawn by whole DAYS of the first year (48 origins x 48 horizons, fixed
%     seed): no value of the test year enters the errors;
%   - forecast at level s (alpha in the paper): x(o+h) + s * residual(o,h) (s = 0: perfect; s = 1: first-year
%     errors); PV and demand are floored at zero.
% Factors, each alone (the others perfect), then together: 'pv', 'load' (demand), 'prix' (spot price perturbed for
% purchase and export), 'achat' (purchase price from the perturbed spot price, exact export price), 'vente'
% (the opposite), 'tout' (all). 'achat' and 'vente' only for the dynamic tariffs: on a spot-only tariff, purchase =
% export. Published prices are always true (previsions_contrat). Controller: LP-pred; references: no battery,
% LP-perfect, LP-pred* (persistence), LP-pred at s = 0 (perfect forecasts over 48 steps). Scores of each forecast
% on the second year: nRMSE (PV, demand; step 1 and mean of the 48 steps) and NICE^Sigma of the purchase and export
% prices (all steps of the horizon, reference: persistence). Saved point after each level.
% Output: <sortie>/e2_<home>_<tariff>.csv
% groupe (optional) = 'ref' (no battery, LP-perfect, persistence, perfect) or one factor ('pv', 'load', 'prix',
% 'achat', 'vente', 'tout'): one task per group, output e2_<home>_<tariff>_<group>.csv; without it, the whole plan.
maxNumCompThreads(coeurs);
tdeb = tic;
if nargin < 6 || isempty(niveaux), niveaux = [0.5 1 1.5 2]; end
if nargin < 7 || isempty(groupe), groupe = ''; end
assert(isempty(groupe) || ismember(groupe, {'ref', 'pv', 'load', 'prix', 'achat', 'vente', 'tout'}), 'E2: unknown group (%s)', groupe);
suf = '';  if ~isempty(groupe), suf = ['_' groupe]; end
H = 48;
site = charger_site('ausgrid', foyer);
N = numel(site.pv);  J2 = find(site.idx2);
tarif = tarif_paire(site, tarif_nom);
bat = bat_params(10, 0.5);
config = sprintf('ausgrid_%03d|C10|%s', foyer, tarif_nom);
fichier = fullfile(sortie, sprintf('e2_%03d_%s%s.csv', foyer, regexprep(tarif_nom, '/', '-'), suf));
empreinte = empreinte_e2(niveaux, groupe);
if isfile(fichier)
    A = readtable(fichier, 'TextType', 'string');
    if all(A.empreinte == empreinte), r = 'already done'; return; end
end

% ---------- forecasts of the campaign (SISO or MIMO chosen by validation, as in tache_E1_2) ----------
lire = @(f, m) load(fullfile(dprev, sprintf('%03d_%s.mat', f, m)), 'P', 'errc');
S = lire(foyer, 'siso_pv');  Ld = lire(foyer, 'siso_load');  Mi = lire(foyer, 'mimo');  Au = lire(0, 'siso_spot_AU');
v = @(e, k) mean(e((k - 1) * H + (1:H)));
cand = {S, 1, Mi, 1; Ld, 1, Mi, 2; Au, 1, Mi, 3};
noms = {'pv', 'load', 'spot_AU'};
P = struct();
for s = 1:3
    [A, ka, B, kb] = cand{s, :};
    if v(A.errc, ka) <= v(B.errc, kb), P.(noms{s}) = double(A.P(:, :, ka)); else, P.(noms{s}) = double(B.P(:, :, kb)); end
end
z = tarif.zone;
if ~strcmp(z, 'AU'), Z = lire(0, ['siso_spot_' z]);  P.(['spot_' z]) = double(Z.P); end
clear S Ld Mi Au Z

% ---------- out-of-block residuals of the first year, redrawn by days for the second year ----------
ser = struct('nom', {'pv', 'load', 'spot'}, 'x', {site.pv(:), site.load(:), site.price.(['spot_' z])(:)}, ...
             'P', {P.pv, P.load, P.(['spot_' z])});
o = (1:N)';
debut1 = find(site.idx1, 1);  fin1 = find(site.idx1, 1, 'last');  debut2 = find(site.idx2, 1);
for s = 1:3
    cible = nan(N, H);
    for h = 1:H
        k = o + h <= N;
        cible(k, h) = ser(s).x(o(k) + h);
    end
    res = ser(s).P - cible;
    jours1 = [];
    for d0 = debut1:48:(fin1 - 47 - H)   % days whose targets all lie in the first year
        bloc = res(d0:d0 + 47, :);
        if all(isfinite(bloc(:))), jours1(end+1) = d0; end %#ok<AGROW>
    end
    flux = RandStream('mt19937ar', 'Seed', 2026 + 100 * s + foyer);
    resid = nan(N, H);
    resid(site.idx1, :) = res(site.idx1, :);
    for d0 = debut2:48:N
        src = jours1(randi(flux, numel(jours1)));
        n = min(48, N - d0 + 1);
        resid(d0:d0 + n - 1, :) = res(src:src + n - 1, :);
    end
    ser(s).cible = cible;  ser(s).resid = resid;  ser(s).P = [];
end

% ---------- references ----------
D = qelm_data(site, tarif, [], [], struct('soc_rep', 48));
net = D.load(J2) - D.pv(J2);
c0 = sum(D.buy(J2) .* max(net, 0) - D.sell(J2) .* max(-net, 0)) * bat.dt;
Fpar = previsions_contrat(site, tarif, 'parfait');
Fper = previsions_contrat(site, tarif, 'persistance');
ckpt = fullfile(sortie, ['reprise_e2_' regexprep(config, '[|/]', '_') suf '.mat']);
lignes = {};
if isfile(ckpt)
    C = load(ckpt);
    if isequal(C.empreinte, empreinte), lignes = C.lignes; end
end
fait = @(f, s) ~isempty(lignes) && any(strcmp(lignes(:, 3), f) & cellfun(@(x) isequaln(x, s), lignes(:, 4)));
refs = isempty(groupe) || strcmp(groupe, 'ref');
if refs && ~fait('sans_stockage', NaN)
    lignes(end+1, :) = {config, tarif_nom, 'sans_stockage', NaN, c0, NaN, NaN, NaN, NaN, NaN, NaN, '', empreinte};
    R = lp_perfect(D, bat, J2);
    lignes(end+1, :) = {config, tarif_nom, 'LP-perfect', NaN, R.cout, NaN, NaN, NaN, NaN, NaN, NaN, solveurs(R.solver), empreinte};
    save(ckpt, 'lignes', 'empreinte');
end
if refs && ~fait('persistance', NaN)
    R = lp_pred(D, bat, J2, Fper);
    lignes(end+1, :) = [{config, tarif_nom, 'persistance', NaN, R.cout}, scores(Fper), {solveurs(R.solver), empreinte}];
    save(ckpt, 'lignes', 'empreinte');
end

% ---------- one factor at a time, then all ----------
fac = {'pv'; 'load'; 'prix'; 'achat'; 'vente'; 'tout'};
if startsWith(tarif_nom, 'spot_'), fac = {'pv'; 'load'; 'prix'; 'tout'}; end   % spot only: purchase = export
plan = [{'parfait', 0}; reshape([repelem(fac, numel(niveaux), 1), ...
        num2cell(repmat(niveaux(:), numel(fac), 1))], [], 2)];
if strcmp(groupe, 'ref'), plan = plan(1, :);
elseif ~isempty(groupe), plan = plan(strcmp(plan(:, 1), groupe), :); end
for q = 1:size(plan, 1)
    [f, sv] = plan{q, :};
    if fait(f, sv), continue; end
    Px = struct('pv', ser(1).cible, 'load', ser(2).cible, 'spot', ser(3).cible);
    if any(strcmp(f, {'pv', 'tout'})), Px.pv = max(ser(1).cible + sv * ser(1).resid, 0); end
    if any(strcmp(f, {'load', 'tout'})), Px.load = max(ser(2).cible + sv * ser(2).resid, 0); end
    if any(strcmp(f, {'prix', 'achat', 'vente', 'tout'})), Px.spot = ser(3).cible + sv * ser(3).resid; end
    F = previsions_contrat(site, tarif, 'elm', Px);
    if strcmp(f, 'achat'), F0 = previsions_contrat(site, tarif, 'elm', setfield(Px, 'spot', ser(3).cible)); F.sell = F0.sell; end %#ok<SFLD>
    if strcmp(f, 'vente'), F0 = previsions_contrat(site, tarif, 'elm', setfield(Px, 'spot', ser(3).cible)); F.buy = F0.buy; end %#ok<SFLD>
    R = lp_pred(D, bat, J2, F);
    lignes(end+1, :) = [{config, tarif_nom, f, sv, R.cout}, scores(F), {solveurs(R.solver), empreinte}]; %#ok<AGROW>
    save(ckpt, 'lignes', 'empreinte');
end
T = cell2table(lignes, 'VariableNames', {'config', 'tarif', 'facteur', 'niveau_s', 'cout', 'nRMSE_pv_h1', ...
    'nRMSE_pv_moy', 'nRMSE_load_h1', 'nRMSE_load_moy', 'NICE_achat', 'NICE_vente', 'solveur', 'empreinte'});
writetable(T, fichier);
if isfile(ckpt), delete(ckpt); end
r = sprintf('ok (%.0f s, %d LP)', toc(tdeb), height(T) - 2 * refs);


    function c = scores(F)
    % nRMSE of PV and demand (step 1, mean of the 48 steps), NICE^Sigma of the purchase and export prices over
    % all cells of the horizon (reference: persistence), rows of the test year
        L = J2(J2 + H - 1 <= N);
        c = cell(1, 6);
        k = 0;
        for x = {'pv', 'load'}
            e = F.(x{1})(L, :) - Fpar.(x{1})(L, :);  mu = mean(Fpar.(x{1})(L, :), 'all');
            k = k + 1;  c{k} = sqrt(mean(e(:, 1) .^ 2, 'omitnan')) / mu;
            k = k + 1;  c{k} = mean(sqrt(mean(e .^ 2, 1, 'omitnan')), 'omitnan') / mu;
        end
        for x = {'buy', 'sell'}
            e = F.(x{1})(L, :) - Fpar.(x{1})(L, :);  ep = Fper.(x{1})(L, :) - Fpar.(x{1})(L, :);
            ok = isfinite(e) & isfinite(ep);  e = e(ok);  ep = ep(ok);
            n = arrayfun(@(q) mean(abs(e) .^ q) ^ (1 / q) / mean(abs(ep) .^ q) ^ (1 / q), 1:3);
            k = k + 1;  c{k} = mean(n);
        end
    end
end


function s = solveurs(v)
[u, ~, k] = unique(string(v));
s = char(strjoin(u + ":" + string(accumarray(k, 1)), ' '));
end


function h = empreinte_e2(niveaux, groupe)
% fingerprint: code used + levels (resume only if they are identical)
ici = fileparts(fileparts(mfilename('fullpath')));
md = java.security.MessageDigest.getInstance('MD5');
for f = {'lp_pred.m', 'lp_perfect.m', 'storage_plan.m', 'previsions_contrat.m', 'tarif_paire.m', 'charger_site.m', ...
         'qelm_data.m', 'bat_step.m', fullfile('campaign', 'tache_E2_2.m')}
    p = fullfile(ici, f{1});
    if exist(p, 'file'), md.update(uint8(fileread(p))); end
end
md.update(uint8([mat2str(niveaux) groupe]));
h = lower(reshape(dec2hex(typecast(md.digest(), 'uint8'))', 1, []));
h = ['E2x_' h(1:8)];
end
