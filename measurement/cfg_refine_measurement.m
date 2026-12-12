function c=cfg_refine_measurement()
c.method='outer'; % for comparison.mat
c.min_frames=[]; % default ceil(0.8*nframe)
c.min_z=7; c.focus_window_n=9; % use nearest sampled Z positions to reliable focus
c.frame_mad_k=3.5; c.frame_floor_px=.05; c.max_frame_reject_fraction=.20;
c.z_outlier_enable=true; c.z_outlier_k=3.5; c.z_outlier_floor_px=.10;
c.z_outlier_dominance=1.5; % at most one isolated interior sample
c.max_frame_sd_px=.10; c.max_resid_px=.25; c.max_residual_U_mrad=1.0;
c.export_excel=true; c.export_plots=true;
end
