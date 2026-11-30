#!/usr/bin/env Rscript
# Draw Figure 1 of Zhang, Johnson et al. (Nature Communications, 2023).
# BioFigure R redraw from the deposited 500-kb display tables.
# Paper and figure: https://doi.org/10.1038/s41467-023-40407-6 (CC BY 4.0).
# Source data and configuration: PattersonWeedLab/Eindica_Subtel_EPSPS_CNV,
# commit f7074831e01f8e4f20f5edfc5e3348083c564ecb. See author-BSD-2-Clause.txt.
# Run: Rscript --vanilla draw_eindica_fig1.R [output_directory]
# Install circlize, ggplot2, gridGraphics, cowplot, ragg, systemfonts,
# RColorBrewer, Arial and Ghostscript. The PDF embeds the installed Arial faces.

file_arg <- grep("^--file=", commandArgs(), value = TRUE)
if (length(file_arg) != 1L) stop("Run this script with Rscript.")
input_dir <- dirname(normalizePath(sub("^--file=", "", file_arg)))
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) stop("Usage: Rscript draw_eindica_fig1.R [output_directory]")
output_dir <- if (length(args)) args[1L] else file.path(input_dir, "replay-output")

suppressPackageStartupMessages({
  library(circlize)
  library(ggplot2)
  library(grid)
  library(gridGraphics)
  library(cowplot)
})
font_family <- "Arial"
faces <- systemfonts::match_fonts(font_family, weight = c("normal", "bold", "normal", "bold"),
                                  italic = c(FALSE, FALSE, TRUE, TRUE))
fonts <- systemfonts::font_info(path = faces$path, index = faces$index)
arial_names <- c("ArialMT", "ArialMT-Bold", "ArialMT-Italic", "ArialMT-BoldItalic")
alternate_names <- c("ArialMT", "Arial-BoldMT", "Arial-ItalicMT", "Arial-BoldItalicMT")
if (!all(fonts$family == font_family) ||
    !(identical(fonts$name, arial_names) || identical(fonts$name, alternate_names))) {
  stop("The four Arial faces are required.")
}
gs <- Sys.which("gs")
if (!nzchar(gs)) gs <- Sys.which("gswin64c")
if (!nzchar(gs)) stop("Ghostscript is required for vector PDF output.")
metrics <- grDevices::pdfFonts()[["ArialMT"]]
if (is.null(metrics)) stop("The R grDevices ArialMT font metrics are required.")
grDevices::pdfFonts(Arial = metrics)
options(device = function(...) grDevices::pdf(file = NULL, ...))

