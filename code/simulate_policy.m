function R = simulate_policy(D, bat, J, policy)
% SIMULATE_POLICY  Runs a policy, or a vector of signed set-points, step by step.
% policy(i,E) returns kW: positive to charge, negative to discharge.
% R.cout includes the value of the change in stored energy (Eq. 2 of the paper); R.cout_brut does not.
J=J(:); n=numel(J);
assert(n>0 && all(diff(J)==1),'EMS:Period','Contiguous steps required.');
if isnumeric(policy), assert(numel(policy)==n); end
R.E=zeros(n+1,1); R.E(1)=bat.E0;
R.Pch=zeros(n,1); R.Pdis=zeros(n,1);
R.Pimp=zeros(n,1); R.Pexp=zeros(n,1); R.t_dec=zeros(n,1);
% Rule shared by all controllers: no discharge when a price known at the decision is negative.
% D.regle holds this rule, computed from the prices known at the decision (qelm_data); without it,
% the true prices of the step are used (tests).
if isfield(D,'regle'), regle=D.regle; else, regle=D.buy<0 | D.sell<0; end
for k=1:n
    t0=tic;
    if isa(policy,'function_handle'), p=policy(J(k),R.E(k)); else, p=policy(k); end
    R.t_dec(k)=toc(t0);
    if regle(J(k)), p=max(p,0); end
    [R.E(k+1),R.Pch(k),R.Pdis(k),R.Pimp(k),R.Pexp(k)]=...
        bat_step(R.E(k),p,D.pv(J(k)),D.load(J(k)),bat);
end
R.summary=trajectory_summary(D,bat,J,R);
R.cout_brut=R.summary.cost_raw;
R.cout=R.summary.cost_adjusted;
end
