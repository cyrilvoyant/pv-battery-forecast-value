function P = qelm_consigne(a, pv, load_kw, bat)
% QELM_CONSIGNE  Signed set-point (kW, positive to charge) of an action of ELM^Q.
%
%   1 = charge at +Pmax, 2 = idle, 3 = discharge at -Pmax,
%   4 = follow the rule RBS (self-consumption mode: set-point pv - demand of the
%       step, as RBS; option with 4 actions, used in the paper).
%   bat_step then applies the limits of power and energy.
P = (2 - a) * bat.Pmax;
r = a == 4;
if any(r(:))
    rbs = pv - load_kw;
    if isscalar(a), P = rbs; else, P(r) = rbs(r); end
end
end
