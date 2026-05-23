function frame_result = attach_truth_snapshot(frame_result, patch, varargin)
% attach_truth_snapshot  (Task 1) 把 patch 的真值快照写入 frame_result
%
% 用法:
%   frame_result = attach_truth_snapshot(frame_result, patch);
%   frame_result = attach_truth_snapshot(frame_result, patch, ...
%                       'z_mm', z, 'pattern_id', 'A2', ...
%                       'feature_id', 2, 'round_id', 1);
%
% 输入:
%   frame_result   struct, 由 fit_feature_center 返回, 必须已含 fit 输出字段
%   patch          struct, 由 simulate_feature_patch / simulate_A2_patch 返回,
%                  仿真模式下含 .u_true_pix .v_true_pix; 实测模式下可缺这两个字段
%                  (例如直接读 sensor 图时, 调用方可传一个空 struct).
%   varargin       name-value pairs, 可选 metadata, 默认 NaN/'':
%                    'z_mm'       (默认 NaN)
%                    'pattern_id' (默认 '')
%                    'feature_id' (默认 NaN)
%                    'round_id'   (默认 NaN)
%
% 输出 frame_result 新增字段:
%   .truth_snapshot.has_truth       logical
%   .truth_snapshot.u_true_pix      double scalar (NaN 若无)
%   .truth_snapshot.v_true_pix      double scalar
%   .truth_snapshot.source          'patch' | 'none'
%   .truth_snapshot.z_mm            double scalar
%   .truth_snapshot.pattern_id      char (空串 = 未知)
%   .truth_snapshot.feature_id      double scalar
%   .truth_snapshot.round_id        double scalar
%
%   .has_truth                      顶层便捷字段 = truth_snapshot.has_truth
%   .u_true_pix                     顶层便捷字段 = truth_snapshot.u_true_pix
%   .v_true_pix                     顶层便捷字段 = truth_snapshot.v_true_pix
%
% 设计要点 (Task 1 alias-only 策略):
%   1. 不修改任何原有 fit 字段;
%   2. 同时填 truth_snapshot 子 struct 和顶层便捷字段 (CSV/报告直接用);
%   3. 缺 truth 时 has_truth=false, 数值字段为 NaN, 字符串为 ''/'';
%   4. 字段集合在任何分支下都完全一致, 保证 struct array concat 不报错.

if ~isstruct(frame_result)
    error('attach_truth_snapshot:invalid', 'frame_result must be a struct');
end

% --- 解析 metadata ---
opts = parse_metadata(varargin{:});

% --- 提取 truth ---
ts = struct();
if isstruct(patch) && isfield(patch, 'u_true_pix') && isfield(patch, 'v_true_pix')
    ts.has_truth   = true;
    ts.u_true_pix  = double(patch.u_true_pix);
    ts.v_true_pix  = double(patch.v_true_pix);
    ts.source      = 'patch';
else
    ts.has_truth   = false;
    ts.u_true_pix  = NaN;
    ts.v_true_pix  = NaN;
    ts.source      = 'none';
end

ts.z_mm       = opts.z_mm;
ts.pattern_id = opts.pattern_id;
ts.feature_id = opts.feature_id;
ts.round_id   = opts.round_id;

frame_result.truth_snapshot = ts;

% --- 顶层便捷字段 (派生自 truth_snapshot, 方便 CSV/报告 直接读取) ---
frame_result.has_truth   = ts.has_truth;
frame_result.u_true_pix  = ts.u_true_pix;
frame_result.v_true_pix  = ts.v_true_pix;

end


% ==========================================================
function opts = parse_metadata(varargin)
% 解析 'name', value pairs, 给缺省值
opts = struct( ...
    'z_mm',       NaN, ...
    'pattern_id', '', ...
    'feature_id', NaN, ...
    'round_id',   NaN);

if mod(numel(varargin), 2) ~= 0
    error('attach_truth_snapshot:invalid', ...
        'metadata must be name-value pairs');
end

allowed = fieldnames(opts);
for kk = 1:2:numel(varargin)
    name = varargin{kk};
    val  = varargin{kk+1};
    if ~ischar(name)
        error('attach_truth_snapshot:invalid', ...
            'metadata name must be char');
    end
    if ~any(strcmp(name, allowed))
        error('attach_truth_snapshot:invalid', ...
            'unknown metadata name: %s (allowed: %s)', ...
            name, strjoin(allowed, ','));
    end
    opts.(name) = val;
end

% 强类型: feature_id / round_id 转 double; z_mm 转 double; pattern_id 转 char
if isnumeric(opts.feature_id), opts.feature_id = double(opts.feature_id); end
if isnumeric(opts.round_id),   opts.round_id   = double(opts.round_id);   end
if isnumeric(opts.z_mm),       opts.z_mm       = double(opts.z_mm);       end
if isstring(opts.pattern_id),  opts.pattern_id = char(opts.pattern_id);   end
if isempty(opts.pattern_id),   opts.pattern_id = '';                       end

end
