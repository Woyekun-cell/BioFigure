# Xie et al. Nature (2025), Fig. 5b | 10.1038/s41586-025-08844-z
# https://github.com/MariaOsmala/TFBS/blob/2c59fc09b2271d200b02be3b7291ac8c4429de06/RProjects/TFBS/code/draw_motif_logos_final.R
# Radial network adaptation of the composite DNA sequence logos for directly matched TF pairs in Fig. 5b. Inner nodes encode shared TF names, omitting the cell network.
# Partial layout adaptation only. Nineteen matched composite pairs. Inner connections encode shared TF identifiers only, without cell associations, enrichment tests or inferred activity.
# Rscript --vanilla Xie_Fig5b.R [input_folder] [output_folder]
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- 'Arial'
if (!font %in% systemfonts::system_fonts()$family) stop("Please install Arial for the original layout.")
stem <- 'Xie_Fig5b'
w <- 180; h <- 170; axis_pt <- 7; ink <- '#232C35'
layout_boxes <- data.frame(id=c('data','labels','legend'),x=c(3,1,2),y=c(2,1,1.5),
 w=c(w-6,w-2,w-4),h=c(h-4,h-2,h-3))
pal <- setNames(c("#00A087","#0072B5","#E18727","#E64B35","#008280","#A20056","#7876B1","#3C5488","#E18727","#0099B4","#BC3C29","#91D1C2","#20854E"),c("A","C","G","T","teal","carmine","violet","blue","orange","sea","berry","lilac","green"))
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

