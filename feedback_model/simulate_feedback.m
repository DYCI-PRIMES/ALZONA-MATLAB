function simulate_feedback()
%SIMULATE_FEEDBACK  Simulate, measure and tune the singer's "in tune" display on the four recorded takes.
%   Run:  cd C:/Users/Robotics/Documents/alzona-matlab/feedback_model
%         build_feedback_model; simulate_feedback
%   The first run also runs pitch.js on every take (about a minute each, kept in work/).
%
%   1. Inputs, per take (load_takes): the singer's pitch in every frame from
%      the browser's OWN detector (pitch.js, 60 frames per second) on the
%      singer's channel with ALZONA's leak taken out; ALZONA's measured tuning
%      as the reference; the truth per note (take_truth: in tune within 25
%      cents of ALZONA's tuning, flat/sharp beyond 50).
%   2. Today's display (live_rule: A440, 15 cents, every frame), then the model
%      with today's numbers - first against A440, then against ALZONA - to
%      see what each change does on its own.
%   3. The sweep, with feedback_reference (fast): TOL_IN 10..30 cents x
%      hysteresis gap 0/5/10 x HOLD 0..250 ms, SILENCE 300 ms - 75 settings.
%   4. The choice: of the settings within 2 points of the best agreement
%      (about one standard error with ~270 notes), the one that flickers
%      least. Checked by leaving each take out in turn: choose on the others,
%      measure on the one left out.
%   5. The chosen setting run in Simulink (tuning_feedback.slx) on every take:
%      it must give the same state as feedback_reference on every frame.
%   6. Two more checks of the real situation: the left channel as saved (with
%      ALZONA's leak left in), and how many of the singer's frames the live
%      page's self-hearing guard would throw away.
%   Measures (feedback_metrics / pool_metrics): flicker = display changes per
%   second of singing (all 4 takes); agreement = share of judged notes whose
%   majority display state over the middle of the note matches the verdict
%   (3 takes; 16:00 has no singer verdict); time-to-verdict = from the note's
%   start until the display first shows the verdict; discrimination = share
%   of in-tune notes shown in tune + share of out-of-tune notes shown out of
%   tune - 1 (0 = the answer does not depend on how the note was sung; a
%   light that is always green scores 0 however much it "agrees").
%   The choice rule (step 4) was fixed before the results were seen and is
%   kept as it is; the discrimination figures show what it does and does not
%   buy, and feedback_choice.json counts the settings that beat today's page
%   on both flicker and discrimination.
%
%   Writes in results/: feedback_sweep.csv, feedback_compare.csv,
%   feedback_leave_one_out.csv, feedback_simulink_check.csv, feedback_guard.csv,
%   feedback_choice.json, feedback_frames.mat (every frame's state),
%   feedback_pareto.png, feedback_timeline.png.

here = fileparts(mfilename('fullpath'));
outDir = fullfile(here, 'results');
SILENCE_MS = 300;
AGREE_MARGIN = 0.02;

takes = load_takes("cancelled");
judged = find(arrayfun(@(tk) height(tk.notes) > 0, takes));
fprintf('%d takes, %d judged notes in %d of them\n', numel(takes), ...
    sum(arrayfun(@(tk) height(tk.notes), takes)), numel(judged));

%% 2. Today's display, and the model with today's numbers
P15 = feedback_params(15, 15, 0, SILENCE_MS);
displays = struct( ...
    'name', {"live page today (A440, 15 c, every frame)"; ...
             "model, live page's numbers, vs A440"; ...
             "model, live page's numbers, vs ALZONA"}, ...
    'fun', {@(tk) live_rule(tk.hz); @(tk) feedback_reference(tk.hz, 0, P15); ...
            @(tk) feedback_reference(tk.hz, tk.ref, P15)}, ...
    'out', {5; [3 4]; [3 4]});

%% 3. The sweep
[tolIn, gap, holdMs] = ndgrid([10 15 20 25 30], [0 5 10], [0 50 100 150 250]);
nSet = numel(tolIn);
sweep = cell(nSet, 1);
MsAll = cell(nSet, 1);
tic;
for s = 1:nSet
    P = feedback_params(tolIn(s), tolIn(s) + gap(s), holdMs(s), SILENCE_MS);
    [m, MsAll{s}] = evaluate(@(tk) feedback_reference(tk.hz, tk.ref, P), [3 4], takes, judged);
    sweep{s} = merge(struct('TOL_IN', P.TOL_IN, 'TOL_OUT', P.TOL_OUT, 'gap', gap(s), ...
        'HOLD_ms', P.HOLD_ms, 'HOLD_FRAMES', P.HOLD_FRAMES), m);
end
fprintf('sweep of %d settings: %.1f s\n', nSet, toc);
T = struct2table(vertcat(sweep{:}));
T.pareto = pareto_front(T.flicker, T.agreement);
T.pareto_binary = pareto_front(T.flicker, T.agreement_binary);
T.pareto_discrimination = pareto_front(T.flicker, T.discrimination);

%% 4. The choice, and a check that it is not tuned to one take
best = choose(T.flicker, T.agreement, T.HOLD_ms, T.gap, AGREE_MARGIN);
T.chosen = (1:nSet)' == best;
writetable(T, fullfile(outDir, 'feedback_sweep.csv'));
Pbest = feedback_params(T.TOL_IN(best), T.TOL_OUT(best), T.HOLD_ms(best), SILENCE_MS);
fprintf('chosen: TOL_IN %g, TOL_OUT %g, HOLD %g ms\n', Pbest.TOL_IN, Pbest.TOL_OUT, Pbest.HOLD_ms);
displays(end + 1) = struct('name', sprintf("model, chosen (TOL_IN %g, TOL_OUT %g, HOLD %g ms), vs ALZONA", ...
    Pbest.TOL_IN, Pbest.TOL_OUT, Pbest.HOLD_ms), ...
    'fun', @(tk) feedback_reference(tk.hz, tk.ref, Pbest), 'out', [3 4]);

%% Today vs the model, pooled and per take, on both channels
shown = cell(numel(displays), 1);
MsDisp = cell(numel(displays), 1);
rows = {};
for d = 1:numel(displays)
    [~, MsDisp{d}, shown{d}] = evaluate(displays(d).fun, displays(d).out, takes, judged);
    rows = [rows; compare_rows("cancelled", displays(d).name, takes, MsDisp{d}, judged)]; %#ok<AGROW>
end
rawTakes = load_takes("raw");
for d = [1 numel(displays)]
    [~, Ms] = evaluate(displays(d).fun, displays(d).out, rawTakes, judged);
    rows = [rows; compare_rows("raw (leak left in)", displays(d).name, rawTakes, Ms, judged)]; %#ok<AGROW>
end
Cmp = struct2table(vertcat(rows{:}));
writetable(Cmp, fullfile(outDir, 'feedback_compare.csv'));
disp(Cmp(Cmp.take == "all", :));

% Leave one take out: choose on the other takes, measure on the one left out.
liveMs = MsDisp{1};
loto = cell(numel(judged), 1);
for h = judged
    rest = setdiff(1:numel(takes), h);
    restJudged = find(ismember(rest, judged));        % positions within rest
    pooled = cellfun(@(Ms) pool_metrics(Ms(rest), restJudged), MsAll);
    k = choose([pooled.flicker]', [pooled.agreement]', T.HOLD_ms, T.gap, AGREE_MARGIN);
    leftOut = pool_metrics(MsAll{k}(h));
    today = pool_metrics(liveMs(h));
    loto{h == judged} = struct('left_out', takes(h).label, 'TOL_IN', T.TOL_IN(k), ...
        'TOL_OUT', T.TOL_OUT(k), 'HOLD_ms', T.HOLD_ms(k), 'same_as_chosen', k == best, ...
        'notes', leftOut.notes, 'agreement', leftOut.agreement, ...
        'agreement_binary', leftOut.agreement_binary, 'flicker', leftOut.flicker, ...
        'discrimination', leftOut.discrimination, ...
        'today_agreement_binary', today.agreement_binary, 'today_flicker', today.flicker, ...
        'today_discrimination', today.discrimination);
end
L = struct2table(vertcat(loto{:}));
writetable(L, fullfile(outDir, 'feedback_leave_one_out.csv'));
disp(L);

%% 5. The chosen setting in Simulink, frame for frame
fprintf('Simulink: chosen setting on %d takes...\n', numel(takes));
cases = arrayfun(@(tk) struct('hz', tk.hz, 'ref', tk.ref, 'P', Pbest), takes);
R = run_feedback_model(cases);
chosenShown = shown{end};
check = table([takes.label]', arrayfun(@(tk) numel(tk.hz), takes)', ...
    arrayfun(@(k) numel(R(k).state), 1:numel(takes))', ...
    arrayfun(@(k) nnz(R(k).hz_seen ~= takes(k).hz(:)), 1:numel(takes))', ...
    arrayfun(@(k) nnz(R(k).state ~= chosenShown{k}), 1:numel(takes))', ...
    'VariableNames', ["take" "frames" "frames_model" "frames_read_wrong" "state_mismatches"]);
writetable(check, fullfile(outDir, 'feedback_simulink_check.csv'));
disp(check);
assert(all(check.frames_model == check.frames) && all(check.frames_read_wrong == 0) && ...
    all(check.state_mismatches == 0), 'Simulink and feedback_reference disagree on the chosen setting');

%% 6. The live page's self-hearing guard
G = struct2table(arrayfun(@guard_share, takes));
writetable(G, fullfile(outDir, 'feedback_guard.csv'));
disp(G);

%% Save
todayAll = pool_metrics(liveMs, judged);
beatsToday = T.flicker < todayAll.flicker & T.discrimination >= todayAll.discrimination;
fprintf('settings calmer than today AND at least as discriminating: %d of %d\n', nnz(beatsToday), nSet);
choice = struct('TOL_IN', Pbest.TOL_IN, 'TOL_OUT', Pbest.TOL_OUT, 'HOLD_ms', Pbest.HOLD_ms, ...
    'HOLD_FRAMES', Pbest.HOLD_FRAMES, 'SILENCE_ms', Pbest.SILENCE_ms, ...
    'SILENCE_FRAMES', Pbest.SILENCE_FRAMES, 'frame_rate_hz', 60, ...
    'rule', sprintf(['Of the %d settings, those within %.0f points of the best exact agreement ' ...
    '(%.1f%%); of those, the least flicker; ties to the shorter HOLD, then the smaller gap.'], ...
    nSet, 100 * AGREE_MARGIN, 100 * max(T.agreement)), ...
    'chosen', table2struct(T(best, :)), 'today', todayAll, ...
    'settings_calmer_and_as_discriminating_as_today', nnz(beatsToday), ...
    'leave_one_take_out', table2struct(L));
fid = fopen(fullfile(outDir, 'feedback_choice.json'), 'w');
fwrite(fid, jsonencode(choice, PrettyPrint=true), 'char');
fclose(fid);
frames = struct('take', {takes.name}', 't', {takes.t}', 'hz', {takes.hz}', ...
    'ref_cents', {takes.ref}', 'live_today', shown{1}(:), 'model_chosen', chosenShown(:));
save(fullfile(outDir, 'feedback_frames.mat'), 'frames', 'Pbest');

plot_pareto(T, best, Cmp(Cmp.take == "all" & Cmp.channel == "cancelled", :), ...
    fullfile(outDir, 'feedback_pareto.png'));
k1805 = find(contains([takes.label], "18:05"), 1);
plot_timeline(takes(k1805), shown{1}{k1805}, chosenShown{k1805}, Pbest, ...
    fullfile(outDir, 'feedback_timeline.png'));
fprintf('simulate_feedback: done\n');
end

function [s, Ms, shown] = evaluate(display, outStates, takes, judged)
% Run one display on every take and measure it.
shown = arrayfun(display, takes, UniformOutput=false);
Ms = arrayfun(@(k) feedback_metrics(shown{k}, takes(k).hz, takes(k).t, takes(k).notes, ...
    outStates), 1:numel(takes));
s = pool_metrics(Ms, judged);
end

function s = merge(a, b)
% One flat struct with the fields of a, then those of b.
s = a;
for f = fieldnames(b)'
    s.(f{1}) = b.(f{1});
end
end

function k = choose(flicker, agreement, holdMs, gap, margin)
% Within margin of the best agreement, the calmest; then the shorter hold, smaller gap.
ok = find(agreement >= max(agreement) - margin);
[~, order] = sortrows([flicker(ok) holdMs(ok) gap(ok)]);
k = ok(order(1));
end

function on = pareto_front(flicker, agreement)
% True for settings no other setting beats on both counts (less flicker AND more agreement).
n = numel(flicker);
on = true(n, 1);
for i = 1:n
    better = flicker <= flicker(i) & agreement >= agreement(i) & ...
        (flicker < flicker(i) | agreement > agreement(i));
    on(i) = ~any(better);
end
end

function rows = compare_rows(channel, name, takes, Ms, judged)
% One row per take and one for all takes together.
rows = cell(numel(takes) + 1, 1);
for k = 1:numel(takes)
    rows{k} = merge(struct('channel', channel, 'display', name, 'take', takes(k).label), ...
        pool_metrics(Ms(k)));
end
rows{end} = merge(struct('channel', channel, 'display', name, 'take', "all"), ...
    pool_metrics(Ms, judged));
end

function g = guard_share(tk)
% Sing.jsx ignores a frame as "ALZONA hearing herself" when its pitch is
% within 0.35 semitone of a note she is singing at that moment. Measured on
% the singer alone, every such frame is the SINGER's voice thrown away.
SHOW_DELAY = 1024 / 48000;              % the page's "now" is the window's end
v = find(tk.hz > 0);
tNow = tk.t(v) + SHOW_DELAY;
midi = 69 + 12 * log2(tk.hz(v) / 440);
playing = false(size(v));
guarded = false(size(v));
A = tk.alzona;
for j = 1:height(A)
    on = tNow >= A.t_take(j) & tNow < A.t_take(j) + A.d(j);
    playing = playing | on;
    guarded = guarded | (on & abs(midi - A.midi(j)) < 0.35);
end
g = struct('take', tk.label, 'singer_frames', numel(v), ...
    'while_alzona_sings', nnz(playing), 'thrown_away', nnz(guarded), ...
    'share_thrown_away', nnz(guarded) / max(1, nnz(playing)));
end

function plot_pareto(T, best, today, file)
% Flicker against three scores for all 75 settings: the model's exact
% verdict, in tune vs not (all that today's page can show), and
% discrimination (does the answer depend on how the note was sung?).
blues = hex2rgb(["#b7d3f6" "#6da7ec" "#2a78d6" "#1c5cab" "#0d366b"]);   % short -> long HOLD
holds = unique(T.HOLD_ms)';
gaps = unique(T.gap)';
markers = ["o" "s" "^"];
fig = figure(Visible="off", Position=[0 0 2100 660]);
theme(fig, "light");
tl = tiledlayout(fig, 1, 3, TileSpacing="compact", Padding="compact");
metric = ["agreement" "agreement_binary" "discrimination"];
front = ["pareto" "pareto_binary" "pareto_discrimination"];
titles = ["Is the verdict right? (in tune / flat / sharp)", ...
    "In tune or not - all that today's page can show", ...
    "Does the answer depend on how the note was sung?"];
ylabels = ["judged notes showing their verdict (%)", ...
    "judged notes showing in tune / not in tune right (%)", ...
    "discrimination (in-tune hit % + out-of-tune hit % - 100)"];
live = find(T.TOL_IN == 15 & T.gap == 0 & T.HOLD_ms == 0);
k = find(contains(today.display, "live page today"));
for p = 1:3
    ax = nexttile(tl);
    hold(ax, "on");
    y = 100 * T.(metric(p));
    F = sortrows(T(T.(front(p)), :), "flicker");
    stairs(ax, F.flicker, 100 * F.(metric(p)), "-", Color=[0.6 0.6 0.6], LineWidth=1.5, ...
        DisplayName="best trade-off (Pareto front)");
    for h = 1:numel(holds)
        for g = 1:numel(gaps)
            sel = T.HOLD_ms == holds(h) & T.gap == gaps(g);
            scatter(ax, T.flicker(sel), y(sel), 64, blues(h, :), markers(g), "filled", ...
                MarkerEdgeColor="w", LineWidth=1, HandleVisibility="off");
        end
    end
    for h = 1:numel(holds)                 % legend: colour = HOLD, shape = gap
        scatter(ax, NaN, NaN, 64, blues(h, :), "o", "filled", DisplayName=sprintf("HOLD %g ms", holds(h)));
    end
    for g = 1:numel(gaps)
        scatter(ax, NaN, NaN, 64, [0.3 0.3 0.3], markers(g), ...
            DisplayName=sprintf("gap TOL\\_OUT-TOL\\_IN = %g c", gaps(g)));
    end
    scatter(ax, T.flicker(best), y(best), 260, [0.92 0.41 0.20], "o", LineWidth=2.5, ...
        DisplayName="chosen");
    text(ax, T.flicker(best), y(best), sprintf("  chosen: %g/%g c, %g ms", T.TOL_IN(best), ...
        T.TOL_OUT(best), T.HOLD_ms(best)), VerticalAlignment="top", FontWeight="bold");
    text(ax, T.flicker(live), y(live), "today's numbers in the model  ", ...
        VerticalAlignment="bottom", HorizontalAlignment="right", Color=[0.3 0.3 0.3]);
    if p > 1                               % today's page has no flat/sharp: not in the left panel
        ty = 100 * today.(metric(p))(k);
        scatter(ax, today.flicker(k), ty, 200, [0.1 0.1 0.1], "pentagram", "filled", ...
            DisplayName="live page today");
        text(ax, today.flicker(k), ty, "live page today  ", FontWeight="bold", ...
            HorizontalAlignment="right", VerticalAlignment="top");
    end
    if p == 3
        yline(ax, 0, "-", "no better than a fixed answer", Color=[0.3 0.3 0.3], ...
            HandleVisibility="off", LabelHorizontalAlignment="left");
    end
    xlabel(ax, "display changes per second of singing (flicker)");
    ylabel(ax, ylabels(p));
    title(ax, titles(p));
    grid(ax, "on");
    legend(ax, Location="southeast");
end
title(tl, "75 settings of the in-tune display: notes from 3 takes, flicker from 4 takes");
exportgraphics(fig, file, Resolution=110);
close(fig);
end

function plot_timeline(tk, liveShown, modelShown, P, file)
% 12 seconds of one take: the singer's deviation, the truth per note, and
% what each display showed.
W = 12;
starts = 0:0.5:(tk.t(end) - W);
count = arrayfun(@(s) nnz(tk.notes.t_take >= s & tk.notes.t_take + tk.notes.d <= s + W), starts);
[~, i] = max(count);
a = starts(i);
b = a + W;
SHOW_DELAY = 1024 / 48000;
colors = struct('silent', hex2rgb("#e6e5e1"), 'listening', hex2rgb("#b9b8b3"), ...
    'inTune', hex2rgb("#1baf7a"), 'flat', hex2rgb("#2a78d6"), 'sharp', hex2rgb("#eb6834"), ...
    'notInTune', hex2rgb("#eda100"));
model = [colors.silent; colors.listening; colors.inTune; colors.flat; colors.sharp];
today = [colors.silent; NaN NaN NaN; colors.inTune; NaN NaN NaN; NaN NaN NaN; colors.notInTune];

fig = figure(Visible="off", Position=[0 0 1500 760]);
theme(fig, "light");
tl = tiledlayout(fig, 6, 1, TileSpacing="tight", Padding="compact");
ax1 = nexttile(tl, [3 1]);
hold(ax1, "on");
[~, dev] = feedback_reference(tk.hz, tk.ref, P);
in = tk.hz > 0 & tk.t >= a & tk.t <= b;
yregion(ax1, -P.TOL_IN, P.TOL_IN, FaceColor=colors.inTune, FaceAlpha=0.15, ...
    DisplayName=sprintf("enter in tune: |dev| <= %g c", P.TOL_IN));
yline(ax1, P.TOL_OUT, "--", Color=colors.inTune, LineWidth=1.2, ...
    DisplayName=sprintf("leave in tune: |dev| > %g c", P.TOL_OUT));
yline(ax1, -P.TOL_OUT, "--", Color=colors.inTune, LineWidth=1.2, HandleVisibility="off");
plot(ax1, tk.t(in), dev(in), ".", Color=[0.2 0.2 0.2], MarkerSize=8, ...
    DisplayName="singer, each frame (pitch.js)");
ylim(ax1, [-50 50]);
ylabel(ax1, {"cents from ALZONA's", "nearest semitone"});
title(ax1, sprintf("%s: %g-%g s (ALZONA's tuning %+.2f c vs A440)", tk.label, a, b, tk.ref));
legend(ax1, Location="northeastoutside");
grid(ax1, "on");

ax2 = nexttile(tl);
hold(ax2, "on");
N = tk.notes(tk.notes.t_take < b & tk.notes.t_take + tk.notes.d > a, :);
verdictColor = [NaN NaN NaN; colors.inTune; colors.flat; colors.sharp];
for j = 1:height(N)
    patch(ax2, N.t_take(j) + [0 N.d(j) N.d(j) 0], [0.1 0.1 0.9 0.9], ...
        verdictColor(N.verdict(j), :), EdgeColor="w", LineWidth=1);
end
ax3 = nexttile(tl);
strip(ax3, tk.t + SHOW_DELAY, liveShown, today, a, b);
ax4 = nexttile(tl);
strip(ax4, tk.t + SHOW_DELAY, modelShown, model, a, b);
labels = ["truth per note", "live page today", sprintf("model %g/%g c, %g ms", ...
    P.TOL_IN, P.TOL_OUT, P.HOLD_ms)];
axs = [ax2 ax3 ax4];
for k = 1:3
    set(axs(k), YTick=[], YLim=[0 1]);
    ylabel(axs(k), labels(k), Rotation=0, HorizontalAlignment="right");
end
for name = ["silent" "listening" "inTune" "flat" "sharp" "notInTune"]   % one shared legend
    patch(ax4, NaN, NaN, colors.(name), DisplayName=name);
end
legend(ax4, ["silent / no pitch yet" "listening" "in tune" "flat" "sharp" ...
    "not in tune (today's page)"], Location="southoutside", NumColumns=6);
linkaxes([ax1 axs], "x");
xlim(ax1, [a b]);
xlabel(ax4, "take time (s)");
exportgraphics(fig, file, Resolution=110);
close(fig);
end

function strip(ax, t, states, palette, a, b)
% The display as a colour strip: one rectangle per run of the same state.
hold(ax, "on");
in = find(t >= a - 1 & t <= b + 1);
s = states(in);
edges = [1; find(diff(s) ~= 0) + 1; numel(s) + 1];
for r = 1:numel(edges) - 1
    x0 = t(in(edges(r)));
    x1 = t(in(edges(r + 1) - 1)) + 1 / 60;
    patch(ax, [x0 x1 x1 x0], [0 0 1 1], palette(s(edges(r)) + 1, :), EdgeColor="none", ...
        HandleVisibility="off");
end
end
