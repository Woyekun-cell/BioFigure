# Tandukar et al. | GitHub 2026 | 5 | 
# https://github.com/nirwan1265/Grain_N_remobilization/blob/fe4d443636ea1bf8db61c196d1d469ac593831e3/Figs/main/Fig5.png
# https://github.com/nirwan1265/Grain_N_remobilization/blob/fe4d443636ea1bf8db61c196d1d469ac593831e3/scripts/15_Fig5_Fst_Tajima_Pi.R
# https://github.com/nirwan1265/Grain_N_remobilization/blob/fe4d443636ea1bf8db61c196d1d469ac593831e3/tables/supplementary/SuppTable_IC_GenWin_windows_Fst_Tajima_pi_genes.csv
# https://github.com/nirwan1265/Grain_N_remobilization/blob/fe4d443636ea1bf8db61c196d1d469ac593831e3/tables/supplementary/SuppTable_J_GenWin_windows_Fst_Tajima_pi_genes.csv
# The repository Fig5.png script uses 2162 IC and 2151 J windows. Same input files and flags, split-chromosome medians, percentiles and highlighted regions.
# Apply the source per chromosome five-window median with truncated ends, 95/5/5 percentiles and 500 kb merge rule. Share one chromosome axis and draw actual and smoothed values in grid.
# This is the repository figure, not the PDF manuscript figure. Display widths are enlarged to at least 12 Mb and are not biological region lengths.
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
  dot <- function(x,y,r,fill,col=NA,lwd=.45) put(circleGrob(X(x),Y(y),r=unit(r,'mm'),gp=gpar(fill=fill,col=col,lwd=lwd)))
  line <- function(x,y,col=ink,lwd=.65) put(linesGrob(X(x),Y(y),gp=gpar(col=col,lwd=lwd,linejoin="round",lineend="round")))
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Maize_RepoFig5"
w <- 183
h <- 107
axis_pt <- 7.4
key_pt <- 6.5
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(12,1,99),y=c(7,1,2),w=c(169,181,80),h=c(93,105,5))

