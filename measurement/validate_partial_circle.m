function [T,S,pass]=validate_partial_circle(R,c)
% Replay real complete circles, freeze whole-frame threshold before crop.
% Automatically sample one complete pattern per type/FOV/Z at middle frame.
% Compare crop result with original full circle (not independent truth).
T=table(); angles=[245 270 300]; dirs={'left','right','top','bottom'};
a=c; a.partial_circle_enable=true;
for s=1:numel(R)
 r=R{s}; P=r.reference; info=imfinfo(r.source_file); nf=r.config.nframe;
 for iz=1:numel(r.config.z_mm)
  I=imread(r.source_file,(iz-1)*nf+ceil(nf/2),'Info',info); B=binarize_raw_frame(I,a);
  types=unique(P.type);
  for tt=1:numel(types)
   ids=find(P.type==types(tt)); chosen=false;
   for p=ids'
    [uv,ok,~,rad,~,arc]=fit_mask_center(B,P.u(p),P.v(p),P.r(p),a,'outer');
    if ok&&arc==360, chosen=true; break; end
   end
   if ~chosen, continue; end
   for ang=angles
    % Crop line offset from center; actual coverage rounded by pixel grid.
    d=rad*cosd((360-ang)/2);
    for k=1:4
     H=size(B,1); W=size(B,2); x=1:W; y=1:H;
     switch k
      case 1, x=max(1,ceil(uv(1)-d+.5)):W;
      case 2, x=1:min(W,floor(uv(1)+d-.5));
      case 3, y=max(1,ceil(uv(2)-d+.5)):H;
      case 4, y=1:min(H,floor(uv(2)+d-.5));
     end
     shift=[x(1)-1 y(1)-1]; [q,g,why,~,~,ar]=fit_mask_center(B(y,x),P.u(p)-shift(1),P.v(p)-shift(2),P.r(p),a,'outer');
     good=g&&strcmp(why,'partial_ok')&&ar>240; er=NaN; if good, er=norm(q+shift-uv); end
     T=[T;table(s,P.id(p),string(P.type(p)),r.config.z_mm(iz),ang,string(dirs{k}),ar,good,er,string(why), ...
      'VariableNames',{'fov','id','type','z','nominal_arc_deg','cut_side','actual_arc_deg','ok','error_px','reason'})];
    end
   end
  end
 end
end
S=table(); pass=false; if isempty(T), return; end
% Gate each nominal angle, all directions pooled; minimum 20 samples per angle.
for ang=angles
 t=T(T.nominal_arc_deg==ang,:); n=height(t); rate=mean(t.ok); p90=quality_p90(t.error_px(t.ok));
 g=n>=20&&rate>=c.center_quality.partial_validation_min_success&&p90<=c.center_quality.partial_validation_limit_px;
 S=[S;table(ang,n,rate,p90,g,'VariableNames',{'nominal_arc_deg','n','success_fraction','error90_px','pass'})];
end
pass=all(S.pass);
end
