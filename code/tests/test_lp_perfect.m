% TEST_LP_PERFECT  Analytical checks of the signs, the losses and the final energy.
addpath(fullfile(fileparts(mfilename('fullpath')),'..'));
D=struct('pv',[0;0],'load',[0;2],'buy',[.1;.4],'sell',[0;0]);
bat=bat_params(2,2); bat.E0=bat.Emin;
bat.Emax=bat.Emin+1/bat.eta_d;   % usable capacity exactly sufficient for the need
R=lp_perfect(D,bat,(1:2)');
% Charging 1/eta^2 kWh (AC) in the first step supplies 1 kWh afterwards.
expected=.1/(bat.eta_c*bat.eta_d);
assert(abs(R.cout-expected)<1e-7);
assert(abs(R.E(end)-bat.E0)<1e-7);
assert(R.Pch(1)>0 && R.Pdis(2)>0);
% No storage: exactly the balance of the home.
R0=lp_perfect(D,bat_params(0),[1;2]);
assert(abs(R0.cout-.4)<1e-9);
% Crossed prices: integer formulation, never two grid flows at once.
D.sell(1)=.2;
R=lp_perfect(D,bat,[1;2]);
assert(strcmp(R.solver,'MILP'));
assert(all(R.Pimp.*R.Pexp<1e-9) && all(R.Pch.*R.Pdis<1e-9));
% Negative price, full battery: no paid dissipative cycle.
bat.E0=bat.Emax;
P=storage_plan(0,0,-1,-1,bat,0);
assert(abs(P.power)<1e-7 && abs(P.cost)<1e-7);
% Crossed prices without need nor available energy: no fictitious arbitrage with the grid.
bat.E0=bat.Emin;
P=storage_plan(0,0,.1,.5,bat,0);
assert(abs(P.power)<1e-7 && abs(P.cost)<1e-7);
fprintf('test_lp_perfect: OK (arbitrage, losses, final energy, no battery, negative and crossed prices)\n');
