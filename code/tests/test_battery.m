function test_battery()
% TEST_BATTERY  Checks the limits and the energy balance on independent cases.
bat = bat_params(10);
tol = 1e-9;
[e,c,d,i,x] = bat_step(5, 2, 3, 1, bat);
assert(abs(e-5.95)<tol && c==2 && d==0 && i==0 && x==0);
[e,c,d,i,x] = bat_step(5, -2, 0, 3, bat);
assert(abs(e-(5-1/0.95))<tol && c==0 && d==2 && i==1 && x==0);
[e,c] = bat_step(bat.Emax, 5, 0, 0, bat);
assert(e==bat.Emax && c==0);
[e,~,d] = bat_step(bat.Emin, -5, 0, 0, bat);
assert(e==bat.Emin && d==0);
[e,c] = bat_step(8.9, 5, 0, 0, bat);
assert(abs(e-bat.Emax)<tol && abs(c-0.1/(0.95*0.5))<tol);
empty = bat_params(0);
[e,c,d,i,x] = bat_step(0, 5, 1, 3, empty);
assert(e==0 && c==0 && d==0 && i==2 && x==0);
rng(23);
e = bat.E0;
for k=1:2000
    previous = e;
    pv = 6*rand;
    demand = 6*rand;
    [e,c,d,i,x] = bat_step(e, 20*rand-10, pv, demand, bat);
    assert(e>=bat.Emin-tol && e<=bat.Emax+tol);
    assert(c<=bat.Pmax && d<=bat.Pmax && c*d==0 && i*x==0);
    assert(abs(i-x-(demand-pv+c-d))<tol);
    assert(abs(e-previous-bat.dt*(bat.eta_c*c-d/bat.eta_d))<tol);
end
fprintf('test_battery: OK (limits, losses, balances, no battery, 2000 random steps)\n');
end
