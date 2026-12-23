# Mouillot et al., Nature Communications (2024), Fig. 1, terrestrial half.
# https://doi.org/10.1038/s41467-024-53241-1
# Source: FRBCesab/pelagic @ 8b16c32b815a77a05e70a338fa7bf02d817b3ff1
# Rscript terrestrial.R   (Arial, ragg, png, systemfonts, data.table, ggplot2)
# cells.csv contains the two ENFA coordinates from li (author labels PCA1/2)
# variables.csv contains signed co coordinates. Rebuild both from the original
# data by running Rscript terrestrial.R --rebuild with the author repo as cwd.
library(grid)
library(ggplot2)
options(warn=2)
script <- sub("^--file=", "", grep("^--file=",commandArgs(),value=TRUE)[1])
out <- if(is.na(script)) getwd() else dirname(normalizePath(script))
if ("--rebuild" %in% commandArgs(TRUE)) {
  groupes <- "terrestrial"
  highly_restricted <- c("Ia","Ib")
  variables_type <- "all"
  categories <- c("None","Restricted","Highly Restricted")
  pca_list <- enfa_list <- vars_coords <- list()
  datas <- list(terrestrial=get(load("data/IUCN_I_VI_ATP_clean.RData")))
  datas[[1]]$island <- as.numeric(datas[[1]]$island)
  vars_list <- list(terrestrial=read.csv("data/list_variables_terrestrial.csv"))
  source("analyses/run_enfa.R")
  data.table::fwrite(datas[[1]][,c("pa_category","PCA1","PCA2")],file.path(out,"cells.csv"))
  data.table::fwrite(vars_coords[[1]],file.path(out,"variables.csv"))
}
setwd(out)
d <- data.table::fread("cells.csv",data.table=FALSE)
v <- read.csv("variables.csv")
stopifnot(all(complete.cases(d)),all(complete.cases(v)),nrow(v)==14,
          !anyDuplicated(v$code),all(v$order==1:14),nrow(d)==517450,
          any(systemfonts::system_fonts()$family=="Arial"))
groups <- list(which(d$pa_category=="None"),which(d$pa_category!="None"),
               which(d$pa_category=="Highly Restricted"))
