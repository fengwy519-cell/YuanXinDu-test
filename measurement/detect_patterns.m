function P=detect_patterns(I,c)
% Dark connected components on reference image. Filled holes preserve outer geometry.
if isfield(c,'input_mode') && strcmp(c.input_mode,'mask')
 BW=I>=0.5; % reference is foreground vote fraction, not intensity
else
 J=mat2gray(I); BW=~imbinarize(J,'adaptive','ForegroundPolarity','dark','Sensitivity',0.5);
end
% MATLAB imbinarize returns bright pixels; dark objects are complement.
BW=imfill(BW,'holes');
BW=imclearborder(BW,8); % reject patterns connected to the sensor boundary
S=regionprops(BW,'Area','Centroid','Perimeter','BoundingBox');
P=table('Size',[0 5],'VariableTypes',{'double','double','double','string','double'}, ...
 'VariableNames',{'u','v','r','type','margin'});
blur=max(abs(c.z_mm))*1000*tan(asin(c.NA))/c.pixel_um;
margin=ceil(blur+c.max_shift_px+3);
for k=1:numel(S)
 r=sqrt(S(k).Area/pi); [err,t]=min(abs(r-c.radius_um/c.pixel_um)./(c.radius_um/c.pixel_um));
 if err>c.radius_tol || 4*pi*S(k).Area/max(eps,S(k).Perimeter^2)<c.min_circularity, continue; end
 u=S(k).Centroid(1); v=S(k).Centroid(2);
 % Detection only requires a complete outer circle, not a full measurement ROI.
 % Bounding-box aspect ratio and filled area reject obvious partial/occluded disks.
 bb=S(k).BoundingBox;
 if min(bb(3:4))/max(bb(3:4))<0.90 || S(k).Area/(pi*prod(bb(3:4))/4)<0.90, continue; end
 if u-r<0.5 || v-r<0.5 || u+r>size(I,2)+0.5 || v+r>size(I,1)+0.5, continue; end
 P(end+1,:)={u,v,r,string(c.types{t}),margin};
end
P=sortrows(P,{'v','u'});
end
