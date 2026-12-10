function name=measurement_fov_name(f,x_mm)
% Index preserves acquisition order; signed X position makes each FOV identifiable.
name=sprintf('FOV_%02d_X%+gmm',f,x_mm);
end
