function [v,e,eq,names]=trajectory_fit(z,xy,pixel)
% xy in field axes (pixels), Z in mm. Descriptive fits, no re-screening.
names={'n_z','z_min_mm','z_max_mm','linear_rms_px','quadratic_rms_px', ...
 'cx_px_mm2','cy_px_mm2','tx_mrad','ty_mrad','rms_x_px','rms_y_px'};
v=nan(1,numel(names)); e=nan(size(xy)); eq=e;
use=all(isfinite(xy),2); t=z(use); n=numel(t); v(1)=n;
if n>0, v(2:3)=[min(t) max(t)]; end
if n<5, return; end
a=t-mean(t); X=[ones(n,1) a]; Y=xy(use,:);
B=X\Y; e(use,:)=Y-X*B;
X=[X a.^2]; C=X\Y; eq(use,:)=Y-X*C;
v(4:end)=[sqrt(mean(sum(e(use,:).^2,2))) sqrt(mean(sum(eq(use,:).^2,2))) ...
 C(3,:) 1000*atan(pixel/1000*B(2,:)) sqrt(mean(e(use,:).^2,1))];
end
