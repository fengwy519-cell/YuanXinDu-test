function c=cfg_single_fov()
c=cfg_refine_measurement();
c.min_patterns=3;
c.common_fraction=0.6;
c.export_plots=false; % detailed per-pattern plots
c.export_excel=false;
c.summary_plot=true;
end