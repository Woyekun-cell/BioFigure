args <- commandArgs(trailingOnly=TRUE)
stopifnot(length(args)==2L)
sheet <- readxl::read_excel(args[[1]],sheet="Fig1,b")
stopifnot(nrow(sheet)==600L,identical(names(sheet),
  c("ASV","Sample","Abundance","id_samples","Name","Replicate","Names_rep","Kingdom","Phylum","Class")))
dir.create(dirname(args[[2]]),showWarnings=FALSE,recursive=TRUE)
write.csv(sheet,args[[2]],row.names=FALSE,na="")