make_plot <- function(input){
 m<-read_table(input,'motifs'); a<-read_table(input,'counts')
 stopifnot(nrow(m)==19L,setequal(m$pair,a$pair),!anyDuplicated(m$pair),
           !anyDuplicated(a[c("pair","position")]),all(as.matrix(a[3:6])>=0))
 with(page(),{
  cx<-90;cy<-85
  # Each polar slot is an observed pair. Put pairs with common factors close together.
  pairs<-m$pair[c(1,2,3,9,7,5,4,6,8,10,11,12,19,18,14,13,17,16,15)]
  spl<-strsplit(pairs,'-',fixed=TRUE)
  shared<-names(which(table(unlist(spl))>1))
  centers<-rbind(HOXB2=c(-6,-24),CEBPD=c(11,-15),FOSB=c(19,-2),MAFF=c(22,11),
     SOX11=c(-1,23),FLI1=c(-17,16),HOXC10=c(-11,2),PBX1=c(-25,-2),PAX1=c(-19,-14))
  stopifnot(setequal(shared,rownames(centers)))
  cc<-setNames(pal[c('violet','carmine','orange','green','carmine','teal','berry','sea','blue')],rownames(centers))
  fade<-function(col,f)rgb(t((col2rgb(col)*f+255*(1-f))/255))
  # Compact outline alphabet on a unit square. The A has a counter.
  glyph<-function(b) {
   if(b=='A')return(list(c(0,.354,.646,1,.735,.673,.327,.265,0,NA,.397,.603,.5),
      c(0,1,1,0,0,.212,.212,0,0,NA,.394,.394,.776)))
   if(b=='T')return(list(c(0,1,1,.64,.64,.36,.36,0),c(1,1,.79,.79,0,0,.79,.79)))
   t<-seq(if(b=='C').225 else .18,if(b=='C')1.775 else 2, length.out=55)*pi
   u<-c(.5+.5*cos(t),.5+.233*cos(rev(t)));v<-c(.5+.5*sin(t),.5+.301*sin(rev(t)))
   if(b=='G'){u<-append(u,c(1,.49,.49,.738),length(t));v<-append(v,c(.552,.552,.38,.38),length(t))}
   list(u,v)
  }
  bases<-c('A','C','G','T');shapes<-setNames(lapply(bases,glyph),bases)
  angle<-pi/2-(seq_along(pairs)-1)*2*pi/length(pairs)
  for(j in seq_along(pairs)){
   th<-angle[j];ex<-cx+cos(th)*34.5;ey<-cy-sin(th)*34.5
   for(id in intersect(spl[[j]],shared)){
     sx<-cx+centers[id,1];sy<-cy+centers[id,2]
     tx<-cx+cos(th)*26;ty<-cy-sin(th)*26
     q<-seq(0,1,length.out=64)
     line((1-q)^2*sx+2*q*(1-q)*tx+q^2*ex,
       (1-q)^2*sy+2*q*(1-q)*ty+q^2*ey,fade(cc[id],.57),1.05)
   }
  }
  for(id in rownames(centers)){
   x<-cx+centers[id,1];y<-cy+centers[id,2]
   points_mm(x,y,cc[id],6.0,21,'white',1.4)
   dx<-c(HOXB2=1,CEBPD=0,FOSB=-.5,MAFF=-2,SOX11=0,FLI1=4,HOXC10=1,PBX1=3,PAX1=6.3)
   dy<-c(HOXB2=4.7,CEBPD=4.7,FOSB=4.7,MAFF=4.7,SOX11=-4.7,FLI1=-4.2,HOXC10=4.5,PBX1=-4.5,PAX1=4.6)
   txt(x+dx[id],y+dy[id],id,7.5,bold=TRUE)
  }
  for(j in seq_along(pairs)){
    v<-a[a$pair==pairs[j],];v<-v[order(v$position),]
    stopifnot(all(v$position==seq_len(nrow(v))))
    th<-angle[j];fl<-if(cos(th)< -1e-5)-1 else 1
    # A reversed baseline on the left preserves the order of bases when reading.
    rot<-th*180/pi+ifelse(fl<0,180,0)
    px<-function(r,t=0)cx+r*cos(th)-t*sin(th)
    py<-function(r,t=0)cy-r*sin(th)-t*cos(th)
    hub<-intersect(spl[[j]],shared)
    col<-if(length(hub))cc[hub[1]]else '#687F88'
    ra<-c(34,54.45,54.45,34);va<-c(-2.15,-2.6,2.6,2.15)
    poly(px(ra,va),py(ra,va),fade(col,.11),fade(col,.45),.48)
    if(length(hub))for(jj in seq_along(hub)){
      vv<- -2.15+4.3*c(jj-1,jj)/length(hub)
      seg(px(34,vv[1]),py(34,vv[1]),px(34,vv[2]),py(34,vv[2]),cc[hub[jj]],1.55)
    }
    txt(px(44.2),py(44.2),pairs[j],7.15,.5,ink,rot,bold=TRUE)
    # Author toPWM(..., type="prob", pseudocounts=0.01, bg=0.25).
    M<-as.matrix(v[bases]);prob<-(M+.0025)/(rowSums(M)+.01)
    stopifnot(max(abs(rowSums(prob)-1))<1e-10)
    step<-24.9/nrow(v)
    for(k in seq_len(nrow(v))){
      bot<-0
      for(b in bases[order(prob[k,])]){
        ht<-prob[k,b];xy<-shapes[[b]]
        if(ht>0){
          rr<-68.95+fl*((k-.5-.5*nrow(v))+.94*(xy[[1]]-.5))*step
          tt<-fl*9.1*(bot+ht*(.018+.965*xy[[2]])-.5)
          valid<-!is.na(rr)
          put(pathGrob(X(px(rr,tt)[valid]),Y(py(rr,tt)[valid]),id=cumsum(!valid)[valid]+1,
               rule='evenodd',gp=gpar(fill=pal[b],col=NA)))
        }
        bot<-bot+ht
      }
    }
  }
  txt(5,151.6,'Base probability',7.4,0,bold=TRUE)
  for(j in 1:4)txt(6.4+5.3*(j-1),157.5,bases[j],10,.5,pal[j],bold=TRUE)
  seg(155,10,161,10,'#8CA1AE',.92);points_mm(155,10,ink,3.7)
  txt(163,10,'Shared TF',7.3,0)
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
