# Panja et al. Nat Genet (2025), Fig. 3a | 10.1038/s41588-025-02418-5
# https://github.com/mskilab-org/lung_coo_2025/blob/c806088fdb8ecded167c8cb6a4ca21947ab5d9ad/R/fig3.R
# Rebuild Fig 3A from the original R notebook output, using a 23 x 242 relative risk matrix, four clustered sample blocks, and aligned covariate tracks.
# Notebook version of Fig. 3A. Cell values are relative risks, not expression. Blank smoking labels stay unclassified. Full track ranges avoid clipping high values. No clinical prediction.
# Rscript --vanilla Panja_Fig3a.R [input_folder] [output_folder]
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- 'Arial'
if (!font %in% systemfonts::system_fonts()$family) stop("Please install Arial for the original layout.")
stem <- 'Panja_Fig3a'
w <- 180; h <- 158; axis_pt <- 7; ink <- '#232C35'
layout_boxes <- data.frame(id=c('data','labels','legend'),x=c(3,1,2),y=c(2,1,1.5),
 w=c(w-6,w-2,w-4),h=c(h-4,h-2,h-3))
pal <- setNames(c("#D57C6A","#7876B1","#008280","#00A087","#E18727","#7876B1","#7876B1","#7876B1","#6F99AD","#374E55","#E18727","#0072B5","#008280","#BC3C29"),c("Tobacco","ID3","SBS1","SBS5","APOBEC","ID1","ID2","ID12","Purity","TMB","smoker","never","low","high"))
read_table <- function(input,file)read.csv(file.path(input,paste0(file,'.csv')),stringsAsFactors=FALSE,check.names=FALSE,na.strings='')
export_pdf <- function(p, path) {
  if (capabilities("aqua")) {
    grDevices::quartz(type = "pdf", file = path, width = w/25.4, height = h/25.4, family = font, bg = "white")
  } else {
    grDevices::cairo_pdf(filename = path, width = w/25.4, height = h/25.4, family = font, bg = "white")
  }
  on.exit(dev.off())
  print(p)
}


# Positions in mm from the upper left. Scale data before composing the layers.
page <- function() {
  g <- list()
  put <- function(ob) {g[[length(g)+1L]] <<- ob; invisible(NULL)}
  X <- function(a) unit(a/w,"npc")
  Y <- function(b) unit(1-b/h,"npc")
  seg <- function(x,y,to,b,col=ink,lwd=.55,lt=1) put(segmentsGrob(X(x),Y(y),X(to),Y(b),gp=gpar(col=col,lwd=lwd,lty=lt,lineend="butt")))
  box <- function(x,y,dx,dy,fill=NA,col=NA,lwd=.4) put(rectGrob(X(x),Y(y),X(dx),unit(dy/h,"npc"),just=c(0,1),gp=gpar(fill=fill,col=col,lwd=lwd)))
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE,italic=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.90)))
  }
  line <- function(x,y,col=ink,lwd=.55,lt=1)put(polylineGrob(X(x),Y(y),gp=gpar(col=col,lwd=lwd,lty=lt,linejoin="round")))
  poly <- function(x,y,fill,col=NA,lwd=.45)put(polygonGrob(X(x),Y(y),gp=gpar(col=col,fill=fill,lwd=lwd,linejoin="round")))
  points_mm <- function(x,y,fill,mm=1.3,shape=21,stroke='white',lw=.3)
   put(pointsGrob(X(x),Y(y),pch=shape,size=unit(mm,'mm'),gp=gpar(col=stroke,fill=fill,lwd=lw)))
  tiles <- function(left,top,sx,sy,fill,id,border=NA,lw=.05){
   nr<-nrow(fill); nc<-ncol(fill)
   v<-viewport(x=X(left),y=Y(top),width=unit(sx*nc,'mm'),height=unit(sy*nr,'mm'),just=c(0,1),name=paste0('body-',id))
   put(rectGrob(x=unit(rep((seq_len(nc)-.5)/nc,each=nr),'npc'),y=unit(rep(1-(seq_len(nr)-.5)/nr,nc),'npc'),
     width=unit(1/nc,'npc'),height=unit(1/nr,'npc'),gp=gpar(fill=as.vector(fill),col=border,lwd=lw),
     vp=v,name=paste0('cells-',id)))
  }
  axisline <- '#52616E'
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