# Adapted from the four preparation steps in scripts/15_Fig5_Fst_Tajima_Pi.R.
# At chromosome ends the running median uses only the available neighbours.
smooth5 <- function(x) {
  vapply(seq_along(x),function(i) median(x[max(1L,i-2L):min(length(x),i+2L)],na.rm=TRUE),numeric(1))
}
regions <- function(x, gap=5e5, minimum=12e6) {
  hits <- x[x$all_three_signals,]
  if (!nrow(hits)) return(data.frame(left=numeric(),right=numeric()))
  hits <- hits[order(hits$chr_num,hits$window_start_bp,hits$window_end_bp),]
  is_new <- c(TRUE,diff(hits$chr_num)!=0 |
    tail(hits$window_start_bp,-1) - head(hits$window_end_bp,-1) > gap)
  do.call(rbind,lapply(split(hits,cumsum(is_new)),function(r) {
    bounds <- c(min(r$window_start_bp),max(r$window_end_bp))+r$offset[1]
    half <- max(minimum,diff(bounds))/2
    data.frame(left=mean(bounds)-half,right=mean(bounds)+half)
  }))
}
prepare_scan <- function(x) {
  flags <- c("fst_outlier","deltaD_outlier","pi_outlier","all_three_signals")
  measures <- c("mean_fst","deltaD","log_pi_ratio")
  stopifnot(!anyDuplicated(x[c("Population","chr_num","window_id")]),
            all(x$window_start_bp<=x$window_mid_bp & x$window_mid_bp<=x$window_end_bp),
            all(x$pi_Gen0>0 & x$pi_Gen14>0),
            all(abs(log2(x$pi_Gen14/x$pi_Gen0)-x$log_pi_ratio)<1e-7))
  for (nm in flags) {
    v <- tolower(x[[nm]])
    stopifnot(all(v %in% c("true","yes","1","false","no","0")))
    x[[nm]] <- v %in% c("true","yes","1")
  }
  stopifnot(all(x$all_three_signals==(x$fst_outlier & x$deltaD_outlier & x$pi_outlier)))
  len <- tapply(x$window_end_bp,x$chr_num,max)
  offset <- cumsum(len)-len
  x$offset <- as.numeric(offset[as.character(x$chr_num)])
  x$position <- x$window_mid_bp+x$offset
  pops <- unique(x$Population)
  stopifnot(length(pops)==2L)
  scans <- lapply(pops,function(nm) {
    sub <- x[x$Population==nm,]
    sub <- sub[order(sub$chr_num,sub$window_id),]
    smooth <- lapply(sub[measures],function(v) ave(v,sub$chr_num,FUN=smooth5))
    cutoff <- vapply(1:3,function(k) quantile(sub[[measures[k]]],c(.95,.05,.05)[k]),numeric(1))
    list(title=nm,windows=sub,filtered=smooth,bands=regions(sub),cutoff=cutoff)
  })
  list(scans=scans,chr=names(len),center=offset+len/2,total=sum(len),measures=measures,flags=flags)
}
make_plot <- function(folder) {
  scan <- prepare_scan(read_input(folder,"windows.csv"))
  tones <- c("#285C8C","#77489B","#00857D")
  focus <- "#BA2946"
  tick <- list(list((0:3)/10, c(-2,0,2), c(-1,-.5,0,.5)),
               list((0:3)/10, -3:3, c(-.8,-.4,0,.4)))
  top <- c(7.6,38.4,69.2)
  with(page(), {
    for (pidx in 1:2) {
      s <- scan$scans[[pidx]]; data <- s$windows; span <- 78.3
      left <- c(11.4,102.3)[pidx]; right <- left+span
      xx <- function(z) left+span*(.005+.99*z/scan$total)
      tx <- xx(data$position)
      txt(left-8.4,3.55,LETTERS[pidx],8.9,0,bold=TRUE)
      txt(left,3.55,s$title,8.3,0,bold=TRUE)
      for (m in 1:3) {
        low <- top[m]+29.2; high <- top[m]
        val <- data[[scan$measures[m]]]; outlier <- data[[scan$flags[m]]]
        breaks <- tick[[pidx]][[m]]
        bounds <- range(breaks,val)
        bounds <- bounds+c(if (m==1) 0 else -.035,.048)*diff(bounds)
        yy <- function(v) low-(v-bounds[1])/diff(bounds)*(low-high)
        # The shared x map is applied to both the interval and the three curves.
        r <- s$bands
        if (nrow(r)) box(xx(r$left),high,xx(r$right)-xx(r$left),low-high,"#F3AD365C","#C0691C",.54)
        dot(tx,yy(val),.156,"#7283975F")
        if (m>1) seg(left,yy(0),right,yy(0),"#647480",.49)
        seg(left,yy(s$cutoff[m]),right,yy(s$cutoff[m]),"#BE4458",.57,"42")
        for (ix in split(seq_len(nrow(data)),data$chr_num)) {
          line(tx[ix],yy(s$filtered[[m]][ix]),tones[m],1.24)
        }
        dot(tx[outlier],yy(val[outlier]),.282,focus,"#FFFFFFA8",.18)
        seg(left,high,left,low,ink,.83)
        seg(left,low,right,low,ink,.83)
        seg(left-0.75,yy(breaks),left,yy(breaks),ink,.53)
        labels <- if(m==2) as.character(breaks) else sprintf("%.1f",breaks)
        txt(left-1.21,yy(breaks),chartr("-","−",labels),axis_pt,1)
        ctr <- (high+low)/2
        if (m==1) {
          txt(left-8.68,ctr+1.56,"F",8.4,angle=90,italic=TRUE)
          txt(left-7.98,ctr-.86,"ST",6.5,angle=90)
        } else if(m==2) txt(left-8.34,ctr,"ΔD",8.15,angle=90)
        else {
          # Use real Arial digits at a shifted baseline, including on machines without subscript glyphs.
          pieces <- c("log","2","(π","14","/π","0",")")
          sub <- c(FALSE,TRUE,FALSE,TRUE,FALSE,TRUE,FALSE)
          size <- ifelse(sub,6.5,8.15)
          ww <- systemfonts::string_width(pieces,family=font,size=size,res=2540)/100
          pos <- ctr+sum(ww)/2-cumsum(ww)+ww
          for (j in seq_along(pieces)) txt(left-8.60+.68*sub[j],pos[j],pieces[j],size[j],0,angle=90)
        }
      }
      xt <- xx(scan$center)
      seg(xt,low,xt,low+.74,ink,.53)
      txt(xt,low+2.25,scan$chr,axis_pt)
      txt(left+span/2,104.5,"Chromosome",7.7,bold=TRUE)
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
