# Four coordinated panels for a shared observational unit. No fitted effects.
suppressPackageStartupMessages(library(grid))
args <- commandArgs(TRUE)
if (!length(args) %in% 2:3) stop("Usage: Rscript aligned_plate.R folder dest")
root <- normalizePath(args[1], mustWork=TRUE)
out <- args[2]
W <- 183
H <- 145
font <- "Arial"
check <- function(ok, message) if (!isTRUE(ok)) stop(message, call.=FALSE)
read_tab <- function(name) {
  d <- read.delim(file.path(root, paste0(name, ".tsv")), fileEncoding="UTF-8-BOM",
                  quote="", check.names=FALSE, colClasses="character", na.strings=NULL,
                  fill=FALSE, row.names=NULL, comment.char="")
  check(nrow(d)>0 && !anyDuplicated(names(d)) && all(nzchar(trimws(names(d)))),
        paste(name,"requires unique, nonempty column names and data"))
  d
}
meta <- c(counts="Composition", matrix="Row z-score", effect="Effect", bubble="Value", id="ID", interval="Interval")
if (file.exists(file.path(root,"metadata.tsv"))) {
  d <- read_tab("metadata")
  check(all(c("key","value") %in% names(d)) && !anyDuplicated(d$key) &&
        all(nzchar(trimws(d$value))), "metadata.tsv requires unique key and nonempty value")
  check(all(d$key %in% names(meta)), "Unrecognized metadata keys")
  meta[d$key] <- d$value
}
if (!grepl("\\bz\\b|z[- ]?score",meta[["matrix"]],ignore.case=TRUE))
  meta[["matrix"]] <- paste(meta[["matrix"]],"(row z)")
tables <- lapply(c("counts","matrix","effect","bubble"), read_tab)
ids <- tables[[1]]$id
check(length(ids)>=2, "At least two IDs are required")
numeric_block <- function(d) {
  check("id" %in% names(d) && all(nzchar(trimws(d$id))) && !anyDuplicated(d$id) &&
        setequal(d$id,ids) && ncol(d)>=2, "All four tables need identical unique nonempty IDs")
  x <- as.matrix(d[match(ids,d$id), names(d)!="id", drop=FALSE])
  suppressWarnings(storage.mode(x) <- "double")
  check(all(is.finite(x)), "All measurements must be finite numbers")
  x
}
counts <- numeric_block(tables[[1]])
features <- numeric_block(tables[[2]])
effects <- numeric_block(tables[[3]])
bubbles <- numeric_block(tables[[4]])
check(ncol(features)>=2, "Row z-scores require at least two columns")
check(all(counts>=0 & counts==floor(counts)) && all(is.finite(rowSums(counts)) & rowSums(counts)>0),
      "Counts must be nonnegative integers with positive row totals")
check(all(bubbles>=0), "Bubble values must be nonnegative")
check(setequal(colnames(effects), c("effect","lower","upper")) &&
      all(effects[,"lower"]<=effects[,"effect"] & effects[,"effect"]<=effects[,"upper"]),
      "effect.tsv requires lower <= effect <= upper")

# Constant rows have no z-score. Keep them in source order, outside the tree.
sd_row <- apply(features,1,sd)
constant <- sd_row==0
z <- (features-rowMeans(features))/sd_row
active <- which(!constant)
tree <- NULL
if (length(active)>1) {
  tree <- hclust(dist(z[active,,drop=FALSE]), method="average")
  active <- active[tree$order]
}
ord <- c(active,which(constant))
n <- length(ord)
m <- ncol(features)
k <- ncol(bubbles)
counts <- counts[ord,,drop=FALSE]
totals <- rowSums(counts)
z <- z[ord,,drop=FALSE]
effects <- effects[ord,,drop=FALSE]
bubbles <- bubbles[ord,,drop=FALSE]
ids <- ids[ord]
constant <- constant[ord]

ink <- "#182F40"
edge <- "#25343C"
cats <- c("#4085AA","#EDB464","#AB7CA5","#53A592","#D86C5A","#838BB9","#9DB665","#C98554")
check(ncol(counts)<=length(cats),"At most eight categories fit this layout")
cats <- cats[seq_len(ncol(counts))]
if (length(args)==3) {
  cats <- strsplit(args[3],",",fixed=TRUE)[[1]]
  check(length(cats)==ncol(counts) && all(grepl("^#[0-9A-Fa-f]{6}$",cats)),"Bad category palette")
}
scales <- jsonlite::fromJSON(Sys.getenv("BIOFIGURE_PANEL_STOPS","{}"))
div <- if(is.null(scales$matrix)) c("#29699E","#A3C9E3","#F9F5EF","#F1AE89","#B53645") else scales$matrix
seqcol <- if(is.null(scales$bubble)) c("#F3F9F5","#A3DFCD","#48AB9F","#075451") else scales$bubble
check(length(div)>=3 && length(div)%%2==1 && (is.null(scales$effect) || identical(scales$effect,div)), "Inconsistent signed scales")
scale_color <- function(values,colors) colorRampPalette(colors)(513)[1+round(512*values)]
palette <- data.frame(label=c(colnames(counts),paste0("row_z_",seq_along(div)),paste0("effect_",seq_along(div)),paste0("bubble_",seq_along(seqcol))),
                      color=c(cats,div,div,seqcol))