# Recreate the default ComplexHeatmap dendrograms without a package dependency.
# Row ordering follows the first block in the combined heatmap (cluster 2).
tree_for <- function(a) reorder(as.dendrogram(hclust(dist(a),method="complete")),-rowMeans(a),agglo.FUN=mean)
rr <- function(v){
 at<-c(.3,.6,.82,.93,1,1.07,1.18,1.4,1.9)
 cols<-col2rgb(c('#24425F','#246884','#339D9A','#A9DACE','#FAF9F4','#F5CCB5','#EF906D','#D35543','#952C3D'))
 channels<-apply(cols,1,function(z)approx(at,z,v,rule=2)$y)
 rgb(channels[,1],channels[,2],channels[,3],maxColorValue=255)
}
make_plot <- function(input) {
  risks<-read_table(input,"risk");d<-read_table(input,"tracks")
  stopifnot(nrow(d)==242,ncol(risks)==24,!anyDuplicated(d$pair),!anyDuplicated(risks$pair),setequal(risks$pair,d$pair))
  mat<-t(as.matrix(risks[match(d$pair,risks$pair),-1]))
  stopifnot(all(is.finite(mat)),min(mat)>.3,max(mat)<1.9)
  colnames(mat)<-d$pair
  blockid<-d$cluster_sk_non_apobec
  rt<-tree_for(mat[,blockid==2]);rord<-order.dendrogram(rt)
  labs<-c("AT0","AT1","AT2","AT2 proliferating","Basal resting","Club (nasal)","Club (non-nasal)","Deuterosomal","Goblet (bronchial)","Goblet (nasal)","Goblet (subsegmental)","Hillock-like","Ionocyte","Multiciliated (nasal)","Multiciliated (non-nasal)","Neuroendocrine","Pre-TB secretory","SMG duct","SMG mucous","SMG serous (bronchial)","SMG serous (nasal)","Suprabasal","Tuft")
  A<-as.matrix(d[,3:12]);limits<-c(250000,12000,3000,180000,30000,5000,8000,4000,1,100)
  stopifnot(all(apply(A,2,max)<=limits),min(A)>=0,all(table(blockid)==c(92,98,30,22)))
  with(page(),{
   sx<-.525;sy<-2.66;left<-15;top<-84;by<-22.1+(0:9)*5.72
   tree<-function(node,middle,anchor,span,horizontal=FALSE){
     j<-0;maxh<-attr(node,'height')
     visit<-function(n){
       if(is.leaf(n)){j<<-j+1;return(c(middle[j],anchor))}
       a<-visit(n[[1]]);b<-visit(n[[2]])
       val<-anchor-span*attr(n,'height')/maxh
       u<-c(a[1],a[1],b[1],b[1]);v<-c(a[2],val,val,b[2])
       if(horizontal)line(v,u,'#394E59',.46)else line(u,v,'#394E59',.36)
       c(mean(c(a[1],b[1])),val)
     }
     visit(node)
   }
   group<-c(2,1,3,4)
   for(k in group){
    ids<-which(blockid==k)
    ct<-tree_for(t(mat[,ids]));ids<-ids[order.dendrogram(ct)]
    nc<-length(ids);wd<-sx*nc;xx<-left+((1:nc)-.5)*sx
    txt(left+wd/2,4.4,paste('Cluster',k),6.65)
    tree(ct,xx,19.8,12)
    for(j in 1:10){
      high<-A[ids,j]/limits[j]*4.9
      seg(left,by[j]+4.9,left+wd,by[j]+4.9,'#9EACB2',.29)
      box(xx-sx*.44,by[j]+4.9-high,sx*.88,high,pal[j])
    }
    sm<-d$Smoker[ids];stopifnot(all(is.na(sm)|sm%in%c('Smoker','Never Smoker')))
    box(xx-sx/2,79,sx,3.2,ifelse(is.na(sm),'#DCE1E4',ifelse(sm=='Smoker',pal['smoker'],pal['never'])))
    tiles(left,top,sx,sy,matrix(rr(as.vector(mat[rord,ids])),23,nc),k,'#FFFFFF32',.065)
    left<-left+wd+2.25
   }
   ylab<-top+(seq_len(23)-.5)*sy
   tree(rt,ylab,14.1,10,TRUE)
   txt(151.17,ylab,labs[rord],6.45,0)
   txt(151.17,by+2.45,c("Tobacco","ID3","SBS1","SBS5","APOBEC","ID1","ID2","ID12","Purity","TMB"),6.65,0)
   txt(151.17,80.6,'Smoking',6.65,0)
   seg(14.25,by,14.25,by+4.9,axisline,.32)
   seg(13.6,by,14.25,by,axisline,.32);seg(13.6,by+4.9,14.25,by+4.9,axisline,.32)
   txt(12.7,by+.88,c('250k','12k','3k','180k','30k','5k','8k','4k','1','100'),6.05,1)
   txt(12.7,by+4.1,'0',6.05,1)
   txt(15,151.1,'Relative risk',6.25,0)
   ramp<-seq(.3,1.9,length.out=201);fx<-function(v)31.3+28*(v-.3)
   box(fx(ramp),148.9,.38,2.65,rr(ramp))
   at<-c(.3,.6,1,1.4,1.9)
   seg(fx(at),151.55,fx(at),152.2,axisline,.34);txt(fx(at),153.9,c('0.3','0.6','1.0','1.4','1.9'),6.15)
   xx<-c(88,108.5,134)
   box(xx,149.5,3,3,c(pal['smoker'],pal['never'],'#DCE1E4'))
   txt(xx+4.15,151,c('Smoker','Never smoker','Unknown'),6.15,0)
   plot()
  })
}

if (sys.nframe() == 0L) {
  opt <- commandArgs(TRUE)
  script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])
  input <- if (length(opt)) opt[1] else dirname(normalizePath(script))
  out <- if (length(opt) > 1) opt[2] else input
  if (!dir.exists(out)) dir.create(out, recursive = TRUE)
  p <- make_plot(input)
  ragg::agg_png(file.path(out, paste0(stem, ".png")), width = w, height = h,
                units = "mm", res = 600, background = "white")
  print(p)
  invisible(dev.off())
  export_pdf(p, file.path(out, paste0(stem, ".pdf")))
}