d <- read.csv(file.path(input_dir, "fig1.csv"))
d$displayed <- as.logical(d$displayed)
k <- read.table(file.path(input_dir, "chromosomes.txt"), stringsAsFactors = FALSE)
names(k) <- c("type", "dash", "chr", "label", "start", "end", "color")
stopifnot(nrow(k)==9,all(k$start==0),sum(k$end)==509878742,nrow(d)==7275)
for(t in c('gene','other','gypsy','copia'))stopifnot(nrow(d[d$track==t&d$displayed,])==1024)
stopifnot(nrow(d[d$track=='te_author_layers',])==3072,sum(!d$displayed)==107)
# Source TE_total is a concatenation of Copia, other and Gypsy layers, not a sum.
# Preserve its source paint order. This is a visual reproduction, not a corrected total.
te<-d[d$track=='te_author_layers',];stopifnot(all(table(paste(te$chromosome,te$start,te$end))==3))
W <- 180
H <- 170
Rmm<-74.5
cx<-87
cy<-84
xlim<-c(-cx/Rmm,(W-cx)/Rmm);ylim<-c(-cy/Rmm,(H-cy)/Rmm)
lengths<-setNames(k$end,k$chr)
gap<-360*.01/1.13
inner<-1207.5/1237.5
chrcol<-c('#996600','#666600','#99991E','#CC0000','#FF0000','#FF00CC','#FFCCCC','#FF9900','#FFCC00')
pal_gene<-RColorBrewer::brewer.pal(9,'YlGnBu');pal_te<-RColorBrewer::brewer.pal(9,'YlOrRd')
linecol<-c(other='#000000',gypsy='#FB6A4A',copia='#6BAED6')
# RGB values are the actual author SVG resolved colors, not generic R named red/blue.
texts<-data.frame()
radial<-data.frame()
native_metrics<-list()
add_text<-function(label,x,y,size,angle=0,hjust=.5,vjust=.5,face='bold',color='#000000',role='axis_text'){
 texts<<-rbind(texts,data.frame(label=label,x=cx+x*Rmm,y=cy+y*Rmm,size_pt=size,angle=angle,hjust=hjust,vjust=vjust,face=face,color=color,role=role))
}
xy<-function(theta,r){cbind(x=r*cos(theta*pi/180),y=r*sin(theta*pi/180))}
# Source circle angles derive analytically from the config: relative gaps .01,
# last gap 5 times default, 82 degree start; no equal-angle approximation.
angles<-data.frame(chr=k$chr,start=82-c(0,cumsum(head(k$end/sum(k$end)*360/1.13+gap,-1))))
angles$end<-angles$start-k$end/sum(k$end)*360/1.13
angle_at<-function(chr,x){i<-match(chr,k$chr);angles$start[i]-(angles$start[i]-angles$end[i])*x/k$end[i]}
source_px_to_lwd<-function(px) px*(Rmm/1237.5)*72/25.4/.75
text_pt <- list(axis_text = 6.5, strip_text = 19.5,
                annotation_text = 8.6666667, panel_label = 13)