measure <- function(s,pt=7,face="plain") {
  systemfonts::string_width(s,family=font,size=pt,res=720,
                            weight=if(face=="bold")"bold" else "normal")*25.4/720
}
fmt <- function(x) vapply(x,function(y) format(signif(y,3),trim=TRUE,scientific=abs(y)>=1e5 ||
                                             (y!=0 && abs(y)<.001)), character(1))
title_width <- function(name) measure(meta[[name]],8,"bold")+6
id_width <- max(measure(c(ids,meta[["id"]]),8))
total_width <- max(measure(c(as.character(totals),"Total"),7))
check(id_width<29 && total_width<16, "IDs or totals too wide for the panel")
top <- 21
margin <- 3.5
bottom_space <- max(15,max(measure(c(colnames(features),colnames(bubbles)),7))+6)
minA <- max(56, 12+id_width+20+total_width+4, title_width("counts"))
minB <- max(if(any(constant)) 33 else 25,title_width("matrix"))
minC <- max(27,title_width("effect"))
minD <- max(31,4.7*k,title_width("bubble"))
space <- W-2*margin-minA-minC-12
cell <- min((H-top-bottom_space)/n,(space-minD)/m)
check(cell>=3.6 && space>=minB+minD, "Too many rows, columns or long labels for 183 x 145 mm")
bwidth <- max(minB,cell*m)
dwidth <- max(minD,min(cell*k,space-bwidth))
spare <- space-bwidth-dwidth
a0 <- margin
a1 <- a0+minA+.52*spare
b0 <- a1+4
b1 <- b0+bwidth
c0 <- b1+4
c1 <- c0+minC+.48*spare
d0 <- c1+4
d1 <- W-margin
bottom <- top+n*cell
y <- top+(seq_len(n)-.5)*cell
check(abs(d1-d0-dwidth)<1e-6, "Invalid bubble grid")

# All coordinates are millimetres from top left. Measure unrotated text runs.
objects <- labels <- list()
add <- function(g) objects[[length(objects)+1]] <<- g
u <- function(x) unit(x,"mm")
v <- function(y) u(H-y)
line <- function(x,y,x2,y2,col=ink,pt=.48)
  add(segmentsGrob(u(x),v(y),u(x2),v(y2),gp=gpar(col=col,lwd=pt/.75,lineend="butt")))
box <- function(x,y,w,h,fill,col=edge,pt=.46)
  add(rectGrob(u(x),v(y),u(w),u(h),gp=gpar(fill=fill,col=col,lwd=pt/.75,linejoin="mitre")))
dot <- function(x,y,r,fill)
  add(circleGrob(u(x),v(y),u(r),gp=gpar(fill=fill,col="#121C24",lwd=.52/.75)))
txt <- function(x,y,s,pt=7,j=.5,face="plain",angle=0) {
  s <- as.character(s)
  check(length(s)==1 && grepl("^[ -~]+$",s), "Use printable English labels")
  glyphs <- systemfonts::glyph_info(strsplit(s,"",fixed=TRUE)[[1]],family=font,size=pt,
                                   res=720,weight=if(face=="bold")"bold" else "normal")
  height <- (max(glyphs$y_bearing)+max(glyphs$height-glyphs$y_bearing))*25.4/720
  labels[[length(labels)+1]] <<- data.frame(panel=panel,text=s,x=x,y=y,pt=pt,just=j,face=face,
                                           angle=angle,width_mm=measure(s,pt,face),height_mm=height)
  add(textGrob(s,u(x),v(y),hjust=j,vjust=.5,rot=angle,
               gp=gpar(fontfamily=font,fontsize=pt,fontface=face,col=ink)))
}
heading <- function(code,x,end,name) {
  panel <<- code
  txt(x,5.3,code,11,0,"bold")
  size <- if (title_width(name)<=end-x) 8 else 7
  check(measure(meta[[name]],size,"bold")+5<end-x,paste("Shorten",name,"label"))
  txt(x+5,5.3,meta[[name]],size,0,"bold")
}

