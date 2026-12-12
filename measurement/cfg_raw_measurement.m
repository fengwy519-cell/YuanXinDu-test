function c=cfg_raw_measurement()
% Raw 16-bit workflow. Change z_mm/nframe to match acquisition exactly.
c=cfg_measurement();
c.z_mm=-2.5:.5:2.5; c.nframe=30; c.min_frames=24; c.min_z=7;
c.method='outer'; c.input_mode='mask'; c.mask_polarity='bright';
c.R=diag([-1 1]); c.same_y_crop_confirmed=true;
c.denoise_median_size=3; % 1 disables median filtering
c.threshold_method='isodata'; % classic iterative intermeans, or otsu
c.export_preprocess_preview=true;
c.export_annotated_stack=false;
c.run_label='Raw';
c.refine=cfg_refine_measurement();
end
