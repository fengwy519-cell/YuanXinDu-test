function [s,w,h,e]=edge_derivative(z,y,z0)
% Derivative at a fixed sensor-plane coordinate. No extrapolation.
assert(numel(z)>=4&&z0>=min(z)&&z0<=max(z),'参考面不在拟合范围内');
d=z-z0; X=[ones(size(z)) d d.^2]; assert(rank(X)==3);
K=X\eye(numel(z)); w=K(2,:)'; h=diag(X*K); e=y-X*(K*y); s=w'*y;
end
