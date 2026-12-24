function Q = qelm_train(D, bat, I, cfg)
% QELM_TRAIN  ELM^Q: fitted Q-iteration on the battery model.
%
%   Q = qelm_train(D, bat, I, cfg)
%
%   D   : data of the home and of the tariff (qelm_data)
%   bat : battery (bat_params)
%   I   : decision steps used for training (first year, or first year
%         without a validation block)
%   cfg : .Nh, .lambda (scalar or vector), .seed, .K (maximum number of iterations),
%         .nSOC, .info, .mem_max (bytes allowed to keep H in memory)
%         .n_ech (optional): number of samples (step, state of charge) drawn
%         at random instead of the full grid (e.g. 2 x 8760)
%         With a vector of lambda, H'H and H are computed once; one
%         factorization and one sequence of iterations per lambda. Q.B(:,:,k,l) =
%         beta after k iterations for lambda(l).
%
%   Principle
%   The battery changes neither PV, nor demand, nor prices. For each step i of I
%   and each sampled state of charge, every action (1 charge, 2 idle,
%   3 discharge, 4 rule RBS if cfg.actions = 4) is therefore simulated exactly:
%   reward r = saving compared with the home without battery, and
%   next state. All actions are covered, without exploration.
%
%   One hidden layer, one output per action: Q(s,.) = H(s) beta.
%   Iteration k (no discount, Q_0 = 0):
%       target(:,a) = r(:,a)/scale + max_a' Q_{k-1}(s'_a, a')
%       beta_k      = (H'H + lambda I) \ H' target
%   After k iterations, Q_k is the saving over the next k steps:
%   the number of iterations sets the planning horizon. It is chosen
%   by validation (qelm_cv) among the beta_k kept.
%   The scale of the rewards is set once on the training data
%   and stored in the model.

tic;
I = I(:);
I = I(I >= 49 & I <= numel(D.pv) - 1);   % 48 lags available + next step
% Option cfg.ecretage, e.g. [1 99]: prices clipped at the percentiles of the training data in the state and in the
% reward (spikes dominated the regression); bounds kept in Q.ecr and applied at the decision (qelm_policy).
ecr = [];
if isfield(cfg, 'ecretage') && ~isempty(cfg.ecretage), [D, ecr] = ecreter_prix(D, I, cfg.ecretage); end

% ---------- samples (step, state of charge) ----------
if isfield(cfg, 'n_ech') && cfg.n_ech > 0
    % random draw of n_ech pairs (step of I, uniform state of charge between
    % its bounds), with a separate generator so that it does not depend on the
    % draw of the hidden layer
    flux = RandStream('mt19937ar', 'Seed', 7919 + cfg.seed);
    Ii = I(randi(flux, numel(I), cfg.n_ech, 1));
    Ei = (bat.soc_min + (bat.soc_max - bat.soc_min) * rand(flux, cfg.n_ech, 1)) * bat.C;
else
    % regular grid: each step x nSOC levels
    soc_grid = linspace(bat.soc_min, bat.soc_max, cfg.nSOC);
    Ii = repmat(I, cfg.nSOC, 1);
    Ei = kron(soc_grid(:) * bat.C, ones(numel(I), 1));
end
n  = numel(Ii);

Xs = qelm_state(D, Ii, Ei / bat.C, cfg.info);
% number of actions: 3 (default), or 4 with "follow the rule RBS" (cfg.actions = 4, used in the paper)
nA = 3;
if isfield(cfg, 'actions'), nA = cfg.actions; end
r  = zeros(n, nA);
Xn = cell(1, nA);
E1s = cell(1, nA);
% reward = saving compared with the home without battery at the same step.
% This reference does not depend on the action: the optimal policy is the
% same as with the raw cost, but Q no longer contains the (large) cost of
% the home, only the (small) effect of the battery.
net = D.load(Ii) - D.pv(Ii);
cout0 = (D.buy(Ii) .* max(net, 0) - D.sell(Ii) .* max(-net, 0)) * bat.dt;
% shared rule: at a negative price (known at the decision), discharging becomes idle
if isfield(D, 'regle'), neg = D.regle(Ii); else, neg = D.buy(Ii) < 0 | D.sell(Ii) < 0; end
for a = 1:nA
    P = qelm_consigne(a * ones(n, 1), D.pv(Ii), D.load(Ii), bat);
    P(neg) = max(P(neg), 0);
    [E1, ~, ~, Pimp, Pexp] = bat_step(Ei, P, D.pv(Ii), D.load(Ii), bat);
    r(:, a) = cout0 - (D.buy(Ii) .* Pimp - D.sell(Ii) .* Pexp) * bat.dt;
    Xn{a} = qelm_state(D, Ii + 1, E1 / bat.C, cfg.info);
    E1s{a} = E1;
end
% the next step must belong to the training pool; otherwise the transition
% is terminal (no future value): no information from outside the pool
% (validation block, test year) enters the targets
suiv = ismember(Ii + 1, I);
tol = 1e-9 * max(1, bat.C);
echelle = mean(abs(r(:))) + eps;

t_etats = toc;
% ---------- hidden layer ----------
t1 = tic;
M = elm_init(Xs, cfg.Nh, cfg.seed);
% Scaling of the inputs by TYPE of series, option cfg.entrees:
% 'colonne' (default, column by column), 'type' (mean and standard deviation shared by the 48 lags of a series and
% by the copies of the state of charge), 'minmax' (each type mapped to [-1, 1], like the sin/cos of the calendar,
% left as they are), 'minmax_p' (same, bounds at the 1st and 99th percentiles; used in the paper).
entrees = 'colonne';
if isfield(cfg, 'entrees'), entrees = cfg.entrees; end
if ~strcmp(entrees, 'colonne') && any(strcmp(cfg.info, {'embedded', 'forecast', 'perfect', 'futur'}))
    groupes = {1:48, 49:96, 97:144, 145:192, 193:192 + D.soc_rep};
    for g = 1:numel(groupes)
        v = sort(reshape(Xs(:, groupes{g}), [], 1));
        switch entrees
            case 'type',     cg = mean(v);  sg = std(v, 1);
            case 'minmax',   cg = (v(end) + v(1)) / 2;  sg = (v(end) - v(1)) / 2;
            case 'minmax_p'
                lo = v(max(1, round(.01 * numel(v))));  hi = v(round(.99 * numel(v)));
                cg = (hi + lo) / 2;  sg = (hi - lo) / 2;
            otherwise, error('qelm_train: unknown cfg.entrees (%s)', entrees);
        end
        if sg < eps, sg = 1; end
        M.mu(groupes{g}) = cg;  M.sd(groupes{g}) = sg;
    end
    if startsWith(entrees, 'minmax')
        k = 193 + D.soc_rep : 198 + D.soc_rep;   % sin/cos of the calendar: already in [-1, 1]
        M.mu(k) = 0;  M.sd(k) = 1;
    end
    if strcmp(entrees, 'minmax_p'), M.borne = true; end   % values beyond the 1st and 99th percentiles set to ±1
end
% DIAGNOSTIC (off by default): robust scaling of the inputs, median and interquartile range / 1.349, so that
% price spikes do not squeeze the ordinary variations.
if isfield(cfg, 'echelle_robuste') && cfg.echelle_robuste
    Xt = sort(Xs, 1);  q = @(p) Xt(max(1, round(p * size(Xt, 1))), :);
    s = (q(0.75) - q(0.25)) / 1.349;
    M.mu = q(0.5);
    M.sd(s > eps) = s(s > eps);
end
Nh = cfg.Nh;
blk = max(1, floor(2e7 / (M.d_in + Nh)));
debuts = 1:blk:n;
garde = (1 + nA) * n * Nh * 4 <= cfg.mem_max;   % H(s) and H(s'_a) of the nA actions, single precision
% Option cfg.gpu: hidden layer, H'H, Cholesky and iterations on the GPU (H kept on the card in single precision,
% H'H and Cholesky in double); same code as on the CPU, g() = identity without GPU.
usegpu = isfield(cfg, 'gpu') && cfg.gpu && gpuDeviceCount > 0;
Mg = M;
if usegpu
    g = @(a) gpuArray(a);
    Mg.W = g(M.W);  Mg.b = g(M.b);  Mg.mu = g(M.mu);  Mg.sd = g(M.sd);
    garde = true;
else
    g = @(a) a;
end
if garde
    Hs = cell(numel(debuts), 1);  Hn = cell(numel(debuts), nA);
end

HtH = zeros(Nh, 'like', g(0));  hsum = zeros(1, Nh, 'like', g(0));
for j = 1:numel(debuts)
    idx = debuts(j):min(n, debuts(j) + blk - 1);
    H = elm_hidden(Mg, g(Xs(idx, :)));
    HtH = HtH + H' * H;
    hsum = hsum + sum(H, 1);
    if garde
        Hs{j} = single(H);
        for a = 1:nA, Hn{j, a} = single(elm_hidden(Mg, g(Xn{a}(idx, :)))); end
    end
end
t_H = toc(t1);
% Option cfg.centrer: outputs centered per action, with a constant term c that is not penalized. Without it
% (paper), the ridge penalty pulls Q towards 0 and not towards its mean, which acts like a discount.
centrer = isfield(cfg, 'centrer') && cfg.centrer;
hbar = hsum / n;
if centrer, HtH = HtH - n * (hbar' * hbar); end
C = zeros(cfg.K, nA, numel(cfg.lambda));
t_chol = 0;  t_fqi = 0;
lam = cfg.lambda(:)';
B = zeros(Nh, nA, cfg.K, numel(lam));
for l = 1:numel(lam)
t2 = tic;
R = chol(HtH + lam(l) * eye(Nh, 'like', HtH));   % one factorization per lambda
t_chol = t_chol + toc(t2);
t3 = tic;

% ---------- fitted Q-iteration ----------
beta = zeros(Nh, nA, 'like', HtH);  c = zeros(1, nA, 'like', HtH);
for k = 1:cfg.K
    HtY = zeros(Nh, nA, 'like', HtH);  ysum = zeros(1, nA, 'like', HtH);
    for j = 1:numel(debuts)
        idx = debuts(j):min(n, debuts(j) + blk - 1);
        if garde
            H = double(Hs{j});
        else
            H = elm_hidden(Mg, g(Xs(idx, :)));
        end
        cible = g(r(idx, :)) / echelle;
        if k > 1
            for a = 1:nA
                if garde
                    Hna = double(Hn{j, a});
                else
                    Hna = elm_hidden(Mg, g(Xn{a}(idx, :)));
                end
                qn = Hna * beta + c;
                % mask: no charge if the battery is full, no discharge if it is empty
                qn(E1s{a}(idx) >= bat.Emax - tol, 1) = -Inf;
                qn(E1s{a}(idx) <= bat.Emin + tol, 3) = -Inf;
                vsuiv = max(qn, [], 2);
                vsuiv(~suiv(idx)) = 0;   % terminal: no future value (and no NaN)
                cible(:, a) = cible(:, a) + vsuiv;
            end
        end
        HtY = HtY + H' * cible;
        ysum = ysum + sum(cible, 1);
    end
    if centrer
        beta = R \ (R' \ (HtY - hbar' * ysum));
        c = ysum / n - hbar * beta;
    else
        beta = R \ (R' \ HtY);
    end
    B(:, :, k, l) = gather(beta);  C(k, :, l) = gather(c);
end
t_fqi = t_fqi + toc(t3);
end

% ---------- model ----------
Q.M = M;
Q.B = B;   % beta for each number of iterations and each lambda
Q.beta = B(:, :, end, 1);   % by default (qelm_cv chooses K and lambda)
Q.C = C;  Q.c = C(end, :, 1);   % constant terms (zero without cfg.centrer)
Q.ecr = ecr;   % clipping bounds of the prices (empty without cfg.ecretage)
Q.gpu = usegpu;
Q.K = cfg.K;
Q.echelle = echelle;
Q.info = cfg.info;
Q.lambda = lam;
Q.n_samples = n;
Q.nA = nA;
Q.M.d_out = nA;
Q.M = elm_count(Q.M);
Q.n_stored = Q.M.n_stored;
Q.n_fitted = Q.M.n_fitted;
Q.mac = Q.M.mac;
Q.t_train = toc;
% breakdown of the time (s): states and transitions, H and H'H, Cholesky, iterations
Q.t_parts = struct('etats', t_etats, 'H', t_H, 'chol', t_chol, 'fqi', t_fqi);
end
