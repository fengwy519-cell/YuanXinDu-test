function y=quality_p90(x)
x=sort(x(isfinite(x))); if isempty(x), y=NaN; else, y=x(ceil(.9*numel(x))); end
end
