# Introgression and disruption of migration routes have shaped the genetic integrity of wildebeest populations.
# https://pmc.ncbi.nlm.nih.gov/articles/PMC11014984/#Fig5
# https://github.com/popgenDK/seqAfrica_wildebeest/blob/72b1b3b8dee96c50813bd50e08c66da6f370e1b0/MainFigure/MainFigure5.R#L2
# https://pmc-oa-opendata.s3.amazonaws.com/PMC11014984.1/41467_2024_47015_MOESM10_ESM.zip
# Nine LD tables give 9269 observed bins within the published 3 and 20 Mb horizontal limits. The ROH table provides 102 samples in 10 populations. Two within-panel descriptive least squares fits pool populations without inference.
# Adapt MainFigure5.R mean r2 lines and geom_smooth lm without a band. Use the published aggregates and draw the two columns manually. Retain the uncertain Okavango classification shown in print.
# Expanded vertical LD scale and lower horizontal limits preserve extreme values clipped or beyond ticks in print. B-Kafue lacks an LD curve. Use the nine published series including Zimbabwe despite the caption sample-size wording. No p values, confidence intervals or population-adjusted effects.
# Requires Arial, ggplot2, grid, ragg, systemfonts, cowplot
# Run with Rscript from any directory. Optional arguments: data directory, output directory.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
ink <- "#1E303F"
if (!font %in% systemfonts::system_fonts()$family) stop("Install Arial before plotting.")
read_input <- function(folder, file) {
  read.csv(file.path(folder, file), stringsAsFactors = FALSE, na.strings = "", check.names = FALSE)
}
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
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.96)))
  }
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Wildebeest_Fig5efgh"
w <- 183
h <- 133
axis_pt <- 7.5
key_pt <- 6.6
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(16,1,38),y=c(4,1,4),w=c(164,181,141),h=c(117,131,30))
make_plot <- function(folder){
  a <- read_input(folder,'ld.csv')
  b <- read_input(folder,'individuals.csv')
  pop <- c('W-Serengeti','E-Nairobi','E-Amboseli','E-Monduli','B-Etosha','B-Kalahari','B-Okavango','B-Kafue','B-Zimbabwe','B-Ovita')
  pal <- c('#D54C30','#B7558B','#5261B5','#79389A','#009A9E','#15456E','#60BCE2','#9AB7CA','#5887B5','#135FA4')
  pt <- c(1,15,18,17,1,0,17,15,15,18)
  lt <- c(1,2,2,2,1,1,1,0,2,2)
  stopifnot(!anyDuplicated(a[c('population','Distance')]),!anyDuplicated(b$sampleID),nrow(a)==9269,nrow(b)==102,
    all(a$r2>=.18&a$r2<=.54),all(a$Distance>0),setequal(pop,b$population),setequal(pop[-8],a$population))
  with(page(),{
    point <- function(x,y,k)put(pointsGrob(X(x),Y(y),pch=pt[k],size=unit(2.35,'mm'),gp=gpar(col=pal[k],lwd=.95)))
    for (j in 1:4){
      east <- j%%2==1; ld <- j<=2
      groups <- if(east)1:4 else 5:10
      l <- if(east)17 else 108
      t <- if(ld)4 else 70
      u <- t+50
      xx <- if(ld){if(east)seq(0,3,.5)else seq(0,20,5)}else if(east)seq(0,.25,.05)else seq(0,.4,.1)
      yy <- if(ld)seq(.2,.5,.1)else if(east)seq(.0018,.0024,.0002)else seq(.002,.0028,.0002)
      xl <- if(ld)c(-.022*max(xx),max(xx))else if(east)c(-.009,.25)else c(-.017,.49)
      yl <- if(ld)c(.18,.54)else if(east)c(.00178,.00249)else c(.00189,.00284)
      xp <- function(x)l+71*(x-xl[1])/diff(xl)
      yp <- function(y)u-50*(y-yl[1])/diff(yl)
      txt(l-13.9,t,LETTERS[j+4],bold=TRUE)
      seg(l,t,l,u);seg(l,u,l+71,u)
      seg(xp(xx),u,xp(xx),u+1.05);txt(xp(xx),u+3.55,as.character(xx))
      seg(l-1.05,yp(yy),l,yp(yy));txt(l-1.85,yp(yy),if(ld)as.character(yy) else sprintf("%.4f",yy),adj=1)
      txt(l+35.5,u+8.9,if(ld)"Distance (Mb)" else "ROH proportion")
      txt(l-14,t+25,if(ld)"Mean LD (r²)"else "Heterozygosity",angle=90)
      if(ld){
        for(k in groups){
          s <- a[a$population==pop[k],]
          if(!nrow(s))next
          stopifnot(all(diff(s$Distance)>0),max(s$Distance)<=xl[2])
          put(linesGrob(X(xp(s$Distance)),Y(yp(s$r2)),gp=gpar(col=pal[k],lwd=1.35,lty=lt[k],lineend="round")))
        }
        for(k in groups){
          y <- t+2.8+4.2*(k-min(groups)) + .9*(k%in%c(2:4,7:10))+.9*(k>=8)
          cx <- l+51
          if(k%in%c(1,2,5,7,8))txt(cx-6.1,y,if(k%in%c(1,5))"Migratory"else if(k==7)"Uncertain"else"Non-migratory",key_pt,adj=1)
          if(k!=8)seg(cx-4.6,y,cx+2.4,y,pal[k],1.35,lt[k])
          point(cx+4.6,y,k)
          txt(cx+7,y,pop[k],key_pt,adj=0)
        }
      } else{
        s <- b[b$population%in%pop[groups],]
        stopifnot(all(yp(s$Het)>t&yp(s$Het)<u),all(xp(s$ROH)>l&xp(s$ROH)<l+71))
        point(xp(s$ROH),yp(s$Het),match(s$population,pop))
        fit <- lm(Het~ROH,s)
        v <- range(s$ROH); f <- predict(fit,newdata=data.frame(ROH=v))
        seg(xp(v[1]),yp(f[1]),xp(v[2]),yp(f[2]),ink,1.85)
      }
    }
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
