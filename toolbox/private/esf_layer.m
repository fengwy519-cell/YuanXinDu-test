function data=esf_layer(file,info,j,P,c)
% One Z layer, pattern index fastest. Coarse positions are sampling origins
% only. Only ESF centres are returned as measurement coordinates.
np=height(P); nf=c.nframe; n=np*nf;
seeds=nan(n,2); source=repmat("frame",n,1);
centers=nan(n,3); widths=nan(n,4);
reason=strings(n,1); threshold=nan(n,1);
pages=(j-1)*nf+(1:nf);
for k=1:nf
    raw=imread(file,pages(k),'Info',info);
    [mask,dn,gray]=binarize_raw_frame(raw,c);
    for i=1:np
        row=(k-1)*np+i;
        threshold(row)=dn;
        if ~isfinite(dn)||dn<=0||dn>=65535
            reason(row)="invalid_threshold";
            continue
        end
        [uv,ok,why,~,err]=fit_mask_center(mask,P.u(i),P.v(i),P.r(i),c,'outer');
        reason(row)=string(why);
        if ~ok||~all(isfinite(uv))||~isfinite(err), continue; end
        seeds(row,:)=uv;
        [centers(row,:),widths(row,:)]=locator_frame(gray,uv,P.r(i));
    end
end
% Wait until all frames of this Z are available. Do not let estimates from
% another pattern or Z, or other fallback frames, enter the median.
missing=~all(isfinite(seeds),2);
for i=1:np
    rows=i:np:n;
    bad=rows(missing(rows));
    if isempty(bad), continue; end
    good=rows(~missing(rows));
    if isempty(good)
        seeds(bad,:)=repmat([P.u(i) P.v(i)],numel(bad),1);
        source(bad)="reference";
    else
        seeds(bad,:)=repmat(median(seeds(good,:),1),numel(bad),1);
        source(bad)="layer_median";
    end
end
% Re-read only pages requiring fallback. Avoid buffering an entire stack.
for k=find(any(reshape(missing,np,nf),1))
    gray=esf_grayscale(imread(file,pages(k),'Info',info),c);
    for i=1:np
        row=(k-1)*np+i;
        if missing(row)
            [centers(row,:),widths(row,:)]=locator_frame(gray,seeds(row,:),P.r(i));
        end
    end
end
data=table(centers(:,1),centers(:,2),all(isfinite(centers),2),centers(:,3), ...
    widths(:,1),widths(:,2),widths(:,3),widths(:,4),seeds(:,1),seeds(:,2), ...
    source,reason,threshold,'VariableNames',{'u','v','ok','circle_rms_px', ...
    'wr','wb','wl','wt','seed_u','seed_v','seed_source','coarse_reason','coarse_dn'});
end
