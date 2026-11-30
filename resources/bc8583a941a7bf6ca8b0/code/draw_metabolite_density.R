#!/usr/bin/env Rscript
# Reproduce Rao et al. Nature Metabolism 2025 Fig.3g (10.1038/s42255-025-01338-2).
# Run: Rscript draw_metabolite_density.R [output-directory]
# The adjacent CSV retains all305 author records; missing correlation values remain missing.
# Class and four focus labels follow cailing20/Melanoma_PDX_metabolomics@435f11bbee7faa91dc03969a277fa4be9559ca2d,
# batch2/Fig3DGHIJK_S3_S4_Table_Ext6_Ext7.R lines98–131. No upstream tests are repeated.
suppressPackageStartupMessages({library(ggplot2);library(ggside);library(ggrepel)})
cowplot::set_null_device("agg")
script <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(), value=TRUE)[1]))
case <- dirname(script)
args <- commandArgs(trailingOnly=TRUE)
out <- if(length(args)) args[1] else case
input <- file.path(case,"metabolite-fig3g-plot-data.csv")
d <- read.csv(input,check.names=FALSE,na.strings="",stringsAsFactors=FALSE)
d$focus_label[is.na(d$focus_label)] <- ""
stopifnot(nrow(d)==305L, !anyDuplicated(d$metabolite), sum(d$plot_valid)==290L,
          sum(nzchar(d$focus_label))==4L, all(is.finite(d$origin_variance)))
d$class <- factor(d$class,levels=c("Carnitines","Hydroxycarnitines","Pyrimidines","other"))
v <- d[d$plot_valid,]
v$repel_label <- ifelse(v$focus_label=="Cystathionine","",v$focus_label)
stopifnot(nrow(v)==290L, all(is.finite(v$Pearson_corr)),all(v$origin_variance>=0&v$origin_variance<=1),
          all(v$Pearson_corr>=-1&v$Pearson_corr<=1))
colors <- c(Carnitines="#68AED4",Hydroxycarnitines="#2DB8B3",Pyrimidines="#DC9295",other="#70777D")
ink <- "#30343B"
family <- "Arial"
width <- 136; height <- 104; dpi <- 450
font <- systemfonts::match_fonts(family)
stopifnot(systemfonts::font_info(path=font$path,index=font$index)$family=="Arial")
p <- ggplot(v,aes(x=origin_variance,y=Pearson_corr)) +
  geom_point(aes(color=class,alpha=highlight,size=highlight),shape=16) +
  geom_text_repel(aes(label=repel_label),family=family,size=8.3/.pt,color=ink,
    seed=20261130,box.padding=.35,point.padding=.45,point.size=2.2,force=5,force_pull=.2,
    max.overlaps=Inf,max.time=Inf,max.iter=20000,min.segment.length=0,
    segment.color="#838A90",segment.size=.24,xlim=c(.06,.99),ylim=c(.54,1.10),
    nudge_y=.08) +
  geom_segment(data=data.frame(x=.50,y=.76,xend=.775,yend=.625),
    aes(x=x,y=y,xend=xend,yend=yend),inherit.aes=FALSE,color="#838A90",linewidth=.24) +
  geom_text(data=v[v$focus_label=="Cystathionine",],aes(x=.38,y=.79,label=focus_label),
    inherit.aes=FALSE,family=family,size=8.3/.pt,color=ink) +
  scale_alpha_manual(values=c(`TRUE`=1,`FALSE`=.5)) +
  scale_size_manual(values=c(`TRUE`=2.0,`FALSE`=.5)) +
  scale_color_manual(values=colors,breaks=names(colors),labels=c("Carnitines","Hydroxycarnitines","Pyrimidines","Other")) +
  geom_ysidedensity(aes(x=after_stat(density)),alpha=NA_real_,linewidth=.6,
    position="stack",colour="#AE9CDC",fill=scales::alpha("#AE9CDC",.26)) +
  geom_ysideabline(slope=0,intercept=0,linetype="dashed",colour="#70777D",linewidth=.35) +
  scale_x_continuous(breaks=c(0,.25,.5,.75,1),labels=c("0","0.25","0.50","0.75","1.00"),
    limits=c(0,1),expand=expansion(mult=c(.015,.025))) +
  scale_y_continuous(breaks=c(-.5,0,.5,1),labels=c("−0.5","0","0.5","1.0"),
    limits=c(-.80,1.13),expand=expansion(mult=c(0,0))) +
  labs(x="Variance explained by origin",y="Correlation between\nP0 and P6",color="Metabolic class") +
  guides(alpha="none",size="none",color=guide_legend(nrow=2,byrow=TRUE,
    override.aes=list(size=2.2,alpha=1))) +
  theme_bw(base_family=family,base_size=8.5) +
  theme(text=element_text(color=ink),axis.text=element_text(size=8,color=ink),
    axis.title=element_text(size=8.5),axis.title.x=element_text(margin=margin(t=5)),
    axis.title.y=element_text(margin=margin(r=4)),panel.grid.minor=element_blank(),
    panel.grid.major=element_line(color="#E9EDF0",linewidth=.3),
    panel.border=element_rect(color="#626A71",fill=NA,linewidth=.35),
    axis.ticks=element_line(color="#626A71",linewidth=.3),
    legend.position="bottom",legend.direction="horizontal",legend.title=element_text(size=8.5),
    legend.text=element_text(size=8),legend.key.width=unit(4,"mm"),legend.key.height=unit(3,"mm"),
    legend.spacing.x=unit(1.4,"mm"),legend.margin=margin(2,0,0,0),
    plot.margin=margin(5,5,4,4),plot.background=element_rect(fill="white",color=NA),
    ggside.panel.scale=.11,ggside.panel.grid=element_blank(),
    ggside.axis.text=element_blank(),ggside.axis.ticks=element_blank(),
    ggside.panel.background=element_rect(fill="white",color=NA))
