bf_ghostscript_command <-
function () 
{
    configured <- trimws(Sys.getenv("R_GSCMD", unset = ""))
    if (nchar(configured) >= 2 && substr(configured, 1, 1) %in% 
        c("\"", "'") && substr(configured, nchar(configured), 
        nchar(configured)) == substr(configured, 1, 1)) 
        configured <- substr(configured, 2, nchar(configured) - 
            1)
    resolve <- function(value) {
        candidate <- if (file.exists(value)) 
            value
        else unname(Sys.which(value))[1]
        if (!length(candidate) || is.na(candidate) || !nzchar(candidate) || 
            !file.exists(candidate) || dir.exists(candidate)) 
            return(NULL)
        normalizePath(candidate, winslash = "/", mustWork = TRUE)
    }
    if (nzchar(configured)) {
        command <- resolve(configured)
        if (is.null(command)) 
            stop("NEEDS_PDF_DEVICE: R_GSCMD must identify an existing Ghostscript executable; no fallback is allowed")
        return(command)
    }
    for (name in c("gs", "gswin64c", "gswin32c")) {
        command <- resolve(name)
        if (!is.null(command)) 
            return(command)
    }
    stop("NEEDS_PDF_DEVICE: install Ghostscript (gs/gswin64c/gswin32c) or set R_GSCMD to its executable")
}
.bf_pdf_font_faces <-
function (font) 
{
    if (!is.list(font) || !font$family %in% c("Arial", "Helvetica") || 
        !is.character(font$path) || length(font$path) != 1 || 
        !file.exists(font$path)) 
        stop("NEEDS_PDF_FONT: resolved Arial/Helvetica font required")
    matched <- systemfonts::match_fonts(rep(font$family, 4), 
        italic = c(FALSE, FALSE, TRUE, TRUE), weight = c("normal", 
            "bold", "normal", "bold"))
    info <- systemfonts::font_info(path = matched$path, index = matched$index)
    if (nrow(info) != 4 || any(info$family != font$family) || 
        any(!file.exists(matched$path)) || normalizePath(font$path) != 
        normalizePath(matched$path[1]) || font$index != matched$index[1]) 
        stop("NEEDS_PDF_FONT: font file/faces differ from the exact resolved family; substitution is forbidden")
    names <- if (font$family == "Arial") 
        c("ArialMT", "ArialMT-Bold", "ArialMT-Italic", "ArialMT-BoldItalic")
    else c("Helvetica", "Helvetica-Bold", "Helvetica-Oblique", 
        "Helvetica-BoldOblique")
    afm_dir <- file.path(R.home("library"), "grDevices", "afm")
    afm <- vapply(c(names, "Symbol"), function(name) {
        files <- file.path(afm_dir, paste0(name, c(".afm", ".afm.gz")))
        found <- files[file.exists(files)]
        if (!length(found)) 
            stop(paste("NEEDS_PDF_FONT: exact AFM metrics missing for", 
                name))
        found[1]
    }, character(1))
    for (i in seq_len(4)) {
        connection <- if (endsWith(afm[i], ".gz")) 
            gzfile(afm[i], open = "rt", encoding = "latin1")
        else file(afm[i], open = "rt", encoding = "latin1")
        header <- tryCatch(readLines(connection, n = 32, warn = FALSE), 
            finally = close(connection))
        ps <- sub("^FontName[[:space:]]+", "", header[grepl("^FontName[[:space:]]+", 
            header)])
        if (length(ps) != 1 || ps != info$name[i] || !grepl("^[A-Za-z0-9_.-]+$", 
            ps)) 
            stop("NEEDS_PDF_FONT: AFM PostScript face differs from the actual installed font; substitution is forbidden")
    }
    metrics <- grDevices::Type1Font(family = info$name[1], metrics = unname(afm), 
        encoding = "default")
    registered <- grDevices::pdfFonts()[[font$family]]
    same_metrics <- !is.null(registered) && identical(registered$family, 
        metrics$family) && identical(sub("[.]gz$", "", basename(registered$metrics)), 
        sub("[.]gz$", "", basename(metrics$metrics)))
    if (!same_metrics) 
        do.call(grDevices::pdfFonts, setNames(list(metrics), 
            font$family))
    lapply(seq_len(4), function(i) list(style = c("regular", 
        "bold", "italic", "bold-italic")[i], family = font$family, 
        postscript_name = info$name[i], path = normalizePath(matched$path[i], 
            winslash = "/", mustWork = TRUE), index = matched$index[i], 
        sha256 = digest::digest(file = matched$path[i], algo = "sha256"), 
        afm_path = normalizePath(afm[i], winslash = "/", mustWork = TRUE), 
        afm_sha256 = digest::digest(file = afm[i], algo = "sha256")))
}
.bf_gs_run <-
function (command, args) 
{
    output <- suppressWarnings(system2(command, args = shQuote(args), 
        stdout = TRUE, stderr = TRUE))
    status <- attr(output, "status")
    if (is.null(status)) 
        status <- 0L
    if (status != 0L) 
        stop(paste("NEEDS_PDF_DEVICE: Ghostscript failed; close the PDF device and verify R_GSCMD/version:", 
            paste(output, collapse = "\n")))
    if (any(grepl("substitut|can't find|cannot find|not found|cannot load|can't load|invalidfont|unknown font|failed to load", 
        output, ignore.case = TRUE))) 
        stop(paste("NEEDS_PDF_FONT: Ghostscript reported font/resource substitution:", 
            paste(output, collapse = "\n")))
    output
}
.bf_pdf_info <-
function (path, command) 
{
    query <- paste("/BFCtx << >> .PDFInit def BFFile (r) file BFCtx .PDFStream", 
        "BFCtx .PDFInfo (BF_PAGES=) print /NumPages get =", "BFCtx 0 .PDFPageInfoExt dup /MediaBox get (BF_BOX=) print ==", 
        "dup /Fonts known { /Fonts get { (BF_FONT=) print dup /BaseFont get", 
        "256 string cvs print (|) print /Embedded get == } forall } { pop } ifelse", 
        "BFCtx .PDFClose quit")
    output <- .bf_gs_run(command, c("-q", "-dNODISPLAY", "-dNOSAFER", 
        paste0("-sBFFile=", path), "-c", query))
    pages <- output[startsWith(output, "BF_PAGES=")]
    box <- output[startsWith(output, "BF_BOX=")]
    if (length(pages) != 1 || length(box) != 1) 
        stop("NEEDS_PDF_DEVICE: Ghostscript cannot audit actual PDF pages and font resources")
    pages <- suppressWarnings(as.integer(sub("BF_PAGES=", "", 
        pages, fixed = TRUE)))
    values <- strsplit(chartr("[]", "  ", sub("BF_BOX=", "", 
        box, fixed = TRUE)), "[[:space:]]+")[[1]]
    values <- suppressWarnings(as.numeric(values[nzchar(values)]))
    if (length(values) != 4 || any(!is.finite(values)) || length(pages) != 
        1 || is.na(pages)) 
        stop("invalid actual PDF page metrics")
    fonts <- lapply(output[startsWith(output, "BF_FONT=")], function(line) {
        fields <- strsplit(sub("BF_FONT=", "", line, fixed = TRUE), 
            "|", fixed = TRUE)[[1]]
        if (length(fields) != 2 || !fields[2] %in% c("true", 
            "false")) 
            stop("invalid actual PDF font embedding audit")
        list(name = fields[1], embedded = fields[2] == "true")
    })
    list(page_count = pages, width_mm = (values[3] - values[1]) * 
        25.399999999999999/72, height_mm = (values[4] - values[2]) * 
        25.399999999999999/72, fonts = fonts, inspection_log = output)
}
bf_pdf_open <-
function (path, width_mm, height_mm, font, bg = "#FFFFFF") 
{
    if (!is.numeric(width_mm) || length(width_mm) != 1 || !is.finite(width_mm) || 
        width_mm <= 0 || !is.numeric(height_mm) || length(height_mm) != 
        1 || !is.finite(height_mm) || height_mm <= 0) 
        stop("PDF width_mm and height_mm must be positive finite millimetres")
    if (!is.character(bg) || length(bg) != 1 || !toupper(bg) %in% 
        c("WHITE", "#FFFFFF")) 
        stop("PDF background must be opaque white")
    if (!is.null(path) && (!is.character(path) || length(path) != 
        1 || !nzchar(path))) 
        stop("PDF path must be one filename or NULL for measurement")
    faces <- .bf_pdf_font_faces(font)
    if (!is.null(path)) 
        bf_ghostscript_command()
    grDevices::pdf(file = path, width = width_mm/25.399999999999999, 
        height = height_mm/25.399999999999999, family = font$family, 
        bg = "#FFFFFF", useDingbats = FALSE, paper = "special", 
        compress = TRUE)
    invisible(list(device = grDevices::dev.cur(), font_faces = faces, 
        width_mm = width_mm, height_mm = height_mm))
}
bf_pdf_finalize <-
function (path, font, width_mm, height_mm) 
{
    if (!is.character(path) || length(path) != 1 || !file.exists(path)) 
        stop("PDF file required; close its device before finalization")
    if (!is.numeric(width_mm) || length(width_mm) != 1 || !is.finite(width_mm) || 
        width_mm <= 0 || !is.numeric(height_mm) || length(height_mm) != 
        1 || !is.finite(height_mm) || height_mm <= 0) 
        stop("PDF width_mm and height_mm must be positive finite millimetres")
    path <- normalizePath(path, winslash = "/", mustWork = TRUE)
    command <- bf_ghostscript_command()
    faces <- .bf_pdf_font_faces(font)
    input_hash <- digest::digest(file = path, algo = "sha256")
    initial <- .bf_pdf_info(path, command)
    if (initial$page_count != 1) 
        stop("standalone figure PDF must contain exactly one page")
    initial_error_pt <- c(width = (initial$width_mm - width_mm) * 
        72/25.399999999999999, height = (initial$height_mm - 
        height_mm) * 72/25.399999999999999)
    if (any(abs(initial_error_pt) > 1.0001)) 
        stop("input PDF size differs from requested size beyond base-R whole-point quantization")
    embedded <- tempfile("bf-embedded-", tmpdir = dirname(path), 
        fileext = ".pdf")
    fontmap <- tempfile("bf-fontmap-", tmpdir = dirname(path))
    on.exit(unlink(c(embedded, fontmap)), add = TRUE)
    hex <- function(value) paste(sprintf("%02x", as.integer(charToRaw(enc2utf8(value)))), 
        collapse = "")
    writeLines(vapply(faces, function(face) paste0("/", face$postscript_name, 
        " <", hex(face$path), "> ;"), character(1)), fontmap, 
        useBytes = TRUE)
    execution <- .bf_gs_run(command, c("-q", "-dNOPAUSE", "-dBATCH", 
        "-dNOSAFER", "-dNOPLATFONTS", "-sDEVICE=pdfwrite", "-dAutoRotatePages=/None", 
        "-dEmbedAllFonts=true", "-dSubsetFonts=true", paste0("-sFONTMAP=", 
            normalizePath(fontmap, winslash = "/", mustWork = TRUE)), 
        paste0("-sFONTPATH=", paste(unique(vapply(faces, function(x) dirname(x$path), 
            character(1))), collapse = .Platform$path.sep)), 
        paste0("-dDEVICEWIDTHPOINTS=", format(width_mm * 72/25.399999999999999, 
            digits = 16, scientific = FALSE, trim = TRUE)), paste0("-dDEVICEHEIGHTPOINTS=", 
            format(height_mm * 72/25.399999999999999, digits = 16, 
                scientific = FALSE, trim = TRUE)), "-dFIXEDMEDIA", 
        paste0("-sOutputFile=", embedded), "-c", "<< /NeverEmbed [] >> setdistillerparams", 
        "-f", path))
    if (!file.exists(embedded) || file.info(embedded)$size <= 
        0) 
        stop("PDF font embedding produced no artifact")
    actual <- .bf_pdf_info(normalizePath(embedded, winslash = "/", 
        mustWork = TRUE), command)
    if (actual$page_count != 1) 
        stop("standalone figure PDF must contain exactly one page")
    error_pt <- c(width = (actual$width_mm - width_mm) * 72/25.399999999999999, 
        height = (actual$height_mm - height_mm) * 72/25.399999999999999)
    if (any(abs(error_pt) > 0.0051000000000000004)) 
        stop("actual PDF MediaBox differs beyond half of the0.01pt serialization unit")
    allowed <- vapply(faces, `[[`, "", "postscript_name")
    if (!length(actual$fonts) || any(!vapply(actual$fonts, function(x) isTRUE(x$embedded), 
        logical(1))) || any(!vapply(actual$fonts, function(x) sub("^[A-Z]{6}[+]", 
        "", x$name) %in% allowed, logical(1)))) 
        stop("NEEDS_PDF_FONT: every actual PDF font must be an embedded exact Arial/Helvetica face")
    if (digest::digest(file = path, algo = "sha256") != input_hash) 
        stop("PDF changed during finalization; original file retained")
    if (!file.copy(embedded, path, overwrite = TRUE)) 
        stop("cannot save verified embedded-font PDF")
    invisible(c(actual, list(path = path, sha256 = digest::digest(file = path, 
        algo = "sha256"), ghostscript = command, font_faces = faces, 
        mediabox_error_pt = as.list(error_pt), max_mediabox_error_pt = 0.0051000000000000004, 
        execution_log = execution, scope = "Actual PDF technical audit; separate final visual inspection required.")))
}