# Shared tree and proportional bars. The translucent joins align categories,
# not subjects or observed flows. Only whole bars receive an outline.
heading("A",a0,a1,"counts")
if (!is.null(tree)) {
  coords <- matrix(NA_real_,nrow(tree$merge),2)
  tip <- a0+8.5
  node <- function(i) if(i<0) c(tip,y[match(-i,tree$order)]) else coords[i,]
  for(i in seq_len(nrow(tree$merge))) {
    p <- node(tree$merge[i,1])
    q <- node(tree$merge[i,2])
    x <- tip-8*if(max(tree$height)>0) tree$height[i]/max(tree$height) else 0
    coords[i,] <- c(x,mean(c(p[2],q[2])))
    line(x,p[2],x,q[2])
    line(x,p[2],p[1],p[2])
    line(x,q[2],q[1],q[2])
  }
}
bar0 <- a0+12+id_width
common <- length(unique(totals))==1
bar1 <- if(common) a1 else a1-total_width-1.7
barh <- .60*cell
cuts <- bar0+(bar1-bar0)*t(apply(cbind(0,counts/totals),1,cumsum))
t <- seq(0,1,length.out=21)
smooth <- t*t*(3-2*t)
for (i in seq_len(n-1)) {
  yy <- y[i]+barh/2+t*(cell-barh)
  for (j in seq_along(cats)) {
    xs <- function(index) cuts[i,index]+smooth*(cuts[i+1,index]-cuts[i,index])
    add(polygonGrob(u(c(xs(j),rev(xs(j+1)))),v(c(yy,rev(yy))),
                    gp=gpar(fill=adjustcolor(cats[j],alpha.f=.4),col=NA)))
  }
}
key_x <- a0
key_y <- 11.6
for (j in seq_along(cats)) {
  box((cuts[,j]+cuts[,j+1])/2,y,cuts[,j+1]-cuts[,j],barh,cats[j],NA)
  name <- colnames(counts)[j]
  width <- 4.3+measure(name)
  if (key_x+width>a1) {
    key_x <- a0
    key_y <- key_y+5
  }
  check(key_y<19 && key_x+width<=a1,"Category legend too large for two lines")
  box(key_x+1.5,key_y,3,3,cats[j])
  txt(key_x+4.3,key_y,name,7,0)
  key_x <- key_x+width+3
}
box((bar0+bar1)/2,y,bar1-bar0,barh,NA)
for (i in seq_len(n)) {
  txt(bar0-1.8,y[i],ids[i],8,1)
  if(!common) txt(a1,y[i],totals[i],7,1)
}
axis_y <- bottom+1
txt(bar0-1.8,axis_y+3.2,meta[["id"]],7,1,"bold")
if (common) {
  if(key_y<15) txt(a0,16.2,paste("Total per row =",totals[1]),7,0)
  else txt(a0,axis_y+7,paste("Total per row =",totals[1]),7,0)
} else txt(a1,axis_y+3.2,"Total",7,1,"bold")
line(bar0,axis_y,bar1,axis_y)
for (q in c(0,.5,1)) {
  x <- bar0+(bar1-bar0)*q
  line(x,axis_y,x,axis_y+1)
  txt(x,axis_y+3.2,paste0(100*q,"%"),7,q)
}

column_label <- function(x,label,available) {
  if(measure(label)+.8<available) txt(x,axis_y+3.2,label,7)
  else txt(x,bottom+2,label,7,1,angle=90)
}
heading("B",b0,b1,"matrix")
zlim <- ceiling(max(c(1,abs(z[!constant,,drop=FALSE])))*10)/10
for (j in seq_len(m)) {
  x <- (b0+b1)/2+(j-(m+1)/2)*cell
  fills <- rep("#ECEFEE",n)
  fills[!constant] <- scale_color(.5+z[!constant,j]/(2*zlim),div)
  box(x,y,cell,cell,fills,"#888F93",.23)
  if (any(constant)) line(x-cell*.3,y[constant]+cell*.3,x+cell*.3,y[constant]-cell*.3,"#687682")
  column_label(x,colnames(features)[j],cell)
}
key0 <- b0+2.2
key1 <- b1-2.2-if(any(constant)) 13 else 0
check(key1-key0>10,"Too little space for the row z-score key")
if(length(active)) {
  box((key0+key1)/2,11.6,key1-key0,2.8,linearGradient(div,x1=0,y1=.5,x2=1,y2=.5),edge,.35)
  for(q in c(-1,0,1)) txt((key0+key1)/2+q*(key1-key0)/2,16.1,fmt(q*zlim))
}
if (any(constant)) {
  x <- if(length(active)) b1-5 else (b0+b1)/2
  box(x,11.6,3,3,"#ECEFEE","#888F93",.23)
  line(x-1,12.6,x+1,10.6,"#687682")
  txt(x,16.1,"Flat")
}

