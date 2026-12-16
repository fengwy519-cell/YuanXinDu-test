function d=pattern_quality_data(q,fov,id)
% Read-only view of the saved single-FOV decisions. Never run QC again.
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
F.state=repmat("未保留",height(F),1);
F.state(F.stat_keep)="保留";
F.state(F.stat_flag)="局部异常";
F.state(~F.recognized)="识别失败";
F.state(F.common_frame)=F.state(F.common_frame)+"·共同跳动";
Z.common=any(reshape(F.common_z,nf,nz),1)';
Z.review=Z.z_flag | Z.z_score>1 | Z.common;
Z.state=repmat("未拟合",nz,1);
Z.state(~Z.in_focus_window)="窗口外";
Z.state(Z.frame_status=="too_few_frames")="帧数不足";
Z.state(Z.frame_status=="excess_frame_outliers")="异常帧过多";
Z.state(Z.z_flag & ~Z.fit_used)="跨 Z 排除";
Z.state(Z.fit_used)="参与拟合";
Z.state(Z.fit_used & Z.review)="标记保留";
Z.state(Z.fit_used & Z.common)="共同异常保留";
% Retain each coordinate separately. A failed fit can still have finite
% trial coordinates; these must never look like measured points.
raw=[F.u F.v]; raw(~F.recognized,:)=NaN;
corrected=raw-[F.du_px F.dv_px];
corrected(~F.has_motion,:)=NaN;
F.raw_delta=center_groups(raw,nf,nz);
F.corrected_delta=center_groups(corrected,nf,nz);
d.mean=[Z.u Z.v];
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
 nnz(Z.fit_used),nz,nnz(F.in_fit),height(F),nnz(~F.recognized),nnz(F.stat_flag),nnz(F.common_frame),nnz(Z.z_flag&~Z.fit_used));
% Compare two SINGLE-observation estimates in the same field axes at k=1.
% U_*_residual are stored at k=2, whereas u_frame_* are already standard.
d.u_frame=[P.u_frame_x_mrad P.u_frame_y_mrad];
d.u_residual=[P.U_x_residual P.U_y_residual]/2;
end

function delta=center_groups(a,nf,nz)
a=reshape(a,nf,nz,2);
delta=reshape(a-median(a,1,'omitnan'),[],2);
end
