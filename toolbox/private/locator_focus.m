function focus=locator_focus(z,w)
focus=NaN; use=isfinite(w); w=w(use); t=z(use);
if numel(w)<5, return; end
[~,m]=min(w);
if m>1&&m<numel(w)&&w(m)<min(w([m-1 m+1]))&&max(w)>1.05*w(m)
 ix=m-1:m+1; b=polyfit(t(ix)-t(m),w(ix),2);
 peak=t(m)-b(2)/(2*b(1));
 if b(1)>0&&peak>=t(m-1)&&peak<=t(m+1), focus=peak; end
end
end
