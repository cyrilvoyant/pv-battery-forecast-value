function S = trajectory_summary(D, bat, J, R)
% TRAJECTORY_SUMMARY  Measures shared by all trajectories: cost, energy balance, cycles, reversals.
% Equivalent full cycles: energy in and out of the store / twice the usable energy.
% Reversals: changes of direction between two active steps, idle steps ignored.
J=J(:); p=R.Pch(:); d=R.Pdis(:); E=R.E(:);
assert(numel(E)==numel(J)+1 && numel(p)==numel(J) && numel(d)==numel(J));
assert(all(isfinite([E;p;d])),'EMS:NonFinite','Non-finite trajectory.');
net=D.load(J)-D.pv(J)+p-d;
imp=max(net,0); exp=max(-net,0);
tol=1e-7*max(1,bat.C);
S.balance_error=max(abs(diff(E)-bat.dt*(bat.eta_c*p-d/bat.eta_d)));
assert(min(E)>=bat.Emin-tol && max(E)<=bat.Emax+tol && ...
    min([p;d])>=-tol && max([p;d])<=bat.Pmax+tol && ...
    max(min(p,d))<=tol && S.balance_error<=tol,'EMS:Physics','Constraints violated.');
S.cost_raw=sum((D.buy(J).*imp-D.sell(J).*exp)*bat.dt);
S.terminal_credit=(E(end)-bat.E0)*bat.eta_d*mean(D.buy(J));
S.cost_adjusted=S.cost_raw-S.terminal_credit;
S.import_kWh=sum(imp)*bat.dt; S.export_kWh=sum(exp)*bat.dt;
S.charge_kWh=sum(p)*bat.dt; S.discharge_kWh=sum(d)*bat.dt;
S.throughput_stock_kWh=sum(bat.eta_c*p+d/bat.eta_d)*bat.dt;
if bat.Emax>bat.Emin
    S.cycles_stock=S.throughput_stock_kWh/(2*(bat.Emax-bat.Emin));
else
    S.cycles_stock=0;
end
charge=p>tol; discharge=d>tol;
S.charge_fraction=mean(charge); S.discharge_fraction=mean(discharge);
S.charge_episodes=sum(diff([false;charge])==1);
S.discharge_episodes=sum(diff([false;discharge])==1);
sens=double(charge)-double(discharge); sens=sens(sens~=0);
S.reversals=sum(diff(sens)~=0);
S.E_min=min(E); S.E_max=max(E); S.E_final=E(end);
S.at_min=mean(E(2:end)<=bat.Emin+tol); S.at_max=mean(E(2:end)>=bat.Emax-tol);
if isfield(R,'t_dec')
    S.decision_median_s=median(R.t_dec); S.decision_p95_s=prctile(R.t_dec,95);
    S.decision_max_s=max(R.t_dec);
end
end
