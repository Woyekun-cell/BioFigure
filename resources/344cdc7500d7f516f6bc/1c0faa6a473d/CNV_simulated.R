# CNV score distributions by region. All measurements are simulated.
# Layout, specimen codes and group sizes follow the supplied image.
# Nothing in these files is an estimate for real patients.
# Usage: Rscript CNV_simulated.R
# Rebuild the seeded CSV in a new folder: Rscript CNV_simulated.R --simulate output_folder
# Use an existing input folder: Rscript CNV_simulated.R data_folder output_folder
# Requires Arial and the R packages ggplot2, ragg, systemfonts, rstatix.
stem <- "CNV_simulated"
panels <- c("CRC1","CRC2","CRC3","BRCA1","BRCA2","ccRCC","HCC1","HCC2","HCC3","HCC4","ICC","OV")
groups <- c("Mal","Bdy","nMal")
group_title <- c("Malignant region (Mal)","Boundary (Bdy)","Non-malignant region (nMal)")
sizes <- matrix(c(638,713,402, 678,728,353, 203,185,85, 640,487,249, 941,722,528, 350,525,335,
                  526,280,74, 738,582,258, 313,201,97, 426,185,71, 740,520,193, 967,801,409),
                ncol=3,byrow=TRUE,dimnames=list(panels,groups))
# Mixtures approximate the visual shape, without fitting a significance target.
# Each component gives a center and SD (in thousands), then a relative weight.
simulate_scores <- function(seed=20261222L) {
  set.seed(seed)
  m <- function(...)matrix(c(...),ncol=3,byrow=TRUE)
  mix <- list(
    CRC1=list(m(4.36,.105,79, 5.07,.055,10, 3.13,.14,8, 1.76,.42,3),
              m(1.19,.16,31, 1.99,.18,9, 3.19,.16,53, 4.05,.57,7),
              m(1.17,.14,52, 2.94,.23,39, 3.65,.26,9)),
    CRC2=list(m(3.77,.023,87, 3.19,.065,9, 2.86,.115,4),
              m(2.74,.19,36, 3.2,.14,21, 3.77,.14,36, 2.03,.26,7),
              m(2.76,.115,42, 3.15,.14,44, 1.84,.15,10, 4.27,.11,4)),
    CRC3=list(m(3.33,.14,24, 4.35,.10,40, 4.82,.11,28, 5.43,.09,6, 2.31,.12,2),
              m(2.17,.195,43, 3.53,.16,40, 4.52,.28,10, 1.67,.131,7),
              m(2.13,.19,57, 3.48,.13,36, 1.48,.23,7)),
    BRCA1=list(m(.78,.09,35, 1.70,.15,47, 2.38,.118,14, .25,.09,4),
               m(.045,.036,36, .71,.078,49, 1.66,.144,12, 2.24,.124,3),
               m(.039,.039,45, .74,.09,44, .58,.095,9, 2.1,.23,2)),
    BRCA2=list(m(.454,.021,88, .304,.04,5, .025,.011,5, .647,.048,2),
               m(0,0,42, .303,.065,35, .545,.09,13, .885,.11,6, 1.21,.07,4),
               m(0,0,52, .318,.056,35, .435,.031,13)),
    ccRCC=list(m(.072,.036,35, .196,.041,41, .285,.063,20, .421,.035,4),
               m(0,0,38, .078,.017,36, .185,.035,15, .317,.046,9, .433,.012,2),
               m(0,0,66, .027,.009,14, .093,.012,9, .161,.028,7, .29,.019,4)),
    HCC1=list(m(2.44,.089,48, 3.21,.073,41, 2.93,.059,8, 1.76,.106,3),
              m(1.44,.113,49, 2.43,.106,23, .53,.146,24, 3.05,.11,4),
              m(.391,.044,50, .62,.047,33, 1.44,.071,14, 2.4,.085,3)),
    HCC2=list(m(.593,.026,67, .375,.023,18, .303,.029,11, .12,.056,4),
              m(.039,.045,30, .354,.059,33, .584,.032,37),
              m(0,0,37, .035,.024,16, .235,.042,26, .42,.055,14, .56,.044,7)),
    HCC3=list(m(1.45,.048,55, 1.19,.045,30, .312,.037,12, .92,.088,3),
              m(.296,.052,72, .13,.052,13, .84,.042,9, 1.36,.043,6),
              m(.303,.024,83, .059,.026,8, .75,.077,7, .891,.02,2)),
    HCC4=list(m(1.34,.072,48, 1.63,.059,34, .28,.131,11, .075,.047,7),
              m(.344,.063,74, .091,.061,12, 1.12,.138,10, 1.50,.082,4),
              m(.043,.031,76, .328,.02,18, .203,.041,6)),
    ICC=list(m(1.432,.019,65, .56,.024,18, .078,.042,8, 2.18,.018,9),
             m(0,0,32, .551,.024,44, 1.40,.027,15, 2.12,.092,9),
             m(0,0,42, .535,.058,51, 1.35,.052,7)),
    OV=list(m(1.53,.025,80, .301,.03,10, .124,.031,5, 2.30,.019,5),
            m(.091,.053,36, .30,.049,25, 1.001,.089,30, 2.26,.15,9),
            m(0,0,49, .21,.053,16, .98,.081,28, 1.99,.121,7)))
  out <- list()
  for(i in seq_along(panels)) for(a in 1:3) {
    n <- sizes[i,a]
    tab <- mix[[i]][[a]]
    idx <- sample.int(nrow(tab),n,replace=TRUE,prob=tab[,3])
    values <- abs(rnorm(n,tab[idx,1],tab[idx,2]))
    out[[length(out)+1L]] <- data.frame(specimen=panels[i],region=groups[a],
      simulated_observation_id=sprintf("%s_%s_%04d",panels[i],groups[a],seq_len(n)),
      CNV_score=round(values*1000,5),data_origin="simulated")
  }
  do.call(rbind,out)
}