dir.create(out,recursive=TRUE,showWarnings=FALSE)
png <- file.path(out,"metabolite-fig3g.png");pdf <- file.path(out,"metabolite-fig3g.pdf")
runtime <- Sys.getenv("BIOFIGURE_ROOT");spec_file <- Sys.getenv("BIOFIGURE_DESIGN_SPEC");authorization <- Sys.getenv("BIOFIGURE_RENDER_AUTH")
if(nzchar(authorization)) {
  stopifnot(nzchar(runtime),nzchar(spec_file))
  helper <- file.path(runtime,"scripts/figure_style.R");source(helper)
  spec <- yaml::read_yaml(spec_file)
  boxes <- data.frame(id=c("data","labels","legend"),x=c(19,3,20),y=c(24,3,3),w=c(111,127,111),h=c(76,97,16))
  bf_render_png(p,png,bf_font(family),unlist(spec$text_contract$allowed_text),width,height,width,
    source_files=c(spec_file,script,helper,normalizePath(input)),boxes=boxes,allowed_pairs=c("data:labels","labels:legend"),
    dpi=dpi,min_text_pt=8,authorization=authorization,skill_root=runtime,
    publication_size_class="one-and-half-column")
} else ggsave(png,p,device=ragg::agg_png,width=width,height=height,units="mm",dpi=dpi,bg="white")
grDevices::quartz(type="pdf",file=pdf,width=width/25.4,height=height/25.4,family=family,bg="white")
print(p);invisible(dev.off())

qa <- Sys.getenv("BIOFIGURE_QA_DIR")
if(nzchar(qa)) {
  dir.create(qa,recursive=TRUE,showWarnings=FALSE)
  built <- ggplot_build(p)
  dens <- built$data[[5]]
  write.csv(dens,file.path(qa,"actual-density-layer.csv"),row.names=FALSE)
  write.csv(data.frame(source_row=v$source_row,metabolite=v$metabolite,
    origin_variance=v$origin_variance,Pearson_corr=v$Pearson_corr,class=as.character(v$class),
    highlight=v$highlight,focus_label=v$focus_label),file.path(qa,"actual-plotted-points.csv"),
    row.names=FALSE,na="")
  jsonlite::write_json(list(source_rows=nrow(d),plotted_points=nrow(v),missing_R=sum(!d$plot_valid),
    classes=as.list(table(v$class)),focus=v[nzchar(v$focus_label),c("metabolite","origin_variance","Pearson_corr")],
    density_rows=nrow(dens),density_n=unique(dens$n),density_bandwidth=stats::bw.nrd0(v$Pearson_corr),
    displayed_y_range=c(-.80,1.13),font=font$path,ggplot2=as.character(packageVersion("ggplot2")),
    ggside=as.character(packageVersion("ggside")),ggrepel=as.character(packageVersion("ggrepel"))),
    file.path(qa,"data-audit.json"),auto_unbox=TRUE,pretty=TRUE)
  writeLines(capture.output(sessionInfo()),file.path(qa,"session-info.txt"))
}
