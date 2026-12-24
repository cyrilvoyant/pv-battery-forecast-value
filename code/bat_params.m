function bat = bat_params(C, c_rate)
% BAT_PARAMS  Home battery: kWh, kW and hours.
if nargin < 2, c_rate = 0.5; end
if isstruct(c_rate)
    cfg = c_rate;
    if isfield(cfg, 'c_rate'), c_rate = cfg.c_rate; else, c_rate = 0.5; end
end
validateattributes(C, {'numeric'}, {'scalar','real','finite','nonnegative'});
validateattributes(c_rate, {'numeric'}, {'scalar','real','finite','positive'});
bat.C = C;
bat.Pmax = c_rate * C;
bat.soc_min = 0.10;
bat.soc_max = 0.90;
bat.eta_c = 0.95;
bat.eta_d = 0.95;
bat.dt = 0.5;
bat.Emin = bat.soc_min * C;
bat.Emax = bat.soc_max * C;
bat.E0 = 0.50 * C;
end