read_scores <- function(path) {
  d <- read.csv(path,stringsAsFactors=FALSE)
  required <- c("specimen","region","simulated_observation_id","CNV_score","data_origin")
  stopifnot(all(required%in%names(d)),!anyNA(d[required]),!anyDuplicated(d$simulated_observation_id),
            all(d$data_origin=="simulated"),all(is.finite(d$CNV_score)),all(d$CNV_score>=0),
            setequal(d$specimen,panels),setequal(d$region,groups))
  d$specimen <- factor(d$specimen,levels=panels)
  d$region <- factor(d$region,levels=groups)
  d <- d[order(d$specimen,d$region,d$simulated_observation_id),]
  stopifnot(all(table(d$specimen,d$region)>=3),
    all(tapply(d$CNV_score,list(d$specimen,d$region),sd)>0))
  d
}
pstring <- function(p) {
  if(p < 2.2e-16) return("P < 2.2e-16")
  if(p >= .001) return(sprintf("P = %.3f",p))
  sub("e-0","e-",sprintf("P = %.1e",p),fixed=TRUE)
}
test_regions <- function(d) {
  # Separate synthetic comparisons within each specimen. The units are independent
  # by simulation, an assumption that cannot be transferred to spatial tissue samples.
  do.call(rbind,lapply(panels,function(k) {
    z <- d[d$specimen==k,]
    kw <- kruskal.test(CNV_score~region,data=z)
    dt <- as.data.frame(rstatix::dunn_test(z,CNV_score~region,p.adjust.method="holm"))
    stopifnot(nrow(dt)==3)
    ii <- match(paste(dt$group1,dt$group2),c("Mal Bdy","Mal nMal","Bdy nMal"))
    dt <- dt[order(ii),]
    x <- z$CNV_score
    ranks <- tapply(rank(x),z$region,mean)
    left <- as.character(dt$group1);right <- as.character(dt$group2)
    diff_rank <- unname(ranks[left]-ranks[right])
    # Independent check of pooled tie-corrected variance and both P columns.
    variance <- var(rank(x))
    zz <- diff_rank/sqrt(variance*(1/dt$n1+1/dt$n2))
    praw <- 2*pnorm(-abs(zz))
    padj <- p.adjust(praw,"holm")
    stopifnot(identical(ii[order(ii)],1:3),all(abs(abs(dt$statistic)-abs(zz))<1e-8),
              max(abs(dt$p-praw))<1e-9,max(abs(dt$p.adj-padj))<1e-9)
    data.frame(specimen=k,region1=left,region2=right,n1=dt$n1,n2=dt$n2,
               mean_rank_diff=diff_rank,z_score=zz,p_raw=praw,p_Holm=padj,
               plot_label=vapply(padj,pstring,character(1)),KW_H=unname(kw$statistic),
               KW_p=kw$p.value,data_origin="simulated",method="Dunn two-sided, Holm within specimen")
  }))
}

