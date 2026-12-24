function a = qelm_act(Q, x, E, bat)
% QELM_ACT  Action of ELM^Q: a = argmax_a Q(s, a), among the feasible actions.
%
%   a = qelm_act(Q, x, E, bat)
%
%   x : row(s) of states (qelm_state), E: stored energy (kWh), same number of rows
%   a : 1 = charge, 2 = idle, 3 = discharge, 4 = follow the rule RBS (option with 4 actions)
%
%   Mask: no charge if the battery is full, no discharge if it is empty
%   (same rule as in the targets of qelm_train). In case of a strict tie
%   (empty model), the battery stays idle.

tol = 1e-9 * max(1, bat.C);
q = elm_hidden(Q.M, x) * Q.beta;
if isfield(Q, 'c'), q = q + Q.c; end   % constant term (option cfg.centrer of qelm_train)
q(E(:) >= bat.Emax - tol, 1) = -Inf;
q(E(:) <= bat.Emin + tol, 3) = -Inf;
[qmax, a] = max(q, [], 2);
a(all(q == qmax | isinf(q), 2)) = 2;
end
