function q=run_esf_scan(folder,cfg,options)
% Discover reference circles once at Z=0. Fit the grayscale ESF on every
% page, including the reference pages. No binary-frame QC or baseline run.
if nargin<3, options=cfg_single_fov(); end
[paths,x,cfg]=scan_files(folder,cfg);
cfg.method='esf';
cfg.esf_seed_mode='frame_outer';
cfg.acquisition_toolbox_version='1.4.0';
cfg.threshold_method='isodata';
cfg.reference_offset_dn=0;
if cfg.batch2_preset
    cfg.threshold_offset_dn=-500; cfg.esf_passes=1; % V1.2 replay
end
z=cfg.z_mm(:); nz=numel(z); nf=cfg.nframe;
options.min_frames=ceil(.8*nf);
root=create_measurement_output(folder,cfg);
reference=fullfile(root,'01_References'); mkdir(reference);
D=cell(size(paths)); F=table(); T=table(); coverage=table();
for f=1:numel(paths)
    [P,info]=detect_reference_circles(paths{f},cfg);
    D{f}=P;
    writetable(P,fullfile(reference,sprintf('FOV_%02d.csv',f)));
    W=info(1).Width; H=info(1).Height; np=height(P);
    coverage=[coverage;table(f,x(f),W,H, ...
        'VariableNames',{'fov','stage_x_mm','width_px','height_px'})]; %#ok<AGROW>
    xy=[x(f);0]+(cfg.pixel_um/1000)*cfg.R*[P.u'-(W+1)/2;P.v'-(H+1)/2];
    T=[T;table(repmat(f,np,1),P.id,string(P.type),xy(1,:)',xy(2,:)', ...
        'VariableNames',{'fov','id','type','x','y'})]; %#ok<AGROW>
    % Pattern varies fastest, then Z, then frame, as required by joint_frame_qc.
    [ip,iz,k]=ndgrid(1:np,1:nz,1:nf);
    layers=cell(nz,1);
    for j=1:nz
        fprintf('ESF  F%d/%d  Z = %g mm  %d 个参考图案\n',f,numel(paths),z(j),np);
        drawnow;
        layers{j}=esf_layer(paths{f},info,j,P,cfg);
    end
    % Input blocks are [pattern,frame,Z]. Restore [pattern,Z,frame].
    order=permute(reshape(1:numel(ip),np,nf,nz),[1 3 2]);
    data=vertcat(layers{:});
    keys=table(repmat(f,numel(ip),1),P.id(ip(:)),z(iz(:)),k(:), ...
        'VariableNames',{'fov','id','z','frame'});
    g=[keys data(order(:),:)];
    F=[F;joint_frame_qc(g,np,z,nf,options,cfg)]; %#ok<AGROW>
end
for key={'tx','ty','rms_u','rms_v','u_random_sensor_x','u_random_sensor_y','nz'}
    T.(key{1})=nan(height(T),1);
end
T.ok=false(height(T),1);
q.config=cfg; q.frames=F; q.patterns=T; q.coverage=coverage; q.detected=D;
q.output=root; q.raw_files=paths; q.single_fov_version='0.7.3';
out=measurement_run_dir(root,'02_SingleFOV','Run');
q=refine_measurement(q,options,[],out);
[group,fov,layer]=findgroups(F.fov,F.z);
count=@(flag) splitapply(@sum,double(flag),group);
stats=table(fov,layer,count(F.seed_source=="frame"),count(F.seed_source=="layer_median"), ...
    count(F.seed_source=="reference"),count(F.ok),count(~F.ok), ...
    'VariableNames',{'fov','z_mm','frame','layer_median','reference','esf_ok','esf_failed'});
stats.converged=count(F.esf_status=="converged");
stats.not_converged=count(F.esf_status=="not_converged");
stats.outside_window=count(F.esf_status=="outside_window");
stats.insufficient_rays=count(F.esf_status=="esf_failed");
stats.first_ok=count(isfinite(F.first_u)&isfinite(F.first_v));
stats.mean_passes=splitapply(@mean,F.esf_passes,group);
writetable(stats,fullfile(out,'Tables','SeedSummary.csv'));
fprintf('ESF 逐帧粗定位 %d，同层中位数 %d，零位回退 %d，ESF 失败 %d（图案帧）\n', ...
    sum(stats.frame),sum(stats.layer_median),sum(stats.reference),sum(stats.esf_failed));
end
