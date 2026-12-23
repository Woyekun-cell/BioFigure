# Michoud et al. Nature Microbiology (2025) Fig. 3a. DOI 10.1038/s41564-024-01874-9
# Run: Rscript metabolism.R   (optional arguments: data_folder output_folder)
# Requires ComplexHeatmap, grid, ragg, systemfonts and Arial.
# Source Data Fig. 3a: mean_tax in percent, no row scaling, no imputation.
# Author code: github.com/michoug/VanishingGlaciersRcode/blob/main/R/Fig_3a_heatmapMarkerGene.R
# The published subset and block order were matched to the figure. Class labels
# retain the inventory totals. They should not be used to recompute proportions.
# Gene_name and Pathway_small are the source fields. block and display_gene
# reproduce the condensed panel groupings, including pmoA-amoA shown as amoA.
suppressPackageStartupMessages(library(ComplexHeatmap))
library(grid)
folder <- function() {
  opt <- grep("^--file=",commandArgs(FALSE),value=TRUE)
  if (length(opt)) dirname(normalizePath(sub("^--file=","",opt[1]))) else getwd()
}
plot_metabolism <- function(input=folder(),output=input) {
  font <- "Arial"
  if (!any(systemfonts::system_fonts()$family==font)) stop("Install Arial before rendering.")
  dat <- read.csv(file.path(input,"markers.csv"),stringsAsFactors=FALSE,check.names=FALSE)
  dat <- dat[order(dat$gene_order,dat$class_order),]
  taxa <- unique(dat[c("class_order","Class")])
  genes <- unique(dat[c("gene_order","Gene_name","display_gene","block_order","block","Metabolism")])
  nr <- nrow(taxa); nc <- nrow(genes)
  stopifnot(!anyDuplicated(dat[c("Class","Gene_name")]), !anyDuplicated(taxa$Class),
            !anyDuplicated(genes$Gene_name), identical(taxa$class_order,seq_len(nr)),
            identical(genes$gene_order,seq_len(nc)), nrow(dat)==nr*nc,
            identical(unique(genes$block_order),1:13), !is.unsorted(genes$block_order),
            all(is.finite(dat$mean_tax) & dat$mean_tax>=0 & dat$mean_tax<=100))
  mat <- matrix(dat$mean_tax,nrow=nr,dimnames=list(taxa$Class,genes$Gene_name))
  palette <- c("Carbon metabolism/autotrophic pathways"="#245C99",
               "Nitrogen metabolism"="#C23864","Sulfur metabolism"="#008574",
               "CO-Oxidation"="#8554A0")
  ink <- "#182832"; secondary <- "#34404B"
  stopifnot(all(genes$Metabolism %in% names(palette)))
  blocks <- factor(genes$block_order,levels=1:13)
  gr <- match(genes$Metabolism,names(palette))
  groups <- gr[!duplicated(blocks)]
  ramps <- lapply(palette,function(color) colorRamp(c("#FFFFFF",color),space="Lab"))
  color <- function(z,m) {
    v <- ramps[[m]](z/100)
    ifelse(z==0,"#FFFFFF",rgb(v[,1],v[,2],v[,3],maxColorValue=255))
  }
  fill <- matrix("#FFFFFF",nr,nc)
  for(j in seq_len(nc)) fill[,j] <- color(mat[,j],gr[j])
  mm <- function(x) unit(x,"mm")
  W <- 183; H <- 98; left <- 30; top <- 14.6; gap <- 1.125
  side <- min(2.16,(166.65-left-12*gap)/nc,64.8/nr)
  if (side < 2.15) stop("This panel needs more room for readable square cells.")
  bw <- nc*side+12*gap; bh <- nr*side
  starts <- left+c(0,cumsum(as.numeric(table(blocks))[-13]*side+gap))
  widths <- as.numeric(table(blocks))*side
  centers <- starts+widths/2
  headings <- c("3-HP/4-HB\npathway","Calvin\ncycle","Formaldehyde\nassimilation",
                "Reductive\ncitrate cycle","Ammonia\noxidation","Assimilatory\nnitrate reduction",
                "Dissimilatory\nnitrate reduction","Denitrification","Urea\nmetabolism",
                "Sulfate\nreduction","Sulfite\noxidation","Thiosulfate\noxidation (SOX)","CO\noxidation")
  label <- function(x,y,txt,size=6.5,adj="centre",angle=0,col=ink) {
    grid.text(txt,mm(x),mm(H-y),just=c(adj,"centre"),rot=angle,
              gp=gpar(fontfamily=font,fontsize=size,col=col,lineheight=.94))
  }
  seg <- function(x,y,x1,y1,col,lwd) grid.segments(mm(x),mm(H-y),mm(x1),mm(H-y1),
                               gp=gpar(col=col,lwd=lwd,lineend="butt"))
  draw <- function(ext) {
    grid.newpage()
    pushViewport(viewport(x=mm(left),y=mm(H-top),width=mm(bw),height=mm(bh),just=c("left","top")))
    ht <- Heatmap(mat,name="MAGs",width=mm(bw),height=mm(bh),
       cluster_rows=FALSE,cluster_columns=FALSE,cluster_column_slices=FALSE,
       row_order=seq_len(nr),column_order=seq_len(nc),column_split=blocks,
       column_gap=mm(gap),column_title=NULL,row_title=NULL,show_row_names=FALSE,
       show_column_names=FALSE,show_heatmap_legend=FALSE,use_raster=FALSE,
       rect_gp=gpar(type="none"),border=FALSE,col=c("white","#245C99"),
       layer_fun=function(j,i,x,y,width,height,fill_colour) {
         grid.rect(x,y,width,height,gp=gpar(fill=fill[cbind(i,j)],col="#8C969F",lwd=.29))
       })
    shown <- ComplexHeatmap::draw(ht,newpage=FALSE,padding=mm(rep(0,4)))
    orders <- ComplexHeatmap::column_order(shown)
    stopifnot(identical(as.integer(unlist(orders)),seq_len(nc)),
              identical(as.integer(ComplexHeatmap::row_order(shown)),seq_len(nr)))
    # Measure each actual slice on both devices, excluding annotation space.
    measurements <- new.env()
    for (k in seq_along(orders)) {
      ComplexHeatmap::decorate_heatmap_body("MAGs",column_slice=k, {
        w <- convertWidth(unit(1,"npc"),"mm",valueOnly=TRUE)
        h <- convertHeight(unit(1,"npc"),"mm",valueOnly=TRUE)
        n <- length(orders[[k]])
        stopifnot(abs(w/n-h/nr)<.001,abs(h/nr-side)<.001)
        measurements[[as.character(k)]] <- data.frame(panel_id=sprintf("block%02d",k),rows=nr,columns=n,
           matrix_rows=nr,matrix_columns=nc,body_width_mm=w,body_height_mm=h,
           cell_width_mm=w/n,cell_height_mm=h/nr,measurement_method="final_body_viewports_mm")
      })
    }
    if(nzchar(Sys.getenv("BF_MEASURE_PREFIX"))) write.csv(do.call(rbind,mget(as.character(seq_along(orders)),measurements)),
                 paste0(Sys.getenv("BF_MEASURE_PREFIX"),ext,".csv"),row.names=FALSE)
    upViewport(0)
    label(left-1.05,top+(seq_len(nr)-.5)*side,taxa$Class,6.1,adj="right")
    xc <- left+(seq_len(nc)-.5)*side+(genes$block_order-1)*gap
    seg(xc,top+bh,xc,top+bh+.65,"#58646F",.4)
    label(xc+.12,top+bh+1.35,genes$display_gene,6.1,adj="right",angle=64)
    for(k in 1:13) {
      high <- k%%2==1
      x <- centers[k]
      seg(starts[k],top-.66,starts[k]+widths[k],top-.66,palette[groups[k]],1.15)
      if (high) seg(x,6.75,x,top-.72,"#919CA3",.4)
      label(x,if(high) 3.93 else if(k==8) 11.22 else 10.13,headings[k])
    }
    # One shared 0-100 percent legend. Four parallel strips follow the groups.
    x <- left+bw+3.1; y <- top+bh/2-7; len <- 16.5; sw <- 1.14
    label(x+5.05,y-3,"MAGs (%)",5.5,col=secondary)
    for(k in 1:4) {
      u <- seq(100,0,length.out=121)
      grid.rect(mm(x+(k-1)*(sw+.12)),mm(H-y-len*(1-u/100)),mm(sw),mm(len/120+.012),
                just=c("left","centre"),gp=gpar(col=NA,fill=color(u,k)))
    }
    at <- y+len*(0:4)/4
    seg(x+5,at,x+5.57,at,"#687179",.43)
    label(x+6.05,at,c("100","75","50","25","0"),5.5,adj="left",col=secondary)
  }
  dir.create(output,showWarnings=FALSE,recursive=TRUE)
  for(ext in c("png","pdf")) {
    file <- file.path(output,paste0("metabolism.",ext))
    if(ext=="png") ragg::agg_png(file,width=W,height=H,units="mm",res=600,background="white")
    else if(capabilities("aqua")) quartz(type="pdf",file=file,width=W/25.4,height=H/25.4,family=font,bg="white")
    else cairo_pdf(file,width=W/25.4,height=H/25.4,family=font,bg="white")
    tryCatch(draw(ext),finally=dev.off())
  }
}
if(sys.nframe()==0) do.call(plot_metabolism,as.list(commandArgs(TRUE)))
