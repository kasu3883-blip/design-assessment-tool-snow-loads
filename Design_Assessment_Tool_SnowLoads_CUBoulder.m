%% Roof Design for Uniform and Drift Snow Loads According to ASCE 7-22
% Katie Sullivan, December 2026, University of Colorado, Boulder CEAE
% Department. This code was created as part of an M.S. Report. The example 
% followed in this starter code is ASCE 7-22 DG40 found in the Rain and 
% Ponding Guide (Example 2)
%
% Two designs are run through the same routine and compared at the end:
%   Design 1: ASCE 7-22 ground snow load  (inputs: pg_ASCE, Ct_ASCE, W2_ASCE)
%   Design 2: LiDAR-derived ground snow load (inputs: pg_LiDAR, Ct_LiDAR, W2_LiDAR)
% Each member is sized for the worst of: no drift / Case 1 (wind N-S) / Case 2 (wind E-W).
clear; clc;

%% TO USE DESIGN TOOL, DOWNLOAD AISC V16.0 DATABASE WITH LINK: 
% https://cloud.aisc.org/biggie_bin/aisc-shapes-database-v160-2.xlsx

%% Building Geometry
roof_width=80;          % ft
roof_length=120;        % ft
s_beams=5;              % ft, spacing of the beams
tribwidth_intgirder=40; % ft
tribwidth_extgirder=20; % ft
tribwidth_intbeam=5;    % ft
tribwidth_extbeam=2.5;  % ft
bay_width=40;           % ft (beam span, E-W)
bay_length=40;          % ft (girder span, N-S)
Fy=50;                  % ksi yield strength of steel
phiB=0.9;               % flexure phi
phiV=1.0;               % shear phi
p_height=48/12;         % parapet height (ft)

%% Loads (to be changed for specific design)
Dl_base = 18;   % psf, base dead load (self-weight of primary members added by iteration)
Lr = 20;        % psf, Live Load of Roofs
R = 0;          % psf, Rain Loads
W = 0;          % psf, Wind Load
E = 0;          % psf, Earthquake Load
Ce = 1.0;       % exposure factor
pm_max = 30;    % psf, minimum snow load limit (Risk Cat. II)

% Governing LRFD factored area load (psf) for a total snow load Stot and dead load Dl
factored_load = @(Stot, Dl) max([1.4*Dl, ...
    1.2*Dl + max([1.6*Lr, 1.0*Stot, 1.6*R])]);

%% Iteration Controls
max_iterations = 10;    % safety limit to prevent infinite loops
tolerance = 0.01;       % convergence tolerance for dead load (psf)

%% Thermal Factor - Table 7.3-2 and 7.3-3
Rroof_table = [20; 30; 40; 50];
pg_table = [10 20 30 40 50 60 70];
Ct_table = [
    1.20 1.11 1.05 1.01 1.00 1.00 1.00
    1.20 1.17 1.14 1.13 1.12 1.11 1.10
    1.20 1.19 1.17 1.16 1.16 1.15 1.15
    1.20 1.20 1.19 1.19 1.19 1.18 1.18
];
T73_3 = array2table(Ct_table, 'RowNames', string(Rroof_table), 'VariableNames', "pg_" + string(pg_table));

clampPg = @(p) min(max(p, min(pg_table)), max(pg_table));
clampR  = @(r) min(max(r, min(Rroof_table)), max(Rroof_table));

%% SNOW LOAD INPUTS FOR EACH DESIGN  (edit these values to change either design)
% Design 1: ASCE 7-22 ground snow load
R_ASCE = 40;   % R-value
pg_ASCE = 96;  % psf, ground snow load
Ct_ASCE = interp2(pg_table, Rroof_table, Ct_table, clampPg(pg_ASCE),  clampR(R_ASCE), 'linear'); % thermal factor (Table 7.3-2/7.3-3)
W2_ASCE = 0.1; % winter wind parameter

% Design 2: LiDAR-collected snow data
R_LiDAR = 40;      % R-value
pg_LiDAR = 35;  % psf, ground snow load from LiDAR snow depth
Ct_LiDAR = interp2(pg_table, Rroof_table, Ct_table, clampPg(pg_LiDAR), clampR(R_LiDAR), 'linear'); % thermal factor
W2_LiDAR = 0.1;    % winter wind parameter

%% Loading AISC Steel Members
opts = detectImportOptions('aisc-shapes-database-v160-2.xlsx','Sheet',2);
opts.VariableNamingRule = 'preserve';   % keeps exact database headers
aisc_table = readtable('aisc-shapes-database-v160-2.xlsx', opts);
w_shapes = aisc_table(strcmp(aisc_table.Type, 'W'), :);   % W-shapes only
w_sorted = sortrows(w_shapes, 'W');                       % lightest first
has_tw = ismember('tw', w_shapes.Properties.VariableNames);

%% Define the two designs
design_name  = {'ASCE 7-22 ground snow load', 'LiDAR-collected snow data'};
design_short = {sprintf('ASCE (pg=%g)', pg_ASCE), sprintf('LiDAR (pg=%g)', pg_LiDAR)};
design_pg    = [pg_ASCE, pg_LiDAR];
design_Ct    = [Ct_ASCE, Ct_LiDAR];
design_W2    = [W2_ASCE, W2_LiDAR];

% Results stored for the comparison table
S_all = zeros(1,2);  pd_all = zeros(2,2);  w_all = zeros(2,2);
tons_girders = zeros(1,2);  tons_beams = zeros(1,2);  tons_total = zeros(1,2);  steel_psf = zeros(1,2);
% Same quantities for the UNIFORM-ONLY designs (flat roof snow, no drift)
tons0_girders = zeros(1,2); tons0_beams = zeros(1,2); tons0_total = zeros(1,2); steel0_psf = zeros(1,2);

gov = {'No drift', 'Case 1', 'Case 2'};
case_name = {'Case 1 (wind N/S)', 'Case 2 (wind E/W)'};

