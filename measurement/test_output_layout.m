function test_output_layout()
% No image processing required: exercise naming, collision handling and FOV labels.
root=tempname; mkdir(root); guard=onCleanup(@()rmdir(root,'s'));
c=cfg_measurement(); c.x_mm=4.5; c.method='compare'; c.run_label='sample01';
a=create_measurement_output(root,c); b=create_measurement_output(root,c);
assert(isfolder(a)&&isfolder(b)&&~strcmp(a,b));
assert(contains(a,fullfile(root,'Results')) && contains(a,'compare_X+4.5mm_sample01'));
assert(strcmp(measurement_fov_name(2,-5.5),'FOV_02_X-5.5mm'));
c.output_root=fullfile(root,'Custom'); c.x_mm=[4.5 -5.5]; c.method='centroid'; c.centroid_margin_px=15;
d=create_measurement_output(root,c);
assert(contains(d,c.output_root) && contains(d,'gray_15px_2FOV'));
disp('Output layout smoke test passed');
end
