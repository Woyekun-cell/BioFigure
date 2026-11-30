#!/usr/bin/env Rscript
# Independent redraw of Navarrete et al., Nature Genetics (2026), Fig. 2b–c.
# Source: https://doi.org/10.1038/s41588-026-02672-1
# Usage: Rscript --vanilla draw_chromatin_fig2bc.R [output_directory]
suppressPackageStartupMessages(library(ggplot2))
script_arg <- grep("^--file=", commandArgs(), value = TRUE)
stopifnot(length(script_arg) == 1L)
input_dir <- dirname(normalizePath(sub("^--file=", "", script_arg), mustWork = TRUE))
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) <= 1L)
out_dir <- if (length(args)) args[[1L]] else "."
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
if (!"Arial" %in% systemfonts::system_fonts()$family) stop("This figure needs Arial.")
contract <- list(species_order = c("Nvec", "Cfra", "Scer", "Spun", "Acas", "Ddis", "Atha", "Ppat", "Gthe", "Tthe", "Bnat", "Ngru"),
                 mark_order = c("H3K9ac", "H3K27ac", "H4K16ac", "H3K4me2", "H3K4me3", "H3K36me3", "H3K79me1", "H3K79me2", "H3K79me3", "H3K27me3", "H3K9me1", "H3K9me3"))
pal <- c("Genome-low" = "#E9E9E9",
         "Genome-high" = "#202020",
         "Emission-low" = "#EDEDED",
         "Emission-mid" = "#B4A173",
         "Emission-high" = "#520A0D",
         "Active" = "#60A92F",
         "Repressive" = "#8C1C4D",
         "Emission-upper" = "#9A5557")
d <- read.csv(file.path(input_dir, "quantitative-values.csv"), stringsAsFactors = FALSE)
state <- read.csv(file.path(input_dir, "state-classes.csv"), stringsAsFactors = FALSE)
nodes <- read.csv(file.path(input_dir, "tree-nodes.csv"), stringsAsFactors = FALSE)
edges <- read.csv(file.path(input_dir, "tree-edges.csv"), stringsAsFactors = FALSE)
stopifnot(nrow(d)==512,nrow(state)==20,nrow(edges)==38)

colpos <- function(x)24.275+(x-1)*4.25
sq <- 3.55
pt <- 72.27/25.4
ramp <- function(v,limits,cols) {
 u <- pmin(1,pmax(0,(v-limits[1])/diff(limits)))
 rgb(colorRamp(cols,space='Lab')(u)/255)
}
g <- d[d$panel=='genome',]; e <- d[d$panel=='emission',]; r <- d[d$panel=='rna',]
gcol <- g$col_id; gcol[gcol %in% c('null','Null','Ø')] <- '21'
g$x <- colpos(as.numeric(gcol))
g$y <- 126-(match(g$row_id,contract$species_order)-1)*4.25
g$fill <- ramp(g$value,c(0,70),c(pal[['Genome-low']],pal[['Genome-high']]))
g$edge <- ifelse(g$value>0,'#000000',NA)
g$fill[g$value==0] <- '#FFFFFF00'
e$x <- colpos(as.numeric(e$col_id));e$y <- 69.5-(match(e$row_id,contract$mark_order)-1)*4.25
e$fill <- ramp(e$value,c(.25,1),c(pal[['Emission-low']],pal[['Emission-mid']],pal[['Emission-upper']],pal[['Emission-high']]))
e$edge <- ifelse(e$value>=.25,'#000000',NA);e$fill[e$value<.25] <- '#FFFFFF00'
r$x <- colpos(as.numeric(r$col_id));r$y <- 15.25
r$fill <- ramp(r$value,c(0,1200),c('#FFFFFF','#000000'));r$edge <- '#000000'
state$x <- colpos(state$metastate);state$y <- 7
state$fill <- unlist(pal[state$state])
nodes$x <- NA_real_
getx <- function(id) {
 z <- nodes[nodes$node_id==id,]
 if(z$node_type=='metastate') return(colpos(z$metastate))
 mean(vapply(edges$child[edges$parent==id],getx,numeric(1)))
}
nodes$x <- vapply(nodes$node_id,getx,numeric(1))
nodes$y <- 134+nodes$display_tip_height/max(nodes$source_height)*11
edges$x <- nodes$x[match(edges$parent,nodes$node_id)]
edges$xend <- nodes$x[match(edges$child,nodes$node_id)]
edges$y <- nodes$y[match(edges$parent,nodes$node_id)]
edges$yend <- nodes$y[match(edges$child,nodes$node_id)]
segments <- rbind(data.frame(x=edges$x,y=edges$y,xend=edges$xend,yend=edges$y),data.frame(x=edges$xend,y=edges$y,xend=edges$xend,yend=edges$yend))
laneg <- data.frame(x=colpos(1:21),y=77.475,yend=131)
lanee <- data.frame(x=colpos(1:20),y=20.975,yend=71.275)
p <- ggplot()+
 geom_segment(data=laneg,aes(x=x,xend=x,y=y,yend=yend),linewidth=sq,colour='#EDEDED',lineend='round')+
 geom_segment(data=lanee,aes(x=x,xend=x,y=y,yend=yend),linewidth=sq,colour='#EDEDED',lineend='butt')+
 geom_segment(data=segments,aes(x=x,y=y,xend=xend,yend=yend),linewidth=.19,colour='#000000',lineend='square')+
 geom_tile(data=g,aes(x=x,y=y,fill=fill,colour=edge),width=sq,height=sq,linewidth=.16)+
 geom_tile(data=e,aes(x=x,y=y,fill=fill,colour=edge),width=sq,height=sq,linewidth=.16)+
 geom_tile(data=r,aes(x=x,y=y,fill=fill,colour=edge),width=sq,height=sq,linewidth=.16)+
 geom_tile(data=state,aes(x=x,y=y,fill=fill),width=sq,height=1.4,colour='#000000',linewidth=.16)+
 scale_fill_identity()+scale_colour_identity(na.value=NA)+
 coord_fixed(ratio=1,xlim=c(0,136),ylim=c(0,158),expand=FALSE,clip='off')+
 theme_void(base_family='Arial',base_size=6.5)+theme(plot.margin=margin(0,0,0,0),plot.background=element_rect(fill='white',colour=NA),panel.background=element_rect(fill='white',colour=NA))
