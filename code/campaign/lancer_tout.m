% LANCER_TOUT  The two experiments that explain the results, in one job:
%   - pooling: 49 groups of homes (data/qc/agregats.csv), shared battery of 10 k kWh and 5 k kW, ELM^Q with 5k
%     neurons and frozen setting, SISO and MIMO forecasts of the groups, same controllers -> E1agreg_Nh5000/;
%   - E2: cost of the forecast errors, one forecast at a time (PV, demand, purchase price, export price, then
%     all), s = 0.5, 1, 1.5, 2 and perfect forecasts, LP-pred, 12 panel homes x 8 tariffs -> E2x/.
% To be run AFTER lancer_futur (this launcher deletes the current jobs). In MATLAB:
%   run code/campaign/lancer_tout
cd(fileparts(mfilename('fullpath')));
delete(gcp('nocreate'));
c = parcluster('Processes');
delete(c.Jobs);
j = batch('lancer_campagne2', 'Pool', 63, 'Workspace', struct('agregation', true, 'e2', true, 'tailles_a_faire', 5000));
fprintf('Pooling + forecast errors started in the background (state: %s).\n', j.State);
