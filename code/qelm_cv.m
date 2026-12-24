function S = qelm_cv(Dsrc, bat, fold, cfg)
% QELM_CV  Validation on the 4 seasonal blocks of the first year.
%
%   S = qelm_cv(D, bat, fold, cfg)        same data for all blocks
%   S = qelm_cv(@(f) ..., bat, fold, cfg) data specific to block f
%
%   The second form is required as soon as the data depend on a trained
%   model: forecasts (elm_forecast, column F.Pcv1(:, f)) or thresholds of the
%   ordinal variables (computed without block f). No part of the chain has
%   then seen the validated block f.
%
%   fold : 0 outside the first year, 1..4 = validation block
%   cfg  : fields of qelm_train + .K_list (numbers of iterations tested)
%          + .purge (steps removed around each block, 48)
%
%   S.cout(f, j, l) : cost of block f with K_list(j) iterations and lambda(l)
%   S.K, S.lambda   : pair with the lowest total cost over the 4 blocks
%   The test (second year) is never used here.

%   Resuming (optional): cfg.reprise = .mat file; the costs are saved after each (block, lambda) and, after a
%   restart, the complete blocks are skipped (an incomplete block is trained again, then only the missing
%   lambda are evaluated). Without this field, nothing changes.

S.K_list = cfg.K_list(:)';
S.lambda_list = cfg.lambda(:)';
S.cout = zeros(4, numel(S.K_list), numel(S.lambda_list));
S.t_train = zeros(4, 1);
reprise = isfield(cfg, 'reprise') && ~isempty(cfg.reprise);
fait = false(4, numel(S.lambda_list));
% with cfg.signature_reprise, a saved point is used only if it has the same signature (configuration, data,
% code); otherwise it is ignored and the computation starts from zero
sig = '';  if isfield(cfg, 'signature_reprise'), sig = cfg.signature_reprise; end
if reprise && isfile(cfg.reprise)
    R0 = load(cfg.reprise);
    if ~isempty(sig) && ~(isfield(R0, 'signature') && strcmp(R0.signature, sig)), R0.K_list = []; end
    if isequal(R0.K_list, S.K_list) && isequal(R0.lambda_list, S.lambda_list)
        S.cout = R0.cout;  S.t_train = R0.t_train;  fait = R0.fait;
    end
end
for f = 1:4
    if all(fait(f, :)), continue; end
    if isa(Dsrc, 'function_handle'), D = Dsrc(f); else, D = Dsrc; end
    bloc = find(fold == f);
    bloc = bloc(bloc >= 49);   % 48 lags needed
    lo = min(bloc) - cfg.purge;
    hi = max(bloc) + cfg.purge;
    It = find(fold > 0);
    It = It(It < lo | It > hi);
    cfgf = cfg;
    cfgf.K = max(S.K_list);
    Q = qelm_train(D, bat, It, cfgf);
    S.t_train(f) = Q.t_train;
    for l = 1:numel(S.lambda_list)
        if fait(f, l), continue; end
        for j = 1:numel(S.K_list)
            Q.beta = Q.B(:, :, S.K_list(j), l);
            if isfield(Q, 'C'), Q.c = Q.C(S.K_list(j), :, l); end   % constant term (cfg.centrer)
            R = qelm_rollout(Q, D, bat, bloc);
            S.cout(f, j, l) = R.cout;
        end
        if reprise
            fait(f, l) = true;
            cout = S.cout;  t_train = S.t_train;  K_list = S.K_list;  lambda_list = S.lambda_list; %#ok<NASGU>
            signature = sig; %#ok<NASGU>
            save(cfg.reprise, 'cout', 't_train', 'fait', 'K_list', 'lambda_list', 'signature');
        end
    end
end
S.cout_total = squeeze(sum(S.cout, 1));   % K x lambda
S.cout_total = reshape(S.cout_total, numel(S.K_list), numel(S.lambda_list));
[~, ib] = min(S.cout_total(:));
[jb, lb] = ind2sub(size(S.cout_total), ib);
S.K = S.K_list(jb);
S.lambda = S.lambda_list(lb);
end