# Maziak et al., Nature Genetics (2026), Fig.1g. DOI:10.1038/s41588-026-02503-3.
# Portable replay: Rscript draw_figure.R [maziak-fig1g-intersections.csv] [output_prefix]
# The paired table retains all six-stage exact membership signatures and per-stage
# record counts. Its count is the author's FUN=max summary, not unique merged loci.
# NC9 and signatures below80 remain in analysis and marginal totals; the native
# ComplexUpset min_size filter omits NC9 from the five-stage display automatically.
suppressPackageStartupMessages({library(ggplot2);library(ComplexUpset);library(cowplot)})
args<-commandArgs(trailingOnly=TRUE);fa<-grep('^--file=',commandArgs(),value=TRUE)
here<-if(length(fa)) dirname(normalizePath(sub('^--file=','',fa[1]))) else getwd()
input<-if(length(args)) args[1] else file.path(here,'maziak-fig1g-intersections.csv')
prefix<-if(length(args)>1) args[2] else file.path(here,'maziak-fig1g')
f<-read.csv(input,check.names=FALSE,stringsAsFactors=FALSE)
stages<-paste0('NC',9:14);display<-paste0('NC',10:14)
stopifnot(nrow(f)==63,all(f$count>=0),all(unlist(f[stages]) %in% c(0,1)),!anyDuplicated(f$intersection_id),
 identical(as.integer(apply(f[paste0(stages,'_record_count')],1,max)),as.integer(f$count)))
