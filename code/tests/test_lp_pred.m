% TEST_LP_PRED  Alignment, causality and constraints of the rolling plan.
addpath(fullfile(fileparts(mfilename('fullpath')),'..'));
D=struct('pv',zeros(4,1),'load',[0;1;2;1],...
    'buy',[.1;.1;.4;.4],'sell',zeros(4,1));
F=persistence_forecasts(D,48);
assert(all(isnan(F.pv(1,:))) && all(F.load(3,:)==D.load(2)));
bat=bat_params(2);
R=lp_pred(D,bat,(2:4)',F);
assert(all(isfinite(R.E)) && all(R.E>=bat.Emin-1e-8) && all(R.E<=bat.Emax+1e-8));
% Future values must not change the first set-point.
D2=D; D2.pv(3:4)=100; D2.load(3:4)=0; D2.buy(3:4)=-3;
R2=lp_pred(D2,bat,(2:4)',F);
assert(abs(R.Pch(1)-R2.Pch(1))<1e-9 && abs(R.Pdis(1)-R2.Pdis(1))<1e-9);
% Perfect forecasts: same first decision as the full plan, same final value.
for champ={'pv','load','buy','sell'}
    F.(champ{1})(2,1:3)=D.(champ{1})(2:4)';
end
R=lp_pred(D,bat,(2:4)',F); P=lp_perfect(D,bat,(2:4)');
assert(abs(R.E(2)-P.E(2))<1e-7);
R0=lp_pred(D,bat_params(0),(2:4)',F);
assert(abs(R0.cout-sum(D.load(2:4).*D.buy(2:4))*.5)<1e-8);
fprintf('test_lp_pred: OK (alignment, causality, perfect reference, no battery)\n');
