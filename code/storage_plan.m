function P = storage_plan(pv, demande, achat, vente, bat, valeur_finale, interdit)
% STORAGE_PLAN  Optimal battery plan for given PV, demand and prices (linear program of the paper).
% Rule shared by all controllers: no discharge at a negative price. interdit (optional, n x 1): steps where
% the discharge is forbidden; default: steps with a negative price. LP-perfect receives the same mask as the
% controllers, so that all choose in the same set; at the steps with a negative price where the discharge stays
% allowed, a binary variable excludes simultaneous charge and discharge. The LP is solved first, a MILP only if
% its solution is not physically feasible.
% A premature stop of the solver is never presented as a certified optimum.
pv=pv(:); demande=demande(:); achat=achat(:); vente=vente(:); n=numel(pv);
assert(n>0 && all([numel(demande),numel(achat),numel(vente)]==n));
assert(all(isfinite([pv;demande;achat;vente;valeur_finale])) && ...
    all(pv>=0 & demande>=0),'EMS:Inputs','Non-finite inputs or negative powers.');
assert(bat.E0>=bat.Emin && bat.E0<=bat.Emax);
t0=tic; net=demande-pv;
if bat.Pmax==0
    P.power=zeros(n,1); P.E=bat.E0*ones(n,1);
    P.cost=sum((achat.*max(net,0)-vente.*max(-net,0))*bat.dt);
    P.solver='analytic'; P.t_solve=toc(t0); P.output=struct(); return;
end
U=speye(n); Z=sparse(n,n);
B=U-sparse(2:n,1:n-1,ones(n-1,1),n,n);
Aeq=[-U,U,U,-U,Z; -bat.dt*bat.eta_c*U,bat.dt/bat.eta_d*U,Z,Z,B];
beq=[net;bat.E0;zeros(n-1,1)];
f=[zeros(2*n,1);bat.dt*achat;-bat.dt*vente;zeros(n,1)];
f(end)=-valeur_finale;
lb=[zeros(4*n,1);bat.Emin*ones(n,1)];
ub=[bat.Pmax*ones(2*n,1);max(net,0)+bat.Pmax;max(-net,0)+bat.Pmax;bat.Emax*ones(n,1)];
% Negative price: discharge forbidden, so simultaneous losses cannot pay. Elsewhere, the cost increases
% with the net import, and the clean-up below removes simultaneous flows without changing the cost.
if nargin < 7 || isempty(interdit), interdit = achat<0 | vente<0; end
ub(n+find(interdit(:)))=0;
% negative price with the discharge allowed by the mask: binary variable, charge or discharge
kb=find((achat<0 | vente<0) & ~interdit(:));
% Simultaneous import and export only pay if the export price exceeds the purchase price.
bad=find(achat<vente); intcon=[];
% Steps without discharge (negative price), exact reductions: no export if the home consumes more than it
% produces (net >= 0), no import if its surplus exceeds Pmax; in between, the binary variable is kept, with
% valid inequalities of the convex hull of the step (import <= c (net+Pmax)/Pmax, export <= -net (1 - c/Pmax)).
sd=bad(ub(n+bad)==0);
ub(3*n+sd(net(sd)>=0))=0;
ub(2*n+sd(net(sd)+bat.Pmax<=0))=0;
mix=sd(net(sd)<0 & net(sd)+bat.Pmax>0);
Ac=sparse(2*numel(mix),5*n); bc=zeros(2*numel(mix),1);
for j=1:numel(mix)
    k=mix(j);
    Ac(2*j-1,[2*n+k k])=[bat.Pmax -(net(k)+bat.Pmax)];
    Ac(2*j,[3*n+k k])=[bat.Pmax -net(k)]; bc(2*j)=-net(k)*bat.Pmax;
end
bad=sort([reshape(setdiff(bad,sd),[],1); mix(:)]);
[x,val,flag,info]=linprog(f,Ac,bc,Aeq,beq,lb,ub,optimoptions('linprog','Display','none'));
solveur='LP';
% HiGHS sometimes stops on a degenerate plan (persistence: constant PV and demand):
% same LP with finer tolerances, then interior point
if flag~=1
    [x,val,flag,info]=linprog(f,Ac,bc,Aeq,beq,lb,ub,optimoptions('linprog','Display','none',...
        'ConstraintTolerance',1e-9,'OptimalityTolerance',1e-9));
    solveur='LP-tol';
