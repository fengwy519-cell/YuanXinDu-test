function A=locator_images(q,T,paths)
% Original reference list. Process even frames excluded by original QC.
F=q.frames; g=q.config; n=height(F);
[ok,obs]=ismember([F.fov F.id],[T.fov T.id],'rows'); assert(all(ok));
A=F(:,{'fov','id','z','frame','ok','stat_keep','u','v'});
A.obs=obs; A.reason=repmat("未处理",n,1); A.dn=nan(n,1);
C=nan(n,12); D=nan(n,13);
for f=1:numel(paths)
 info=imfinfo(paths{f}); ref=q.coverage(q.coverage.fov==f,:);
 assert(numel(info)==numel(g.z_mm)*g.nframe&&info(1).Width==ref.width_px&& ...
  info(1).Height==ref.height_px&&info(1).BitDepth==16,'F%d 原图尺寸、页数或位深错误',f);
 for j=1:numel(g.z_mm)
  z=g.z_mm(j); fprintf('F%d/%d  Z %g mm\n',f,numel(paths),z); drawnow;
  ix=find(F.fov==f&F.z==z);
  for frame=1:g.nframe
   rows=ix(F.frame(ix)==frame);
   [B,dn,I]=binarize_raw_frame(imread(paths{f},(j-1)*g.nframe+frame,'Info',info),g);
   for i=rows'
    k=obs(i); seed=[T.u_ref(k) T.v_ref(k)]; r=T.radius_px(k);
    if F.ok(i)
     [uv,found,~,~,rms]=fit_mask_center(B,seed(1),seed(2),r,g,'outer');
     assert(found&&norm(uv-[F.u(i) F.v(i)])<1e-4&&abs(rms-F.circle_rms_px(i))<1e-4, ...
      'F%d ID%d Z%g 帧%d 与记录不符',f,T.id(k),z,frame);
     seed=uv;
    else
     a=ix(obs(ix)==k&F.ok(ix));
     if ~isempty(a), seed=median([F.u(a) F.v(a)],1); end
    end
    [c,d,why]=locator_frame(I,seed,r,dn);
    C(i,:)=reshape(c',1,[]); D(i,:)=d; A.reason(i)=why; A.dn(i)=dn;
   end
  end
 end
end
names={'strict_u','strict_v','strict_rms','half_u','half_v','half_rms', ...
 'gradient_u','gradient_v','gradient_rms','esf_u','esf_v','esf_rms', ...
 'contrast','half','width','global_joint','opposite','right','bottom','left','top', ...
 'wr','wb','wl','wt'};
A=[A array2table([C D],'VariableNames',names)];
end
