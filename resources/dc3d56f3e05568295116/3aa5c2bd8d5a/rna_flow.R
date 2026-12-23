# Hikmet et al., Nature Communications (2026), Fig. 1B. doi:10.1038/s41467-026-71692-6
# Rscript rna_flow.R [input_directory] [output_directory]
# Packages: ggplot2, ggalluvial, grid, systemfonts, ragg. Font: Arial.
# Author code: https://github.com/LindskogLab/Spatial-map-of-cilia-associated-proteins-in-the-human-fallopian-tube/blob/main/FT_proteome_figures.R#L217-L296
# Source Data, Source_data_Figures_1B_1C_2A_2C_5A_6A.tsv. One row per gene.
# genes.csv retains the authors' first maximum (ties in original order) from
# columns 16:65 and 66:146 separately, substituting 0 for NA only for ranking.
# Example: C1QTNF8 -> Fallopian tube and GJB7 -> Ciliated cells. Five author
# overrides affect cell labels only. An entirely missing peak remains NA.
# Each column is a classification of the same genes, not a time series.
suppressPackageStartupMessages({ library(ggplot2); library(ggalluvial); library(grid) })
W <- 120; H <- 157
folder <- function() {
  arg <- grep("^--file=", commandArgs(FALSE), value=TRUE)
  if(length(arg)) dirname(normalizePath(sub("^--file=", "", arg[1]))) else getwd()
}
render_figure <- function(input=folder(), output=input) {
  font <- "Arial"
  if (!any(systemfonts::system_fonts()$family==font)) stop("Install Arial and rerun.")
  if (!dir.exists(output)) dir.create(output,recursive=TRUE)
  ink <- "#182634"
  # All layout coordinates are measured in mm from the top left.
  at <- function(x,y,w,h) viewport(x=unit(x,"mm"),y=unit(H-y,"mm"),
      width=unit(w,"mm"),height=unit(h,"mm"),just=c("left","top"))
  text_at <- function(label,x,y,size=8,col=ink,just="centre") {
    grid.text(label,unit(x,"mm"),unit(H-y,"mm"),just=c(just,"centre"),
              gp=gpar(fontfamily=font,fontsize=size,col=col,lineheight=1.06))
  }
  stem <- "rna_flow"
  g <- read.csv(file.path(input,"genes.csv"),stringsAsFactors=FALSE)
  stopifnot(nrow(g)>0, !anyNA(g$ensg_id), !anyDuplicated(g$ensg_id), !anyDuplicated(g$source_row))
  g <- g[order(g$source_row),]
  fix <- c(ENSG00000275163="Not detected",CCDC103="Not detected",ENSG00000286022="Not detected",
           PRRT1B="Not detected",ENSG00000289723="Not available")
  ix <- g$Gene %in% names(fix)
  stopifnot(all(g$author_override==ix),all(g$Cell_types[ix]==fix[g$Gene[ix]]))
  # Explicit factors preserve the source's top-to-bottom order on all axes.
  ordered_axis <- function(x,r) {
    z <- unique(data.frame(x=x,r=r))
    stopifnot(!anyNA(z), !anyDuplicated(z$x), !anyDuplicated(z$r))
    factor(x,levels=z$x[order(z$r)])
  }
  g$RNA_specificity <- ordered_axis(g$RNA_specificity,g$rna_order)
  g$Tissues <- ordered_axis(g$Tissues,g$tissue_order)
  g$Cell_types <- ordered_axis(g$Cell_types,g$cell_order)
  # Tissue groups follow the HPA groupings in the source. The palette is
  # keyed by name so sorting or omitting a gene cannot shift adjacent fills.
  tissue <- list(
    "Adipose"="Adipose tissue", "Bone marrow\nand lymphoid"=c("Spleen","Thymus"),
    "Brain and eye"=c("Spinal cord","Hypothalamus","Cerebellum","Retina","Cerebral cortex","Basal ganglia","Choroid plexus"),
    "Endocrine"=c("Pituitary gland","Parathyroid gland","Adrenal gland"),
    "Female tissues"=c("Ovary","Breast","Cervix","Endometrium","Fallopian tube"),
    "Gastrointestinal"=c("Duodenum","Stomach","Small intestine"),
    "Kidney and\nurinary bladder"=c("Urinary bladder","Kidney"), "Liver"="Liver",
    "Male tissues"=c("Epididymis","Testis"), "Muscle"="Skeletal muscle",
    "Proximal digestive"="Salivary gland", "Respiratory"="Lung")
  key <- c("#91D1C2","#B44368","#F1BD4B","#8976B2","#F39480","#397CB6",
           "#D48A32","#BFC0DE","#77C8DC","#9F7158","#EFBEC7","#318675")
  tissue_col <- setNames(rep(key,lengths(tissue)),unlist(tissue,use.names=FALSE))
  rna_col <- c("Tissue enhanced"="#435388","Group enriched"="#087F79","Tissue enriched"="#A64165")
  cell <- list(
    "#285B79"=c("Ciliated cells","Secretory cells","Proximal enterocytes","Glandular and luminal cells",
                "Prostatic glandular cells","Distal enterocytes"),
    "#77C8DC"=c("Early spermatids","Late spermatids","Spermatocytes","Oocytes"),
    "#F1BD4B"=c("Astrocytes","Inhibitory neurons","Oligodendrocyte precursor cells",
                "Excitatory neurons","Oligodendrocytes","Rod photoreceptor cells","Bipolar cells"),
    "#438D9D"=c("Mesothelial cells","AT2 cells","Distal tubular cells","Ductal cells",
                "Granulosa cells","Proximal tubular cells","Sertoli cells"),
    "#F39480"=c("Endometrial stromal cells","Syncytiotrophoblasts","Breast glandular cells","Cytotrophoblasts"),
    "#B44368"=c("Monocytes","Dendritic cells","Granulocytes","Plasma cells"),
    "#9F7158"="Smooth muscle cells", "#8976B2"=c("Leydig cells","Enteroendocrine cells"),
    "#62A77F"=c("Ovarian stromal cells","Peritubular cells"), "#EFBEC7"="Basal squamous epithelial cells",
    "#C39954"="Schwann cells", "#A5ACB2"="Not detected", "#D9DEE3"="Not available")
  colours <- c(rna_col,tissue_col,setNames(rep(names(cell),lengths(cell)),unlist(cell,use.names=FALSE)))
  stopifnot(all(c(levels(g$Tissues),levels(g$Cell_types),levels(g$RNA_specificity)) %in% names(colours)))
  n <- nrow(g); bw <- .52
  p <- ggplot(g,aes(axis1=RNA_specificity,axis2=Tissues,axis3=Cell_types)) +
    geom_flow(aes(fill=Tissues),curve_type="sigmoid",segments=80,width=bw-.015,
              alpha=.54,colour="transparent",reverse=TRUE) +
    geom_stratum(aes(fill=after_stat(stratum)),width=bw,colour="white",linewidth=.105,reverse=TRUE) +
    scale_x_continuous(limits=c(1-bw/2,3+bw/2),expand=c(0,0)) +
    scale_y_continuous(limits=c(0,n),expand=c(0,0)) +
    scale_fill_manual(values=colours,guide="none") + theme_void(base_family=font)
  built <- ggplot_build(p)
  strata <- built$data[[2]]
  flows <- built$data[[1]]
  stopifnot(all(tapply(strata$count,strata$x,sum)==n), all(tapply(flows$count,list(flows$x,flows$flow),sum,default=0) %in% c(n,0)))
  # Older ggalluvial versions silently remove a ribbon if colour=NA.
  # Keep its border transparent, and require both ends of every observed link.
  npair <- function(a,b) nrow(unique(data.frame(a=a,b=b)))
  links <- npair(g$RNA_specificity,g$Tissues)+npair(g$Tissues,g$Cell_types)
  stopifnot(nrow(flows)==2*links,all(complete.cases(flows)))
  major <- c(names(rna_col),"Choroid plexus","Testis","Fallopian tube",
             "Ciliated cells","Early spermatids","Late spermatids","Secretory cells")
  left <- 2.5; top <- 8; wid <- 115; ht <- 129.5
  xpos <- function(v) left+wid*(v-1+bw/2)/(2+bw)
  draw <- function() {
    grid.newpage()
    tab <- ggplot_gtable(built)
    pushViewport(at(left,top,wid,ht))
    grid.draw(tab$grobs[[which(tab$layout$name=="panel")]])
    popViewport()
    text_at(c("RNA specificity","Tissues","Cells"),xpos(1:3),4,8.5)
    for (j in which(strata$stratum %in% major)) {
      s <- strata[j,]; label <- as.character(s$stratum)
      fg <- if (label %in% c(names(rna_col),"Secretory cells","Ciliated cells")) "white" else ink
      if (s$x==1) {
        if(label!="Tissue enriched") label <- sub(" ","\n",label)
        label <- paste0(label,"\n",s$count," genes")
      }
      text_at(label,xpos(s$x),top+ht*(1-s$y/n),8,fg)
    }
    for (j in seq_along(key)) {
      x <- c(4,32.5,60.5,89.5)[ceiling(j/3)]
      y <- c(142,148,154)[1+(j-1)%%3]
      grid.rect(unit(x,"mm"),unit(H-y,"mm"),unit(2.75,"mm"),unit(2.75,"mm"),
                gp=gpar(fill=key[j],col="#FFFFFF",lwd=.25))
      text_at(names(tissue)[j],x+2.5,y,7,just="left")
    }
  }
  for (ext in c("png","pdf")) {
    file <- file.path(output,paste0(stem,".",ext))
    if (ext=="png") ragg::agg_png(file,width=W,height=H,units="mm",res=600,background="white")
    else if (capabilities("aqua")) quartz(type="pdf",file=file,width=W/25.4,height=H/25.4,family=font,bg="white")
    else cairo_pdf(file,width=W/25.4,height=H/25.4,family=font,bg="white")
    tryCatch(draw(),finally=dev.off())
  }
}
if (sys.nframe()==0) do.call(render_figure,as.list(commandArgs(TRUE)))