end
if flag~=1
    [x,val,flag,info]=linprog(f,Ac,bc,Aeq,beq,lb,ub,optimoptions('linprog','Display','none',...
        'Algorithm','interior-point-legacy','ConstraintTolerance',1e-10,'OptimalityTolerance',1e-10));
    solveur='LP-pi';
end
if flag==1 && (any(min(x(2*n+bad),x(3*n+bad))>1e-6) || any(min(x(kb),x(n+kb))>1e-6))
    nb=numel(bad); nk=numel(kb); m=5*n;
    mode_reseau=m+(1:nb); mode_bat=m+nb+(1:nk); intcon=[mode_reseau mode_bat];
    A=sparse(2*nb+2*nk,m+nb+nk); b=zeros(2*nb+2*nk,1);
    for j=1:nb
        k=bad(j); r=2*j-1;
        A(r,[2*n+k mode_reseau(j)])=[1 -ub(2*n+k)];
        A(r+1,[3*n+k mode_reseau(j)])=[1 ub(3*n+k)]; b(r+1)=ub(3*n+k);
    end
    for j=1:nk
        k=kb(j); r=2*nb+2*j-1;
        A(r,[k mode_bat(j)])=[1 -bat.Pmax];
        A(r+1,[n+k mode_bat(j)])=[1 bat.Pmax]; b(r+1)=bat.Pmax;
    end
    A=[Ac sparse(size(Ac,1),nb+nk); A]; b=[bc; b];
    Aeq=[Aeq sparse(2*n,nb+nk)]; f=[f;zeros(nb+nk,1)];
    lb=[lb;zeros(nb+nk,1)]; ub=[ub;ones(nb+nk,1)];
    % optimum certified to 0.1 cent (absolute gap); at the time limit, the integer solution is kept with its gap
    % (solver 'MILP-ecart', gap in P.output) and is never presented as a certified optimum
    opts=optimoptions('intlinprog','Display','off','RelativeGapTolerance',1e-8,...
        'AbsoluteGapTolerance',1e-3,'MaxTime',120);
    [x,val,flag,info]=intlinprog(f,intcon,A,b,Aeq,beq,lb,ub,opts);
    solveur='MILP';
    if flag==2, flag=1; solveur='MILP-ecart'; end
end
assert(flag==1,'EMS:UnprovenOptimum','Optimum not certified: %s',info.message);
assert(max(abs(Aeq*x-beq))<1e-5,'EMS:Residual','Solver residual too large.');
% Clean-up of the degenerate steps with positive prices: same stored energy, no simultaneous losses,
% grid balance recomputed.
E=x(4*n+1:5*n); delta=diff([bat.E0;E])/bat.dt;
charge=max(delta,0)/bat.eta_c; decharge=max(-delta,0)*bat.eta_d;
power=charge-decharge; reseau=net+power;
cout=sum((achat.*max(reseau,0)-vente.*max(-reseau,0))*bat.dt)...
    -(E(end)-bat.E0)*valeur_finale;
objectif=val+bat.E0*valeur_finale;
assert(max(abs(power))<=bat.Pmax+1e-5,'EMS:PlanPower','Power too large.');
tolc=1e-5*max(1,abs(objectif));
% A MILP is certified only to the absolute gap (1e-3 EUR). It can stop at the root node with simultaneous
% charge and discharge, which the clean-up removes while lowering the cost. For a MILP, the clean-up may
% therefore only keep or lower the cost.
if startsWith(solveur,'MILP')   % solution certified to the gap, or not optimal (MILP-ecart)
    assert(cout<=objectif+tolc,'EMS:CanonicalCost','The clean-up increases the cost.');
else
    assert(abs(cout-objectif)<=tolc,...
        'EMS:CanonicalCost','Removing simultaneous flows changes the optimal cost.');
end
P.power=power; P.E=E; P.cost=cout; P.solver=solveur;
P.output=info; P.t_solve=toc(t0); P.n_binary=numel(intcon);
end
