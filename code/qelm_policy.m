function pol = qelm_policy(Q, D, bat)
% QELM_POLICY  ELM^Q in the form expected by simulate_policy.
%
%   pol = qelm_policy(Q, D, bat)
%   R   = simulate_policy(D, bat, J, pol)
%
%   pol(i, E) returns the set-point in kW (positive to charge), see
%   qelm_consigne. ELM^Q is thus evaluated by the same simulation and the same
%   measures (cost, cycles on the storage side, reversals, time) as the others.

% prices clipped as in training (Q.ecr, option cfg.ecretage of qelm_train) for the STATE only;
% the simulation always counts the cost at the true prices
Ds = D;
if isfield(Q, 'ecr') && ~isempty(Q.ecr), Ds = ecreter_prix(D, [], Q.ecr); end
pol = @(i, E) qelm_consigne(qelm_act(Q, qelm_state(Ds, i, E / bat.C, Q.info), E, bat), D.pv(i), D.load(i), bat);
end
