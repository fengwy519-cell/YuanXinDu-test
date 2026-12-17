function [S,B]=uncertainty_budget(T,options,stable)
% T in mrad, one independently acquired full-field result per row.
% Formal use requires documented independent inputs and a coverage review.
if nargin<2, options=struct(); end
if nargin<3, stable=false; end
T=T(:); r=numel(T);
assert(r>=2&&isreal(T)&&all(isfinite(T)&T>=0),'至少需要两轮有效全场结果');
cfg=struct('report',"single",'scan',1,'correction_mrad',0,'formal',false, ...
 'components',[NaN NaN NaN NaN],'dof',[NaN NaN NaN NaN], ...
 'seam',"unresolved",'evidence',"");
for key=fieldnames(options)'
 name=key{1}; assert(isfield(cfg,name),'未知预算参数 %s',name); cfg.(name)=options.(name);
end
mode=string(cfg.report); assert(isscalar(mode)&&any(mode==["single" "mean"]));
validateattributes(cfg.scan,{'numeric'},{'integer','scalar','>=',1,'<=',r});
validateattributes(cfg.correction_mrad,{'numeric'},{'real','finite','scalar'});
validateattributes(cfg.formal,{'logical'},{'scalar'});
s=std(T,0); u=s; t=T(cfg.scan); idx=cfg.scan;
if mode=="mean", t=mean(T); u=s/sqrt(r); idx=NaN; end
tc=t+cfg.correction_mrad; assert(tc>=0,'校正后 T 不能为负');
v=cfg.components; nu=cfg.dof;
assert(isnumeric(v)&&isreal(v)&&isequal(size(v),[1 4])&&all(isnan(v)|(isfinite(v)&v>=0)));
assert(isnumeric(nu)&&isreal(nu)&&isequal(size(nu),[1 4])&&all(isnan(nu)|nu>=1));
seam=string(cfg.seam); evidence=string(cfg.evidence);
assert(isscalar(seam)&&any(seam==["unresolved" "clear" "corrected"]));
assert(isscalar(evidence)&&~ismissing(evidence));
x=[u tc*v(1) v(2:4)]'; df=[r-1 nu]';
B=table(["repeat";"scale";"threshold";"seam";"other"],x,df, ...
 'VariableNames',{'component','u_mrad','dof'});
S=table(r,mode,idx,mean(T),s,u,r-1,t,cfg.correction_mrad,tc,logical(stable),seam, ...
 'VariableNames',{'r','report','scan','mean_T_mrad','s_T_mrad','u_A_mrad','nu_A','T_mrad', ...
 'correction_mrad','T_c_mrad','seam_alert','seam_review'});
S.u_c_mrad=NaN; S.nu_eff=NaN; S.k95=NaN; S.U95_mrad=NaN;
S.complete_budget=false; S.evidence=evidence;
if r<=3
 S.status="预试验，继续独立重扫"; return
elseif ~cfg.formal
 S.status="重复性统计，尚未申请合成"; return
elseif strlength(strtrim(evidence))==0
 S.status="待记录独立性、分量依据和分布适用性"; return
elseif seam=="unresolved" || (stable&&seam~="corrected") || ...
 (seam=="corrected"&&~(v(3)>0)) || (seam=="clear"&&v(3)>0)
 S.status="接缝待复核，稳定失配须校正并量化剩余分量"; return
elseif any(~isfinite(x))||any(isnan(df))||s==0
 S.status="分量、自由度待评或未分辨出重复性"; return
end
% The component vector is already in the output domain. Do not add u_cond.
uc=norm(x); ne=1/sum((x/uc).^4 ./ df);
if isinf(ne)
 k=sqrt(2)*erfcinv(.05);
else
 z=betaincinv(.95,.5,ne/2); k=sqrt(ne*z/(1-z));
end
assert(isfinite(k)&&k>0,'包含因子计算异常，请检查自由度');
S.u_c_mrad=uc; S.nu_eff=ne; S.k95=k; S.U95_mrad=k*uc;
S.complete_budget=true; S.status="独立分量合成，近似双侧 95%";
end
