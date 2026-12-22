function d=pattern_quality_data(q,fov,id)
% Saved flags control every view. Replay thresholds only to explain them.
belongs=@(a) a.fov==fov & a.id==id;
P=q.patterns(belongs(q.patterns),:);
Z=sortrows(q.zstats(belongs(q.zstats),:),'z');
F=sortrows(q.frames(belongs(q.frames),:),{'z','frame'});
nf=q.config.nframe; nz=numel(q.config.z_mm);
% The display is spatially sorted. TIFF pages are in acquisition order.
[z,scan]=sort(q.config.z_mm(:));
assert(height(P)==1 && isequal(Z.z,z) && isequal(F.z,repelem(z,nf)) && ...
 isequal(F.frame,repmat((1:nf)',nz,1)),'该图案的 Z 或帧记录不完整，无法一一对应原始页。');
Z.scan_index=scan;
F.page=(repelem(scan,nf)-1)*nf+F.frame;
F.recognized=F.ok & isfinite(F.u) & isfinite(F.v);
F.in_fit=F.recognized & F.stat_keep & repelem(Z.fit_used,nf);
F.has_motion=F.joint_available & isfinite(F.du_px) & isfinite(F.dv_px);
Z.common=any(reshape(F.common_z,nf,nz),1)';
Z.review=Z.z_flag | Z.z_score>1 | Z.common;
raw=[F.u F.v]; raw(~F.recognized,:)=NaN;
% joint_frame_qc uses zero shift where too few patterns support a frame.
shift=[F.du_px F.dv_px]; shift(~F.has_motion,:)=0;
corrected=raw-shift;
F.raw_delta=center_groups(raw,nf,nz);
F.corrected_delta=center_groups(corrected,nf,nz);
d.c=q.refine_config; d.circle_limit=q.config.mask_circle_rms_px;
if strcmp(q.config.method,'esf'), d.circle_limit=[]; end
d.mean=[Z.u Z.v];
[F,Z]=explain_frames(F,Z,corrected,d.c,nf);
Z=explain_positions(Z,d.mean,d.c,q.config);
d.eligible=Z.in_focus_window & all(isfinite(d.mean),2);
d.removed=d.eligible & ~Z.fit_used;
d.budget=floor(d.c.max_frame_reject_fraction*nf);
d.before=[Z.resid_u_before Z.resid_v_before];
d.after=[Z.resid_u_after Z.resid_v_after];
% Fitted ordinates from the original OLS residuals (no second fit).
d.line=d.mean-d.after; d.line(~Z.fit_used,:)=NaN;
origin=median(d.mean(Z.fit_used,:),1,'omitnan');
if ~any(Z.fit_used), origin=median(raw,1,'omitnan'); end
origin(~isfinite(origin))=0;
d.mean=d.mean-origin; d.line=d.line-origin; d.cloud=raw-origin;
d.F=F; d.Z=Z; d.P=P; d.nf=nf; d.nz=nz;
d.summary=sprintf('拟合 Z %d/%d    拟合所用帧 %d/%d    识别失败 %d    局部异常 %d    共同跳动 %d    跨 Z 排除 %d', ...
 nnz(Z.fit_used),nz,nnz(F.in_fit),height(F),nnz(~F.recognized),nnz(F.stat_flag),nnz(F.common_frame),nnz(d.removed));
% Compare two SINGLE-observation estimates in the same field axes at k=1.
% U_*_residual are stored at k=2, whereas u_frame_* are already standard.
d.u_frame=[P.u_frame_x_mrad P.u_frame_y_mrad];
d.u_residual=[P.U_x_residual P.U_y_residual]/2;
end

function delta=center_groups(a,nf,nz)
a=reshape(a,nf,nz,2);
delta=reshape(a-median(a,1,'omitnan'),[],2);
end

function [F,Z]=explain_frames(F,Z,corrected,c,nf)
Z.frame_limit=nan(height(Z),2);
Z.frame_verified=false(height(Z),1);
F.ratio=nan(height(F),1);
F.state=repmat("整组未用",height(F),1);
F.state(F.stat_keep)="帧保留";
F.state(F.stat_flag)="局部异常";
F.state(~F.recognized)="识别失败";
for j=1:height(Z)
 ix=(j-1)*nf+(1:nf);
 [~,flag,~,lim]=refine_frame_group(corrected(ix,:),F.recognized(ix),c);
 Z.frame_verified(j)=isequal(flag,F.stat_flag(ix));
 if ~Z.frame_verified(j)||~all(isfinite(lim)&lim>0), continue; end
 Z.frame_limit(j,:)=lim;
 ratio=abs(F.corrected_delta(ix,:))./lim;
 F.ratio(ix)=max(ratio,[],2);
 F.state(ix(ratio(:,1)>1))="U 超限";
 F.state(ix(ratio(:,2)>1))="V 超限";
 F.state(ix(all(ratio>1,2)))="U、V 超限";
end
F.state(F.common_frame)=F.state(F.common_frame)+"·共同跳动";
end

function Z=explain_positions(Z,m,c,cfg)
eligible=all(isfinite(m),2)&Z.in_focus_window;
[r,v]=refine_z_fit(Z.z,m,eligible,c,cfg.pixel_um,cfg.R);
finite=isfinite(r.score)&isfinite(Z.z_score);
verified=isequal(isnan(r.score),isnan(Z.z_score)) && isequal(Z.z_flag,r.flag) && ...
 isequal(Z.z_score>1,r.score>1) && all(abs(Z.z_score(finite)-r.score(finite))<=1e-8*max(1,r.score(finite)));
Z.pred_error=v.error; Z.pred_limit=v.limit;
if ~verified
 Z.pred_error(:)=NaN; Z.pred_limit(:)=NaN;
end
Z.state=repmat("未拟合",height(Z),1);
Z.state(~Z.in_focus_window)="窗口外";
Z.state(Z.frame_status=="too_few_frames")="帧数不足";
Z.state(Z.frame_status=="excess_frame_outliers")="异常帧过多";
Z.state(Z.z_flag & ~Z.fit_used)="跨 Z 排除";
Z.state(Z.fit_used)="参与拟合";
Z.state(Z.fit_used & Z.review)="标记保留";
Z.state(Z.fit_used & Z.common)="共同异常保留";
Z.why=strings(height(Z),1);
for j=1:height(Z)
 if Z.frame_status(j)=="excess_frame_outliers"
  s=sprintf('局部异常 %d 帧，最多允许 %d 帧，整组停用',Z.n_flagged(j),floor(c.max_frame_reject_fraction*cfg.nframe));
 elseif Z.frame_status(j)=="too_few_frames"
  s=sprintf('保留 %d 帧，至少需要 %d 帧',Z.n(j),c.min_frames);
 elseif ~Z.in_focus_window(j)
  s='位于所选焦面窗口外';
 elseif ~verified
  s='复算与历史记录不一致，沿用记录，隐藏复算阈值';
 elseif nnz(eligible)<max(5,c.min_z+1)
  s=sprintf('可用 Z 少于 %d 个，未做逐点预测检查',max(5,c.min_z+1));
 elseif ~Z.fit_used(j)
  s='单个内部位置明显超限，排除后重新拟合';
 elseif Z.z_score(j)>1
  if Z.common(j)
   s='同场多个图案同时异常，保留待查';
  elseif nnz(Z.z_score>1)>1
   s='多个 Z 同时超限，保留待查';
  elseif ~Z.z_flag(j)
   s=sprintf('最大比值未达到次大值的 %g 倍，保留待查',c.z_outlier_dominance);
  elseif ~c.z_outlier_enable
   s='未启用自动排除，保留待查';
  else
   s='有效 Z 范围的端点，保留待查';
  end
 elseif Z.common(j)
  s='本点未超限，同场其他图案共同异常';
 else
  s='两方向的预测误差均在限值内';
 end
 Z.why(j)=string(s);
end
end
