function test_combine_verdict()
% test_combine_verdict  combine_object_image_verdict 单元测试
%
% 覆盖判定矩阵:
%   T1: obj=PASS, img=[]     -> 'PASS_OBJECT_ONLY'
%   T2: obj=FAIL, img=[]     -> 'FAIL_OBJECT'
%   T3: obj=PASS, img=PASS   -> 'PASS'
%   T4: obj=PASS, img=FAIL   -> 'FAIL_OR_DISPUTE'
%   T5: obj=FAIL, img=PASS   -> 'FAIL_OR_DISPUTE'
%   T6: 静态检查: combine_object_image_verdict.m 内禁用三元 / 短路 ternary
%
% 注意: MATLAB 没有 ?: 三元运算符, 这里的检查主要防止误用
%       JavaScript/Python 风格的写法, 同时也防止其它伪三元 (如 (cond)*a + (~cond)*b
%       这种紧凑写法). 我们只用最严的 ?: 检查保证 v0.1.1 规范.

% 准备路径
this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = fileparts(fileparts(fileparts(pwd)));
else
    proj_root = fileparts(fileparts(fileparts(this_file)));
end
addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

cfg = cfg_default();

% =================================================================
% T1: obj PASS, img 为 [] -> 'PASS_OBJECT_ONLY'
% =================================================================
summary_obj_pass = make_summary(0.05, 0.04);   % 0.05 + 0.04 = 0.09 < 0.20
final = combine_object_image_verdict(summary_obj_pass, [], cfg);
assert(final.pass_obj == true, ...
    'T1: pass_obj should be true (0.05+0.04=0.09 <= 0.20)');
assert(isnan(final.pass_img), ...
    'T1: pass_img should be NaN when summary_img is empty');
assert(strcmp(final.final_verdict_str, 'PASS_OBJECT_ONLY'), ...
    'T1: verdict should be PASS_OBJECT_ONLY, got %s', final.final_verdict_str);

% =================================================================
% T2: obj FAIL, img 为 [] -> 'FAIL_OBJECT'
% =================================================================
summary_obj_fail = make_summary(0.20, 0.05);   % 0.20 + 0.05 = 0.25 > 0.20
final = combine_object_image_verdict(summary_obj_fail, [], cfg);
assert(final.pass_obj == false, ...
    'T2: pass_obj should be false (0.20+0.05=0.25 > 0.20)');
assert(isnan(final.pass_img), ...
    'T2: pass_img should be NaN when summary_img is empty');
assert(strcmp(final.final_verdict_str, 'FAIL_OBJECT'), ...
    'T2: verdict should be FAIL_OBJECT, got %s', final.final_verdict_str);

% =================================================================
% T3: obj PASS, img PASS -> 'PASS'
% =================================================================
summary_img_pass = make_summary(0.08, 0.05);   % 0.13 < 0.20
final = combine_object_image_verdict(summary_obj_pass, summary_img_pass, cfg);
assert(final.pass_obj == true, 'T3: pass_obj should be true');
assert(final.pass_img == true, 'T3: pass_img should be true');
assert(strcmp(final.final_verdict_str, 'PASS'), ...
    'T3: verdict should be PASS, got %s', final.final_verdict_str);

% =================================================================
% T4: obj PASS, img FAIL -> 'FAIL_OR_DISPUTE'
% =================================================================
summary_img_fail = make_summary(0.18, 0.05);   % 0.23 > 0.20
final = combine_object_image_verdict(summary_obj_pass, summary_img_fail, cfg);
assert(final.pass_obj == true, 'T4: pass_obj should be true');
assert(final.pass_img == false, 'T4: pass_img should be false');
assert(strcmp(final.final_verdict_str, 'FAIL_OR_DISPUTE'), ...
    'T4: verdict should be FAIL_OR_DISPUTE, got %s', final.final_verdict_str);

% =================================================================
% T5: obj FAIL, img PASS -> 'FAIL_OR_DISPUTE'
% =================================================================
final = combine_object_image_verdict(summary_obj_fail, summary_img_pass, cfg);
assert(final.pass_obj == false, 'T5: pass_obj should be false');
assert(final.pass_img == true, 'T5: pass_img should be true');
assert(strcmp(final.final_verdict_str, 'FAIL_OR_DISPUTE'), ...
    'T5: verdict should be FAIL_OR_DISPUTE, got %s', final.final_verdict_str);

% =================================================================
% T6: 静态检查 - combine_object_image_verdict.m 不得含三元运算符 ?:
% =================================================================
src_path = fullfile(proj_root, 'solve', 'telecentricity', ...
                    'combine_object_image_verdict.m');
src_txt = fileread(src_path);

% 逐行扫描, 跳过注释和字符串字面量, 检查 '?' 出现
lines = regexp(src_txt, '\r?\n', 'split');
ternary_hits = {};
for i = 1:numel(lines)
    L = lines{i};
    % 去掉行注释 (% 之后)
    pct_pos = strfind(L, '%');
    if ~isempty(pct_pos)
        % 但要排除字符串中的 % (粗略处理: 取第一个 %)
        L_code = L(1:pct_pos(1)-1);
    else
        L_code = L;
    end
    % 去掉单引号字符串内容 (粗略: 简单的 ' ... ' 匹配)
    L_clean = regexprep(L_code, '''[^'']*''', '');
    if any(L_clean == '?')
        ternary_hits{end+1} = sprintf('line %d: %s', i, L); %#ok<AGROW>
    end
end
assert(isempty(ternary_hits), ...
    'T6: combine_object_image_verdict.m contains ternary operator hits:\n  %s', ...
    strjoin(ternary_hits, sprintf('\n  ')));

% =================================================================
% 全部通过
% =================================================================
fprintf('test_combine_verdict: ALL 6 sub-tests PASSED\n');
end


% ---------------------------------------------------------------
% 辅助: 构造最小 summary 结构, 仅含 verdict 所需字段
% ---------------------------------------------------------------
function s = make_summary(theta_max_mrad, U_k2_mrad)
% 构造 verdict 计算所需最小 summary 结构.
% verdict 只看 theta_raw_max_mrad + U_raw_k2_mrad 是否 <= theta_spec_mrad.
s.theta_raw_max_mrad = theta_max_mrad;
s.U_raw_k2_mrad      = U_k2_mrad;
% 其它字段不影响判定, 但保证后续不报错
s.zones              = {'T3'};
s.test_mode_str      = 'object';
s.verdict_mode_str   = 'unused';
s.timestamp          = datetime('now');
s.per_feature        = struct([]);
s.uncertainty_budget = struct();
end