heading("C",c0,c1,"effect")
limit <- max(abs(effects))
if (limit==0) limit <- 1
mid <- (c0+c1)/2
mapx <- function(x) mid+(c1-c0-4)*x/(2*limit)
interval <- function(l,r,x,y,fill) {
  box((l+r)/2,y,r-l,.64,"#C8D8E2",edge,.32)
  line(l,y-.75,l,y+.75)
  line(r,y-.75,r,y+.75)
  dot(x,y,min(1.35,.26*cell),fill)
}
interval(mid-6,mid+6,mid,11.6,div[(length(div)+1)%/%2])
check(measure(meta[["interval"]])<c1-c0,"Shorten interval legend")
txt(mid,16.1,meta[["interval"]])
line(mid,top,mid,bottom,"#85949E",.45)
estimate <- effects[,"effect"]
scale <- max(abs(estimate))
fill <- scale_color(if(scale>0) .5+estimate/(2*scale) else rep(.5,n),div)
interval(mapx(effects[,"lower"]),mapx(effects[,"upper"]),mapx(estimate),y,fill)
line(mapx(-limit),axis_y,mapx(limit),axis_y)
for(tick in c(-limit,0,limit)) {
  x <- mapx(tick)
  line(x,axis_y,x,axis_y+1)
  txt(x,axis_y+3.2,fmt(tick))
}

heading("D",d0,d1,"bubble")
maximum <- max(bubbles)
draw_bubble <- function(x,y,value) {
  if (value==0) {
    add(polygonGrob(u(x+c(0,.61,0,-.61)),v(y+c(-.61,0,.61,0)),
         gp=gpar(col="#516879",fill="white",lwd=.40/.75)))
  } else {
    fraction <- value/maximum
    dot(x,y,min(2.65,.39*cell,.4*dwidth/k)*sqrt(fraction),scale_color(fraction,seqcol))
  }
}
for(j in seq_len(k)) {
  x <- d0+(j-.5)*dwidth/k
  for(i in seq_len(n)) draw_bubble(x,y[i],bubbles[i,j])
  column_label(x,colnames(bubbles)[j],dwidth/k)
}
keys <- unique(c(0,maximum/4,maximum/2,maximum))
if (max(measure(fmt(keys)))+1>dwidth/length(keys)) keys <- unique(c(0,maximum/2,maximum))
if (max(measure(fmt(keys)))+1>dwidth/length(keys)) keys <- unique(c(0,maximum))
for(i in seq_along(keys)) {
  x <- d0+(d1-d0)*(i-.5)/length(keys)
  draw_bubble(x,11.6,keys[i])
  txt(x,16.5,fmt(keys[i]))
}

labels <- do.call(rbind,labels)
check(all(labels$x>0 & labels$x<W & labels$y>0 & labels$y<H), "Label outside canvas")
layout <- data.frame(id=ids,rank=seq_len(n),y_mm=y,total=totals,constant=constant,effects)
picture <- gTree(children=do.call(gList,objects))
dir.create(out,recursive=TRUE,showWarnings=FALSE)
script <- sub("^--file=","",grep("^--file=",commandArgs(FALSE),value=TRUE)[1])
source(file.path(dirname(normalizePath(script)),"figure_style.R"))
pdf <- file.path(out,"Aligned.pdf")
face <- bf_font(font)
invisible(bf_validate_publication_size(W,H,"double-column"))
bf_pdf_open(pdf,W,H,face)
grid.newpage()
grid.draw(picture)
invisible(dev.off())
invisible(bf_pdf_finalize(pdf,face,W,H))
status <- system2("pdftoppm",c("-r","360","-png","-singlefile",shQuote(pdf),shQuote(file.path(out,"Aligned"))))
check(status==0,"PDF rasterization failed")
write_tab <- function(data,name) write.table(data,file.path(out,name),sep="\t",row.names=FALSE,quote=FALSE)
write_tab(layout,"order.tsv")
write_tab(labels,"labels.tsv")
write_tab(palette,"palette.tsv")
writeLines(c(sprintf("Size %g x %g mm, square cell %.8g mm",W,H,cell),
             "Row z-score (sample SD), Euclidean distance, average linkage. Constants appended separately.",
             "Adjacent rows linked by category proportions only. The joins do not encode flows.",
             "Effects and limits supplied by input. The colors encode signed estimates.",
             "Bubble area and color encode the same nonnegative value. An open diamond denotes zero.",
             capture.output(sessionInfo())),file.path(out,"runtime.txt"))
