args=commandArgs(TRUE);out=args[1];dir.create(out,showWarnings=FALSE)
d=readxl::read_excel('ed9.xlsx',sheet='ED9',.name_repair='minimal')
v=readxl::read_excel('table10.xlsx',sheet='Node frequencies',skip=1)
t=readxl::read_excel('table10.xlsx',sheet='Tree structure')
stopifnot(all(as.matrix(d[,2:9])==as.matrix(v)),identical(d[[21]],t[[11]]),identical(d[[20]],t[[10]]))
n=data.frame(id=as.integer(sub('Node ','',v$Nodes)),parent=t[[11]],feature=match(t[[9]],c("Number of clusters in a 3'UTR","ΣB","ΔΣB","Number of binding sites in a cluster","Proximity to PAS","UTR length","Transcript Level")),level=c('L','M','H','LM','MH')[match(t[[10]],c('<= 1','(1, 2]','> 2','<= 2','> 1'))],v[,2:8])
stopifnot(identical(n$id,1:25),all(rowSums(n[,6:11])==n$Frequency))
# Published 2074 x 2463 panel, inner patch medians. Separately transcribed count badges.
im=jpeg::readJPEG("ed9.jpg");stopifnot(all(dim(im)==c(2463,2074,3)))
mat=sapply(0:6,function(j)sapply(0:20,function(i){
 x=round(1554+55.9*j);y=round(336+60.35*i)
 g=median(im[y+(-9:9),x+(-9:9),2]);stopifnot(g<.35||g>.7)
 if(g<.35)'H' else if(g<.94)'M' else 'L'
}))
colnames(mat)=paste0('F',1:7)
g=data.frame(group=1:21,N=c(10,8,19,28,52,25,NA,45,26,10,13,9,5,17,10,9,11,55,5,22,34),pool=c(1:6,6,8:21),class=rep(c('HH','HM','LM','LL','MH','ML'),c(5,4,3,3,3,3)),mat)
stopifnot(sum(g$N,na.rm=TRUE)==413)
write.csv(n,file.path(out,'nodes.csv'),row.names=FALSE);write.csv(g,file.path(out,'groups.csv'),row.names=FALSE)
