function R = lp_pred(D, bat, J, F)
% LP_PRED  Plans the next 24 h at every step; only the first set-point is applied.
% F.pv/load/buy/sell: N x H, row i known BEFORE step i, column 1 = step i.
% The controller reads no future value of D.
% Same solver as lp_perfect; R.solver tells LP from MILP.
J=J(:); n=numel(J); H=round(24/bat.dt); N=numel(D.pv);
assert(n>0 && all(diff(J)==1) && J(1)>=1 && J(end)<=N);
for champ={'pv','load','buy','sell'}
    assert(isequal(size(F.(champ{1})),[N,H]),'EMS:ForecastShape','Forecasts expected as N x 24-h horizon.');
end
R.E=zeros(n+1,1); R.E(1)=bat.E0;
R.Pch=zeros(n,1); R.Pdis=zeros(n,1); R.Pimp=zeros(n,1); R.Pexp=zeros(n,1);
R.t_dec=zeros(n,1); R.solver=strings(n,1);
if isfield(D,'regle'), regle=D.regle; else, regle=D.buy<0 | D.sell<0; end
for k=1:n
    i=J(k); h=1:min(H,J(end)-i+1); t0=tic;
    local=bat; local.E0=min(bat.Emax,max(bat.Emin,R.E(k)));   % machine rounding
    % Mask of the plan = rule applied to the price KNOWN when each step of the horizon is decided:
    % step 1 = D.regle(i); next steps = price of the step if it is published at its decision, otherwise price
    % of the previous step (real time), all read in the forecast F issued before i (never in future values of D).
    bf=F.buy(i,h); sf=F.sell(i,h);
    if isfield(D,'buy_i_connu') && ~D.buy_i_connu,   bf=[NaN bf(1:end-1)]; end
    if isfield(D,'sell_i_connu') && ~D.sell_i_connu, sf=[NaN sf(1:end-1)]; end
    masque=bf(:)<0 | sf(:)<0;
    masque(1)=regle(i);
    p=storage_plan(F.pv(i,h),F.load(i,h),F.buy(i,h),F.sell(i,h),...
        local,local.eta_d*mean(F.buy(i,h)),masque);
    R.t_dec(k)=toc(t0); R.solver(k)=string(p.solver);
    u=p.power(1);
    if regle(i), u=max(u,0); end   % shared rule, on the price known at the decision
    [R.E(k+1),R.Pch(k),R.Pdis(k),R.Pimp(k),R.Pexp(k)]=...
        bat_step(R.E(k),u,D.pv(i),D.load(i),bat);
end
R.summary=trajectory_summary(D,bat,J,R);
R.cout=R.summary.cost_adjusted; R.cout_brut=R.summary.cost_raw;
end
