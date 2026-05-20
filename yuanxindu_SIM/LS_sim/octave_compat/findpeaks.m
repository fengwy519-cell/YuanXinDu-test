function [pks, locs] = findpeaks(x, varargin)
% findpeaks - Octave 兼容 shim (仅本地验证用, 不进 src/)
%
% 支持的 Name-Value:
%   'MinPeakHeight'      - 峰高最低阈值
%   'MinPeakProminence'  - 峰显著度最低阈值 (按 MATLAB 标准定义)
%   'MinPeakDistance'    - 相邻峰最小距离 (按高度贪心抑制)
%
% MATLAB 标准 prominence 定义:
%   对每个 local max i, 向左走到遇到更高 sample (或边界), 记录路径最低点 vL.
%   向右同理得 vR. prominence(i) = x(i) - max(vL, vR).
%
% 注意: 不支持其它 MATLAB 选项 ('SortStr', 'NPeaks' 等).

    height_thresh = -Inf;
    prom_thresh = 0;
    dist_thresh = 0;
    k = 1;
    while k <= numel(varargin)
        name = varargin{k};
        if ~ischar(name), k = k + 1; continue; end
        val = varargin{k+1};
        switch lower(name)
            case 'minpeakheight',     height_thresh = val;
            case 'minpeakprominence', prom_thresh   = val;
            case 'minpeakdistance',   dist_thresh   = val;
            otherwise
                % 忽略未知选项
        end
        k = k + 2;
    end

    x = x(:)';
    n = numel(x);

    % Step 1: 找所有 local maxima 候选 (strict local max)
    cand_locs = [];
    for i = 2:n-1
        if x(i) > x(i-1) && x(i) > x(i+1)
            cand_locs(end+1) = i; %#ok<AGROW>
        end
    end

    if isempty(cand_locs)
        pks = []; locs = []; return;
    end

    % Step 2: 计算每个候选的 prominence (MATLAB 定义)
    cand_pks  = x(cand_locs);
    cand_prom = zeros(size(cand_locs));
    for k = 1:numel(cand_locs)
        i = cand_locs(k);
        h = x(i);
        % 向左走到遇到 >= h 的样本 (或边界), 路径最低点
        vL = h;
        for j = i-1:-1:1
            if x(j) > h, break; end
            if x(j) < vL, vL = x(j); end
        end
        % 向右
        vR = h;
        for j = i+1:n
            if x(j) > h, break; end
            if x(j) < vR, vR = x(j); end
        end
        cand_prom(k) = h - max(vL, vR);
    end

    % Step 3: 按 height 和 prominence 阈值过滤
    mask = (cand_pks >= height_thresh) & (cand_prom >= prom_thresh);
    locs = cand_locs(mask);
    pks  = cand_pks(mask);

    % Step 4: 按 distance 贪心抑制 (高峰优先)
    if dist_thresh > 0 && numel(locs) > 1
        [~, sort_idx] = sort(pks, 'descend');
        keep = true(size(locs));
        for ii = 1:numel(sort_idx)
            if ~keep(sort_idx(ii)), continue; end
            for jj = ii+1:numel(sort_idx)
                if keep(sort_idx(jj)) && ...
                   abs(locs(sort_idx(jj)) - locs(sort_idx(ii))) < dist_thresh
                    keep(sort_idx(jj)) = false;
                end
            end
        end
        locs = locs(keep);
        pks  = pks(keep);
        % 重新按 location 排序
        [locs, sort_idx] = sort(locs);
        pks = pks(sort_idx);
    end
end
