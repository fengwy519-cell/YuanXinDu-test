function c=cfg_field_fusion()
c.cross=cfg_cross_fov(); c.bias=cfg_fov_bias();
c.confirmed=false; c.plots=true;
c.max_support_shift_mrad=.50; % exploratory, not a product tolerance
c.exclude_key=[]; % Archive metadata for main/esf. All eligible pairs are used.
c.draws=5000; c.seed=519;
end
