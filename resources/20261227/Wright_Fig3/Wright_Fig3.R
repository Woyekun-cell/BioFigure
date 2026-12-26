# Wright et al. Nat Ecol Evol (2024), Fig. 3a-c | 10.1038/s41559-024-02329-4
# https://github.com/charlottewright/Chromosome_evolution_Lepidoptera_MS/blob/9e2742ba8270aa88e9ce14b08e2c4fd7c1c56cc2/3_interchromosomal_rearrangements/fusion_frequency/Fig3.R
# Aligned distributions of chromosome lengths, pairwise fusion frequency and two types of fusion counts per Merian element, Fig. 3a to c.
# Only 30 elements have length observations. Leave M17+M20 length blank. The symmetric count matrix contains mirrored entries. Do not count them twice.
# Rscript --vanilla Wright_Fig3.R [input_folder] [output_folder]
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- 'Arial'
if (!font %in% systemfonts::system_fonts()$family) stop("Please install Arial for the original layout.")
stem <- 'Wright_Fig3'
w <- 180; h <- 108; axis_pt <- 7; ink <- '#232C35'
layout_boxes <- data.frame(id=c('data','labels','legend'),x=c(3,1,2),y=c(2,1,1.5),
 w=c(w-6,w-2,w-4),h=c(h-4,h-2,h-3))
pal <- setNames(c("#BC3C29","#E64B35","#F39B7F","#E18727","#DF8F44","#A6761D","#E6AB02","#F1C75B","#66A61E","#42B540","#20854E","#008B45","#1B9E77","#00A087","#79AF97","#91D1C2","#008280","#0099B4","#4DBBD5","#00A1D5","#0072B5","#00468B","#3C5488","#3B4992","#5F559B","#7876B1","#925E9F","#631879","#A20056","#E7298A","#B24745","#DC0000","#F7D7C7","#BC3C29","#72A8C1","#E18727"),c("MZ","M1","M2","M3","M4","M5","M6","M7","M8","M9","M10","M11","M12","M13","M14","M15","M16","M17","M18","M19","M20","M21","M22","M23","M24","M25","M26","M27","M28","M29","M30","M31","single","multiple","autosomes","sex"))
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

make_plot <- function(input) {
  d<-read_table(input,'lengths'); a<-read_table(input,'pairs');meta<-read_table(input,'elements')
  els<-meta$element; ord<-rev(els); fr<-matrix(NA_real_,31,31,dimnames=list(els,els))
  fr[cbind(a$row,a$column)]<-a$count
  stopifnot(length(els)==31, !anyNA(fr), all(fr==t(fr)),sum(fr)==304,all(diag(fr)==0),
   all(rowSums(fr)==meta$autosome+meta$z_linked),all(table(factor(d$element,levels=els))==meta$n),
   all(fr[els!='MZ','MZ']==meta$z_linked[els!='MZ']))
  with(page(),{
   sy<-2.49;top<-12.5;bot<-top+31*sy;yy<-top+(seq_along(ord)-.5)*sy
   x0<-55.7;bx<-136.9;eb<-176
   ramp<-c('#FCFCFA','#F7D7C7','#F0A184','#E56949','#BC3C29')
   tiles(x0,top,sy,sy,matrix(ramp[fr[ord,els]+1],31,31),1,'#E5E8E8',.16)
   txt(x0+(1:31-.5)*sy,bot+1.35,els,6.1,1,angle=90)
   txt(x0+15.5*sy,104,'Merian element',7.2)
   txt(4.1,7,'Merian element',6.25,0);txt(22,7,'n',6.25,1,italic=TRUE)
   txt(4.1,yy,ord,6.15,0)
   ids<-rev(meta$n)>0
   txt(22,yy[ids],rev(meta$n)[ids],6.1,1,col=axisline)
   xlen<-function(v)25+v*4.17
   for(j in which(ids)){
    z<-d$percent[d$element==ord[j]]
    q<-quantile(z,c(.25,.50,.75),names=FALSE);iq<-diff(q[c(1,3)])
    q<-c(min(z[z>=q[1]-1.5*iq]),q,max(z[z<=q[3]+1.5*iq]))
    pos<-xlen(q);y<-yy[j];col<-pal[ord[j]]
    seg(pos[1],y,pos[5],y,col,.7)
    seg(pos[c(1,5)],y-.38,pos[c(1,5)],y+.38,col,.53)
    box(pos[2],y-.75,pos[4]-pos[2],1.5,'white',col,.78)
    seg(pos[3],y-.78,pos[3],y+.78,col,1)
   }
   at<-c(0,2,4,6)
   seg(xlen(0),bot,xlen(6.7),bot,axisline)
   seg(xlen(0),top,xlen(0),bot,axisline)
   seg(xlen(at),bot,xlen(at),bot+1.1,axisline)
   txt(xlen(at),bot+3.5,at,6.5)
   txt(35,99.4,'Proportional chromosome length (%)',6.8)
   unitx<-(eb-bx)/30
   z<-rev(meta$z_linked)*unitx;a1<-rev(meta$autosome)*unitx
   box(bx,yy-.94,z,1.88,pal['sex']);box(bx+z,yy-.94,a1,1.88,pal['autosomes'])
   at<-c(0,10,20,30);seg(bx,top,bx,bot,axisline);seg(bx,bot,eb,bot,axisline)
   seg(bx+at*unitx,bot,bx+at*unitx,bot+1.1,axisline)
   txt(bx+at*unitx,bot+3.5,at,6.5);txt(156.45,99.4,'Fusion events',7)
   txt(60.8,7,'Pairwise fusions',6.25,0)
   xx<-83.2+0:4*9.0;box(xx,5.5,3,3,ramp,'#CFD4D5',.28)
   txt(xx+4.1,7,0:4,6.15,0)
   box(136.9,c(2.95,7.05),3,3,pal[c('autosomes','sex')])
   txt(141.2,c(4.45,8.55),c('Autosome-autosome','Z-autosome'),6.15,0)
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
