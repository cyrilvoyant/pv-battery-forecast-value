function F = elm_forecast(x, t, idx1, idx2, fold, cfg)
% ELM_FORECAST  Direct forecast of 30-min series over several horizons.
%
%   F = elm_forecast(x, t, idx1, idx2, fold, cfg)
%
%   x    : series to forecast, N x V (e.g. PV, demand, spot price). One ELM
%          forecasts all series and all horizons at once.
%   t    : datetime N x 1 (calendar inputs)
%   idx1 : logical, first year (development); idx2: logical, second year (test)
%   fold : 0 outside the first year, 1..4 = seasonal block of the first year
%   cfg  : .Nlag (48), .H (48), .Nh_grid, .lambda_grid, .seeds, .purge (48)
%          .positif (1 x V, default true): series floored at 0 (PV, demand;
%          not the prices, which can be negative)
%          Options used in the paper:
%          .echelle_type     : inputs of each series in [-1, 1] (1st and 99th percentiles, ±1 beyond)
%          .sorties_centrees : outputs in [-1, 1] (same bounds) or standardized, constant term not penalized
%          .mode             : 'mh' (one lambda), 'siso' (one lambda per horizon), 'serie' (one lambda per series)
%          .sans_pcv1        : no cross-validated 30-min forecasts for ELM^Q
%          .cv_complet       : nested cross-validated forecasts over the 48 horizons (F.Pcv)
%          With these options, ALL transformations (bounds, scale of the outputs, weights of the errors) are
%          estimated on the training pool of each model only, inner validation included.
%
%   Inputs at origin i: x(i-Nlag+1..i) + 6 sin/cos of the hour, weekday and
%   day of year (as in the state of ELM^Q). Outputs: x(i+1..i+H),
%   all at once (a single ELM).
%
%   Independence rule: a model learns only from origins whose whole window
%   (inputs + outputs) lies in its allowed blocks, with a purge around the
%   excluded blocks. The settings (Nh, lambda, seed) are also chosen without
%   the excluded blocks (inner validation by blocks). A forecast is issued at
%   every origin whose inputs exist (i >= Nlag): the outputs are not needed
%   to forecast.
%
%   F.P    : N x H (x V), final forecasts:
%            first year, block g: model trained without g (out-of-block forecasts)
%            second year        : model trained on the whole first year
%   F.Pcv1 : N x 4 (x V), 30-min horizon, for the cross-validation of ELM^Q:
%            column f = forecasts where NO model has seen block f
%            (block f: model without f; block g: model without f and g)
%   F.Pcv  : (cfg.cv_complet) N x H x V x 4, same rule over the 48 horizons: F.Pcv(:, :, :, f) owes
%            nothing to a model that has seen block f
%   F.score, F.score_all: scores on the second year; F.best: settings kept
%   for the final model; F.n_stored, F.n_fitted, F.mac; F.t_train, F.t_pred

if isvector(x), x = x(:); end
[N, V] = size(x);
L = cfg.Nlag;
H = cfg.H;
if isfield(cfg, 'positif'), positif = logical(cfg.positif); else, positif = true(1, V); end
% output columns floored at 0 (outputs stored series by series, H per series)
col_pos = repelem(positif, H);
ecrete = @(Yh) Yh .* ~col_pos + max(Yh, 0) .* col_pos;
% scale of each series (first year), to compare the errors of different series (original path)
ech = std(x(idx1, :), 0, 1);  ech(ech < eps) = 1;
ech_col = repelem(ech, H);
ech_type = isfield(cfg, 'echelle_type') && cfg.echelle_type;
sor_c = isfield(cfg, 'sorties_centrees') && cfg.sorties_centrees;
nouveau = ech_type || sor_c;   % transformations estimated on each training pool
mode = 'mh';  if isfield(cfg, 'mode'), mode = cfg.mode; end
opts = struct('sans_norm', ech_type, 'centrer', sor_c);

% ---------- calendar, origins, outputs ----------
hh = hour(t) + minute(t) / 60;
dy = day(t, 'dayofyear');
dw = weekday(t);   % 1 = Sunday ... 7 = Saturday
cal = [sin(2*pi*hh/24),     cos(2*pi*hh/24), ...
       sin(2*pi*dw/7),      cos(2*pi*dw/7), ...
       sin(2*pi*dy/365.25), cos(2*pi*dy/365.25)];
orig = (L:N)';
no = numel(orig);
Y = nan(no, H * V);
ok_y = orig + H <= N;
for v = 1:V
    iy = orig(ok_y) + (1:H);
    Y(ok_y, (v - 1) * H + (1:H)) = reshape(x(iy, v), [], H);
