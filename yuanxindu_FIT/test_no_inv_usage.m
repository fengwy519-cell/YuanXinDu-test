function test_no_inv_usage(output_dir_base)
% test_no_inv_usage  静态检查: 拟合侧源文件不得使用 inv().
%
%   test_no_inv_usage()
%   test_no_inv_usage(output_dir_base)
%
% 检查范围: src/fitting/*.m
% 禁用模式: \binv\s*\(   (词边界 + 可选空格 + 左括号)
% 排除: 行内注释 % 之后的内容 (允许在注释里讨论 "禁用 inv" 等).
%
% 硬性规则 (背景文档 §11 第 9 条).
%
% v0.1.1, 2026-05-19.

    if nargin < 1
        output_dir_base = 'output/test_artifacts';
    end
    out_dir = ensure_output_dir(output_dir_base, 'test_no_inv_usage');
    fprintf('[test_no_inv_usage] output dir: %s\n', out_dir);

    src_dir = fullfile('src', 'fitting');
    assert(exist(src_dir, 'dir') == 7, ...
        sprintf('源目录不存在: %s', src_dir));

    file_list = dir(fullfile(src_dir, '*.m'));
    assert(~isempty(file_list), ...
        sprintf('src/fitting/ 下无 .m 文件, 测试无意义'));

    fprintf('  扫描目录: %s\n', src_dir);
    fprintf('  共 %d 个 .m 文件\n', numel(file_list));

    inv_pattern = '\<inv\s*\(';     % \< 是 MATLAB regexp 词起始

    violations = {};         % 累积所有违规 (用于报告)
    n_files_scanned = 0;
    n_lines_scanned = 0;

    for i = 1:numel(file_list)
        fpath = fullfile(file_list(i).folder, file_list(i).name);
        fid = fopen(fpath, 'r');
        assert(fid > 0, sprintf('无法打开文件: %s', fpath));
        c = onCleanup(@() fclose(fid));

        line_no = 0;
        while true
            tline = fgetl(fid);
            if ~ischar(tline), break; end
            line_no = line_no + 1;
            n_lines_scanned = n_lines_scanned + 1;

            % 去注释: 找到第一个 % 截断 (简化处理, 不严格区分字符串里的 %)
            comment_idx = strfind(tline, '%');
            if ~isempty(comment_idx)
                code_part = tline(1:comment_idx(1)-1);
            else
                code_part = tline;
            end

            if ~isempty(regexp(code_part, inv_pattern, 'once'))
                violations{end+1} = sprintf('%s:%d: %s', ...
                    file_list(i).name, line_no, strtrim(tline));   %#ok<AGROW>
            end
        end
        clear c;     % 强制 fclose

        n_files_scanned = n_files_scanned + 1;
    end

    fprintf('  扫描行数: %d\n', n_lines_scanned);
    fprintf('  扫描文件: %d\n', n_files_scanned);

    if ~isempty(violations)
        fprintf('\n  发现 inv() 使用 (违反硬性规则 §11.9):\n');
        for v = 1:numel(violations)
            fprintf('    %s\n', violations{v});
        end
    end

    % ---- 保存报告 ----
    report_path = fullfile(out_dir, 'no_inv_usage_report.txt');
    fid_r = fopen(report_path, 'w');
    if fid_r > 0
        fprintf(fid_r, 'test_no_inv_usage report (v0.1.1)\n');
        fprintf(fid_r, '  scanned dir : %s\n', src_dir);
        fprintf(fid_r, '  n_files     : %d\n', n_files_scanned);
        fprintf(fid_r, '  n_lines     : %d\n', n_lines_scanned);
        fprintf(fid_r, '  n_violations: %d\n', numel(violations));
        if ~isempty(violations)
            fprintf(fid_r, '\nViolations:\n');
            for v = 1:numel(violations)
                fprintf(fid_r, '  %s\n', violations{v});
            end
        end
        fclose(fid_r);
    end

    % ---- 硬断言 ----
    assert(isempty(violations), ...
        sprintf('test_no_inv_usage: 发现 %d 处 inv() 使用, 详见 %s', ...
                numel(violations), report_path));

    fprintf('[test_no_inv_usage] PASS (无 inv() 使用)\n');
end
