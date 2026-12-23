function s=calc_relative_theta(T)
% T contains valid signed global tilt components in mrad.
s=struct('x',NaN,'y',NaN,'xy',NaN,'pair',[],'pair_x',[],'pair_y',[]);
if height(T)<2, return; end
[a,i]=min(T.tx); [b,j]=max(T.tx); s.x=(b-a)/2; s.pair_x=[i j];
[a,i]=min(T.ty); [b,j]=max(T.ty); s.y=(b-a)/2; s.pair_y=[i j];
dmax=-1;
for i=1:height(T)-1
 [d,j]=max(hypot(T.tx(i+1:end)-T.tx(i),T.ty(i+1:end)-T.ty(i)));
 if d>dmax, dmax=d; s.pair=[i i+j]; end
end
s.xy=dmax/2;
end
