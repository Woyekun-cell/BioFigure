# Wang et al., Nature Cardiovascular Research (2025), Fig. 3a.
# Read the publisher's plotted hg19 observations. No genotype inputs are used.

source_number <- function(value, field, missing_ok=FALSE) {
  missing <- is.na(value) | value == "NA"
  number <- suppressWarnings(as.numeric(value))
  if (any((missing & !missing_ok) | (!missing & !is.finite(number)))) {
    stop("Invalid numeric source field: ", field)
  }
  number
}

chromosome <- function(x) {
  result <- sub("^(?i:chr)", "", x, perl=TRUE)
  if (anyNA(result) || any(!grepl("^(?:[1-9][0-9]*|X|Y)$", result, perl=TRUE))) {
    stop("Invalid source chromosome")
  }
  paste0("Chr", result)
}

source_rgba <- function(values) {
  vapply(values, function(value) {
    value <- gsub("[[:space:]]", "", value)
    if (grepl("^[0-9]{9}$",value)) {
      # Several worksheet RGB triples are stored as three zero-padded groups.
      parts <- substring(value, c(1,4,7), c(3,6,9))
    } else {
      parts <- strsplit(value, ",", fixed=TRUE)[[1]]
    }
    numbers <- source_number(parts, "color")
    if (!length(numbers) %in% c(3,4) || any(numbers[1:3]<0 | numbers[1:3]>255)) {
      stop("Invalid source RGBA: ", value)
    }
    alpha <- if (length(numbers)==4) numbers[4] else 1
    if (alpha<0 || alpha>1) stop("Invalid source alpha: ", value)
    grDevices::rgb(numbers[1], numbers[2], numbers[3], alpha*255, maxColorValue=255)
  }, character(1), USE.NAMES=FALSE)
}

endpoint <- function(values) {
  t(vapply(strsplit(values,"-",fixed=TRUE),function(parts) {
    x <- source_number(parts, "link endpoint")
    if (length(x)==1L) x <- rep(x,2L)
    if (length(x)!=2L || x[1]>x[2]) stop("Invalid endpoint interval")
    x
  }, numeric(2)))
}

read_plot_data <- function(file, segments_file=file.path(dirname(file),"chromhmm-segments.tsv")) {
  sheet <- function(circle, width, skip=0, headers=TRUE) {
    d <- readxl::read_excel(file, sheet=paste0("Fig_3a_Circle",circle), skip=skip,
                            col_names=headers, col_types="text", .name_repair="minimal")
    if (ncol(d)!=width) stop("Unexpected width in Circle ",circle)
    as.data.frame(d, stringsAsFactors=FALSE)
  }
  point <- function(d, pos, chr, value, name) {
    data.frame(chr=chromosome(d[[chr]]), pos=source_number(d[[pos]],"SNV position"),
               id=d[[2]], value=source_number(d[[value]],name))
  }
  band <- function(d) {
    data.frame(chr=chromosome(d[[3]]), start=source_number(d[[1]],"interval start"),
               end=source_number(d[[2]],"interval end"), color=source_rgba(d[[4]]))
  }

  d <- sheet(1,9)
  from <- endpoint(d[[4]])
  to <- endpoint(d[[6]])
  type <- c("Epistasis (from lo-siRF)"="Epistasis", "eQTLs"="eQTLs",
            "Chromatin interaction"="Chromatin interactions")
  links <- data.frame(type=unname(type[d[[1]]]), from_chr=chromosome(d[[3]]),
                      from_start=from[,1], from_end=from[,2], to_chr=chromosome(d[[5]]),
                      to_start=to[,1], to_end=to[,2], color=source_rgba(d[[7]]))
  if (anyNA(links$type)) stop("Unrecognized Circle 1 interaction")
  loci <- band(sheet(2,4,1))
  clumps <- band(sheet(3,4,1))
  d <- sheet(4,5)
  sectors <- band(d[c(1:3,5)])
  declared <- source_number(sub("^0:","",d[[4]]),"sector span")
  if (anyDuplicated(sectors$chr) || any(sectors$end-sectors$start!=declared) || any(declared<=0)) {
    stop("Sector windows disagree with declared spans")
  }
  occurrence <- point(sheet(5,5),3,4,5,"normalized occurrence frequency")
  d <- sheet(6,6)
  partners <- point(d,3,4,6,"normalized partner count")
  partners$count <- source_number(d[[5]],"number of partners")

  d <- sheet(7,14,headers=FALSE)
  annotated <- d[!is.na(d[[2]]) & seq_len(nrow(d))>1L,]
  states <- data.frame(chr=chromosome(annotated[[3]]), pos=source_number(annotated[[4]],"ChromHMM position"),
                       id=annotated[[2]], LV=source_number(annotated[[5]],"LV state"),
                       RV=source_number(annotated[[6]],"RV state"), RA=source_number(annotated[[7]],"RA state"),
                       Fetal=source_number(annotated[[8]],"fetal heart state"))
  legend <- d[!is.na(d[[10]]) & seq_len(nrow(d))>2L,]
  chromhmm <- data.frame(state=source_number(legend[[10]],"state number"),
                         label=legend[[11]], color=source_rgba(legend[[14]]))
  if (anyDuplicated(chromhmm$state) || !all(unlist(states[4:7]) %in% chromhmm$state)) {
    stop("ChromHMM state has no unique published color")
  }
  d <- sheet(8,9)
  r2_censored <- d[[7]]=="<0.6"
  r2 <- d[[7]]
  r2[r2_censored] <- NA_character_
  gwas <- data.frame(chr=chromosome(d[[3]]), pos=source_number(d[[4]],"GWAS position"),
                     id=d[[2]], source=d[[5]], score=source_number(d[[6]],"−log10(P)",TRUE),
                     r2=source_number(r2,"LD r²",TRUE), r2_censored=r2_censored,
                     color=source_rgba(d[[9]]))
  if (!all((gwas$source=="GWAS" & (is.na(gwas$score) | gwas$score>=0)) |
           (gwas$source=="FUMA Reference Panel" & is.na(gwas$score) & is.finite(gwas$r2))) ||
      any(gwas$r2<0 | gwas$r2>1,na.rm=TRUE)) {
    stop("GWAS and reference-panel point semantics disagree")
  }
  d <- sheet(9,5)
  genes <- data.frame(gene=d[[1]], chr=chromosome(d[[2]]), start=source_number(d[[3]],"gene start"),
                      end=source_number(d[[4]],"gene end"), strand=source_number(d[[5]],"strand"))
  if (anyNA(genes$gene) || anyDuplicated(genes$gene) || any(!genes$strand %in% c(-1,1))) stop("Invalid gene annotations")

  data <- list(links=links,loci=loci,clumps=clumps,sectors=sectors,occurrence=occurrence,
               partners=partners,states=states,chromhmm=chromhmm,gwas=gwas,genes=genes)
  if (file.exists(segments_file)) {
    data$segments <- read_segments(segments_file, sectors, chromhmm)
  }
  validate_tracks(data)
  data
}

