function A=locator_images(q,T,paths)
% Original reference list. Process even frames excluded by original QC.
F=q.frames; g=q.config; n=height(F);
[ok,obs]=ismember([F.fov F.id],[T.fov T.id],'rows'); assert(all(ok));
A=F(:,{'fov','id','z','frame','ok','stat_keep','u','v'});
A.obs=obs; C=nan(n,3); D=nan(n,4);
for f=1:numel(paths)
 info=imfinfo(paths{f}); ref=q.coverage(q.coverage.fov==f,:);
 assert(numel(info)==numel(g.z_mm)*g.nframe&&info(1).Width==ref.width_px&& ...
  info(1).Height==ref.height_px&&info(1).BitDepth==16,'F%d 原图尺寸、页数或位深错误',f);
 for j=1:numel(g.z_mm)
  z=g.z_mm(j); fprintf('F%d/%d  Z %g mm\n',f,numel(paths),z); drawnow;
  ix=find(F.fov==f&F.z==z);
  for frame=1:g.nframe
   rows=ix(F.frame(ix)==frame);
   [B,~,I]=binarize_raw_frame(imread(paths{f},(j-1)*g.nframe+frame,'Info',info),g);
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
    [C(i,:),D(i,:)]=locator_frame(I,seed,r);
   end
  end
 end
end
names={'esf_u','esf_v','esf_rms','wr','wb','wl','wt'};
A=[A array2table([C D],'VariableNames',names)];
end
