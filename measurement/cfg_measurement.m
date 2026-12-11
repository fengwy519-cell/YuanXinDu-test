function c=cfg_measurement()
c.x_mm=[24.5 14.5 4.5 -5.5 -15.5 -24.5];
c.z_mm=-2:0.5:2; c.nframe=10; c.pixel_um=6.5; c.NA=0.033;
c.R=eye(2); % sensor u,v to stage X,Y; verify orientation before use
c.orientation_confirmed=false;
c.method='centroid'; % centroid | binary | outer | edge | compare
c.compare_methods={'centroid','binary','outer','edge'};
c.compare_margins_px=[12 15 18 22]; % fixed apertures; diagnostics, not automatic selection
c.centroid_margin_px=[]; % empty: original automatically computed margin
c.binary_fraction=0.5;
c.input_mode='gray'; % gray | mask (already binarized TIFF)
c.mask_polarity='dark'; % actual pixel values: dark or bright foreground
c.mask_radius_ratio=[0.55 1.45]; % per-frame radius relative to focus reference
c.mask_circle_rms_px=1.0; % pixelated contour residual, initial QC
c.mask_min_circularity=0.75;
c.outer_radial_step_px=0.25; c.outer_angles=180;
c.outer_min_arc_fraction=0.75; c.outer_max_rms_px=0.5;
c.radius_um=[500 250]; c.types={'A1','A2'};
c.radius_tol=0.20; c.min_circularity=0.85;
c.min_frames=8; c.min_z=9; c.max_shift_px=8;
c.min_contrast=0.02; c.max_resid_px=0.10;
c.output_root=''; % empty: Results under the selected data folder
c.run_label=''; % optional sample/experiment identifier
c.export_csv=true; c.export_excel=true; c.export_overlay=true;
c.export_annotated_stack=false; % large RGB TIFF, opt in
c.export_fit_plots=true;
c.export_centroid_trajectory=true;
c.review=false; c.spec_mrad=0.20;
c.field_bounds_mm=[]; % [xmin xmax ymin ymax], required for coverage claim
end
