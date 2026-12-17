function [r,diagnostics]=refine_z_fit(z,m,eligible,c,p,R)
% Stage Z values; no hard span gate. Detect at most one isolated interior
% sample using leave-one-out prediction normalized by prediction uncertainty.
r.used=eligible; r.flag=false(size(z)); r.score=nan(size(z)); r.before=fit_line(z,m,eligible,p,R);
if nargout>1
 diagnostics.error=nan(size(m)); diagnostics.limit=nan(size(m));
end
ix=find(eligible); n=numel(ix);
if n>=max(5,c.min_z+1)
 for j=1:n
  k=ix(j); use=eligible; use(k)=false;
  a=z(use); y=m(use,:); A=[ones(numel(a),1),a]; B=A\y;
  e=y-A*B; s=sqrt(sum(e.^2,1)/(numel(a)-2));
  h=[1 z(k)]*((A'*A)\[1;z(k)]);
  pred=abs(m(k,:)-[1 z(k)]*B);
  threshold=max(c.z_outlier_floor_px,c.z_outlier_k*s*sqrt(1+h));
  if nargout>1
   diagnostics.error(k,:)=pred; diagnostics.limit(k,:)=threshold;
  end
  r.score(k)=max(pred./threshold);
 end
 [score,order]=sort(r.score(ix),'descend'); k=ix(order(1));
 if score(1)>1 && score(1)>=c.z_outlier_dominance*max(score(2),eps)
  r.flag(k)=true;
  % Endpoints have high leverage: flag only, do not auto-delete.
  if c.z_outlier_enable && z(k)>min(z(ix)) && z(k)<max(z(ix)), r.used(k)=false; end
 end
end
r.after=fit_line(z,m,r.used,p,R);
end
function q=fit_line(z,m,keep,p,R)
q=struct('theta',[NaN NaN],'rms',[NaN NaN],'u_sensor',[NaN NaN],'U_global',[NaN NaN],'resid',nan(size(m)));
n=nnz(keep); if n<3, return; end
a=z(keep); y=m(keep,:); A=[ones(n,1),a]; if rank(A)<2, return; end
B=A\y; E=y-A*B; q.resid(keep,:)=E; q.rms=sqrt(mean(E.^2,1));
q.theta=(1000*atan(p/1000*R*B(2,:)'))';
q.u_sensor=p*sqrt(sum(E.^2,1)/(n-2)/sum((a-mean(a)).^2));
q.U_global=2*p*sqrt(sum((E*R').^2,1)/(n-2)/sum((a-mean(a)).^2));
end
