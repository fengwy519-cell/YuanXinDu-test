function q=run_esf_scan(folder,cfg,options)
% Discover reference circles once at Z=0. Fit the grayscale ESF on every
% page, including the reference pages. No binary-frame QC or baseline run.
if nargin<3, options=cfg_single_fov(); end
[paths,x,cfg]=scan_files(folder,cfg);
cfg.method='esf';
cfg.threshold_method='otsu'; % Reference discovery only
cfg.threshold_offset_dn=0;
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
    indices=reshape(1:numel(ip),np,nz,nf);
    C=nan(numel(ip),3); widths=nan(numel(ip),4);
    for j=1:nz
        fprintf('ESF  F%d/%d  Z = %g mm  %d 个参考图案\n',f,numel(paths),z(j),np);
        drawnow;
        for frame=1:nf
            I=imread(paths{f},(j-1)*nf+frame,'Info',info);
            I=esf_grayscale(I,cfg);
            for i=1:np
                row=indices(i,j,frame);
                [C(row,:),widths(row,:)]=locator_frame(I,[P.u(i) P.v(i)],P.r(i));
            end
        end
    end
    g=table(repmat(f,numel(ip),1),P.id(ip(:)),z(iz(:)),k(:),C(:,1),C(:,2), ...
        all(isfinite(C),2),C(:,3),'VariableNames', ...
        {'fov','id','z','frame','u','v','ok','circle_rms_px'});
    g=[g array2table(widths,'VariableNames',{'wr','wb','wl','wt'})];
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
end
