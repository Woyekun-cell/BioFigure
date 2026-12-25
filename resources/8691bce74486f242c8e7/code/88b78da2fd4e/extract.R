# Digitise visible marks of the standalone A plot from Scalpel生信分析.
# Input is a display image, never a measurement table.
out=commandArgs(TRUE)[1];dir.create(out,recursive=TRUE,showWarnings=FALSE)
im=png::readPNG("panel.png");stopifnot(all(dim(im)[1:2]==c(862,1080)))
r=im[,,1]*255;g=im[,,2]*255;b=im[,,3]*255;x=col(r);y=row(r)
area=x>10 & x<1076 & y>7 & y<849 & !(x<65&y<103) & !(x<180&y>711) &
 !(x>194&x<405&y>754&y<793) & !(x>198&x<364&y>=793) & !(x>735&y>731) & !(x>643&y>803)
score=(255-r)*.72+(g-r)*1.2
mask=area & g-r>=12 & r<198 & g>b-16 & abs(g-b)<75
score[!mask]=0
set.seed(17);score=score+matrix(runif(length(r),0,.001),nrow(r))
peak=mask
for(dx in -2:2)for(dy in -2:2)if(dx*dx+dy*dy<=5)
 peak=peak & score>=score[(seq_len(nrow(r))+dy-1)%%nrow(r)+1,(seq_len(ncol(r))+dx-1)%%ncol(r)+1]
# Sample dark regions with merged dots, separately from the peaks.
extra=mask & r<99 & x%%3==0 & y%%3==0
q=peak|extra
# Visual gradient position, not re-estimated identity.
tone=ifelse(g[q]-b[q]>6,.75+pmin(.25,(g[q]-b[q]-6)/110),pmax(0,pmin(.74,(g[q]-47)/195)))
d=data.frame(x=x[q],y=y[q],tone=round(tone,3),radius=ifelse(peak[q],2.25+tone*.83,2.05))
write.csv(d,file.path(out,'marks.csv'),row.names=FALSE)
# Build reference support from background swatches. Aggregate in 10 px windows.
keep=area & x>85 & x<957 & y>116 & y<690 & r>=209&r<=232&g-r>=6&g-r<=18&g-b>=2
a=matrix(tabulate(1+(x[keep]-1)%/%10+108*((y[keep]-1)%/%10),108*87),108)
smooth=function(a)apply(a,2,function(z)as.numeric(stats::filter(z,c(1,2,3,2,1)/9)))
a=t(smooth(t(smooth(a))));a[is.na(a)]=0
cl=contourLines(seq(5,1075,10),seq(5,865,10),a,levels=5)
poly=do.call(rbind,lapply(seq_along(cl),function(i)if(length(cl[[i]]$x)>14)data.frame(group=i,x=round(cl[[i]]$x,2),y=round(cl[[i]]$y,2))))
write.csv(poly,file.path(out,'contours.csv'),row.names=FALSE)
print(c(nrow(d),length(unique(poly$group)),nrow(poly)))
