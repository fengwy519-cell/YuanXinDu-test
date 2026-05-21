function [dx_sensor_um, dy_sensor_um] = compute_stage_runout_truth(truth, z_mm)
% compute_stage_runout_truth  把 truth 的 stage runout 转为 sensor 横向位移
%
% 用法:
%   [dx_um, dy_um] = compute_stage_runout_truth(truth, z_mm);
%
% 输入:
%   truth   struct, 必含:
%     truth.stage_apparent_x_mrad   stage runout 真值 x (mrad)
%     truth.stage_apparent_y_mrad   stage runout 真值 y (mrad)
%   z_mm    double, z 位置 (mm)
%
% 输出:
%   dx_sensor_um   sensor 坐标系横向位移 x (μm)
%   dy_sensor_um   sensor 坐标系横向位移 y (μm)
%
% 公式:
%   1 mrad = 1 μm/mm
%   dx_sensor_um = stage_apparent_x_mrad * z_mm
%   dy_sensor_um = stage_apparent_y_mrad * z_mm
%
% 设计意图:
%   - truth.stage_apparent_*_mrad: 仿真注入的真实 stage 漂移
%     进入 apparent θ, 不应被自动扣除 (集成侧不知道真值)
%   - cfg.u_stage_residual_*_mrad: stage 标定残差不确定度
%     进入 U_raw_k2 预算
%   - 两者彻底分开, 永远不混用

if ~isstruct(truth)
    error('compute_stage_runout_truth:bad_input', 'truth must be struct');
end
if ~isfield(truth, 'stage_apparent_x_mrad') || ...
   ~isfield(truth, 'stage_apparent_y_mrad')
    error('compute_stage_runout_truth:missing_field', ...
        'truth must contain stage_apparent_x_mrad and stage_apparent_y_mrad');
end

dx_sensor_um = truth.stage_apparent_x_mrad * z_mm;
dy_sensor_um = truth.stage_apparent_y_mrad * z_mm;

end
