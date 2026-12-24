function R = lp_perfect(D, bat, J)
% LP_PERFECT  Perfect foresight over the steps J: lowest attainable cost, reference of Eq. (3).
% Same value for the final stored energy as the other controllers; the final state of charge is free.
% The program becomes a MILP when the prices require exclusive flows; R.solver records it.
J=J(:); n=numel(J); t0=tic;
assert(n>0 && all(diff(J)==1),'EMS:Period','Contiguous steps required.');
% Same discharge mask as the controllers (D.regle).
if isfield(D,'regle'), masque=D.regle(J); else, masque=[]; end
P=storage_plan(D.pv(J),D.load(J),D.buy(J),D.sell(J),bat,bat.eta_d*mean(D.buy(J)),masque);
tol=1e-6*max(1,bat.C);
% The grid balance is recomputed, without simultaneous import and export.
R=simulate_policy(D,bat,J,P.power);   % same mask in the replay (D.regle)
R.lp_objective=P.cost;
assert(abs(R.cout-R.lp_objective)<1e-5*max(1,abs(R.lp_objective)),...
    'EMS:LPReplay','The physical replay differs from the LP cost.');
assert(max(abs(R.E(2:end)-P.E))<tol,'EMS:LPEnergy','Energy of the plan not reproduced.');
R.t_solve=toc(t0); R.solver_output=P.output; R.solver=P.solver;
end