for n = 1:numel(design_pg)

    fprintf('\n%s\n', repmat('=', 1, 84));
    fprintf(' DESIGN: %s,  pg = %.2f psf\n', design_name{n}, design_pg(n));
    fprintf('%s\n', repmat('=', 1, 84));

    pg = max(design_pg(n), pm_max);   % same minimum used in the original script (no effect for 96 or 31.72)
    Ct = design_Ct(n);
    W2 = design_W2(n);

    %% Flat roof snow load + uniform design with self-weight iteration
    S = 0.7 * Ce * Ct * pg;           % flat roof snow load (psf)
    assumed_sw_psf = 1;               % initial assumed self weight of primary member
    converged = false;
    iteration_count = 0;
    
    %%% BEAMS (Dl does not include Girder SW)
    u_BeamLoad = factored_load(S,Dl_base) * tribwidth_intbeam;    % plf
    b_moment   = u_BeamLoad * bay_width^2 / 8 / 1000;
    b_Zx       = (b_moment * 12) / (phiB * Fy);
    bsec = pick_section(w_sorted, b_Zx);
    fprintf('Interior beam:   Mu = %.1f kip-ft, Zx req = %.1f in^3 -> %s (%.0f plf)\n', ...
            b_moment, b_Zx, bsec.AISC_Manual_Label{1}, bsec.W);
    
    %%% Girder design with SW Iteration
    while ~converged && (iteration_count < max_iterations)
        iteration_count = iteration_count + 1;
        Dl = Dl_base + assumed_sw_psf;
        W_LoadCombo = factored_load(S, Dl);

        u_GirLoad = W_LoadCombo * tribwidth_intgirder;
        u_moment  = u_GirLoad * bay_length^2 / 8 / 1000;      % kip-ft
        u_shear   = u_GirLoad * bay_length / 2 / 1000;        % kips
        Zx_required = (u_moment * 12) / (phiB * Fy);

        sec = pick_section(w_sorted, Zx_required);
        if isempty(sec)
            error('No W-shape found in the database that satisfies a Zx of %f in^3.', Zx_required);
        end
        actual_sw_psf = sec.W / tribwidth_intgirder;

        if abs(actual_sw_psf - assumed_sw_psf) <= tolerance
            converged = true;
        else
            fprintf('Iteration %d: Selected member %s (Weight: %.1f plf -> %.2f psf). Re-running...\n', ...
                iteration_count, sec.AISC_Manual_Label{1}, sec.W, actual_sw_psf);
            assumed_sw_psf = actual_sw_psf;
        end
    end

    if converged
        fprintf('\n--- UNIFORM DESIGN WITH UPDATED GIRDER SELF WEIGHT ---\n');
    else
        fprintf('\n--- WARNING: Design loop terminated at max iterations without converging ---\n');
    end
    fprintf('Flat roof snow load pf = %.2f psf, factored area load = %.2f psf (D = %.1f psf)\n', S, W_LoadCombo, Dl);
    fprintf('Interior girder: Mu = %.1f kip-ft, Vu = %.1f kips, Zx req = %.1f in^3 -> %s (%.0f plf, %.2f psf)\n', ...
        u_moment, u_shear, Zx_required, sec.AISC_Manual_Label{1}, sec.W, actual_sw_psf);

    %% Drift check
    fprintf('\n--- DESIGN FOR SNOW DRIFT LOADS ---\n');
    U_wt = min(0.13*pg + 14, 30);     % pcf, Eqn. 7.7-1
    hb = S/U_wt;                      % balanced snow depth (ft)
    hc = p_height - hb;               % clear height above balanced snow (ft)
    drift_required = (hc/hb) > 0.2;

    lu_c = [roof_length, roof_width];         % index c: 1 = wind N/S, 2 = wind E/W
    hd_c = zeros(1,2);  w_c = ones(1,2);  pd_c = zeros(1,2);

    if drift_required
        fprintf('Drift design required (hc/hb = %.2f > 0.2), gamma = %.2f pcf, hb = %.2f ft, hc = %.2f ft\n', ...
            hc/hb, U_wt, hb, hc);
        for c = 1:2
            hd = 0.75*1.5*sqrt(((pg^0.74)*(lu_c(c)^0.70)*(W2^1.7))/U_wt);  % 0.75 for RTU/parapet
            if hd <= hc
                wd = 8*hd;
            else
                % drift height limited by clear height (verify limits in ASCE 7-22 Sec. 7.7.1)
                wd = min(8*hd^2/hc, 16*hc);
                hd = hc;
            end
            hd_c(c) = hd;  w_c(c) = wd;  pd_c(c) = U_wt*hd;
            fprintf('%s: lu = %.0f ft, hd = %.2f ft, w = %.2f ft, pd = %.2f psf\n', ...
                case_name{c}, lu_c(c), hd, wd, pd_c(c));
        end
        if w_c(1) > bay_length || w_c(2) > bay_width
            fprintf('WARNING: a drift is wider than the end span; loads on the adjacent span are not included.\n');
        end
    else
        fprintf('No drift design required (hc/hb = %.2f <= 0.2)\n', hc/hb);
    end

    %% Helpers
    % surcharge (psf) at distance x from the parapet for case c (triangular)
    drift_p = @(x,c) pd_c(c)*max(1 - x/w_c(c), 0);
    % average surcharge over a strip [x1,x2] from the parapet for case c (closed form)
    avg_drift = @(x1,x2,c) pd_c(c)*( (min(x2,w_c(c)) - min(x1,w_c(c))) ...
                           - (min(x2,w_c(c))^2 - min(x1,w_c(c))^2)/(2*w_c(c)) )/(x2 - x1);
    combo   = @(Stot) factored_load(Stot, Dl);        % girders: base DL + girder self-weight
    combo_b = @(Stot) factored_load(Stot, Dl_base);   % beams: base DL only

    xg = linspace(0, bay_length, 2001);   % along a girder span, from the N/S parapet
    xb = linspace(0, bay_width,  2001);   % along a beam span, from the E/W parapet
    q_flat = combo(S);                                         % no drift (girders)
    q_flat_b = combo_b(S);                                     % no drift (beams)
    q_g1   = arrayfun(@(xi) combo(S + drift_p(xi,1)), xg);     % Case 1 triangular on girder end span
    q_b2   = arrayfun(@(xi) combo_b(S + drift_p(xi,2)), xb);   % Case 2 triangular on beam end span (base DL)

    % member schedule (one entry per member group)
    % item_W = plf of the drift design, item_W0 = plf of the uniform-only (no drift) design
    item_grp = {};  item_label = {};  item_W = [];  item_W0 = [];  item_n = [];  item_L = [];

    %% BEAMS: worst of no drift / Case 1 / Case 2
    % Case 1: uniform (average drift over each row's tributary strip) on ALL spans of the row
    % Case 2: triangular on the END spans (spans next to the E/W parapets)
    fprintf('\n--- BEAMS: worst of no drift / Case 1 / Case 2 (rows counted from the N parapet; symmetric) ---\n');
    fprintf('%-14s %-9s %5s %8s %8s %8s %8s  %-8s %s\n', ...
        'Beam row', 'Span', 'Trib', 'Mu C1', 'Mu C2', 'Mu used', 'Zx req', 'Governs', 'Section');
    n_rows = round(roof_length/s_beams) + 1;
    n_bw   = round(roof_width/bay_width);        % spans per beam row
    n_end_b = min(2, n_bw);   n_int_b = n_bw - n_end_b;
    n_loaded = 0;                                % rows reached by the Case 1 drift
    for i = 1:ceil(n_rows/2)
        yb = (i-1)*s_beams;                      % distance from the N parapet (ft)
        if i == 1
            trib = tribwidth_extbeam;  x1 = 0;  x2 = trib;
        else
            trib = tribwidth_intbeam;  x1 = yb - trib/2;  x2 = yb + trib/2;
        end
        mult = 2;                                % row i and its mirror row at the S parapet
        if 2*i == n_rows + 1, mult = 1; end      % middle row (odd number of rows) has no mirror
        if drift_required && x1 < w_c(1), n_loaded = n_loaded + 1; end

        [Mu0, Vu0] = simple_span_demands(xb, q_flat_b*trib*ones(size(xb)));
        q1 = combo_b(S + avg_drift(x1, x2, 1));
        [Mu1, Vu1] = simple_span_demands(xb, q1*trib*ones(size(xb)));
        [Mu2, Vu2] = simple_span_demands(xb, q_b2*trib);

        for st = 1:2
            if st == 1
                ns = n_end_b;  spn = 'end';        a2 = 1;
            else
                ns = n_int_b;  spn = 'interior';   a2 = 0;     % Case 2 drift does not reach interior spans
            end
            if ns == 0, continue; end
            [Mu, im] = max([Mu0, Mu1, a2*Mu2]);
            Vu = max([Vu0, Vu1, a2*Vu2]);
            Zx_req = (Mu*12)/(phiB*Fy);
            sec = pick_section(w_sorted, Zx_req);
            if isempty(sec)
                error('No W-shape satisfies Zx = %.1f in^3 for beam row %d.', Zx_req, i);
            end
            if has_tw && Vu > phiV*0.6*Fy*sec.d*sec.tw
                fprintf('   WARNING: shear governs for beam row %d, Vu = %.1f kips\n', i, Vu);
            end
            sec0 = pick_section(w_sorted, (Mu0*12)/(phiB*Fy));    % uniform-only section
            if isempty(sec0)
                error('No W-shape satisfies the uniform-only Zx for beam row %d.', i);
            end
            item_grp{end+1} = 'Beams';  item_label{end+1} = sec.AISC_Manual_Label{1};    
            item_W(end+1) = sec.W;  item_W0(end+1) = sec0.W;                              
            item_n(end+1) = mult*ns;  item_L(end+1) = bay_width;                         
            fprintf('%-14s %-9s %5.1f %8.1f %8.1f %8.1f %8.1f  %-8s %s (%.0f plf) x%d\n', ...
                sprintf('Row %d (y=%g)', i, yb), spn, trib, Mu1, a2*Mu2, Mu, Zx_req, ...
                gov{im}, sec.AISC_Manual_Label{1}, sec.W, mult*ns);
        end
    end

    %% GIRDERS: worst of no drift / Case 1 / Case 2
    % Case 1: triangular on the END spans (spans next to the N/S parapets)
    % Case 2: uniform (average drift over tributary strip) on ALL spans
    fprintf('\n--- GIRDERS: worst of no drift / Case 1 / Case 2 ---\n');
    fprintf('%-14s %-9s %5s %8s %8s %8s %8s  %-8s %s\n', ...
        'Girder line', 'Span', 'Trib', 'Mu C1', 'Mu C2', 'Mu used', 'Zx req', 'Governs', 'Section');
    n_gl = round(roof_width/bay_width) + 1;     % girder lines
    n_gs = round(roof_length/bay_length);       % spans per girder line
    n_end_g = min(2, n_gs);   n_int_g = n_gs - n_end_g;
    for k = 1:n_gl
        pos  = (k-1)*bay_width;                 % ft from the W parapet
        dist = min(pos, roof_width - pos);      % distance to nearest E/W parapet
        if k == 1 || k == n_gl
            trib = tribwidth_extgirder;  x1 = 0;  x2 = trib;
        else
            trib = tribwidth_intgirder;  x1 = max(dist - trib/2, 0);  x2 = dist + trib/2;
        end
        [Mu0, Vu0] = simple_span_demands(xg, q_flat*trib*ones(size(xg)));
        [Mu1, Vu1] = simple_span_demands(xg, q_g1*trib);
        q2 = combo(S + avg_drift(x1, x2, 2));
        [Mu2, Vu2] = simple_span_demands(xg, q2*trib*ones(size(xg)));

        for st = 1:2
            if st == 1
                ns = n_end_g;  spn = 'end';        a1 = 1;
            else
                ns = n_int_g;  spn = 'interior';   a1 = 0;     % Case 1 drift does not reach interior spans
            end
            if ns == 0, continue; end
            [Mu, im] = max([Mu0, a1*Mu1, Mu2]);
            Vu = max([Vu0, a1*Vu1, Vu2]);
            Zx_req = (Mu*12)/(phiB*Fy);
            sec = pick_section(w_sorted, Zx_req);
            if isempty(sec)
                error('No W-shape satisfies Zx = %.1f in^3 for girder line %d.', Zx_req, k);
            end
            if has_tw && Vu > phiV*0.6*Fy*sec.d*sec.tw
                fprintf('   WARNING: shear governs for girder line %d, Vu = %.1f kips\n', k, Vu);
            end
            sec0 = pick_section(w_sorted, (Mu0*12)/(phiB*Fy));    % uniform-only section
            if isempty(sec0)
                error('No W-shape satisfies the uniform-only Zx for girder line %d.', k);
            end
            item_grp{end+1} = 'Girders';  item_label{end+1} = sec.AISC_Manual_Label{1};   
            item_W(end+1) = sec.W;  item_W0(end+1) = sec0.W;                              
            item_n(end+1) = ns;  item_L(end+1) = bay_length;                               
            fprintf('%-14s %-9s %5.1f %8.1f %8.1f %8.1f %8.1f  %-8s %s (%.0f plf) x%d\n', ...
                sprintf('Line %d (x=%g)', k, pos), spn, trib, a1*Mu1, Mu2, Mu, Zx_req, ...
                gov{im}, sec.AISC_Manual_Label{1}, sec.W, ns);
        end
    end

    %% Does the Case 1 drift reach more than the exterior beam?
    if drift_required
        if n_loaded > 1
            fprintf('\nCase 1 drift width (%.1f ft) reaches %d interior beam row(s) beyond the exterior beam at the parapet.\n', ...
                w_c(1), n_loaded - 1);
        else
            fprintf('\nCase 1 drift width (%.1f ft) only loads the exterior beam at the parapet.\n', w_c(1));
        end
    end

    %% Member schedule and tonnage
    fprintf('\n--- MEMBER SCHEDULE (worst case) ---\n');
    print_schedule(item_grp, item_label, item_n, 'Girders');
    print_schedule(item_grp, item_label, item_n, 'Beams');

    lb  = item_W  .* item_n .* item_L;           % lb of steel per entry, drift design (plf x count x length)
    lb0 = item_W0 .* item_n .* item_L;           % lb of steel per entry, uniform-only design
    isG = strcmp(item_grp, 'Girders');
    isB = strcmp(item_grp, 'Beams');

    S_all(n)  = S;
    pd_all(n,:) = pd_c;
    w_all(n,:)  = w_c;
    tons_girders(n) = sum(lb(isG))/2000;
    tons_beams(n)   = sum(lb(isB))/2000;
    tons_total(n)   = sum(lb)/2000;
    steel_psf(n)    = sum(lb)/(roof_width*roof_length);

    tons0_girders(n) = sum(lb0(isG))/2000;
    tons0_beams(n)   = sum(lb0(isB))/2000;
    tons0_total(n)   = sum(lb0)/2000;
    steel0_psf(n)    = sum(lb0)/(roof_width*roof_length);

    fprintf('\nSteel, uniform only: girders %.2f tons + beams %.2f tons = %.2f tons total (%.2f psf of roof)\n', ...
        tons0_girders(n), tons0_beams(n), tons0_total(n), steel0_psf(n));
    fprintf('Steel, with drift:   girders %.2f tons + beams %.2f tons = %.2f tons total (%.2f psf of roof)\n', ...
        tons_girders(n), tons_beams(n), tons_total(n), steel_psf(n));
end

%% COMPARISON TABLE - total steel tonnage
fprintf('\n\n');
fprintf('%s\n', repmat('=', 1, 84));
fprintf(' STEEL TONNAGE COMPARISON  (W-shape girders + beams; columns not included)\n');
fprintf('%s\n', repmat('=', 1, 84));
fprintf('%-34s %16s %16s %14s\n', 'Quantity', design_short{1}, design_short{2}, 'LiDAR - ASCE');
fprintf('%s\n', repmat('-', 1, 84));
print_row('Ground snow load pg (psf)',        design_pg(1),     design_pg(2),     '%.2f');
print_row('Flat roof snow load pf (psf)',     S_all(1),         S_all(2),         '%.2f');
print_row('Drift surcharge, Case 1 pd (psf)', pd_all(1,1),      pd_all(2,1),      '%.2f');
print_row('Drift surcharge, Case 2 pd (psf)', pd_all(1,2),      pd_all(2,2),      '%.2f');
print_row('Drift width, Case 1 (ft)',         w_all(1,1),       w_all(2,1),       '%.2f');
print_row('Drift width, Case 2 (ft)',         w_all(1,2),       w_all(2,2),       '%.2f');
fprintf('%s\n', repmat('-', 1, 84));
print_row('Girders (tons)',                   tons_girders(1),  tons_girders(2),  '%.2f');
print_row('Beams (tons)',                     tons_beams(1),    tons_beams(2),    '%.2f');
print_row('TOTAL STEEL (tons)',               tons_total(1),    tons_total(2),    '%.2f');
print_row('Steel intensity (psf of roof)',    steel_psf(1),     steel_psf(2),     '%.2f');
fprintf('%s\n', repmat('=', 1, 84));
fprintf('LiDAR design uses %.1f%% less steel than the ASCE design (%.2f tons saved).\n', ...
    100*(1 - tons_total(2)/tons_total(1)), tons_total(1) - tons_total(2));
fprintf('Weights are W-shape plf x member length; 1 ton = 2000 lb.\n');

%% STEEL TONNAGE: UNIFORM LOADS ONLY vs DRIFTING LOADS
% Uniform only = members sized for flat roof snow load (no drift surcharge)
% Drift        = members sized for the worst of no drift / Case 1 / Case 2
fprintf('\n\n');
fprintf('%s\n', repmat('=', 1, 96));
fprintf(' STEEL TONNAGE: UNIFORM LOADS ONLY vs DRIFTING LOADS  (W-shape girders + beams; columns not included)\n');
fprintf('%s\n', repmat('=', 1, 96));
fprintf('%-22s | %-31s | %-31s\n', '', design_short{1}, design_short{2});
fprintf('%-22s | %9s %9s %10s | %9s %9s %10s\n', 'Quantity', 'Uniform', 'Drift', 'Increase', 'Uniform', 'Drift', 'Increase');
fprintf('%s\n', repmat('-', 1, 96));
print_uniform_drift_row('Girders (tons)',         tons0_girders, tons_girders);
print_uniform_drift_row('Beams (tons)',           tons0_beams,   tons_beams);
print_uniform_drift_row('TOTAL STEEL (tons)',     tons0_total,   tons_total);
print_uniform_drift_row('Steel intensity (psf)',  steel0_psf,    steel_psf);
fprintf('%s\n', repmat('=', 1, 96));
for n = 1:2
    fprintf('%s: drift adds %.2f tons (%.1f%%) over the uniform-only design.\n', design_short{n}, ...
        tons_total(n) - tons0_total(n), 100*(tons_total(n)/tons0_total(n) - 1));
end

%% >>>>>>>>>> ADDED BLOCK 1 START >>>>>>>>>>
%% Pack the fixed inputs so design_roof can use them
P.roof_width = roof_width;
P.roof_length = roof_length;
P.s_beams = s_beams;
P.tribwidth_intgirder = tribwidth_intgirder;
P.tribwidth_extgirder = tribwidth_extgirder;
P.tribwidth_intbeam = tribwidth_intbeam;
P.tribwidth_extbeam = tribwidth_extbeam;
P.bay_width = bay_width;
P.bay_length = bay_length;
P.Fy = Fy;
P.phiB = phiB;
P.phiV = phiV;
P.p_height = p_height;
P.Dl_base = Dl_base;
P.Ce = Ce;
P.pm_max = pm_max;
P.factored_load = factored_load;
P.max_iterations = max_iterations;
P.tolerance = tolerance;
P.w_sorted = w_sorted;
P.has_tw = has_tw;

%% LOAD SWEEP: steel tonnage as the LiDAR ground snow load increases toward ASCE
% Each step is a full redesign. Ct is recomputed for every pg; R_LiDAR and W2_LiDAR are held constant.
sweep_step = 5;                                   % psf increment
sweep_pg = unique([pg_LiDAR:sweep_step:pg_ASCE, pg_ASCE]);   % always ends exactly at the ASCE load
n_sw = numel(sweep_pg);

sw_total = zeros(1,n_sw);  sw_shear = false(1,n_sw);

for i = 1:n_sw
    pg_s = sweep_pg(i);
    Ct_s = interp2(pg_table, Rroof_table, Ct_table, clampPg(pg_s), clampR(R_LiDAR), 'linear');
    log_text = evalc('r = design_roof(P, ''sweep'', pg_s, Ct_s, W2_LiDAR);');   % hides the detailed printout
    sw_shear(i) = ~isempty(strfind(log_text, 'shear governs'));
    sw_total(i) = r.tons_total;
end

load_cut = pg_ASCE - sweep_pg;          % reduction in ground snow load from ASCE (psf)
saved    = tons_total(1) - sw_total;    % steel difference from the ASCE design (tons)

fprintf('\n\n%s\n', repmat('=', 1, 70));
fprintf(' Load vs. Steel Tonnage Relationships  (ASCE design: pg = %g psf, %.2f tons)\n', pg_ASCE, tons_total(1));
fprintf('%s\n', repmat('=', 1, 70));
fprintf('%10s %18s %18s %20s\n', 'pg (psf)', 'Load red. (psf)', 'Total (tons)', 'Steel diff. (tons)');
fprintf('%s\n', repmat('-', 1, 70));
for i = 1:n_sw
    fprintf('%10.2f %18.2f %18.2f %20.2f\n', sweep_pg(i), load_cut(i), sw_total(i), saved(i));
end
fprintf('%s\n', repmat('=', 1, 70));
if any(sw_shear)
    fprintf('WARNING: shear governs at pg = %s psf; run those loads individually to check.\n', mat2str(sweep_pg(sw_shear)));
end

load_cut_pct = 100*load_cut/pg_ASCE;
saved_pct    = 100*saved/tons_total(1);

figure('Name', 'Steel saved vs load reduction', 'Color', 'w');
plot(load_cut_pct, saved_pct, '-o', 'LineWidth', 2); hold on;
plot([0 70], [0 70], 'k--');      % 1:1 reference line
grid on;  axis square;
xlim([0 70]);  ylim([0 70]);
xticks(0:10:70);  yticks(0:10:70);
xlabel('Reduction in ground snow load from ASCE (%)');
ylabel('Reduction in steel tonnage from ASCE (%)');
title('Steel saved vs load reduction');
legend('Design results', '1:1 line', 'Location', 'northwest');

%% <<<<<<<<<< ADDED BLOCK 1 END <<<<<<<<<<

%% =====================================================================
%  LOCAL FUNCTIONS (must stay at the end of the script file)
%  =====================================================================
function sec = pick_section(w_sorted, Zreq)
% Lightest W-shape (first in the weight-sorted table) with Zx >= Zreq; [] if none
    idx = find(w_sorted.Zx >= Zreq, 1);
    if isempty(idx)
        sec = [];
    else
        sec = w_sorted(idx, :);
    end
end

function print_schedule(item_grp, item_label, item_n, grp_name)
% Count of each section used in a group (girders or beams)
    sel = strcmp(item_grp, grp_name);
    labels = item_label(sel);
    cnt = item_n(sel);
    [u, ~, j] = unique(labels);
    tot = accumarray(j(:), cnt(:));
    fprintf('%s (%d total):\n', grp_name, sum(cnt));
    for q = 1:numel(u)
        fprintf('   %3d x %s\n', tot(q), u{q});
    end
end

function print_row(label, a, b, fmt)
% One row of the comparison table: ASCE value, LiDAR value, and the difference
    fprintf(['%-34s ' repmat('%16s ', 1, 2) '%14s\n'], label, sprintf(fmt, a), sprintf(fmt, b), sprintf(fmt, b - a));
end

function print_uniform_drift_row(label, uni, dr)
% One row of the uniform-vs-drift table: for each design, uniform-only, drift, and the increase
    fprintf('%-22s | %9.2f %9.2f %10.2f | %9.2f %9.2f %10.2f\n', label, ...
        uni(1), dr(1), dr(1) - uni(1), uni(2), dr(2), dr(2) - uni(2));
end

function [Mu, Vu] = simple_span_demands(x, w_plf)
% Simply supported member, x in ft from the left support, w_plf = factored line load (lb/ft)
% at each x. Returns max moment (kip-ft) and max shear (kips).
    L  = x(end);
    R0 = trapz(x, w_plf.*(L - x))/L;     % left reaction (lb)
    V  = R0 - cumtrapz(x, w_plf);        % shear diagram (lb)
    M  = cumtrapz(x, V);                 % moment diagram (lb-ft)
    Mu = max(M)/1000;
    Vu = max(abs(V))/1000;
end

%% >>>>>>>>>> ADDED BLOCK 2 START >>>>>>>>>>
function r = design_roof(P, name, pg_input, Ct, W2)
% Sizes all beams and girders for one ground snow load and returns the steel tonnage.
% COPY of the design loop above, used only by the load sweep.
% If you change the design calculations in the loop, make the same change here.
    roof_width = P.roof_width;
    roof_length = P.roof_length;
    s_beams = P.s_beams;
    tribwidth_intgirder = P.tribwidth_intgirder;
    tribwidth_extgirder = P.tribwidth_extgirder;
    tribwidth_intbeam = P.tribwidth_intbeam;
    tribwidth_extbeam = P.tribwidth_extbeam;
    bay_width = P.bay_width;
    bay_length = P.bay_length;
    Fy = P.Fy;
    phiB = P.phiB;
    phiV = P.phiV;
    p_height = P.p_height;
    Dl_base = P.Dl_base;
    Ce = P.Ce;
    pm_max = P.pm_max;
    factored_load = P.factored_load;
    max_iterations = P.max_iterations;
    tolerance = P.tolerance;
    w_sorted = P.w_sorted;
    has_tw = P.has_tw;
    gov = {'No drift', 'Case 1', 'Case 2'};
    case_name = {'Case 1 (wind N/S)', 'Case 2 (wind E/W)'};

    fprintf('\n%s\n', repmat('=', 1, 84));
    fprintf(' DESIGN: %s,  pg = %.2f psf\n', name, pg_input);
    fprintf('%s\n', repmat('=', 1, 84));

    pg = max(pg_input, pm_max);   % same minimum used in the original script (no effect for 96 or 31.72)

    %% Flat roof snow load + uniform design with self-weight iteration
    S = 0.7 * Ce * Ct * pg;           % flat roof snow load (psf)
    assumed_sw_psf = 1;               % initial assumed self weight of primary member
    converged = false;
    iteration_count = 0;
    
    %%% BEAMS (Dl does not include Girder SW)
    u_BeamLoad = factored_load(S,Dl_base) * tribwidth_intbeam;    % plf
    b_moment   = u_BeamLoad * bay_width^2 / 8 / 1000;
    b_Zx       = (b_moment * 12) / (phiB * Fy);
    bsec = pick_section(w_sorted, b_Zx);
    fprintf('Interior beam:   Mu = %.1f kip-ft, Zx req = %.1f in^3 -> %s (%.0f plf)\n', ...
            b_moment, b_Zx, bsec.AISC_Manual_Label{1}, bsec.W);
    
    %%% Girder design with SW Iteration
    while ~converged && (iteration_count < max_iterations)
        iteration_count = iteration_count + 1;
        Dl = Dl_base + assumed_sw_psf;
        W_LoadCombo = factored_load(S, Dl);

        u_GirLoad = W_LoadCombo * tribwidth_intgirder;
        u_moment  = u_GirLoad * bay_length^2 / 8 / 1000;      % kip-ft
        u_shear   = u_GirLoad * bay_length / 2 / 1000;        % kips
        Zx_required = (u_moment * 12) / (phiB * Fy);

        sec = pick_section(w_sorted, Zx_required);
        if isempty(sec)
            error('No W-shape found in the database that satisfies a Zx of %f in^3.', Zx_required);
        end
        actual_sw_psf = sec.W / tribwidth_intgirder;

        if abs(actual_sw_psf - assumed_sw_psf) <= tolerance
            converged = true;
        else
            fprintf('Iteration %d: Selected member %s (Weight: %.1f plf -> %.2f psf). Re-running...\n', ...
                iteration_count, sec.AISC_Manual_Label{1}, sec.W, actual_sw_psf);
            assumed_sw_psf = actual_sw_psf;
        end
    end

    if converged
        fprintf('\n--- UNIFORM DESIGN WITH UPDATED GIRDER SELF WEIGHT ---\n');
    else
        fprintf('\n--- WARNING: Design loop terminated at max iterations without converging ---\n');
    end
    fprintf('Flat roof snow load pf = %.2f psf, factored area load = %.2f psf (D = %.1f psf)\n', S, W_LoadCombo, Dl);
    fprintf('Interior girder: Mu = %.1f kip-ft, Vu = %.1f kips, Zx req = %.1f in^3 -> %s (%.0f plf, %.2f psf)\n', ...
        u_moment, u_shear, Zx_required, sec.AISC_Manual_Label{1}, sec.W, actual_sw_psf);

    %% Drift check
    fprintf('\n--- DESIGN FOR SNOW DRIFT LOADS ---\n');
    U_wt = min(0.13*pg + 14, 30);     % pcf, Eqn. 7.7-1
    hb = S/U_wt;                      % balanced snow depth (ft)
    hc = p_height - hb;               % clear height above balanced snow (ft)
    drift_required = (hc/hb) > 0.2;

    lu_c = [roof_length, roof_width];         % index c: 1 = wind N/S, 2 = wind E/W
    hd_c = zeros(1,2);  w_c = ones(1,2);  pd_c = zeros(1,2);

    if drift_required
        fprintf('Drift design required (hc/hb = %.2f > 0.2), gamma = %.2f pcf, hb = %.2f ft, hc = %.2f ft\n', ...
            hc/hb, U_wt, hb, hc);
        for c = 1:2
            hd = 0.75*1.5*sqrt(((pg^0.74)*(lu_c(c)^0.70)*(W2^1.7))/U_wt);  % 0.75 for RTU/parapet
            if hd <= hc
                wd = 8*hd;
            else
                % drift height limited by clear height (verify limits in ASCE 7-22 Sec. 7.7.1)
                wd = min(8*hd^2/hc, 16*hc);
                hd = hc;
            end
            hd_c(c) = hd;  w_c(c) = wd;  pd_c(c) = U_wt*hd;
            fprintf('%s: lu = %.0f ft, hd = %.2f ft, w = %.2f ft, pd = %.2f psf\n', ...
                case_name{c}, lu_c(c), hd, wd, pd_c(c));
        end
        if w_c(1) > bay_length || w_c(2) > bay_width
            fprintf('WARNING: a drift is wider than the end span; loads on the adjacent span are not included.\n');
        end
    else
        fprintf('No drift design required (hc/hb = %.2f <= 0.2)\n', hc/hb);
    end

    %% Helpers
    % surcharge (psf) at distance x from the parapet for case c (triangular)
    drift_p = @(x,c) pd_c(c)*max(1 - x/w_c(c), 0);
    % average surcharge over a strip [x1,x2] from the parapet for case c (closed form)
    avg_drift = @(x1,x2,c) pd_c(c)*( (min(x2,w_c(c)) - min(x1,w_c(c))) ...
                           - (min(x2,w_c(c))^2 - min(x1,w_c(c))^2)/(2*w_c(c)) )/(x2 - x1);
    combo   = @(Stot) factored_load(Stot, Dl);        % girders: base DL + girder self-weight
    combo_b = @(Stot) factored_load(Stot, Dl_base);   % beams: base DL only

    xg = linspace(0, bay_length, 2001);   % along a girder span, from the N/S parapet
    xb = linspace(0, bay_width,  2001);   % along a beam span, from the E/W parapet
    q_flat = combo(S);                                         % no drift (girders)
    q_flat_b = combo_b(S);                                     % no drift (beams)
    q_g1   = arrayfun(@(xi) combo(S + drift_p(xi,1)), xg);     % Case 1 triangular on girder end span
    q_b2   = arrayfun(@(xi) combo_b(S + drift_p(xi,2)), xb);   % Case 2 triangular on beam end span (base DL)

    % member schedule (one entry per member group)
    % item_W = plf of the drift design, item_W0 = plf of the uniform-only (no drift) design
    item_grp = {};  item_label = {};  item_W = [];  item_W0 = [];  item_n = [];  item_L = [];

    %% BEAMS: worst of no drift / Case 1 / Case 2
    % Case 1: uniform (average drift over each row's tributary strip) on ALL spans of the row
    % Case 2: triangular on the END spans (spans next to the E/W parapets)
    fprintf('\n--- BEAMS: worst of no drift / Case 1 / Case 2 (rows counted from the N parapet; symmetric) ---\n');
    fprintf('%-14s %-9s %5s %8s %8s %8s %8s  %-8s %s\n', ...
        'Beam row', 'Span', 'Trib', 'Mu C1', 'Mu C2', 'Mu used', 'Zx req', 'Governs', 'Section');
    n_rows = round(roof_length/s_beams) + 1;
    n_bw   = round(roof_width/bay_width);        % spans per beam row
    n_end_b = min(2, n_bw);   n_int_b = n_bw - n_end_b;
    n_loaded = 0;                                % rows reached by the Case 1 drift
    for i = 1:ceil(n_rows/2)
        yb = (i-1)*s_beams;                      % distance from the N parapet (ft)
        if i == 1
            trib = tribwidth_extbeam;  x1 = 0;  x2 = trib;
        else
            trib = tribwidth_intbeam;  x1 = yb - trib/2;  x2 = yb + trib/2;
        end
        mult = 2;                                % row i and its mirror row at the S parapet
        if 2*i == n_rows + 1, mult = 1; end      % middle row (odd number of rows) has no mirror
        if drift_required && x1 < w_c(1), n_loaded = n_loaded + 1; end

        [Mu0, Vu0] = simple_span_demands(xb, q_flat_b*trib*ones(size(xb)));
        q1 = combo_b(S + avg_drift(x1, x2, 1));
        [Mu1, Vu1] = simple_span_demands(xb, q1*trib*ones(size(xb)));
        [Mu2, Vu2] = simple_span_demands(xb, q_b2*trib);

        for st = 1:2
            if st == 1
                ns = n_end_b;  spn = 'end';        a2 = 1;
            else
                ns = n_int_b;  spn = 'interior';   a2 = 0;     % Case 2 drift does not reach interior spans
            end
            if ns == 0, continue; end
            [Mu, im] = max([Mu0, Mu1, a2*Mu2]);
            Vu = max([Vu0, Vu1, a2*Vu2]);
            Zx_req = (Mu*12)/(phiB*Fy);
            sec = pick_section(w_sorted, Zx_req);
            if isempty(sec)
                error('No W-shape satisfies Zx = %.1f in^3 for beam row %d.', Zx_req, i);
            end
            if has_tw && Vu > phiV*0.6*Fy*sec.d*sec.tw
                fprintf('   WARNING: shear governs for beam row %d, Vu = %.1f kips\n', i, Vu);
            end
            sec0 = pick_section(w_sorted, (Mu0*12)/(phiB*Fy));    % uniform-only section
            if isempty(sec0)
                error('No W-shape satisfies the uniform-only Zx for beam row %d.', i);
            end
            item_grp{end+1} = 'Beams';  item_label{end+1} = sec.AISC_Manual_Label{1};    
            item_W(end+1) = sec.W;  item_W0(end+1) = sec0.W;                              
            item_n(end+1) = mult*ns;  item_L(end+1) = bay_width;                         
            fprintf('%-14s %-9s %5.1f %8.1f %8.1f %8.1f %8.1f  %-8s %s (%.0f plf) x%d\n', ...
                sprintf('Row %d (y=%g)', i, yb), spn, trib, Mu1, a2*Mu2, Mu, Zx_req, ...
                gov{im}, sec.AISC_Manual_Label{1}, sec.W, mult*ns);
        end
    end

    %% GIRDERS: worst of no drift / Case 1 / Case 2
    % Case 1: triangular on the END spans (spans next to the N/S parapets)
    % Case 2: uniform (average drift over tributary strip) on ALL spans
    fprintf('\n--- GIRDERS: worst of no drift / Case 1 / Case 2 ---\n');
    fprintf('%-14s %-9s %5s %8s %8s %8s %8s  %-8s %s\n', ...
        'Girder line', 'Span', 'Trib', 'Mu C1', 'Mu C2', 'Mu used', 'Zx req', 'Governs', 'Section');
    n_gl = round(roof_width/bay_width) + 1;     % girder lines
    n_gs = round(roof_length/bay_length);       % spans per girder line
    n_end_g = min(2, n_gs);   n_int_g = n_gs - n_end_g;
    for k = 1:n_gl
        pos  = (k-1)*bay_width;                 % ft from the W parapet
        dist = min(pos, roof_width - pos);      % distance to nearest E/W parapet
        if k == 1 || k == n_gl
            trib = tribwidth_extgirder;  x1 = 0;  x2 = trib;
        else
            trib = tribwidth_intgirder;  x1 = max(dist - trib/2, 0);  x2 = dist + trib/2;
        end
        [Mu0, Vu0] = simple_span_demands(xg, q_flat*trib*ones(size(xg)));
        [Mu1, Vu1] = simple_span_demands(xg, q_g1*trib);
        q2 = combo(S + avg_drift(x1, x2, 2));
        [Mu2, Vu2] = simple_span_demands(xg, q2*trib*ones(size(xg)));

        for st = 1:2
            if st == 1
                ns = n_end_g;  spn = 'end';        a1 = 1;
            else
                ns = n_int_g;  spn = 'interior';   a1 = 0;     % Case 1 drift does not reach interior spans
            end
            if ns == 0, continue; end
            [Mu, im] = max([Mu0, a1*Mu1, Mu2]);
            Vu = max([Vu0, a1*Vu1, Vu2]);
            Zx_req = (Mu*12)/(phiB*Fy);
            sec = pick_section(w_sorted, Zx_req);
            if isempty(sec)
                error('No W-shape satisfies Zx = %.1f in^3 for girder line %d.', Zx_req, k);
            end
            if has_tw && Vu > phiV*0.6*Fy*sec.d*sec.tw
                fprintf('   WARNING: shear governs for girder line %d, Vu = %.1f kips\n', k, Vu);
            end
            sec0 = pick_section(w_sorted, (Mu0*12)/(phiB*Fy));    % uniform-only section
            if isempty(sec0)
                error('No W-shape satisfies the uniform-only Zx for girder line %d.', k);
            end
            item_grp{end+1} = 'Girders';  item_label{end+1} = sec.AISC_Manual_Label{1};
            item_W(end+1) = sec.W;  item_W0(end+1) = sec0.W;                             
            item_n(end+1) = ns;  item_L(end+1) = bay_length;                             
            fprintf('%-14s %-9s %5.1f %8.1f %8.1f %8.1f %8.1f  %-8s %s (%.0f plf) x%d\n', ...
                sprintf('Line %d (x=%g)', k, pos), spn, trib, a1*Mu1, Mu2, Mu, Zx_req, ...
                gov{im}, sec.AISC_Manual_Label{1}, sec.W, ns);
        end
    end

    %% Does the Case 1 drift reach more than the exterior beam?
    if drift_required
        if n_loaded > 1
            fprintf('\nCase 1 drift width (%.1f ft) reaches %d interior beam row(s) beyond the exterior beam at the parapet.\n', ...
                w_c(1), n_loaded - 1);
        else
            fprintf('\nCase 1 drift width (%.1f ft) only loads the exterior beam at the parapet.\n', w_c(1));
        end
    end

    %% Member schedule and tonnage
    fprintf('\n--- MEMBER SCHEDULE (worst case) ---\n');
    print_schedule(item_grp, item_label, item_n, 'Girders');
    print_schedule(item_grp, item_label, item_n, 'Beams');

    lb  = item_W  .* item_n .* item_L;           % lb of steel per entry, drift design (plf x count x length)
    lb0 = item_W0 .* item_n .* item_L;           % lb of steel per entry, uniform-only design
    isG = strcmp(item_grp, 'Girders');
    isB = strcmp(item_grp, 'Beams');

    r.S  = S;
    r.pd = pd_c;
    r.w  = w_c;
    r.tons_girders = sum(lb(isG))/2000;
    r.tons_beams   = sum(lb(isB))/2000;
    r.tons_total   = sum(lb)/2000;
    r.steel_psf    = sum(lb)/(roof_width*roof_length);

    r.tons0_girders = sum(lb0(isG))/2000;
    r.tons0_beams   = sum(lb0(isB))/2000;
    r.tons0_total   = sum(lb0)/2000;
    r.steel0_psf    = sum(lb0)/(roof_width*roof_length);

    fprintf('\nSteel, uniform only: girders %.2f tons + beams %.2f tons = %.2f tons total (%.2f psf of roof)\n', ...
        r.tons0_girders, r.tons0_beams, r.tons0_total, r.steel0_psf);
    fprintf('Steel, with drift:   girders %.2f tons + beams %.2f tons = %.2f tons total (%.2f psf of roof)\n', ...
        r.tons_girders, r.tons_beams, r.tons_total, r.steel_psf);
end
%% <<<<<<<<<< ADDED BLOCK 2 END <<<<<<<<<<