% LANCER_FUTUR  ELM^Q-ahead: the state holds the next 48 prices as LP-pred sees them (published: true value;
% otherwise forecast spot price) in place of the past 48 prices. The 9 sizes (3k and more on the GPU), selection
% (10 cases x 5 seeds), then main experiment (12 homes x 8 tariffs). AND confirmation on the 12 homes never used
% before (data/qc/panel_confirmation.csv), frozen settings, at the 9 sizes. To be run AFTER the campaign. In MATLAB:
%   run code/campaign/lancer_futur
cd(fileparts(mfilename('fullpath')));
delete(gcp('nocreate'));
c = parcluster('Processes');
delete(c.Jobs);
j = batch('lancer_campagne2', 'Pool', 63, 'Workspace', struct('variante', 'futur', 'confirmation', true, 'tolerer_incomplet', 20000, 'gpu_max', 4));
fprintf('ELM^Q-ahead + confirmation started in the background (state: %s).\n', j.State);