native_draw<-function(){
 circos.clear();par(mar=c(0,0,0,0),xaxs='i',yaxs='i',family=font_family,ps=12,xpd=NA)
 circos.par(start.degree=82,gap.after=c(rep(gap,8),5*gap),track.margin=c(0,0),cell.padding=c(0,0,0,0),points.overflow.warning=FALSE,canvas.xlim=xlim,canvas.ylim=ylim,unit.circle.segments=1800)
 circos.initialize(factors=factor(k$chr,levels=k$chr),xlim=cbind(k$start,k$end))
 circos.trackPlotRegion(ylim=c(0,1),track.height=1-inner,bg.border=NA,panel.fun=function(x,y){
  chr<-CELL_META$sector.index;i<-match(chr,k$chr)
  circos.rect(0,0,k$end[i],1,col=chrcol[i],border='#000000',lwd=source_px_to_lwd(2))
 })
 # All plot radii in the original config refer to the INNER ideogram radius.
 track<-function(id,r0,r1,panel){
  prev<-get.cell.meta.data('cell.bottom.radius',sector.index=k$chr[1])
  top<-r1*inner
  bottom<-r0*inner
  circos.trackPlotRegion(ylim=c(0,1),track.height=top-bottom,track.margin=c(0,prev-top),bg.border=NA,panel.fun=panel)
  radial<<-rbind(radial,data.frame(track=id,r0_native=bottom,r1_native=top,width_mm=(top-bottom)*Rmm))
 }
 track('gene',.82,.97,function(x,y){
  chr<-CELL_META$sector.index;a<-d[d$track=='gene'&d$chromosome==chr,]
  cols<-pal_gene[pmin(9,pmax(1,floor(a$value/.8*9)+1))]
  circos.rect(a$start,0,a$end,1,col=cols,border=cols,lwd=source_px_to_lwd(1))
 })
 track('te_lines',.64,.79,function(x,y){
  chr<-CELL_META$sector.index
  for(z in seq(0,1,.1))circos.lines(c(0,lengths[[chr]]),c(z,z),col='#BDBDBD',lwd=source_px_to_lwd(2))
  for(t in c('other','gypsy','copia')){
   a<-d[d$track==t&d$chromosome==chr,]
   circos.lines((a$start+a$end)/2,pmin(1,pmax(0,a$value/.5)),col=linecol[[t]],lwd=source_px_to_lwd(4))
  }
 })
 track('te_author_ring',.46,.61,function(x,y){
  chr<-CELL_META$sector.index;a<-te[te$chromosome==chr,]
  cols<-pal_te[pmin(9,pmax(1,floor(a$value/.55*9)+1))]
  circos.rect(a$start,0,a$end,1,col=cols,border=cols,lwd=source_px_to_lwd(1))
 })
 # Axis tick positions are chromosome coordinates, outside native ideogram radius.
 for(i in seq_len(nrow(k))){
  chr<-k$chr[i];ticks<-seq(0,k$end[i],1e6);theta<-angle_at(chr,ticks)
  major<-ticks%%5e6==0;sz<-ifelse(ticks%%10e6==0,24,ifelse(major,20,10))/1237.5
  p0<-xy(theta,1);p1<-xy(theta,1+sz)
  segments(p0[,1],p0[,2],p1[,1],p1[,2],lwd=source_px_to_lwd(3),col='black')
 }
 # Native rectangular highlight markers match original source coordinates.
 hi<-read.table(text=readLines(file.path(input_dir, 'highlights_epsps.txt'),warn=FALSE),stringsAsFactors=FALSE)
 for(i in seq_len(nrow(hi))){
  a<-angle_at(hi[i,1],hi[i,2]);b<-angle_at(hi[i,1],hi[i,3]);tt<-seq(a,b,length.out=8)
  q<-rbind(xy(tt,inner),xy(rev(tt),1287.5/1237.5));polygon(q[,1],q[,2],col='#969696',border=c('#FB6A4A','#6BAED6')[i],lwd=source_px_to_lwd(1))
 }
 native_metrics<<-list(usr=par('usr'),pin=par('pin'),angle_start=angles$start,angle_end=angles$end)
 circos.clear()
}
# Vector capture preserves all polygons and lines. No rasterized source or panel.
native<-grid.grabExpr(gridGraphics::grid.echo(native_draw),width=W/25.4,height=H/25.4,warn=0)
stopifnot(max(abs(native_metrics$usr-c(xlim,ylim)))<1e-10)
# Source typography: tangent-facing chromosome IDs, radial coordinate values.
for(i in seq_len(nrow(k))){
 th<-((mean(c(angles$start[i],angles$end[i]))+180)%%360)-180;q<-xy(th,1382.5/1237.5)
 # Reserve 1.2 mm extra left space for the full rotated Arial glyph bounding box.
 if(i==7)q[1,1]<-q[1,1]+1.2/Rmm
 # Labels follow source clockwise tangent and retain strong 3:1 hierarchy.
 add_text(k$label[i],q[1,1],q[1,2],text_pt$strip_text,angle=if(th<0)th+90 else th-90,role='strip_text')
 for(t in seq(0,k$end[i],5e6)){
  th<-angle_at(k$chr[i],t);q<-xy(th,(1237.5+32)/1237.5)
  # Readable radial labels: outward to the right, reversed on left semicircle.
  theta<-((th+180)%%360)-180;ang<-if(theta>90||theta< -90)theta+180 else theta
  hj<-if(theta>90||theta< -90)1 else 0
  add_text(as.character(t/1e6),q[1,1],q[1,2],text_pt$axis_text,angle=ang,hjust=hj)
 }
}
# Published a-d labels added in Inkscape by authors, restored from the publication.
for(j in seq_len(4))add_text(paste0(letters[j],'.'),0,c(1.02,.895,.715,.535)[j]*inner,text_pt$panel_label,role='panel_label')
lab<-read.table(text=readLines(file.path(input_dir, 'labels_epsps.circos.txt'),warn=FALSE),stringsAsFactors=FALSE)
for(i in seq_len(nrow(lab))){
 th<-angle_at(lab[i,1],mean(c(lab[i,2],lab[i,3])));q<-xy(th,1293/1237.5)
 q[1,2]<-q[1,2]+c(.012,-.018)[i]
 add_text(lab[i,4],q[1,1],q[1,2],text_pt$annotation_text,angle=th,hjust=0,face='bold.italic',color=c('#FB6A4A','#6BAED6')[i],role='annotation_text')
}
# Native capture contains no text. Every actual label is a separately inspected layer.
p<-cowplot::ggdraw(native)+geom_text(data=texts,aes(x=x/W,y=y/H,label=label,angle=angle,hjust=hjust,vjust=vjust,color=color,fontface=face,size=size_pt),family=font_family,inherit.aes=FALSE)+scale_size_identity()+scale_color_identity()+theme(text=element_text(family=font_family,size=6.5),plot.margin=margin(0,0,0,0,'mm'),plot.background=element_rect(fill='white',colour=NA))
# geom_text uses millimetres for size, convert from declared points.
p$layers[[length(p$layers)]]$data$size_pt<-texts$size_pt*25.4/72.27

dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
output_dir <- normalizePath(output_dir, mustWork = TRUE)

ragg::agg_png(file.path(output_dir, "eindica-fig1.png"),
              width = W, height = H, units = "mm", res = 300, background = "white")
grid::grid.draw(ggplot2::ggplotGrob(p))
invisible(grDevices::dev.off())

write_vector_pdf <- function(path) {
  unembedded <- tempfile(fileext = ".pdf")
  embedded <- tempfile(tmpdir = dirname(path), fileext = ".pdf")
  fontmap <- tempfile()
  on.exit(unlink(c(unembedded, embedded, fontmap)))
  grDevices::pdf(unembedded, width = W / 25.4, height = H / 25.4,
                 family = font_family, bg = "white", useDingbats = FALSE)
  print(p)
  invisible(grDevices::dev.off())
  font_paths <- normalizePath(faces$path, winslash = "/")
  hex_path <- vapply(font_paths, function(path) {
    paste(sprintf("%02x", as.integer(charToRaw(enc2utf8(path)))), collapse = "")
  }, character(1))
  writeLines(paste0("/", fonts$name, " <", hex_path, "> ;"), fontmap)
  args <- c("-q", "-dNOPAUSE", "-dBATCH", "-dNOPLATFONTS", "-sDEVICE=pdfwrite",
            paste0("--permit-file-read=", c(font_paths, fontmap)),
            "-dAutoRotatePages=/None", "-dEmbedAllFonts=true", "-dSubsetFonts=true",
            paste0("-sFONTMAP=", fontmap),
            paste0("-dDEVICEWIDTHPOINTS=", format(W * 72 / 25.4, digits = 16, trim = TRUE)),
            paste0("-dDEVICEHEIGHTPOINTS=", format(H * 72 / 25.4, digits = 16, trim = TRUE)),
            "-dFIXEDMEDIA", paste0("-sOutputFile=", embedded),
            "-c", "<< /NeverEmbed [] >> setdistillerparams", "-f", unembedded)
  result <- system2(gs, shQuote(args), stdout = TRUE, stderr = TRUE)
  if (!is.null(attr(result, "status")) || !file.exists(embedded) ||
      any(grepl("substitut|can.t find|not found|invalidfont", result, ignore.case = TRUE))) {
    stop("Arial embedding failed. ", paste(result, collapse = "\n"))
  }
  query <- paste("/Ctx << >> .PDFInit def FigureFile (r) file Ctx .PDFStream",
                 "Ctx 0 .PDFPageInfoExt /Fonts get",
                 "{ dup /BaseFont get 64 string cvs print (|) print /Embedded get == } forall",
                 "Ctx .PDFClose quit")
  report <- system2(gs, shQuote(c("-q", "-dNODISPLAY", paste0("--permit-file-read=", embedded),
                                  paste0("-sFigureFile=", embedded), "-c", query)),
                    stdout = TRUE, stderr = TRUE)
  names <- sub("^[A-Z]{6}\\+", "", sub("\\|true$", "", report))
  if (!is.null(attr(report, "status")) || !length(names) || !all(names %in% fonts$name)) {
    stop("The rendered PDF does not contain embedded Arial text.")
  }
  if (!file.copy(embedded, path, overwrite = TRUE)) stop("Cannot save the rendered PDF.")
}
write_vector_pdf(file.path(output_dir, "eindica-fig1.pdf"))
