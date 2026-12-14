function c=cfg_raw_measurement()
% Raw 16-bit workflow. Change z_mm/nframe to match acquisition exactly.
c=cfg_measurement();
c.z_mm=-2.5:.5:2.5; c.nframe=30; c.min_frames=24; c.min_z=7;
c.method='outer'; c.input_mode='mask'; c.mask_polarity='bright';
c.R=diag([-1 1]); c.same_y_crop_confirmed=true;
c.denoise_median_size=1; % off by default; 3 enables 3x3 median
c.threshold_method='isodata'; % isodata | otsu | fixed
c.threshold_offset_dn=0; % additive offset to automatic threshold (native 16-bit DN)
c.threshold_fixed_dn=32768; % used only in fixed mode
c.threshold_hist_bins=256; % IsoData histogram resolution (256 preserves earlier behavior)
c.export_preprocess_preview=true; % one reference preview and focus plots per FOV
c.export_denoised_stack=false; % native uint16, all pages
c.export_recognition_stack=true; % RGB8 mask + actual center/radius + QC
c.live_preview=false; % MATLAB preview once per Z during preprocessing
c.export_annotated_stack=false;
c.run_label='Raw';
c.refine=cfg_refine_measurement();
c.center_quality=struct('min_frame_fraction',.8,'min_z',7,'min_coverage',.75, ...
 'motion_enable',true,'motion_max_px',2,'motion_agreement_px',.15,'motion_min_corr',.80, ...
 'partial_validation_limit_px',.05,'partial_validation_min_success',.90, ...
 'min_compared_fraction',.95,'min_fov_compared_fraction',.90,'validate_partial',true);
end
