function c=cfg_raw_measurement()
% Raw 16-bit workflow. Change z_mm/nframe to match acquisition exactly.
c.x_mm=[]; % Read from X_%g.tif in descending order.
c.pixel_um=6.5; c.NA=0.033;
c.radius_um=[500 250]; c.types={'A1','A2'};
c.radius_tol=.20; c.min_circularity=.85;
c.mask_radius_ratio=[.55 1.45]; c.mask_circle_rms_px=1; c.mask_min_circularity=.75;
c.max_shift_px=8;
c.crop_y_start_px=[]; c.field_bounds_mm=[]; c.output_root='';
c.z_mm=-2.5:.5:2.5; c.nframe=20; c.min_frames=16; c.min_z=7;
c.method='outer'; c.input_mode='mask'; c.mask_polarity='bright';
c.R=diag([-1 1]); c.same_y_crop_confirmed=true;
c.denoise_median_size=1; % off by default; 3 enables 3x3 median
c.threshold_method='isodata'; % isodata | otsu | fixed
c.threshold_offset_dn=0; % additive offset to automatic threshold (native 16-bit DN)
c.threshold_fixed_dn=32768; % used only in fixed mode
c.threshold_hist_bins=256; % IsoData histogram resolution (256 preserves earlier behavior)
c.run_label=''; c.export_excel=true;
c.center_quality=struct('min_frame_fraction',.8,'min_z',7,'min_coverage',.75, ...
 'min_compared_fraction',.95,'min_fov_compared_fraction',.90);
end
