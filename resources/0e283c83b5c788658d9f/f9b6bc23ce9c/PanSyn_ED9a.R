# Rscript PanSyn_ED9a.R  |  requires Arial, gggenomes, systemfonts, ragg
# Yu et al., Nature Protocols 2024, Extended Data Fig. 9a (doi:10.1038/s41596-024-00966-4)
# Track order: yhw320/PanSyn, Example_files/Track-micro-macrosynteny.ini.
# genes.csv: MOESM13_ED_Fig9_a_left/right (ed13.xlsx), unaltered start/end,
# source_row is the 1-based worksheet row. Identical ranges drawn only once.
# Human profiles: Zenodo 10115240, Integrated_Micro_Macro/Step87_89/HSap_chr7.pdf
# vector path vertices, zero referenced. Mouse profiles: publisher Fig13_ESM.jpg
# digitized integrated column darkness (384 columns, approx. 390 kb/column). Neither is
# primary signal. Each height scaled to the row's own absolute maximum.
# Do not use these paths to call peaks/TADs or compare absolute measurements.
# Chromosome lengths taken from Step40_41/inputDir_S28/karyotype.txt.
suppressPackageStartupMessages(library(gggenomes))
library(grid)
options(warn=2)
f <- grep("^--file=", commandArgs(),value=TRUE)
if(length(f)) setwd(dirname(normalizePath(sub("^--file=","",f[1]))))
g <- read.csv("genes.csv")
p <- read.csv("profiles.csv")
lens <- c(chr7=159345973,chr6=149736546)
stopifnot(any(systemfonts::system_fonts()$family=="Arial"), nrow(g)==885,
          all(g$start>=0 & g$start<g$end & g$end<=lens[g$chr]),
          all(p$bp_approx>=0 & p$bp_approx<=lens[p$chr]),
          all(is.finite(p$relative_height)),all(abs(p$relative_height)<=1),
          all(p$relative_height[p$track!="A/B compartments"]>=0))
g <- g[!duplicated(g[c("chr","track","start","end")]),]
g$seq_id <- g$chr
seqs_df <- data.frame(seq_id=names(lens),length=unname(lens))
genome <- gggenomes(seqs=seqs_df,feats=g)
z <- feats()(genome)
stopifnot(nrow(z)==870,all(z$x==z$start-1),all(z$xend==z$end))
key <- c("Macro","Micro","Both","TADs","A/B compartments","ATAC-seq","RNA-seq","TF ChIP-seq","Histone ChIP-seq")
labels <- c("Macrosynteny","Microsynteny",key[3:9])
cols <- c("#2979AC","#078574","#C74D51","#AF5A97","#D88030","#149D91","#CC5051","#CB921F","#4270AF")
ink <- "#203241"
draw <- function(){
 grid.newpage()
 pushViewport(viewport(xscale=c(0,183),yscale=c(0,108)))
 txt <- function(x,y,l,s=7,font=1,rot=0,col=ink) grid.text(l,x,y,default.units="native",rot=rot,gp=gpar(fontfamily="Arial",fontsize=s,fontface=font,col=col))
 line <- function(x,y,col=ink,w=.55) grid.lines(x,y,default.units="native",gp=gpar(col=col,lwd=w,lineend="butt"))
 box <- function(x,y,w,h,c,b=NA) grid.rect(x,y,w,h,just=c("left","bottom"),default.units="native",gp=gpar(fill=c,col=b,lwd=.4))
 yy <- c(86,79.5,73,63.5,52,40.5,29.5,18.5,7.5)
 for(i in 1:9) txt(91.5,yy[i],labels[i],7.4)
 for(j in 1:2){
  chr <- names(lens)[j]; L <- lens[j]
  left <- c(6,107)[j]; right <- left+70
  X <- function(bp) left+70*bp/L
  txt(left+28,103.8,c("H. sapiens","M. musculus")[j],8.5,3)
  txt(left+46,103.8,c("Chr7","Chr6")[j],8,2)
  box(left,98.4,70,2.2,"#DBE5EF","#808080")
  line(c(left,right),c(96.8,96.8))
  for(m in seq(0,L/1e6,10)){
    x <- X(m*1e6); major <- m%%20==0
    line(c(x,x),c(96.8,96.8-if(major)1.15 else .55))
    if(major) txt(x,93.1,m)
  }
  txt(right+1.5,93.1,"Mb")
  for(i in 1:3){
    d <- z[z$chr==chr & z$track==key[i],]
    # Minimum width for print visibility, centered on the true interval.
    w <- pmax(70*(d$xend-d$start)/L,.115)
    box(X((d$start+d$xend)/2)-w/2,yy[i]-1.95,w,3.9,cols[i])
  }
  for(i in 4:9){
    d <- p[p$chr==chr & p$track==key[i],]
    stopifnot(nrow(d)>0, max(abs(d$relative_height))==1)
    base <- yy[i]-if(i==5)0 else 3
    h <- if(i==5)3.65 else 6.35
    line(c(left,right),rep(base,2),"#9FAAB3",.45)
    for(section in split(d,d$segment)){
      x <- X(section$bp_approx); y <- base+h*section$relative_height
      if(length(x)==1) {line(rep(x,2),c(base,y),cols[i],.26);next}
      grid.polygon(c(x[1],x,tail(x,1)),c(base,y,base),default.units="native",
                   gp=gpar(fill=cols[i],col=NA))
      line(x,y,cols[i],.19)
    }
    edge <- if(j==1)left else right
    ticks <- if(i==5)c(-1,1) else c(0,1)
    txt(edge+if(j==1)-2.55 else 2.55,base+h*ticks,ticks)
    line(rep(edge,2),base+c(if(i==5)-h else 0,h),"#778693",.45)
  }
 }
 popViewport()
}
if(Sys.info()[["sysname"]]=="Darwin") quartz(type="pdf",file="PanSyn_ED9a.pdf",width=183/25.4,height=108/25.4,family="Arial") else cairo_pdf("PanSyn_ED9a.pdf",width=183/25.4,height=108/25.4,family="Arial")
draw()
invisible(dev.off())

# PNG uses top-to-bottom pixel order.
ragg::agg_png("PanSyn_ED9a.png", width=183,height=108,units="mm",res=600,background="white")
draw()
invisible(dev.off())
