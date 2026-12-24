% LANCER  Starts the campaign in the background. In MATLAB:
%   run code/campaign/lancer
% Closes a pool left open, deletes the old jobs of the profile, then batch() with 63 workers.
% After a stop: same command (nothing is lost).
cd(fileparts(mfilename('fullpath')));
delete(gcp('nocreate'));
c = parcluster('Processes');
delete(c.Jobs);
j = batch('lancer_campagne2', 'Pool', 63);
fprintf('Campaign started in the background (state: %s).\n', j.State);
