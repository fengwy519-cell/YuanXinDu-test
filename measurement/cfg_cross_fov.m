function c=cfg_cross_fov()
c.method='outer';
c.R=diag([-1 1]); % U opposite stage X; Y positive along V by convention
c.same_y_crop_confirmed=true;
c.crop_y_start_px=[]; % optional original 1-based row
c.sensor_size_px=[2048 2048];
c.match_tol_mm=.20; c.match_min_margin_mm=.05;
c.min_matches_per_edge=2;
c.accept_matches=false; % operator confirmation after reviewing plot
c.min_frames=8; c.min_z=7; c.max_frame_sd_px=.10; c.max_resid_px=.25;
c.max_residual_U_mrad=1.0; % residual-only component, not full uncertainty
c.spec_mrad=5; c.target_U_mrad=1.25;
c.field_bounds_mm=[]; c.export_excel=true; c.export_plots=true;
end
