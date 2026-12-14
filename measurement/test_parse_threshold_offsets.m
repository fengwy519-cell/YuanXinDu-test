function test_parse_threshold_offsets()
expected=-2000:500:2000;
assert(isequal(parse_threshold_offsets('-2000:500:2000'),expected));
assert(isequal(parse_threshold_offsets('[ -1000, -500, 0, 500, 1000 ]'),-1000:500:1000));
assert(isequal(parse_threshold_offsets('1000:-500:-1000'),-1000:500:1000));
assert(isequal(parse_threshold_offsets('0 2 5'),[0 2 5]));
assert(isequal(parse_threshold_offsets('0'),0));
bad={'','-2000:0:2000','2000:500:-2000','[1 2','1+2','0:1:2000','foo','0 1.5 2'};
for i=1:numel(bad)
 failed=false;
 try, parse_threshold_offsets(bad{i}); catch, failed=true; end
 assert(failed,'Invalid input accepted: %s',bad{i});
end
disp('Threshold offset parser tests passed');
end