expanded<-f[rep(seq_len(nrow(f)),f$count),stages];expanded[]<-lapply(expanded,as.logical)
semantics<-upset_data(expanded,intersect=stages,min_size=80,sort_sets=FALSE,encode_sets=FALSE)
selected<-f[f$count>=80,];selected<-selected[order(-selected$count),]
stopifnot(identical(as.integer(selected$count),c(1624L,369L,289L,276L,234L,174L,123L,119L,94L)),
 identical(as.integer(sort(semantics$sizes$exclusive_intersection,decreasing=TRUE)),as.integer(selected$count)),
 identical(semantics$sets_ordering_in_ids,display),all(selected$show_column==1),all(selected$published_column==seq_len(9)))
margins<-colSums(expanded)
stopifnot(identical(as.integer(margins),c(18L,231L,658L,1254L,1486L,2656L)))
# BioFigure Bright categorical bank. The intersection series retains neutral
# bars so its fill cannot imply membership in one particular nuclear cycle.
colors<-c(NC10='#68AED4',NC11='#DC9295',NC12='#2DB8B3',NC13='#AE9CDC',NC14='#C69F6A')
font_match<-systemfonts::match_fonts('Arial');font_info<-systemfonts::font_info(path=font_match$path,index=font_match$index)
if(font_info$family!='Arial') stop('Arial required; substitution is forbidden')
font<-list(family='Arial',path=font_match$path,index=font_match$index)
W<-136;H<-77;dpi<-300
base_theme<-theme(text=element_text(family='Arial',size=8,color='#22272B'),
 axis.text=element_text(size=7.5,color='#22272B'),axis.title=element_text(size=8),
 panel.grid=element_blank(),panel.background=element_rect(fill='white',color=NA),plot.margin=margin(2,2,2,2,'mm'),
 axis.line=element_line(linewidth=.22,color='#30343B'),axis.ticks=element_line(linewidth=.22),
 legend.position='none',plot.background=element_rect(fill='white',color=NA))
