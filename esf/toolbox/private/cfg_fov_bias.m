function c=cfg_fov_bias()
% V0.5 candidate common-mode tilt correction; no metrological acceptance.
c.reference_fov=3; % falls back to middle available FOV if absent
c.min_pairs_per_edge=2;
c.max_shape_rel_mrad=0.5; % exploratory overlap shape mismatch threshold
c.matches_confirmed=false; % operator has verified spatial correspondence
c.export_excel=true; c.export_plots=true;
end
