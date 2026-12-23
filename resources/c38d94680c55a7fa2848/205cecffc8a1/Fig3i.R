# Sang-aram et al., Nature Protocols (2025), Fig. 3i. DOI 10.1038/s41596-024-01121-9
# Rscript Fig3i.R  |  ggplot2, ggforce, systemfonts, ragg, Arial
# Geometry adapted from saeyslab/nichenetr R/application_visualization.R
# Data columns follow the paper's R/procedure_code.R and make_mushroom_plot.
# paper_rank is the published ranking; prioritization_rank is the local rerun.
suppressPackageStartupMessages({library(ggplot2);library(ggforce);library(grid)})
options(warn=2)
f <- grep("^--file=",commandArgs(),value=TRUE)
if(length(f)) setwd(dirname(normalizePath(sub("^--file=","",f[1]))))
d <- read.csv("Fig3i.csv",na.strings=c("","NA"))
stopifnot(any(systemfonts::system_fonts()$family=="Arial"),length(unique(d$receiver))==1,
 !anyDuplicated(d[c("sender","ligand","receptor")]),!anyDuplicated(d[c("pair_order","sender_order")]))
pair <- paste(d$ligand,d$receptor,sep="–")
rows <- unique(pair[order(d$pair_order)])
cols <- unique(d$sender[order(d$sender_order)])
nr <- length(rows); nc <- length(cols)
d$x <- match(d$sender,cols); d$y <- nr+1-match(pair,rows)
keep <- !is.na(d$paper_rank)
stopifnot(all(sort(d$paper_rank[keep])==seq_len(sum(keep))),sum(keep)>0)
pals <- list(c("#C3E9E1","#006B70"),c("#FFD9B7","#B73922"))
radius <- function(area) .461*sqrt(area)
ramp <- function(i,z) rgb(colorRamp(pals[[i]])(z),maxColorValue=255)
bounds <- list()
halves <- list()
for(i in 1:2){
 type <- c("ligand","receptor")[i]
 area <- d[[paste0("scaled_avg_exprs_",type)]]
 score <- d[[paste0("scaled_p_val_adapted_",type)]]
 stopifnot(all(is.finite(area)),all(area>=0 & area<=1.00101),all(is.finite(score)),all(score>=0 & score<=1))
 b <- bounds[[i]] <- range(score[keep])
 frac <- if(diff(b)>0) pmin(1,pmax(0,(score-b[1])/diff(b))) else rep(.5,nrow(d))
 fills <- ramp(i,frac)
 fills[!keep] <- rgb(colorRamp(c("#F3F5F6","#C4CAD1"))(frac[!keep]),maxColorValue=255)
 halves[[i]] <- data.frame(x=d$x,y=d$y,r=radius(area),start=c(-pi,0)[i],fill=fills)
}
h <- do.call(rbind,halves)
plot <- ggplot(h)+
 geom_arc_bar(aes(x0=x,y0=y,r0=0,r=r,start=start,end=start+pi,fill=fill),
              colour="#FAFAFA",linewidth=.15,n=180)+scale_fill_identity()+
 coord_fixed(xlim=c(.5,nc+.5),ylim=c(.5,nr+.5),expand=FALSE)+theme_void()
pdf(NULL)
panel <- ggplotGrob(plot)
invisible(dev.off())
panel <- panel$grobs[[which(panel$layout$name=="panel")]]
width_mm <- 121
draw <- function(){
 grid.newpage()
 pushViewport(viewport(xscale=c(0,width_mm),yscale=c(0,87)))
 ink <- "#203143"
 txt <- function(x,y,l,s=7,just="centre",bold=FALSE,col=ink)
   grid.text(l,x,y,default.units="native",just=just,gp=gpar(fontfamily="Arial",fontsize=s,fontface=if(bold)"bold" else "plain",col=col))
 box <- function(x,y,w,h,fill=NA,col="#D3DADE",lwd=.45)
   grid.rect(x,y,w,h,default.units="native",gp=gpar(col=col,fill=fill,lwd=lwd))
 step <- min(60/nc,70/nr)
 X <- function(x) 54+step*(x-(nc+1)/2)
 Y <- function(y) 39+step*(y-(nr+1)/2)
 loc <- expand.grid(x=1:nc,y=1:nr)
 box(X(loc$x),Y(loc$y),step,step)
 box(54,39,step*nc,step*nr,col="#808080",lwd=.67)
 pushViewport(viewport(x=54,y=39,width=step*nc,height=step*nr,default.units="native"))
 grid.draw(panel)
 popViewport()
 txt(54,83,"Sender cell types",8.5,bold=TRUE)
 txt(X(1:nc),78,cols,7.5)
 txt(X(.5)-1.7,Y(nr:1),rows,7.5,"right")
 # A narrow white halo keeps rank numbers readable across both halves.
 for(a in seq(0,2*pi,length.out=13)[-1])
   txt(X(d$x[keep])+.16*cos(a),Y(d$y[keep])+.16*sin(a),d$paper_rank[keep],7,bold=TRUE,col="white")
 txt(X(d$x[keep]),Y(d$y[keep]),d$paper_rank[keep],7,bold=TRUE)
 # Compact guides share the data scale, with lighter type than the matrix.
 key <- function(x,y,label,just="centre",title=FALSE)
   txt(x,y,label,if(title) 7 else 6.5,just,col=if(title) "#293B4B" else "#485866")
 mid <- 102
 key(mid,64,"Scaled signed P rank",title=TRUE)
 for(i in 1:2){
   x <- mid+c(-7,7)[i]
   key(x,59.8,c("Ligand","Receptor")[i])
   tick <- seq(0,1,length.out=121)
   box(x-3.1,43+13*tick,2.2,.14,ramp(i,tick),NA)
   box(x-3.1,49.5,2.2,13.14,col="#87939B")
   key(x-.85,43+13*c(0,.5,1),sprintf("%.2f",seq(bounds[[i]][1],bounds[[i]][2],length.out=3)),"left")
 }
 key(mid,36.8,"Scaled mean expression",title=TRUE)
 for(i in 1:4){
   theta <- seq(pi/2,3*pi/2,length.out=91)
   sz <- i/4; rad <- step*radius(sz); x <- mid+7.4*(i-2.5)
   grid.polygon(x+rad*.5+rad*cos(theta),29+rad*sin(theta),default.units="native",gp=gpar(fill="#728391",col="#52616C",lwd=.4))
   key(x,21.8,sprintf("%.2f",sz))
 }
 box(mid-8.5,15,3,3,"#C4CAD1","#808080")
 key(mid-5.7,15,"Outside top 10","left")
 popViewport()
}
device <- if(Sys.info()[["sysname"]]=="Darwin") function(...) quartz(type="pdf",...) else cairo_pdf
device(file="Fig3i.pdf",width=width_mm/25.4,height=87/25.4,family="Arial")
draw()
invisible(dev.off())
ragg::agg_png("Fig3i.png",width=width_mm,height=87,units="mm",res=300,background="white")
draw()
invisible(dev.off())
