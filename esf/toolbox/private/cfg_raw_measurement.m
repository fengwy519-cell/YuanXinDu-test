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
c.method='esf';
c.R=diag([-1 1]); c.same_y_crop_confirmed=true;
c.denoise_median_size=1; % off by default; 3 enables 3x3 median
c.batch2_preset=false;
c.esf_passes=10; c.esf_tol_px=.001;
c.threshold_method='isodata'; % automatic reference and frame detection
c.reference_offset_dn=0;
c.threshold_offset_dn=0; % additive offset to automatic threshold (native 16-bit DN)
c.threshold_fixed_dn=32768; % used only in fixed mode
c.threshold_hist_bins=256; % IsoData histogram resolution (256 preserves earlier behavior)
c.run_label=''; c.export_excel=true;
end
