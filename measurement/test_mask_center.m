function test_mask_center()
c=cfg_measurement(); c.input_mode='mask'; [X,Y]=meshgrid(1:320,1:320);
u=159.3; v=160.6; r=500/c.pixel_um;
for scale=[.7 1 1.3]
 d=hypot(X-u,Y-v); B=d<=r*scale & d>=r*scale*.3;
 for polarity={'dark','bright'}
  c.mask_polarity=polarity{1}; if strcmp(c.mask_polarity,'dark'), I=uint8(~B)*255; else, I=uint8(B)*255; end
  assert(isequal(read_binary_mask(I,c),B));
  for method={'binary','outer'}
   [uv,ok,why,rad]=fit_mask_center(B,159,161,r,c,method{1});
   assert(ok,why); assert(norm(uv-[u v])<.15); assert(abs(rad-r*scale)<1);
  end
 end
end
disp('Mask center smoke test passed');
end