read_segments <- function(file, sectors, palette) {
  s <- utils::read.delim(file,colClasses=c("character","numeric","numeric","character","integer"))
  keys <- c("chr","start0","end0","tissue","state")
  if (!identical(names(s),keys) || anyNA(s)) stop("Invalid ChromHMM interval file")
  s$chr <- chromosome(s$chr)
  if (any(s$start0>=s$end0) ||
      any(!s$chr %in% sectors$chr) || any(!s$state %in% palette$state) ||
      any(!s$tissue %in% c("LV","RV","RA","Fetal"))) stop("Invalid ChromHMM interval file")
  s <- s[order(s$chr,s$tissue,s$start0),]
  by_track <- split(s,interaction(s$chr,s$tissue,drop=TRUE))
  if (length(by_track)!=4L*nrow(sectors)) stop("Incomplete ChromHMM sector or tissue coverage")
  for (track in by_track) {
    bounds <- sectors[match(track$chr[1],sectors$chr),]
    if (track$start0[1]>bounds$start || tail(track$end0,1)<bounds$end ||
        any(head(track$end0,-1)!=tail(track$start0,-1))) {
      stop("ChromHMM intervals are not contiguous across published window: ", track$chr[1]," / ",track$tissue[1])
    }
  }
  s
}

validate_tracks <- function(data) {
  bounds <- data$sectors
  within <- function(chr, left, right, name, allow_partial=FALSE) {
    key <- match(chr,bounds$chr)
    if (anyNA(key) || any(!is.finite(left) | !is.finite(right) | left>right)) {
      stop("Invalid position or unknown chromosome in ",name)
    }
    inside <- if (allow_partial) right>=bounds$start[key] & left<=bounds$end[key]
              else left>=bounds$start[key] & right<=bounds$end[key]
    if (!all(inside)) stop("Records outside published window in ",name)
  }
  for (key in c("loci","clumps","genes")) {
    t <- data[[key]]
    within(t$chr,t$start,t$end,key,allow_partial=key=="genes")
  }
  for (key in c("occurrence","partners","states","gwas")) {
    t <- data[[key]]
    within(t$chr,t$pos,t$pos,key)
  }
  link <- data$links
  within(link$from_chr,link$from_start,link$from_end,"link source")
  within(link$to_chr,link$to_start,link$to_end,"link target")
  if (any(data$occurrence$value<0 | data$occurrence$value>1) ||
      any(data$partners$value<0 | data$partners$value>1)) stop("Source normalization outside [0,1]")
  invisible(TRUE)
}