# Run with Rscript from any directory. Optional arguments: data directory, output directory.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
ink <- "#1C2027"
if (!font %in% systemfonts::system_fonts()$family) stop("Install Arial before plotting.")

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
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(bold)"bold" else "plain",lineheight=.96)))
  }
  dot <- function(x,y,r,fill,col=NA,lwd=.45) put(circleGrob(X(x),Y(y),r=unit(r,'mm'),gp=gpar(fill=fill,col=col,lwd=lwd)))
  line <- function(x,y,col=ink,lwd=.65) put(linesGrob(X(x),Y(y),gp=gpar(col=col,lwd=lwd,linejoin="round",lineend="round")))
  poly <- function(x,y,fill,col=NA,lwd=.45) put(polygonGrob(X(x),Y(y),gp=gpar(fill=fill,col=col,lwd=lwd,linejoin="round")))

  plot <- function(p=NULL) {
    if(is.null(p)) p <- ggplot()
    p + annotation_custom(gTree(children=do.call(gList,g)),xmin=0,xmax=w,ymin=0,ymax=h) +
      coord_cartesian(xlim=c(0,w),ylim=c(0,h),expand=FALSE,clip="on") +
      theme_void(base_family=font) + theme(plot.margin=unit(rep(0,4),"mm"),
        plot.background=element_rect(fill="white",colour=NA),legend.position="none")
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

# Physical sizes. Each column has its own score axis and no background grid.
w <- 210
h <- 89
axis_pt <- 6.8
region_color <- c(Mal="#DC485D",Bdy="#2587BB",nMal="#F2A445")
layout_boxes <- data.frame(id=c("data","labels","legend"),
 x=c(10,1,116),y=c(9,6,1),w=c(197,208,92),h=c(72,82,4.7))

make_plot <- function(folder){
  d <- read_scores(file.path(folder,paste0(stem,".csv")))
  tests <- read.csv(file.path(folder,paste0(stem,"_tests.csv")),stringsAsFactors=FALSE)
  stopifnot(nrow(tests)==36L,!anyDuplicated(tests[c("specimen","region1","region2")]),
            all(tests$data_origin=="simulated"))
  lo <- c(.26,1.15,-.36,-.145,-.074,-.027, -.04,-.037,-.091,-.094,-.14,-.145)
  ticks <- list(c(2,4,6),2:5,c(0,2,4,6),0:3,seq(0,1.5,.5),seq(0,.6,.2),
                1:4,seq(0,.8,.2),seq(0,2,.5),seq(0,2,.5),0:3,0:3)
  with(page(), {
    pen <- "#25262D"
    # The common color key is anchored above the right half of the plot.
    for(j in 1:3) {
      lx <- c(119.5,151,175.3)[j]
      dot(lx,2.85,1.02,region_color[j],pen,.42)
      txt(lx+1.9,2.85,group_title[j],6.15,0)
    }
    for(i in seq_along(panels)){
      id <- panels[i]
      z <- d[d$specimen==id,]
      v <- split(z$CNV_score/1000,z$region)
      num <- lengths(v)
      left <- 10.6+33.98*((i-1)%%6)
      base <- 38.3+42*((i-1)%/%6)
      width <- 26.8
      xc <- left+(1:3-.5)*width/3
      lower <- min(lo[i],min(unlist(v))-.015*diff(range(unlist(v))))
      rng <- max(unlist(v))-lower
      scale_y <- function(q)base-(q-lower)*20.45/rng
      ty <- ticks[[i]]
      if(max(ty)<max(unlist(v))*.70 || min(ty)<lower-.5*rng)ty <- pretty(c(lower,max(unlist(v))),4)
      ty <- ty[ty>=max(0,lower)&scale_y(ty)>base-28.9]
      yt <- if(i%in%c(5,6,8,9,10))sprintf("%.1f",ty) else as.character(ty)
      line(c(left,left,left+width),c(base-29.1,base,base),pen,.72)
      seg(left-.69,scale_y(ty),left,scale_y(ty),pen,.57)
      txt(left-1.12,scale_y(ty),yt,6.5,1)
      txt(left,base-30.5,id,7.35,0)
      if(i%in%c(1,7))txt(2.30,base-14.6,"CNV score (10³)",7.2,angle=90)
      seg(xc,base,xc,base+.56,pen,.54)
      txt(xc,base+2.35,groups,axis_pt)
      txt(xc,base+5.27,paste0("(n=",num,")"),6.05)
      for(j in 1:3) {
        x <- xc[j]; a <- v[[j]]; fill <- region_color[j]
        # A trimmed Gaussian kernel with the same maximum width for each violin.
        bw <- max(bw.nrd0(a)*.72,.012*rng)
        kde <- density(a,bw=bw,from=min(a),to=max(a),n=512)
        rad <- 3.39*kde$y/max(kde$y)
        poly(c(x-rad,x+rev(rad)),scale_y(c(kde$x,rev(kde$x))),
             adjustcolor(fill,.47),pen,.57)
        # Empirical IQR and median. Whiskers end at the furthest observations
        # within 1.5 times the IQR. Show outliers without adding horizontal jitter.
        q <- quantile(a,c(.25,.5,.75),names=FALSE,type=7)
        fence <- q[c(1,3)]+c(-1.5,1.5)*diff(q[c(1,3)])
        out <- a<fence[1] | a>fence[2]
        wh <- range(a[!out])
        seg(x,scale_y(wh),x,scale_y(q[c(1,3)]),pen,.50)
        seg(x-.57,scale_y(wh),x+.57,scale_y(wh),pen,.48)
        if(any(out))dot(x,scale_y(a[out]),.124,adjustcolor(pen,.32))
        box(x-2.10,scale_y(q[3]),4.20,scale_y(q[1])-scale_y(q[3]),adjustcolor(fill,.45),pen,.57)
        seg(x-2.10,scale_y(q[2]),x+2.10,scale_y(q[2]),pen,.88)
      }
      # Match the exact two endpoints for every contrast. Row order in the table is irrelevant.
      tab <- tests[tests$specimen==id,]
      pairs <- list(c(1,2),c(1,3),c(2,3))
      for(r in 1:3) {
        ab <- pairs[[r]]
        u <- tab[tab$region1==groups[ab[1]] & tab$region2==groups[ab[2]],]
        stopifnot(nrow(u)==1,u$n1==num[ab[1]],u$n2==num[ab[2]],u$plot_label==pstring(u$p_Holm))
        br <- base-22.40-(r-1)*3.28
        line(rep(xc[ab],each=2),br+c(.73,0,0,.73),pen,.53)
        txt(mean(xc[ab]),br-1.34,u$plot_label,6.0)
      }
    }
    plot()
  })
}

if(sys.nframe()==0L) {
  opt <- commandArgs(TRUE)
  here <- dirname(normalizePath(sub("^--file=","",grep("^--file=",commandArgs(FALSE),value=TRUE)[1])))
  create <- length(opt)>0 && opt[1]=="--simulate"
  folder <- if(length(opt)>0 && !create) opt[1] else here
  out <- if(length(opt)>=2) opt[2] else folder
  if(!dir.exists(out)) dir.create(out,recursive=TRUE)
  f <- paste0(stem,".csv")
  if(create){
    if(file.exists(file.path(out,f)))stop("For simulation, choose a fresh output directory to protect your CSV.")
    write.csv(simulate_scores(),file.path(out,f),row.names=FALSE)
  } else if(normalizePath(folder)!=normalizePath(out)) {
    stopifnot(file.copy(file.path(folder,f),file.path(out,f),overwrite=TRUE))
  }
  tab <- test_regions(read_scores(file.path(out,f)))
  write.csv(tab,file.path(out,paste0(stem,"_tests.csv")),row.names=FALSE)
  p <- make_plot(out)
  ragg::agg_png(file.path(out,paste0(stem,".png")),width=w,height=h,units="mm",res=600,background="white")
  print(p)
  invisible(dev.off())
  export_pdf(p,file.path(out,paste0(stem,".pdf")))
}
