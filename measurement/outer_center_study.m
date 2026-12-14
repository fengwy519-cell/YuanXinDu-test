function r=outer_center_study(file,c,offsets,out)
% Image-domain only; one FOV, all fixed reference patterns, Outer only.
[P,info]=threshold_reference(file,c); c.method='outer'; c.partial_circle_enable=true;
offsets=unique([0 offsets(:)']); methods={c.threshold_method};
if strcmp(c.threshold_method,'isodata'), methods{2}='otsu'; elseif strcmp(c.threshold_method,'otsu'), methods{2}='isodata'; end
V=table();
for i=1:numel(methods)
 for d=offsets, V=[V;table(string(methods{i}),d,'VariableNames',{'threshold_method','delta_DN'})]; end
end
np=height(P); nz=numel(c.z_mm); nf=c.nframe; nv=height(V);
U=nan(np,nz,nf,nv,2); O=false(np,nz,nf,nv); arc=nan(size(O)); rms=arc; th=nan(nz,nf,nv);
motion=nan(nz,nf,2); motionOK=false(nz,nf); motionAgreement=nan(nz,nf);
for iz=1:nz
 ref=imread(file,(iz-1)*nf+ceil(nf/2),'Info',info);
 for k=1:nf
  I=imread(file,(iz-1)*nf+k,'Info',info);
  if c.center_quality.motion_enable
   [d,g,ag]=estimate_same_z_motion(ref,I,c.center_quality);
  else, d=[0 0]; g=true; ag=NaN; end
  motion(iz,k,:)=reshape(d,1,1,2); motionOK(iz,k)=g; motionAgreement(iz,k)=ag;
  for j=1:nv
   a=c; a.threshold_method=char(V.threshold_method(j));
   if strcmp(a.threshold_method,'fixed'), a.threshold_fixed_dn=min(65535,max(0,c.threshold_fixed_dn+V.delta_DN(j)));
   else, a.threshold_offset_dn=c.threshold_offset_dn+V.delta_DN(j); end
   [B,t]=binarize_raw_frame(I,a); th(iz,k,j)=t;
   for p=1:np
    [uv,g,~,~,er,ar]=fit_mask_center(B,P.u(p),P.v(p),P.r(p),a,'outer');
    U(p,iz,k,j,:)=reshape(uv,1,1,1,1,2); O(p,iz,k,j)=g; rms(p,iz,k,j)=er; arc(p,iz,k,j)=ar;
   end
  end
 end
 fprintf('Outer image-domain study Z %d/%d\n',iz,nz);
end
assert(~isfolder(out),'Study output exists'); mkdir(out);
r=struct('output',out,'source_file',file,'config',c,'reference',P,'variants',V,'centers',U,'ok',O,'arc',arc,'circle_rms',rms,'thresholds',th,'motion',motion,'motion_ok',motionOK,'motion_agreement',motionAgreement,'image_size',[info(1).Height info(1).Width]);
save(fullfile(out,'outer_study.mat'),'r','-v7.3');
end
