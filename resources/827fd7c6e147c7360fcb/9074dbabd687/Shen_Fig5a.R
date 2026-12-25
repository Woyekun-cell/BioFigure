# Shen et al., Nature Aging (2024), Fig. 5a. DOI 10.1038/s43587-024-00692-2
# Rscript --vanilla Shen_Fig5a.R [directory_with_CSVs] [output_directory]
# Uses only the two plot tables. Raw labels and coordinates stay in nodes.csv.
# Membership edges carry no causal direction. Count is a supplied size variable.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
ink <- "#1D2331"
# BioFigure palette-library.yaml | biofigure-macaron-8, named here for editing.
macaron <- c(blue="#72A8C1",mint="#91C9B5",gold="#F1C75B",apricot="#E89A72",
             rose="#D97C8B",lilac="#A998C8",sea="#7FB3A5",ochre="#C7A36A")
pal <- setNames(unname(macaron[c("rose","rose","blue","gold","lilac")]),
                c("function","function_module","transcriptome","proteomics","metabolomics"))
# Use BioFigure aaas-inspired-10, swatch 7, to separate metabolomics from blue.
pal["metabolomics"] <- "#5F559B"
bands_fill <- unname(macaron[c("rose","sea","blue","ochre","blue","sea","rose")])
crests <- unname(macaron[c("rose","blue")])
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
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.90)))
  }
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Shen_Fig5a"
w <- 180; h <- 120; axis_pt <- 6.6; key_pt <- 5.1
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(15,1,14),y=c(6,1,111),
                           w=c(149,178,165),h=c(102,109,8))
# Explicit display alias map, keyed by the published label.
aliases <- c("Skin-Muscle"="Skin/muscle",
  "RHO GTPase cycle"="RHO GTPase cycle",
  "actin filament organization"="Actin filament\norganization",
  "actin binding"="Actin binding",
  "phosphatidylinositol binding"="Phosphatidylinositol\nbinding",
  "Immune"="Immune",
  "positive regulation of cell adhesion"="Positive regulation\nof cell adhesion",
  "mononuclear cell differentiation"="Mononuclear cell\ndifferentiation",
  "regulation of hemopoiesis"="Regulation of hemopoiesis",
  "viral process"="Viral process",
  "CVD"="CVD",
  "lipid_metabolism"="Lipid metabolism",
  "Alcohol_metabolism"="Alcohol metabolism",
  "Complement and coagulation cascades"="Complement and\ncoagulation cascades",
  "Platelet degranulation"="Platelet degranulation",
  "Complement cascade"="Complement cascade",
  "blood coagulation"="Blood coagulation",
  "protein activation cascade"="Protein activation cascade",
  "fibrinolysis"="Fibrinolysis",
  "Scavenging of heme from plasma"="Scavenging of heme\nfrom plasma",
  "Plasma lipoprotein remodeling"="Plasma lipoprotein\nremodeling",
  "HDL remodeling"="HDL remodeling",
  "glycosaminoglycan binding"="Glycosaminoglycan binding",
  "extracellular matrix structural constituent"="Extracellular matrix\nstructural constituent",
  "alcohol binding"="Alcohol binding",
  "Chylomicron assembly"="Chylomicron assembly",
  "protease binding"="Protease binding",
  "cytolysis"="Cytolysis",
  "Kindey_function"="Kidney function",
  "Carbohydrate_metabolism"="Carbohydrate metabolism",
  "acute-phase response"="Acute-phase response",
  "zymogen activation"="Zymogen activation",
  "antimicrobial humoral response"="Antimicrobial humoral\nresponse",
  "Regulation of actin cytoskeleton"="Regulation of actin\ncytoskeleton",
  "complement binding"="Complement binding",
  "glomerular filtration"="Glomerular filtration",
  "carbohydrate binding"="Carbohydrate binding",
  "structural constituent of muscle"="Structural constituent\nof muscle",
  "ABC transporters"="ABC transporters",
  "Caffeine metabolism"="Caffeine metabolism",
  "Phenylalanine metabolism"="Phenylalanine metabolism",
  "Caffeine_metabolism"="Caffeine metabolism",
  "Glycine, serine and threonine metabolism"="Glycine, serine and\nthreonine metabolism",
  "Valine, leucine and isoleucine biosynthesis"="Valine, leucine and\nisoleucine biosynthesis",
  "Alanine, aspartate and glutamate metabolism"="Alanine, aspartate and\nglutamate metabolism",
  "Alpha Linolenic Acid and Linoleic Acid Metabolism"="Alpha Linolenic Acid and\nLinoleic Acid Metabolism")
