function r=threshold_study(file,c,ids,offsets,out_override)
% Sweep on one raw FOV stack, fixed reference IDs, both center estimators.
% No automatic threshold selection; compare slopes on paired common support.
if nargin<2||isempty(c), c=cfg_raw_measurement(); end
if nargin<1||isempty(file), [f,p]=uigetfile('*.tif','Select raw FOV'); if isequal(f,0), r=[]; return; end; file=fullfile(p,f); end
d=cfg_raw_measurement(); for k=fieldnames(d)', if ~isfield(c,k{1}), c.(k{1})=d.(k{1}); end; end
[P,info]=threshold_reference(file,c);
if nargin>=3&&~isempty(ids), assert(all(ismember(ids,P.id)),'Unknown reference ID'); P=P(ismember(P.id,ids),:); end
if nargin<4||isempty(offsets), offsets=[-2000 -1000 -500 0 500 1000 2000]; end
offsets=unique([0 offsets(:)']); assert(all(isfinite(offsets)),'Invalid offsets');
% Include alternative auto method as separate diagnostic (same base offset).
V=table(); methods={c.threshold_method}; if strcmp(c.threshold_method,'isodata'), methods{2}='otsu'; elseif strcmp(c.threshold_method,'otsu'), methods{2}='isodata'; end
for j=1:numel(methods)
 for off=offsets
  V=[V;table(string(methods{j}),off,'VariableNames',{'threshold_method','delta_DN'})];
 end
end
base=find(V.threshold_method==string(c.threshold_method)&V.delta_DN==0,1); nv=height(V); np=height(P); nz=numel(c.z_mm); nf=c.nframe;
U=nan(np,nz,nf,nv,2,2); ok=false(np,nz,nf,nv,2); rad=nan(size(ok)); rms=rad; th=nan(nz,nf,nv); methods2={'outer','binary'};
for iz=1:nz
 for k=1:nf
  I=imread(file,(iz-1)*nf+k,'Info',info);
  for j=1:nv
   a=c; a.threshold_method=char(V.threshold_method(j));
   if strcmp(a.threshold_method,'fixed'), a.threshold_fixed_dn=min(65535,max(0,c.threshold_fixed_dn+V.delta_DN(j))); else, a.threshold_offset_dn=c.threshold_offset_dn+V.delta_DN(j); end
   [B,t]=binarize_raw_frame(I,a); th(iz,k,j)=t;
   for p=1:np
    for m=1:2
     [uv,good,~,rr,er]=fit_mask_center(B,P.u(p),P.v(p),P.r(p),a,methods2{m});
     U(p,iz,k,j,m,:)=reshape(uv,1,1,1,1,1,2); ok(p,iz,k,j,m)=good; rad(p,iz,k,j,m)=rr; rms(p,iz,k,j,m)=er;
    end
   end
  end
 end
 fprintf('Threshold study Z %d/%d\n',iz,nz);
end
S=table(); D=table(); z=c.z_mm(:); need=ceil(.8*nf);
for p=1:np
 for m=1:2
  b=reshape(U(p,:,:,base,m,:),nz,nf,2); ob=reshape(ok(p,:,:,base,m),nz,nf);
  for j=1:nv
   a=reshape(U(p,:,:,j,m,:),nz,nf,2); oa=reshape(ok(p,:,:,j,m),nz,nf);
   own=nan(nz,2); pairA=own; pairB=own; sd=own; nown=zeros(nz,1); ncommon=nown;
   for iz=1:nz
    av=reshape(a(iz,:,:),nf,2); bv=reshape(b(iz,:,:),nf,2);
    va=oa(iz,:)'&all(isfinite(av),2); vb=ob(iz,:)'&all(isfinite(bv),2); v=va&vb;
    nown(iz)=nnz(va); ncommon(iz)=nnz(v);
    if nown(iz)>=need, own(iz,:)=mean(av(va,:),1); sd(iz,:)=std(av(va,:),0,1); end
    if ncommon(iz)>=need, pairA(iz,:)=mean(av(v,:),1); pairB(iz,:)=mean(bv(v,:),1); end
    delta=pairA(iz,:)-pairB(iz,:);
    D=[D;table(P.id(p),string(methods2{m}),j,z(iz),nown(iz),ncommon(iz),own(iz,1),own(iz,2),delta(1),delta(2),'VariableNames',{'id','center_method','variant','z','n_valid','n_common','u','v','delta_u','delta_v'})];
   end
   [theta,rr]=fit(z,own,c); [ta,~]=fit(z,pairA,c); [tb,~]=fit(z,pairB,c); dt=ta-tb;
   dr=pairA-pairB; medrad=reshape(rad(p,:,:,j,m),[],1); er=reshape(rms(p,:,:,j,m),[],1); v=oa(:);
   S=[S;table(P.id(p),string(P.type(p)),string(methods2{m}),j,V.threshold_method(j),V.delta_DN(j),mean(oa(:)),sum(nown>=need),sum(ncommon>=need),theta(1),theta(2),rr(1),rr(2),mean(sd(:,1),'omitnan'),mean(sd(:,2),'omitnan'),median(medrad(v),'omitnan'),median(er(v),'omitnan'),max(hypot(dr(:,1),dr(:,2)),[],'omitnan'),dt(1),dt(2),hypot(dt(1),dt(2)),'VariableNames',{'id','type','center_method','variant','threshold_method','delta_DN','valid_frame_fraction','valid_z','common_z','tx','ty','rms_u','rms_v','mean_sd_u','mean_sd_v','median_radius_px','median_circle_rms_px','max_center_shift_px','delta_tx_common','delta_ty_common','delta_theta_common'})];
  end
 end
end
root=fileparts(file); if isempty(root), root=pwd; end
if nargin>=5&&~isempty(out_override)
 out=char(out_override); assert(~isfolder(out),'Study output already exists'); mkdir(out);
else
 name=c; name.method='threshold_study'; name.run_label=''; out=create_measurement_output(root,name);
end
r=struct('output',out,'source_file',file,'config',c,'reference',P,'variants',V,'baseline_variant',base,'summary',S,'zstats',D,'thresholds',th,'centers',U,'ok',ok,'radius',rad,'circle_rms',rms);
save(fullfile(out,'threshold_study.mat'),'r','-v7.3'); writetable(S,fullfile(out,'summary.csv')); writetable(D,fullfile(out,'zstats.csv')); writetable(V,fullfile(out,'variants.csv'));
if c.export_excel, xl=fullfile(out,'threshold_study.xlsx'); writetable(S,xl,'Sheet','Summary'); writetable(D,xl,'Sheet','ZStats'); writetable(V,xl,'Sheet','Variants'); write_threshold_cn_guide(xl,'study'); end
if nargin<5||isempty(out_override)
for p=1:np
 fig=figure('Visible','off','Color','w','Position',[100 100 1000 700]);
 for j=1:numel(methods)
  for m=1:2
   a=S(S.id==P.id(p)&S.center_method==string(methods2{m})&S.threshold_method==string(methods{j}),:); a=sortrows(a,'delta_DN');
   subplot(2,2,1); hold on; plot(a.delta_DN,a.valid_frame_fraction,'-o','DisplayName',[methods{j} '/' methods2{m}]);
   subplot(2,2,2); hold on; plot(a.delta_DN,a.max_center_shift_px,'-o','DisplayName',[methods{j} '/' methods2{m}]);
   subplot(2,2,3); hold on; plot(a.delta_DN,a.delta_tx_common,'-o','DisplayName',[methods{j} '/' methods2{m}]);
   subplot(2,2,4); hold on; plot(a.delta_DN,a.delta_ty_common,'-o','DisplayName',[methods{j} '/' methods2{m}]);
  end
 end
 labs={'Valid frame fraction','Max paired center shift (px)','Paired X tilt change (mrad)','Paired Y tilt change (mrad)'};
 for j=1:4, subplot(2,2,j); grid on; xlabel('Threshold offset relative to configured base (DN)'); ylabel(labs{j}); legend('Location','best'); end
 saveas(fig,fullfile(out,sprintf('Pattern_%03d.png',P.id(p)))); close(fig);
end
end
fprintf('Threshold study output: %s\n',out);
end
function [theta,rms]=fit(z,m,c)
g=all(isfinite(m),2); theta=[NaN NaN]; rms=theta;
if nnz(g)<max(3,c.refine.min_z), return; end
a=z(g); A=[ones(numel(a),1),a]; B=A\m(g,:); E=m(g,:)-A*B;
theta=(1000*atan(c.pixel_um/1000*c.R*B(2,:)'))'; rms=sqrt(mean(E.^2,1));
end
