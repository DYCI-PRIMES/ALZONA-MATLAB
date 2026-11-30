function files = print_alzona_twin()
%PRINT_ALZONA_TWIN  Pictures of the joined model's diagrams: results/alzona_twin_model.png and _controller.png.
%   files = print_alzona_twin()
%   alzona_twin_model.png        the top level: controller (cyan) <-> plant (yellow), the 1 ms samplers
%   alzona_twin_controller.png   inside the controller: the Arduino inputs, the Stateflow chart, the servo pins
root = twin_paths();
here = fullfile(root, 'simulink');
mdl = twin_ensure_built();
load_system(fullfile(here, [mdl '.slx']));
files.model = fullfile(root, 'results', 'alzona_twin_model.png');
files.controller = fullfile(root, 'results', 'alzona_twin_controller.png');
print(['-s' mdl], '-dpng', '-r150', files.model);
ctl = find_system(mdl, 'SearchDepth', 1, 'BlockType', 'SubSystem', 'SystemSampleTime', 'twinTs');
print(['-s' ctl{1}], '-dpng', '-r150', files.controller);
fprintf('print_alzona_twin: %s\n                   %s\n', files.model, files.controller);
end