stopifnot(all(lengths(groups)==c(258725,258725,43247)))
cols <- c("#A3ABB7","#13A99C","#173C67")
families <- c(Environment="#287D9B",Socioeconomic="#DE6845")
ink <- "#263440"
xr <- extendrange(d$PCA1,f=.04); yr <- extendrange(d$PCA2,f=.04)
X <- function(x) 16+125*(x-xr[1])/diff(xr)
Y <- function(y) 65+76*(y-yr[1])/diff(yr)
marg <- function(z,a) lapply(groups,function(i) density(z[i],adjust=a))
dx <- marg(d$PCA1,2); dy <- marg(d$PCA2,4)
# Use the complete cloud at print resolution. Category I also belongs to I–VI.
tmp <- tempfile(fileext=".png")
ragg::agg_png(tmp,width=125,height=76,units="mm",res=600,background="transparent")
par(mar=rep(0,4),xaxs="i",yaxs="i")
plot.new();plot.window(xlim=xr,ylim=yr)
for(i in 1:3) {
  k <- groups[[i]]
  points(d$PCA1[k],d$PCA2[k],pch=19,cex=.115,col=paste0(cols[i],"22"))
}
invisible(dev.off())
cloud <- png::readPNG(tmp,native=TRUE)
cloud_png <- cloud
# Quartz PDF inverts native raster scanlines. Reverse scanlines only on that device.
if (Sys.info()[["sysname"]]=="Darwin") cloud[] <- matrix(as.integer(cloud),nrow=ncol(cloud))[,nrow(cloud):1,drop=FALSE]
# Diverging bars with one shared row index, separate axis scales as in Fig. 1.
bars <- lapply(c("PCA1","PCA2"),function(j) {
  p <- ggplot(v,aes(x=.data[[j]],y=order,fill=family))+
    geom_col(width=.69,orientation="y",colour="#808080",linewidth=.08)+
    scale_fill_manual(values=families)
  ggplot_build(p)$data[[1]]
})
draw <- function(){
  grid.newpage()
  pushViewport(viewport(xscale=c(0,183),yscale=c(0,170)))
  line <- function(x,y,col=ink,w=.65) grid.lines(x,y,default.units="native",gp=gpar(col=col,lwd=w))
  box <- function(x,y,w,h,fill=NA,col=ink,l=.6) grid.rect(x,y,w,h,just=c("left","bottom"),default.units="native",gp=gpar(fill=fill,col=col,lwd=l))
  txt <- function(x,y,label,size=7,just="centre",bold=FALSE,rot=0)
    grid.text(label,x,y,default.units="native",just=just,rot=rot,gp=gpar(fontfamily="Arial",fontsize=size,fontface=if(bold)"bold" else "plain",col=ink))
  xt <- seq(-4,6,2); yt <- -2:4
  for(x in xt) {
    line(rep(X(x),2),c(65,141),"#DFE5E8",.35)
    line(rep(X(x),2),c(65,63.8));txt(X(x),61.9,x)
  }
  for(y in yt){
    line(c(16,141),rep(Y(y),2),"#DFE5E8",.35)
    line(c(14.8,16),rep(Y(y),2));txt(13.6,Y(y),y,just="right")
  }
  grid.raster(cloud,16,65,125,76,just=c("left","bottom"),default.units="native",interpolate=FALSE)
  for(i in 1:3){
    k <- groups[[i]]; j <- k[chull(d$PCA1[k],d$PCA2[k])]
    grid.polygon(X(d$PCA1[j]),Y(d$PCA2[j]),default.units="native",gp=gpar(col=cols[i],lwd=.59,fill=NA))
  }
  line(rep(X(0),2),c(65,141),"#6D7883",.47);line(c(16,141),rep(Y(0),2),"#6D7883",.47)
  box(16,65,125,76,col="#596877")
  txt(78.5,57.8,"ENFA axis 1",8);txt(5,103,"ENFA axis 2",8,rot=90)
  for(i in 1:3){
    for(side in 1:2){
      a <- if(side==1) dx[[i]] else dy[[i]]
      z <- if(side==1) X(a$x) else Y(a$x)
      keep <- if(side==1) z>=16 & z<=141 else z>=65 & z<=141
      z <- z[keep]; f <- a$y[keep]
      stopifnot(max(f)<if(side==1) .44 else 1.23)
      h <- c(z[1],z,tail(z,1)); b <- c(0,f,0)
      grid.polygon(if(side==1) h else 144+26*b,if(side==1) 144+45*b else h,
         default.units="native",gp=gpar(fill=paste0(cols[i],"50"),col=cols[i],lwd=.78))
    }
    yy <- 148+(i-1)*6
    box(145,yy-1.5,3,3,cols[i],"#808080",.3)
    txt(150,yy,c("Unprotected","All protected","IUCN I")[i],7,just="left")
  }
  line(c(16,141),c(144,144));line(c(16,16),c(144,164))
  line(c(144,144),c(65,141));line(c(144,176),c(65,65))
  for(t in c(0,.2,.4)){line(c(14.8,16),rep(144+45*t,2));txt(13.6,144+45*t,t,just="right")}
  for(t in c(0,.4,.8,1.2)){line(rep(144+26*t,2),c(65,63.8));txt(144+26*t,61.9,t)}
  txt(5,154,"Density",8,rot=90);txt(160,57.8,"Density",8)
  txt(78.5,167,"Terrestrial",8.5,bold=TRUE)
  line(c(6,177),rep(54.5,2),"#B8C2CB",.5)
  row <- function(z) 5.7+2.95*z
  for (j in 1:2) {
    mid <- row(c(4,11)[j])
    grid.text(names(families)[j],5,mid,rot=90,default.units="native",
              gp=gpar(fontfamily="Arial",fontsize=7,col=c("#216885","#AC482D")[j]))
    line(c(8,8),mid+c(-9.7,9.7),families[j],1.25)
  }
  for(i in 1:14) txt(37,row(i),v$variable[i],just="right")
  for(j in 1:2){
    lim <- if(j==1)c(-.5,.55) else c(-.8,.6)
    bx <- function(x) 40+71*(j-1)+65*(x-lim[1])/diff(lim)
    txt(bx(mean(lim)),51,"ENFA axis " |> paste0(j),8,bold=TRUE)
    for(t in if(j==1)seq(-.4,.4,.2) else seq(-.8,.6,.2)){
      line(rep(bx(t),2),c(6.2,48.5),"#DEE4E9",.36)
      txt(bx(t),4.2,round(t,1))
    }
    b <- bars[[j]]
    box(bx(b$xmin),row(b$ymin),bx(b$xmax)-bx(b$xmin),row(b$ymax)-row(b$ymin),b$fill,"#808080",.27)
    line(rep(bx(0),2),c(7,48.5));line(bx(lim),c(7,7))
  }
  popViewport()
}
if (Sys.info()[["sysname"]]=="Darwin") quartz(type="pdf",file="terrestrial.pdf",width=183/25.4,height=170/25.4,family="Arial") else cairo_pdf("terrestrial.pdf",width=183/25.4,height=170/25.4,family="Arial")
draw();invisible(dev.off())

# PNG uses top-to-bottom pixel order.
cloud <- cloud_png
ragg::agg_png("terrestrial.png", width=183,height=170,units="mm",res=600,background="white")
draw()
invisible(dev.off())
