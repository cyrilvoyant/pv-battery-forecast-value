function [E_next, Pch, Pdis, Pimp, Pexp] = bat_step(E, Pbat, pv, load_kw, bat)
% BAT_STEP  Applies a signed set-point: positive to charge, negative to discharge.
% The limits apply to the power actually exchanged. Losses are counted in the battery only;
% PV and demand are measured on the AC side.
validateattributes(E, {'numeric'}, {'real','finite'});
validateattributes(Pbat, {'numeric'}, {'real','finite'});
validateattributes(pv, {'numeric'}, {'real','finite','nonnegative'});
validateattributes(load_kw, {'numeric'}, {'real','finite','nonnegative'});
% Scalars are expanded; arrays must have the same shape.
args = {E,Pbat,pv,load_kw};
shape = [];
for k=1:numel(args)
    if ~isscalar(args{k})
        if isempty(shape), shape=size(args{k}); end
        assert(isequal(size(args{k}),shape), 'EMS:Shape', ...
            'Arrays must have the same shape.');
    end
end
tol = 1e-9 * max(1, bat.C);
assert(all(E >= bat.Emin-tol & E <= bat.Emax+tol, 'all'), ...
    'EMS:InitialEnergy', 'Initial energy outside the physical bounds.');
E = min(bat.Emax, max(bat.Emin, E));
Pch = min(min(max(Pbat,0),bat.Pmax), (bat.Emax-E)/(bat.eta_c*bat.dt));
Pdis = min(min(max(-Pbat,0),bat.Pmax), (E-bat.Emin)*bat.eta_d/bat.dt);
E_next = E + bat.dt*(bat.eta_c*Pch-Pdis/bat.eta_d);
Pgrid = load_kw-pv+Pch-Pdis;
Pimp = max(Pgrid, 0);
Pexp = max(-Pgrid, 0);
end
