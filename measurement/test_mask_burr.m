function test_mask_burr()
% Diagnostic synthetic known-center disk with connected protrusion.
% Reports actual errors, no assumed superiority on all shapes.
c=cfg_raw_measurement(); [X,Y]=meshgrid(1:240); u=120.3; v=119.7; r=50;
B=hypot(X-u,Y-v)<=r;
for len=[0 3 6 10]
 M=B | (X>=u+r-1 & X<=u+r+len & abs(Y-v)<=1);
 [a,oa,~,~,er]=fit_mask_center(M,u,v,r,c,'outer');
 [b,ob]=fit_mask_center(M,u,v,r,c,'binary');
 fprintf('Burr %g px | outer err %.4f ok %d RMS %.4f | binary err %.4f ok %d\n',len,norm(a-[u v]),oa,er,norm(b-[u v]),ob);
end
end