read_graph <- function(folder) {
  n <- read_input(folder,"nodes.csv")
  e <- read_input(folder,"edges.csv")
  stopifnot(all(c("node_id","label","class","omics_class","crest","Count","x","y") %in% names(n)),
            all(c("from","to","class") %in% names(e)),
            !anyNA(n$node_id), !anyDuplicated(n$node_id), all(n$y %in% 0:6),
            all(is.finite(n$x)), all(is.finite(n$Count)), all(n$Count>0),
            all(n$omics_class %in% names(pal)), all(e$class %in% names(pal)),
            all(n$class %in% c("function","module","pathway","gene","protein","metabolite")))
  n <- n[order(-n$y,n$x,n$node_id,method="radix"),]
  e$a <- match(e$from,n$node_id); e$b <- match(e$to,n$node_id)
  stopifnot(!anyNA(e), all(paste(n$y[e$a],n$y[e$b]) %in%
            c("6 5","6 4","5 4","4 3","0 1","0 2","1 2","2 3")))
  e <- e[order(e$a,e$b,e$class,method="radix"),]
  n$X <- 16+142*n$x/2000
  n$Y <- c(106,92,73.8,55,40,22,8)[1+n$y]
  # Slightly widen the labelled lower metabolite lane to fit its six names.
  j <- which(n$y==2 & n$omics_class=="metabolomics")
  if(length(j)) n$X[j] <- seq(135,161.7,length.out=length(j))
  n$display <- unname(aliases[n$label])
  n$display[is.na(n$display)] <- n$label[is.na(n$display)]
  list(n=n,e=e)
}
diam <- function(count) .58+2.18*sqrt((count-1)/299)
make_plot <- function(input) {
  graph <- read_graph(input)
  n <- graph$n; e <- graph$e
  with(page(),{
    glyph <- function(x,y,d,type,fill,stroke=.28) {
      outline <- "#27272B"
      if(type=='pathway'){
        put(circleGrob(X(x),Y(y),r=X(d/2),gp=gpar(fill=fill,col=outline,lwd=stroke)))
      } else {
        verts <- switch(type, 'function'=rbind(c(0,1,0,-1),c(-1,0,1,0))*.62,
          module=rbind(c(-1,1,1,-1),c(-1,-1,1,1))*.465,
          molecule=rbind(c(-1,0,1),c(.69,-1,.69))*.60)
        k <- ncol(verts)
        put(polygonGrob(X(rep(x,each=k)+as.vector(verts[1,]%o%d)),
                        Y(rep(y,each=k)+as.vector(verts[2,]%o%d)),
                        id.lengths=rep(k,length(x)),gp=gpar(fill=fill,col=outline,lwd=stroke,linejoin='round')))
      }
    }
    # Vertical tangents at both ends of each membership curve.
    t <- seq(0,1,length.out=39)
    curves <- function(ids,stroke,opacity) {
      a <- e$a[ids]; b <- e$b[ids]
      interp <- function(v,s) rep(v[a],each=length(t))+as.vector(s%o%(v[b]-v[a]))
      put(polylineGrob(X(interp(n$X,t*t*(3-2*t))),Y(interp(n$Y,t*(1.5+t*(t-1.5)))),
          id.lengths=rep(length(t),length(a)),
          gp=gpar(col=unname(pal[e$class[ids]]),lwd=stroke,alpha=opacity,lineend="round")))
    }
    curves(which(n$y[e$b]==3),.245,.51)
    curves(which(n$class[e$a]=="module"),.45,.80)
    curves(which(n$class[e$a]=="function"),.64,1)
    shapes <- ifelse(n$y==3,'molecule',n$class)
    for (type in c('function','module','pathway','molecule')) {
      j <- which(shapes==type)
      j <- j[order(-n$Count[j])]
      glyph(n$X[j],n$Y[j],diam(n$Count[j])*if(type=="molecule") 1.18 else 1,type,unname(pal[n$omics_class[j]]),
            if(type=="molecule") .075 else .30)
    }
    bands <- c(1,15,30.5,48,64,83,99,110.8)
    side <- c("Function","Functional\nmodule","Pathway","Transcript/\nprotein/\nmetabolite",
              "Pathway","Functional\nmodule","Function")
    for(k in 1:7) {
      box(1,bands[k],13.8,diff(bands)[k]-.32,bands_fill[k])
      txt(7.9,mean(bands[k:(k+1)])-.16,side[k],6.22,col=ink)
    }
    for(k in which(!is.na(n$display))) {
      x <- n$X[k]; y <- n$Y[k]; s <- n$display[k]
      if(n$class[k]=="function") {
        if(n$y[k]==0 && n$x[k] %in% c(500,700,900,1100,1300,1500)) x <- x+c(-3.8,-2.7,.15,1.3,2,6.1)[match(n$x[k],c(500,700,900,1100,1300,1500))]
        if(n$y[k]==6 && n$x[k] %in% c(500,750,1000,1250,1500)) x <- x+c(0,-1,-1.6,1.4,4)[match(n$x[k],c(500,750,1000,1250,1500))]
        txt(x,y+if(n$y[k]==6) -3.5 else 3.35,s,5.85)
      } else {
        dir <- if(n$y[k]==5) -1 else 1
        off <- diam(n$Count[k])*.39+if(grepl("\n",s)) 1.10 else .60
        # Fade only the ink directly behind labels, keeping the links continuous.
        pieces <- strsplit(s,"\n",fixed=TRUE)[[1]]
        len <- max(systemfonts::string_width(pieces,family=font,size=key_pt,res=720,include_bearing=TRUE))*25.4/720
        u <- dir*c(-.14,len+.15,len+.15,-.14)
        v <- c(-1,-1,1,1)*(.88+.81*(length(pieces)-1))
        ax <- x+dir*off; ay <- y-dir*off
        put(polygonGrob(X(ax+(u+v)/sqrt(2)),Y(ay+(-u+v)/sqrt(2)),
                        gp=gpar(fill="#FFFFFF91",col=NA)))
        txt(ax,ay,s,key_pt,as.numeric(dir<0),angle=45)
      }
    }
    seg(175.6,c(8.9,56.2),175.6,c(53.8,104.4),crests,1.2)
    txt(175.35,6.5,"Crest 1",6.2,col=crests[1])
    txt(175.35,107,"Crest 2",6.2,col=crests[2])
    txt(15.5,113.1,"Count",6.25,0)
    txt(48,113.1,"Node class",6.25,0)
    at <- 117
    glyph(c(16.5,26,36.8),rep(at,3),diam(c(100,200,300)),"pathway","black")
    txt(c(18.4,28.1,39.1),at,c("100","200","300"),6.15,0)
    for(j in 1:4) glyph(c(49.5,64.5,78.8,94)[j],at,2.02,c('function','module','pathway','molecule')[j],"white",.84)
    txt(c(51.7,66.5,81,96.4),at,c("Function","Module","Pathway","Gene/protein/metabolite"),6.05,0)
    glyph(c(123,143,159.4),rep(at,3),rep(1.8,3),"pathway",unname(pal[c("metabolomics","proteomics","transcriptome")]),.36)
    txt(c(124.75,144.75,161.15),at,c("Metabolomics","Proteomics","Transcriptomics"),6.05,0)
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
