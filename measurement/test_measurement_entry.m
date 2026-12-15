function test_measurement_entry()
v={'-2 -1.5 -1 -0.5 0 0.5 1 1.5 2','10','6.5','-1 1',''};
c=scan_settings_from_text(v);
assert(isequal(c.z_mm,-2:.5:2)&&c.nframe==10&&c.min_frames==8&&isequal(c.R,diag([-1 1])));
v{1}='2.5 2 1.5 1 0.5 0 -0.5 -1 -1.5 -2 -2.5'; v{2}='30';
c=scan_settings_from_text(v); assert(isequal(c.z_mm,2.5:-.5:-2.5)&&c.min_frames==24);
cases={1,'1 2 3 4 5 6 7';1,'0 0 1 2 3 4 5';1,'-2:.5:2';2,'2.5';3,'NaN';4,'1 0'};
for i=1:size(cases,1)
 a=v; a{cases{i,1}}=cases{i,2}; rejected=false;
 try, scan_settings_from_text(a); catch, rejected=true; end
 assert(rejected);
end
test_field_fusion();
end