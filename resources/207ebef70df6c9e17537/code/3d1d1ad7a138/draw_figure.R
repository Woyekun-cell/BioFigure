library(grid)
read_case=function(path){
 getcsv=function(x,...)read.csv(file.path(path,paste0(x,'.csv')),check.names=FALSE,...)
 list(n=getcsv('nodes'),e=getcsv('edges'),m=as.matrix(getcsv('roe',row.names=1)),s=getcsv('systems'))
}
plan=function(n,e,m,s){
 key=function(x,y)paste(x,y,sep=':')
 stopifnot(!anyNA(n),!anyNA(e),!anyNA(s),is.numeric(m),all(is.finite(m)),all(m>=0),
   nrow(m)>=2,ncol(m)>=2,!anyDuplicated(colnames(m)),!anyDuplicated(rownames(m)),
   !anyDuplicated(s$tissue),setequal(colnames(m),s$tissue),setequal(rownames(m),n$module),
   !anyDuplicated(key(n$module,n$node)),!anyDuplicated(key(n$module,n$position)),
   all(e$from!=e$to),all(e$modules %in% 1:4),!anyDuplicated(key(e$module,key(pmin(e$from,e$to),pmax(e$from,e$to)))),
   all(key(e$module,e$from)%in%key(n$module,n$node)),all(key(e$module,e$to)%in%key(n$module,n$node)),
   all(table(n$module)<=10),nrow(m)<=12,ncol(m)<=34,all(nchar(n$node)<=4))
 m=m[sort(rownames(m)),sort(colnames(m)),drop=FALSE]
 a=hclust(dist(m));b=hclust(dist(t(m)));m=m[a$order,b$order,drop=FALSE]
 list(n=n,e=e,m=m,s=setNames(s$system,s$tissue)[colnames(m)],a=a,b=b)
}
cell=c('B cells'='#3274AE','CD4 T'='#E78954','CD8 T'='#108278',Endothelial='#7657A1','Innate lymphoid'='#465B78',Myeloid='#AE487C',Stromal='#E6B44C')
sys=setNames(c('#C95744','#2A8F81','#D4992E','#3D589B','#AD699B','#819AC3','#88C8AE','#8A3D52','#926845','#9F9E57'),c('Circulatory','Digestive','Endocrine','Immune','Locomotor','Nervous','Reproductive','Respiratory','Skin','Urinary'))
heat=colorRampPalette(c('#F7F9FB','#DCF1E9','#94D6C7','#43ACA6','#397D99','#514C90','#43226B'))(301)
ink='#19293D'
label=function(x,y,z,size=8,b=FALSE,col=ink,rot=0,just='centre')grid.text(z,x,y,default.units='native',just=just,rot=rot,gp=gpar(fontfamily='Arial',fontsize=size,fontface=if(b)'bold' else 'plain',col=col))
boxx=function(x,y,w,h,color)grid.rect(x,y,w,h,default.units='native',gp=gpar(fill=color,col=NA))
line=function(x,y,u,v,col='#26354A',lwd=1)grid.segments(x,y,u,v,default.units='native',gp=gpar(col=col,lwd=lwd))
dot=function(x,y,r,col)grid.circle(x,y,r,default.units='native',gp=gpar(fill=col,col=NA))
shade=function(z)c('#A6B3BF','#64798A','#354B61','#10233E')[z]
net=function(p){
 pushViewport(viewport(xscale=c(0,210),yscale=c(90,0)))
 ids=sort(rownames(p$m));k=min(6,ceiling(length(ids)/2))
 for(i in seq_along(ids)){
  id=ids[i];d=subset(p$n,module==id);d=d[order(d$position),];e=subset(p$e,module==id)
  cx=105+((i-1)%%k-(k-1)/2)*34;cy=22+37*((i-1)%/%k)
  a=pi/2-2*pi*(seq_len(nrow(d))-1)/nrow(d)
  x=setNames(cx+12.36*cos(a),d$node);y=setNames(cy-12.36*sin(a),d$node)
  label(cx,cy-17.5,id,9,TRUE)
  line(x[e$from],y[e$from],x[e$to],y[e$to],shade(e$modules),.98+.34*e$modules)
  dot(x,y,3.55,cell[d$type])
  label(x,y,d$node,col=ifelse(d$type%in%c('CD4 T','Stromal'),ink,'white'))
 }
 label(4,82,'Modules per pair',8,TRUE,just='left')
 for(k in 1:4){
  u=30+(k-1)*6
  line(u-2.2,81.5,u+2.2,81.5,shade(k),.98+.34*k)
  label(u,85.5,as.character(k))
 }
 for(i in seq_along(cell)){
  x=c(55,70,85,100,124,153,173)[i]+(i-1)*1.6
  dot(x,82,1.6,cell[i]);label(x+2.6,82,names(cell)[i],just='left')
 }
 popViewport()
}
tree=function(h,pos,base,extent,top){
 xy=list()
 for(i in seq_along(pos))xy[[as.character(-h$order[i])]]=c(pos[i],base)
 for(i in seq_along(h$height)){
  a=xy[[as.character(h$merge[i,1])]];b=xy[[as.character(h$merge[i,2])]]
  v=base-extent*h$height[i]/max(c(h$height,1e-10))
  u=c(a[1],a[1],b[1],b[1]);z=c(a[2],v,v,b[2])
  grid.lines(if(top)u else z,if(top)z else u,default.units='native',gp=gpar(col='#26354A',lwd=.86))
  xy[[as.character(i)]]=c(mean(c(a[1],b[1])),v)
 }
}
mat=function(p){
 pushViewport(viewport(xscale=c(0,210),yscale=c(92,0)))
 m=p$m;dx=148/ncol(m);dy=52/nrow(m)
 x=17+(seq_len(ncol(m))-.5)*dx;y=18+(seq_len(nrow(m))-.5)*dy
 tree(p$a,y,16,12,FALSE);tree(p$b,x,12,10,TRUE)
 boxx(x,14.8,dx,3.7,sys[p$s]);
 for(j in seq_along(x)){
  z=m[,j];boxx(x[j],y,dx,dy,heat[1+round(pmin(3,z)*100)])
  for(k in which(z>=1)){
   count=min(3,floor(z[k]));xx=x[j]+(seq_len(count)-(count+1)/2)*1.16
   cc=if(z[k]>=2)'white' else ink
   line(xx-.39,y[k],xx+.39,y[k],cc,.83);line(xx,y[k]-.46,xx,y[k]+.46,cc,.83)
  }
 }
 label(166.2,y,rownames(m),8,TRUE,just='left')
 nm=colnames(m);nm[nm=='Oral']='Oral mucosa'
 nice=c(BoneMarrow='Bone marrow',CommonBileDuct='Common bile duct',SalivaryGland='Salivary gland',SkeletalMuscle='Skeletal muscle',LymphNode='Lymph node',SmallIntestine='Small intestine')
 nm[nm%in%names(nice)]=nice[nm[nm%in%names(nice)]]
 label(x,71.5,nm,rot=45,just=c('right','centre'))
 label(180,14.8,'O/E',8,TRUE);boxx(179,seq(20,66,length.out=301),3,.18,rev(heat))
 label(181.5,seq(20,66,length.out=4),c('3+','2','1','0'),just='left');label(181.5,c(24,39,54),c('+++','++','+'),just='left')
 label(190,14.8,'System',8,TRUE,just='left')
 yy=seq(20,66,length.out=length(sys));boxx(190,yy,3,3,sys);label(192.4,yy,names(sys),just='left')
 popViewport()
}
render=function(p,out){
 stopifnot(all(p$n$type%in%names(cell)),all(p$s%in%names(sys)))
 dir.create(out,showWarnings=FALSE,recursive=TRUE)
 grab=function(f,h)grid.grabExpr(f(p),device=function(width,height)ragg::agg_capture(width=width,height=height,units='in',res=100),width=210/25.4,height=h/25.4,wrap=TRUE,wrap.grobs=TRUE)
 fig=cowplot::plot_grid(grab(net,90),grab(mat,92),ncol=1,rel_heights=c(90,92))
 ragg::agg_png(file.path(out,'figure.png'),width=210,height=182,units='mm',res=300,bg='white');print(fig);dev.off()
 pdf=file.path(out,'figure.pdf')
 if(capabilities('aqua'))quartz(type='pdf',file=pdf,width=210/25.4,height=182/25.4,family='Arial',bg='white') else cairo_pdf(pdf,width=210/25.4,height=182/25.4,family='Arial',bg='white')
 print(fig);dev.off()
 write.csv(p$m,file.path(out,'ordered.csv'))
}
if(sys.nframe()==0){args=commandArgs(TRUE);render(do.call(plan,read_case(args[1])),args[2])}
