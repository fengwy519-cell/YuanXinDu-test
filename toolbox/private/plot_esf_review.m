function lines=plot_esf_review(d)
% One screen captures the decision, the effect of selection and the seam tests.
S=d.Summary; E=d.Seams; M=d.Pairs;
f=figure('Color','w','Visible','off','Position',[30 30 1340 860]);
g=onCleanup(@()close(f)); measurement_plot_style(f);
ax=axes('Parent',f,'Position',[0 0 1 1],'Visible','off');
hold(ax,'on'); xlim(ax,[0 1]); ylim(ax,[0 1]);
at(ax,.035,.95,sprintf('全场相对远心度 %.4f mrad      单次扫描条件 U %.4f mrad（k = 2）', ...
 S.relative_xy_mrad,S.U_cond_k2_mrad),19);
lines=strings(5,1);
lines(1)=sprintf('模拟中位数 %.4f mrad，均值 %.4f mrad，中间 95%% 范围 [%.4f, %.4f] mrad。', ...
 S.sim_median_mrad,S.sim_mean_mrad,S.p025_mrad,S.p975_mrad);
lines(2)=sprintf('固定实测点对时均值偏移 %+.4f mrad，重新搜索最大差另增加 %.4f mrad，合计 %+.4f mrad。', ...
 S.fixed_draw_shift_mrad,S.selection_gain_mrad,S.draw_mean_shift_mrad);
lines(3)=sprintf('实测值 ± 2u 内的模拟占比 %.1f%%，实测最大差点对保持率 %.1f%%。', ...
 100*S.sim_inside_2u,100*S.same_pair_fraction);
at(ax,.035,.877,'最大差点对切换的影响',15);
for j=1:3, at(ax,.035,.875-.054*j,lines(j),13); end
at(ax,.035,.642,'接缝残差与全场结果的变化（mrad）',15);
x=[.035 .122 .187 .28 .375 .474 .58 .695 .804];
titles={'接缝','对数','X 散布','Y 散布','实测跨缝','模拟跨缝','退出一对','切换代表','最大残差配对'};
for i=1:numel(titles), at(ax,x(i),.581,titles{i},12); end
for j=1:min(height(E),8)
 a=E(j,:); tag='否'; if a.path_fixed, tag='是'; end
 b=M(M.edge==a.edge,:); [~,k]=max(b.res_norm_mrad);
 swap='—'; if a.swap_n>0, swap=sprintf('%.4f',a.max_swap_abs_mrad); end
 omit='—'; if all(b.enough_after_omit), omit=sprintf('%.4f',a.max_omit_abs_mrad); end
 vals={sprintf('F%d/F%d',a.fov_a,a.fov_b),num2str(a.n_fit),sprintf('%.4f',a.rms_x_mrad), ...
  sprintf('%.4f',a.rms_y_mrad),tag,sprintf('%.1f%%',100*a.path_fraction),omit,swap, ...
  sprintf('F%d/%d  F%d/%d',a.fov_a,b.id_a(k),a.fov_b,b.id_b(k))};
 for i=1:numel(vals), at(ax,x(i),.581-.042*j,vals{i},12); end
end
at(ax,.035,.196,'跨缝表示最大差点对分居接缝两侧。退出一对与切换代表两列分别给出重新搜索后的最大 |ΔT|。',12);
lines(4)="各接缝同时退出一对的对照未执行，"+S.joint_status+"。";
if S.joint_count>0
 lines(4)=sprintf('各缝各退一对，%d 种组合，T 范围 [%.4f, %.4f] mrad，固定点对与全场变化 RMS 为 %.4f、%.4f mrad。', ...
 S.joint_count,S.joint_min_mrad,S.joint_max_mrad,S.joint_fixed_rms_mrad,S.joint_global_rms_mrad);
end
lines(5)="无符合条件的同名图案可切换代表。";
if S.swap_count>0
 [~,i]=max(abs(M.swap_shift_mrad),[],'omitnan');
 a=M.representative_obs(i); b=M.alt_obs(i); T=d.Observations;
 lines(5)=sprintf('切换代表共 %d 次，影响最大的一次由 F%d/ID%d 换至 F%d/ID%d，ΔT = %+.4f mrad。', ...
 S.swap_count,T.fov(a),T.id(a),T.fov(b),T.id(b),M.swap_shift_mrad(i));
end
at(ax,.035,.134,lines(4),13); at(ax,.035,.080,lines(5),13);
at(ax,.035,.028,'配对与代表点对照仅检验敏感性，主结果沿用原始筛选和配对。',11);
export_measurement_png(f,fullfile(d.output,'04_Review.png'));
end

function at(ax,x,y,msg,sz)
text(ax,x,y,char(msg),'Interpreter','none','FontSize',sz,'Color',[.05 .20 .30]);
end
