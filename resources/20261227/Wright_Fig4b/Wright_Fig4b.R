# Wright et al. Nat Ecol Evol (2024), Fig. 4b | 10.1038/s41559-024-02329-4
# https://github.com/charlottewright/Chromosome_evolution_Lepidoptera_MS/blob/9e2742ba8270aa88e9ce14b08e2c4fd7c1c56cc2/4_highly_rearranged_genomes/merian_paints/Fig4.R
# Five butterfly chromosome paints, with a branch diagram, ancestral elements and rearrangement classes, as in panel 4b.
# Branches show topology, not divergence time. The majority element is gray within each chromosome. Within status, sort by accession. The other panel and unplaced loci are excluded.
# Rscript --vanilla Wright_Fig4b.R [input_folder] [output_folder]
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- 'Arial'
if (!font %in% systemfonts::system_fonts()$family) stop("Please install Arial for the original layout.")
stem <- 'Wright_Fig4b'
w <- 180; h <- 144; axis_pt <- 7; ink <- '#232C35'
layout_boxes <- data.frame(id=c('data','labels','legend'),x=c(3,1,2),y=c(2,1,1.5),
 w=c(w-6,w-2,w-4),h=c(h-4,h-2,h-3))
pal <- setNames(c("#BC3C29","#E64B35","#F39B7F","#E18727","#DF8F44","#A6761D","#E6AB02","#F1C75B","#66A61E","#42B540","#20854E","#008B45","#1B9E77","#00A087","#79AF97","#91D1C2","#008280","#0099B4","#4DBBD5","#00A1D5","#0072B5","#00468B","#3C5488","#3B4992","#5F559B","#7876B1","#925E9F","#631879","#A20056","#E7298A","#B24745","#DC0000","#B4BCC2","#E64B35","#526775"),c("MZ","M1","M2","M3","M4","M5","M6","M7","M8","M9","M10","M11","M12","M13","M14","M15","M16","M17","M18","M19","M20","M21","M22","M23","M24","M25","M26","M27","M28","M29","M30","M31","dominant","rearranged","ancestral"))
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
 m <- read_table(input,'markers'); ch <- read_table(input,'chromosomes')
 stopifnot(!anyDuplicated(ch$chromosome),nrow(ch)==120,nrow(m)==20316,all(m$element %in% names(pal)),all(m$chromosome %in% ch$chromosome))
 spp<-unique(ch$species)
 stopifnot(all(table(factor(ch$species,levels=spp))==c(30,25,25,15,25)))
 # Independent sequence bins start at zero. Physical length is set by the assembly, never the last gene.
 track <- gggenomes::gggenomes(seqs=data.frame(seq_id=ch$chromosome,bin_id=ch$chromosome,length=ch$bp),spacing=0)
 seqs <- as.data.frame(gggenomes::get_seqs(track))
 ch$span <- with(seqs,(xend-x)[match(ch$chromosome,seq_id)])
 stopifnot(all(ch$span==ch$bp))
 with(page(),{
  left<-4.8+(0:4)*34.6; mid<-left+15.5
  c0<-'#536973'; c1<-'#4C5F68'
  # Matches the source cladogram, with no time scale on internal branches.
  bif<-function(a,b,y,ya,yb)line(c(a,a,b,b),c(ya,y,y,yb),c0,.69)
  n4<-mean(mid[4:5]);n3<-mean(c(mid[3],n4));n2<-mean(c(mid[2],n3))
  bif(mid[1],n2,3.5,22.5,9)
  bif(mid[2],n3,9,22.5,15)
  bif(mid[3],n4,15,22.5,20)
  bif(mid[4],mid[5],20,22.5,22.5)
  points_mm(n2,9,'#E64B35',2.8)
  txt(mid[1]+1.5,13,'1 fusion',6.4,0,c1)
  txt(n2+2,7.05,'18 fusions, 38 fissions',6.4,0,c1)
  txt(n2,11.75,'Pierini',6.5)
  txt(mid[2]+1.5,c(16,19.1),c('39 fusions','13 fissions'),6.3,0,c1)
  txt(n3+1,13.1,'35 fusions, 9 fissions',6.3,0,c1)
  txt(n4+1,18.25,'10 fusions',6.25,0,c1)
  txt(mid,25.1,gsub('_',' ',spp),7.2,italic=TRUE)
  txt(mid,28.8,paste0('n = ',c(30,25,25,15,25)),6.35,col=c1)
  for(k in seq_along(spp)){
    s<-ch[ch$species==spp[k],];top<-31.6;pitch<-79/nrow(s);dy<-pitch*.72
    stopifnot(all(s$row==seq_len(nrow(s))))
    x0<-left[k];scale<-31/max(s$span)
    X0<-function(bp)x0+bp*scale
    yy<-top+(s$row-1)*pitch
    sub<-m[m$chromosome%in%s$chromosome,];j<-match(sub$chromosome,s$chromosome)
    # One tie (HG993173.1, M1 and M9, 74 each): take the lower element number.
    dominant<-vapply(split(sub$element,sub$chromosome),function(z){
      counts<-table(factor(z,levels=names(pal)[1:32]))
      names(counts)[which.max(counts)]
    },"")
    fill<-ifelse(sub$element==dominant[sub$chromosome],pal['dominant'],pal[sub$element])
    pos<-(sub$start+sub$end)/2
    a<-pmax(0,pos-2e4);b<-pmin(s$span[j],pos+2e4)
    stopifnot(all(a<b))
    box(X0(a),yy[j],(b-a)*scale,dy,unname(fill))
    box(x0,yy,s$span*scale,dy,NA,ifelse(s$status=='ancestral',pal['ancestral'],pal['rearranged']),.55)
    at<-seq(0,max(s$span)/1e6,by=5)
    seg(x0,111,x0+31,111,axisline)
    seg(X0(at*1e6),111,X0(at*1e6),112.15,axisline)
    txt(X0(at*1e6),114.4,at,6.5)
  }
  txt(90,118.8,'Chromosome position (Mb)',7.2)
  txt(5,123.65,'Merian element',6.25,0)
  for(a in 1:32){
    xx<-38+((a-1)%/%4)*17.45; yy<-123.6+((a-1)%%4)*4.66
    box(xx,yy-1.42,3,2.84,pal[a]);txt(xx+4.3,yy,names(pal)[a],6.15,0)
  }
  box(5,126.8,4,2.9,pal['dominant'])
  box(5,c(131.46,136.12),4,2.9,NA,pal[c('ancestral','rearranged')],.7)
  txt(10.4,c(128.25,132.91,137.57),c('Dominant','Ancestral','Rearranged'),6.15,0)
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