end
blocO = fold(orig);   % block of each origin (0 outside the first year)
T0 = estimer([]);   % transformation of the original path (identity, error scale of the first year)
X0 = construire(T0);   % raw inputs (original path)

tic;
% ---------- final model (whole first year) and forecast of the second year ----------
[model, F.best] = ajuster(1:4);
te = idx2(orig);
t0 = tic;
P = nan(N, H * V);
P(orig(te), :) = predire(model, te);
F.t_pred = toc(t0) / max(1, nnz(te));

% ---------- first year: each block forecast by a model that has not seen it ----------
Mg = cell(1, 4);
for g = 1:4
    Mg{g} = ajuster(setdiff(1:4, g));
    k = blocO == g;
    P(orig(k), :) = predire(Mg{g}, k);
end

% ---------- cross-validation of ELM^Q: no model has seen block f ----------
cv_complet = isfield(cfg, 'cv_complet') && cfg.cv_complet;
faire_cv = ~(isfield(cfg, 'sans_pcv1') && cfg.sans_pcv1) || cv_complet;
Pcv1 = nan(N, 4, V);
if cv_complet, Pcv = nan(N, H * V, 4, 'single'); end
c1 = 1 + (0:V-1) * H;   % column of horizon 1 of each series
for f = 1:4 * faire_cv
    k = blocO == f;
    Yh = predire(Mg{f}, k);
    Pcv1(orig(k), f, :) = reshape(Yh(:, c1), [], 1, V);
    if cv_complet, Pcv(orig(k), :, f) = Yh; end
    for g = setdiff(1:4, f)
        Mfg = ajuster(setdiff(1:4, [f g]));
        k = blocO == g;
        Yh = predire(Mfg, k);
        Pcv1(orig(k), f, :) = reshape(Yh(:, c1), [], 1, V);
        if cv_complet, Pcv(orig(k), :, f) = Yh; end
    end
end
F.t_train = toc;

% ---------- scores on the second year (reference: simple persistence) ----------
o2 = orig(te & orig + H <= N);
P = reshape(P, N, H, V);
for v = 1:V
    xv = x(:, v);
    ref = xv(o2);   % persistence: x(i+h) forecast by x(i)
    sc = struct('h', {}, 'm', {});
    for h = unique([1, H])
        sc(end+1) = struct('h', h, 'm', metrics_forecast(xv(o2+h), P(o2, h, v), ref)); %#ok<AGROW>
    end
    Yt = xv(o2 + (1:H));
    F.scores{v} = sc;
    F.scores_all(v) = metrics_forecast(Yt(:), reshape(P(o2, :, v), [], 1), repmat(ref, H, 1));
end
F.score = F.scores{1};   % a single series: same fields
F.score_all = F.scores_all(1);

