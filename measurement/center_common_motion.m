function [motion,support,used]=center_common_motion(centers,common,need)
% centers: pattern x Z x frame x candidate x axis. Shared by all candidates.
% Keep only temporally supported tracks and remove their own Z-specific origins.
[np,nz,nf,~,~]=size(centers);
common=common & sum(common,3)>=need;
centers(repmat(~common,1,1,1,size(centers,4),2))=NaN;
delta=centers-median(centers,3,'omitnan');
delta=reshape(median(delta,4,'omitnan'),np,nz,nf,2);
support=reshape(sum(common,1),nz,nf);
% Three other references even when leaving out the target. Use one mode per Z.
used=all(support>=4,2);
motion=zeros(nz,nf,2,np);
for p=1:np
 if ~any(used), break; end
 peers=delta((1:np)~=p,used,:,:);
 motion(used,:,:,p)=reshape(median(peers,1,'omitnan'),nnz(used),nf,2);
end
end