# Keep the source min_size and all-six expansion: native set marginals include
# undisplayed signatures, whereas the matrix shows only the nine large groups.
themes<-upset_themes
themes$default<-base_theme
themes$intersections_matrix<-base_theme+theme(axis.text.y=element_text(size=8),axis.title.y=element_blank(),axis.text.x=element_blank(),axis.ticks.x=element_blank())
themes$overall_sizes<-base_theme
up<-upset(expanded,intersect=stages,name=NULL,min_size=80,sort_sets=FALSE,
 set_sizes=(upset_set_size(geom=geom_bar(width=.6,colour='#30343B',linewidth=.35))+
  scale_y_reverse(breaks=c(0,1000,2000),labels=c('0','1,000','2,000'))+
  ylab('Loop count')+base_theme+theme(axis.text.y=element_blank(),axis.ticks.y=element_blank(),axis.title.y=element_blank())),
 base_annotations=list('Loop\nintersects'=intersection_size(counts=TRUE,colour='#30343B',linewidth=.35,
  fill='#4C5055',text=list(size=7.5/ggplot2::.pt,family='Arial',fontface='plain'),
  text_colors=c(on_background='#22272B',on_bar='white'),
  text_mapping=aes(label=scales::comma(exclusive_intersection_size,accuracy=1)))+
  scale_y_continuous(breaks=c(0,500,1000,1500),labels=c('0','500','1,000','1,500'),expand=expansion(mult=c(0,.08)))+
  base_theme+theme(axis.text.x=element_blank(),axis.ticks.x=element_blank())+xlab('Intersection')),
 queries=lapply(display,function(s) upset_query(set=s,fill=colors[[s]])),
 matrix=intersection_matrix(geom=geom_point(size=2.25),segment=geom_segment(linewidth=.4),
  outline_color=list(active='#30343B',inactive='#C8CDD1')),
 width_ratio=.22,height_ratio=1,
 themes=themes,stripes=upset_stripes(colors=c('white','white')))+xlab('Grouping')