F.P = P;   % N x H (x V)
F.Pcv1 = Pcv1;   % N x 4 (x V)
if cv_complet, F.Pcv = reshape(Pcv, N, H, V, 4); end
F.n_stored = model.n_stored;
F.n_fitted = model.n_fitted;
F.mac = model.mac;


    % ======================================================================
    function T = estimer(pool)
    % Transformation learned on the origins of the pool only. Empty pool or original path: identity, and
    % error scale of the first year.
        T = struct('mid', zeros(1, V), 'demi', ones(1, V), 'muY', zeros(1, H * V), 'sdY', ones(1, H * V), ...
                   'echc', ech_col);
        if ~nouveau || isempty(pool), return; end
        xp = x(orig(pool), :);   % values of the series at the origins of the pool (no other period)
        e = std(xp, 0, 1);  e(e < eps) = 1;
        T.echc = repelem(e, H);
        for w = 1:V
            u = sort(xp(:, w));
            lo = u(max(1, round(.01 * numel(u))));  hi = u(max(1, round(.99 * numel(u))));
            if hi - lo < eps, hi = lo + 1; end
            T.mid(w) = (hi + lo) / 2;  T.demi(w) = (hi - lo) / 2;
        end
        if sor_c
            if ech_type
                T.muY = repelem(T.mid, H);  T.sdY = repelem(T.demi, H);
            else
                T.muY = repelem(mean(xp, 1), H);  T.sdY = T.echc;
            end
        end
    end

    function Xt = construire(T)
    % Inputs of all origins with the transformation T (bounded to ±1 if echelle_type)
        xs = x;
        if ech_type, xs = min(max((x - T.mid) ./ T.demi, -1), 1); end
        Xt = zeros(no, L * V + size(cal, 2));
        il = orig - (0:L-1);
        for w = 1:V
            Xt(:, (w - 1) * L + (1:L)) = reshape(xs(il, w), no, L);
        end
        Xt(:, L * V + 1:end) = cal(orig, :);
    end

    function Yh = predire(M, lignes)
    % Forecasts (units of the series) of a model at the given origins, with ITS transformation
        if nouveau, Xt = construire(M.T); else, Xt = X0; end
        Yh = ecrete(elm_predict(M, Xt(lignes, :)) .* M.T.sdY + M.T.muY);
    end

    function [M, best] = ajuster(blocs)
    % Chooses (Nh, lambda, seed) by inner validation on the allowed blocks
    % (one block left out in turn), then trains on all these blocks.
    % With the options above, each model (inner folds included) learns
    % its transformation on its own pool.
        best.err = Inf;
        lg = cfg.lambda_grid;
        om = opts;  om.multi = true;
        pool = origines_autorisees(blocs);
        for Nh = cfg.Nh_grid
            for seed = cfg.seeds
                errc = zeros(numel(lg), H * V);   % relative error per lambda and output, summed over the blocks
                for v = blocs
                    tr = origines_autorisees(setdiff(blocs, v));
                    % inner validation: whole window (inputs AND outputs)
                    % in the allowed blocks, away from the excluded blocks
                    va = blocO == v & pool;
                    if nouveau, Tv = estimer(tr); Xv = construire(Tv); else, Tv = T0; Xv = X0; end
                    Mv = elm_fit(Xv(tr, :), (Y(tr, :) - Tv.muY) ./ Tv.sdY, Nh, lg, seed, om);
                    for l = 1:numel(lg)
                        Yh = ecrete(elm_predict(Mv, Xv(va, :), l) .* Tv.sdY + Tv.muY);
                        errc(l, :) = errc(l, :) + sqrt(mean(((Yh - Y(va, :)) ./ Tv.echc).^2, 1));
                    end
                end
                switch mode
                    case 'siso'   % one lambda per horizon and series
                        [e, il] = min(errc, [], 1);  lam = lg(il);  err = mean(e);  ec = e;
                    case 'serie'   % one lambda per series (block of H outputs)
                        lam = zeros(1, H * V);  e = zeros(1, V);  ec = zeros(1, H * V);
                        for w = 1:V
                            cw = (w - 1) * H + (1:H);
                            [e(w), il] = min(mean(errc(:, cw), 2));  lam(cw) = lg(il);  ec(cw) = errc(il, cw);
                        end
                        err = mean(e);
                    otherwise   % 'mh': one lambda for all outputs (original)
                        [err, il] = min(mean(errc, 2));  lam = lg(il);  ec = errc(il, :);
                end
                if err < best.err   % ec: validation error per output (choice between SISO and MIMO)
                    best = struct('err', err, 'Nh', Nh, 'lambda', lam, 'seed', seed, 'errc', ec / numel(blocs));
                end
            end
        end
        if nouveau, T = estimer(pool); Xf = construire(T); else, T = T0; Xf = X0; end
        M = elm_fit(Xf(pool, :), (Y(pool, :) - T.muY) ./ T.sdY, best.Nh, best.lambda, best.seed, opts);
        M.T = T;
    end

    function ok = origines_autorisees(blocs)
    % Origins whose whole window [i-L+1, i+H] lies in the allowed blocks,
    % with a purge around the excluded blocks of the first year.
        pas_ok = ismember(fold, blocs);
        exclus = fold > 0 & ~ismember(fold, blocs);
        if any(exclus)
            % every step closer than 'purge' to an excluded block is removed
            pas_ok = pas_ok & bwdist_1d(exclus, N) > cfg.purge;
        end
        ok = all(isfinite(Y), 2) & fenetre_dans(orig, pas_ok, L - 1, H);
    end
end


function ok = fenetre_dans(orig, masque, avant, apres)
% True if all steps i-avant .. i+apres are in masque.
c = [0; cumsum(masque(:))];
N = numel(masque);
a = orig - avant;  b = orig + apres;
ok = a >= 1 & b <= N;
ok(ok) = (c(b(ok) + 1) - c(a(ok))) == (b(ok) - a(ok) + 1);
end


function d = bwdist_1d(masque, N)
% Distance (in steps) to the nearest step where masque is true.
d = inf(N, 1);
idx = find(masque);
if isempty(idx), return; end
p = -inf;
for i = 1:N
    if masque(i), p = i; end
    d(i) = i - p;
end
p = inf;
for i = N:-1:1
    if masque(i), p = i; end
    d(i) = min(d(i), p - i);
end
end
