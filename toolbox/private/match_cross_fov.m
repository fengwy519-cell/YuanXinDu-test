function [M,L,E]=match_cross_fov(T,G,c)
% Match only adjacent nominal overlaps, same type, mutual nearest, ambiguity gate.
M=table('Size',[0 6],'VariableTypes',repmat({'double'},1,6),'VariableNames',{'edge','obs_a','obs_b','dx_mm','dy_mm','distance_mm'});
L=table('Size',[0 4],'VariableTypes',{'double','double','double','string'},'VariableNames',{'edge','obs','fov','status'});
E=table(); G=sortrows(G,'stage_x_mm','descend');
for k=1:height(G)-1
 a=G(k,:); b=G(k+1,:); xmin=max(a.xmin,b.xmin); xmax=min(a.xmax,b.xmax);
 ymin=max(a.ymin,b.ymin); ymax=min(a.ymax,b.ymax);
 gate=c.match_tol_mm;
 ia=find(T.fov==a.fov & T.x>=xmin-gate & T.x<=xmax+gate & T.y>=ymin-gate & T.y<=ymax+gate);
 ib=find(T.fov==b.fov & T.x>=xmin-gate & T.x<=xmax+gate & T.y>=ymin-gate & T.y<=ymax+gate);
 sa=repmat("unmatched",numel(ia),1); sb=repmat("unmatched",numel(ib),1); m0=height(M);
 if xmax>xmin && ymax>ymin && ~isempty(ia) && ~isempty(ib)
  D=hypot(T.x(ia)-T.x(ib)',T.y(ia)-T.y(ib)');
  D(T.type(ia)~=T.type(ib)')=Inf;
  for i=1:numel(ia)
   [s,jj]=sort(D(i,:)); j=jj(1); if s(1)>gate, continue; end
   [t,ii]=sort(D(:,j));
   if (numel(s)>1 && s(2)-s(1)<c.match_min_margin_mm) || (numel(t)>1 && t(2)-t(1)<c.match_min_margin_mm)
    sa(i)="ambiguous"; if sb(j)~="matched", sb(j)="ambiguous"; end; continue
   end
   if ii(1)~=i, continue; end
   M(end+1,:)={k,ia(i),ib(j),T.x(ia(i))-T.x(ib(j)),T.y(ia(i))-T.y(ib(j)),s(1)};
   sa(i)="matched"; sb(j)="matched";
  end
 end
 L=[L;table(repmat(k,numel(ia)+numel(ib),1),[ia;ib],T.fov([ia;ib]),[sa;sb],'VariableNames',L.Properties.VariableNames)];
 q=M(m0+1:end,:); dx=NaN; dy=NaN;
 if ~isempty(q), dx=median(q.dx_mm); dy=median(q.dy_mm); end
 E=[E;table(k,a.fov,b.fov,max(0,xmax-xmin),max(0,ymax-ymin),numel(ia),numel(ib),height(q),dx,dy,'VariableNames',{'edge','fov_a','fov_b','overlap_x_mm','overlap_y_mm','candidates_a','candidates_b','matches','median_dx_mm','median_dy_mm'})];
end
M.match_id=(1:height(M))'; M.fov_a=T.fov(M.obs_a); M.id_a=T.id(M.obs_a); M.fov_b=T.fov(M.obs_b); M.id_b=T.id(M.obs_b); M.type=T.type(M.obs_a);
M.both_ok=false(height(M),1);
for k={'dtx','dty','n_common_z','diff_rms_x','diff_rms_y','diff_Ux_residual','diff_Uy_residual','resid_corr_x','resid_corr_y'}, M.(k{1})=nan(height(M),1); end
for k={'valid_pairs','mean_dtx','mean_dty','sd_dtx','sd_dty','max_delta'}, E.(k{1})=nan(height(E),1); end
L.id=T.id(L.obs); L.type=T.type(L.obs);
end
