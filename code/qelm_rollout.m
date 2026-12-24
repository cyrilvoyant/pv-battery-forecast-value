function R = qelm_rollout(Q, D, bat, J)
% QELM_ROLLOUT  Runs the policy step by step over the indices J.
%
%   R = qelm_rollout(Q, D, bat, J)
%
%   J must be contiguous steps (>= 49). Start at E0 (50 %).
%   Used to choose the settings (qelm_cv) and for diagnostics.
%   The results of the paper come from the common simulation (simulate_policy).
%
%   R.cout      : cost over J (EUR) with the value of the change in stored
%                 energy (E_end - E0, at the mean purchase price over J); the
%                 final state of charge is not constrained
%   R.cout_brut : cost alone
%   R.a         : actions; R.Pch, R.Pdis: power applied
%   R.E         : stored energy (nJ+1 values)
%   R.t_dec     : decision time per step (s)
%   R.resume    : time at minimum / maximum state of charge, equivalent cycles, import due to charging

J = J(:);
nJ = numel(J);
E = bat.E0;
R.a = zeros(nJ, 1);  R.Pch = zeros(nJ, 1);  R.Pdis = zeros(nJ, 1);
R.E = zeros(nJ + 1, 1);  R.E(1) = E;
R.t_dec = zeros(nJ, 1);
cout = 0;
imp_charge = 0;
tol = 1e-9 * max(1, bat.C);
% state with prices clipped as in training (Q.ecr); cost at the true prices
Ds = D;
if isfield(Q, 'ecr') && ~isempty(Q.ecr), Ds = ecreter_prix(D, [], Q.ecr); end
for k = 1:nJ
    i = J(k);
    tic;
    x = qelm_state(Ds, i, E / bat.C, Q.info);
    a = qelm_act(Q, x, E, bat);
    R.t_dec(k) = toc;
    % shared rule: no discharge when a price known at the decision is negative
    P = qelm_consigne(a, D.pv(i), D.load(i), bat);
    if isfield(D, 'regle') && D.regle(i) || ~isfield(D, 'regle') && (D.buy(i) < 0 || D.sell(i) < 0)
        P = max(P, 0);
    end
    [E, Pch, Pdis, Pimp, Pexp] = bat_step(E, P, D.pv(i), D.load(i), bat);
    cout = cout + (D.buy(i) * Pimp - D.sell(i) * Pexp) * bat.dt;
    % additional import caused by charging (compared with idle)
    imp_charge = imp_charge + (Pimp - max(D.load(i) - D.pv(i), 0)) * bat.dt * (Pch > 0);
    R.a(k) = a;  R.Pch(k) = Pch;  R.Pdis(k) = Pdis;
    R.E(k + 1) = E;
end
R.cout_brut = cout;
R.cout = cout - (E - bat.E0) * bat.eta_d * mean(D.buy(J));

R.resume.part_socmin = mean(R.E(2:end) <= bat.Emin + tol);
R.resume.part_socmax = mean(R.E(2:end) >= bat.Emax - tol);
% cycles on the storage side, same definition as trajectory_summary (cycles_stock)
R.resume.cycles = sum(bat.eta_c * R.Pch + R.Pdis / bat.eta_d) * bat.dt / (2 * (bat.Emax - bat.Emin));
R.resume.import_charge_kWh = imp_charge;
R.resume.part_ch_appliquee = mean(R.Pch > 0);
R.resume.part_dis_appliquee = mean(R.Pdis > 0);
end