bf_pdf_open(NULL,W,H,font)
up_grob<-patchwork::patchworkGrob(up)
dev.off()
plot<-cowplot::ggdraw(up_grob)
allowed<-c('Loop\nintersects','Intersection','Grouping','Loop count',display,'0','500','1,000','1,500','2,000',format(selected$count,big.mark=',',trim=TRUE))
allowed<-unique(allowed)
dir.create(dirname(prefix),recursive=TRUE,showWarnings=FALSE)
formal_root<-Sys.getenv('BIOFIGURE_FORMAL_ROOT');authorization<-Sys.getenv('BIOFIGURE_AUTHORIZATION')
if(nzchar(formal_root)) {
 source(file.path(formal_root,'scripts/figure_style.R'))
 spec_path<-file.path(here,'internal/design-spec.yaml')
 boxes<-data.frame(id=c('data','labels','legend'),x=c(11,1,0),y=c(10,1,0),w=c(123,134,1),h=c(65,75,1))
 bf_render_png(plot,paste0(prefix,'.png'),font,allowed,W,H,W,
  source_files=c(normalizePath(sub('^--file=','',fa[1])),normalizePath(input),file.path(formal_root,'scripts/figure_style.R'),spec_path),
  boxes=boxes,allowed_pairs=c('data:labels'),dpi=dpi,min_text_pt=7.5,
  authorization=authorization,skill_root=formal_root,publication_size_class='one-and-half-column')
 stopifnot(file.rename(paste0(prefix,'.png.render.json'),file.path(here,'internal/render-receipt.json')))
} else {
 ragg::agg_png(paste0(prefix,'.png'),width=W,height=H,units='mm',res=dpi,background='white');print(plot);dev.off()
}
bf_pdf_open(paste0(prefix,'.pdf'),W,H,font);print(plot)
grid::grid.force()
vps<-grid::grid.ls(viewports=TRUE,grobs=FALSE,print=FALSE)
panel_vps<-unique(vps$name[grepl('^panel[-.]',vps$name)])
panel_metrics<-lapply(panel_vps,function(n){
 grid::seekViewport(n)
 list(viewport=n,width_mm=grid::convertWidth(grid::unit(1,'npc'),'mm',valueOnly=TRUE),
 height_mm=grid::convertHeight(grid::unit(1,'npc'),'mm',valueOnly=TRUE))
})
dev.off()
pdf_audit<-bf_pdf_finalize(paste0(prefix,'.pdf'),font,W,H)
text<-function(g){out<-character();if(inherits(g,'text'))out<-as.character(g$label);if(length(g$children))out<-c(out,unlist(lapply(g$children,text)));if(length(g$grobs))out<-c(out,unlist(lapply(g$grobs,text)));out}
actual<-unique(text(up_grob));actual<-actual[nzchar(actual)]
audit<-list(schema_version=1,status='PASS',denominator='Author FUN=max exact-signature counts; not unique merged genomic loci.',
 source_record_counts=as.list(setNames(colSums(f[paste0(stages,'_record_count')]),stages)),weighted_margins=as.list(margins),
 analyzed_stages=stages,display_stages=rev(display),threshold=80,total_weighted_count=sum(f$count),
 selected=selected,rendered_text=actual,allowed_text=allowed,font=font,pdf=pdf_audit,canvas_mm=c(W,H),minimum_font_pt=7.5,
 actual_pdf_panels=panel_metrics,palette_id='biofigure-bright-8',semantic_colors=as.list(colors),
 method_boundary='Six author BEDPE tables. Exact unordered two-anchor overlap at5000bp followed by per-stage record membership residual counts and max across stages. No Pico-C matrix or loop calling recomputed.',
 package_versions=as.list(vapply(c('ComplexUpset','ggplot2','patchwork','cowplot','ragg','systemfonts'),function(x)as.character(packageVersion(x)),character(1))))
if(dir.exists(file.path(here,'internal')))jsonlite::write_json(audit,file.path(here,'internal/render-measurements.json'),auto_unbox=TRUE,pretty=TRUE,digits=16)
cat('Rendered',paste0(prefix,c('.pdf','.png')),'\n')