addtext <- function(p,df,size=6.5,hjust=.5,fontface='plain') p+geom_text(data=df,aes(x=x,y=y,label=label),family='Arial',size=size/pt,hjust=hjust,fontface=fontface,lineheight=1)
p <- addtext(p,data.frame(x=20.5,y=126-(0:11)*4.25,label=contract$species_order),hjust=1)
marklabels <- contract$mark_order;marklabels[marklabels=='H3K9me3'] <- 'H3K9me2/3'
p <- addtext(p,data.frame(x=20.5,y=69.5-(0:11)*4.25,label=marklabels),hjust=1)
p <- addtext(p,data.frame(x=colpos(1:21),y=131,label=c(as.character(1:20),'Ø')))
p <- addtext(p,data.frame(x=colpos(1:20),y=10.5,label=as.character(1:20)))
p <- addtext(p,data.frame(x=c(20.5,20.5),y=c(15.25,7),label=c('RNA counts','State')),hjust=1)
p <- addtext(p,data.frame(x=mean(colpos(1:20)),y=149,label='Metastates'),size=7.5)
p <- addtext(p,data.frame(x=c(3,3),y=c(151,73.5),label=c('b','c')),size=9,hjust=0,fontface='bold')
visg <- g[g$value>0,];visg$label <- as.character(round(visg$value))
# Choose label contrast from the actual mapped fill, retaining exact values.
fill_rgb <- t(col2rgb(visg$fill))/255
linear <- ifelse(fill_rgb<=.04045,fill_rgb/12.92,((fill_rgb+.055)/1.055)^2.4)
luminance <- as.vector(linear %*% c(.2126,.7152,.0722))
visg$txtcol <- ifelse((1.05/(luminance+.05))>((luminance+.05)/.05),'white','black')
p <- p+geom_text(data=visg,aes(x=x,y=y,label=label,colour=txtcol),family='Arial',size=6.5/pt)
legendbar <- function(p,x,y,h,limits,colors,ticks,title,labels=as.character(ticks)) {
 # One opaque continuous band avoids subpixel line antialiasing against white.
 vals <- seq(limits[1],limits[2],length.out=1000)
 band <- as.raster(matrix(rev(ramp(vals,limits,colors)),ncol=1))
 p <- p+annotation_raster(band,xmin=x-1.15,xmax=x+1.15,ymin=y,ymax=y+h,interpolate=TRUE)
 p <- p+annotate('segment',x=x-1.15,xend=x+1.15,y=y,yend=y,linewidth=.16)+annotate('segment',x=x-1.15,xend=x+1.15,y=y+h,yend=y+h,linewidth=.16)+annotate('segment',x=x-1.15,xend=x-1.15,y=y,yend=y+h,linewidth=.16)+annotate('segment',x=x+1.15,xend=x+1.15,y=y,yend=y+h,linewidth=.16)
 p <- addtext(p,data.frame(x=x-1.5,y=y+h+3.2,label=title),size=7,hjust=0)
 addtext(p,data.frame(x=x+2.7,y=y+(ticks-limits[1])/diff(limits)*h,label=labels),hjust=0)
}
p <- legendbar(p,117,110,11.5,c(0,70),c(pal[['Genome-low']],pal[['Genome-high']]),c(0,20,40,60),'Genome %')
p <- legendbar(p,117,57,11.5,c(.25,1),c(pal[['Emission-low']],pal[['Emission-mid']],pal[['Emission-upper']],pal[['Emission-high']]),c(.25,.5,.75,1),'Emission',c('0.25','0.50','0.75','1.00'))
p <- legendbar(p,117,39,11.5,c(0,1200),c('#FFFFFF','#000000'),c(0,300,600,900),'RNA counts')
p <- addtext(p,data.frame(x=115.5,y=32.5,label='State'),size=7,hjust=0)
legendstate <- data.frame(x=117,y=c(28.5,24.3),fill=unlist(pal[c('Active','Repressive')]))
# State legend swatches use segments so they remain distinct from numerical heatmaps.
p <- p+geom_segment(data=legendstate,aes(x=x-1.1,xend=x+1.1,y=y,yend=y,colour=fill),linewidth=2.2,lineend='butt')
p <- addtext(p,data.frame(x=120,y=c(28.5,24.3),label=c('Active','Repressive')),hjust=0)

ragg::agg_png(file.path(out_dir, "chromatin-fig2bc.png"), units = "mm",
              width = 136, height = 158, res = 600, background = "white")
print(p)
invisible(grDevices::dev.off())

pdf_file <- file.path(out_dir, "chromatin-fig2bc.pdf")
if (capabilities("aqua")) {
  grDevices::quartz(type = "pdf", file = pdf_file, width = 136 / 25.4,
                    height = 158 / 25.4, family = "Arial")
} else if (capabilities("cairo")) {
  grDevices::cairo_pdf(pdf_file, width = 136 / 25.4, height = 158 / 25.4, family = "Arial")
} else {
  stop("Native Quartz or Cairo PDF support is required.")
}
print(p)
invisible(grDevices::dev.off())
