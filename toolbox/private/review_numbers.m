function out=review_numbers(x)
% Leave unavailable estimates blank rather than reporting zero.
out=num2cell(round(x,5));
out(~isfinite(x))={'—'};
tiny=isfinite(x)&x~=0&abs(x)<1e-5;
if any(tiny(:)), out(tiny)=cellstr(compose("%.3g",x(tiny))); end
end
