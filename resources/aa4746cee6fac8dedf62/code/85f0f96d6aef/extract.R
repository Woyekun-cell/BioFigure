# The layout and visual categories were read from Saraswat et al., Nature Fig. 5e.
out=commandArgs(TRUE)[1];dir.create(out,recursive=TRUE,showWarnings=FALSE)
n=read.table(text="
gene x y lx ly align parts
EGR1 382 128 383 111 c gold
SOX4 403 129 421 113 c lime:cyan
SOX11 424 134 431 125 l mist:navy
BCL11B 461 152 469 144 l navy:mist
MYC 490 181 497 170 l mauve
HES1 500 196 508 188 l mauve
DDIT3 507 212 516 207 l mauve
JUND 512 232 522 229 l mauve
MAF 514 250 524 249 l mauve
ATF3 513 269 523 270 l mauve
ETS1 510 288 520 290 l mauve
JUNB 503 308 513 310 l mauve
RELB 493 326 502 328 l mauve
JUN 481 343 491 346 l plum:mauve
HSF1 466 358 476 362 l plum
FOSL2 449 369 458 375 l plum
NFATC2 430 377 438 388 l plum
PPARA 410 383 415 400 l plum
RUNX2 389 384 390 411 c plum
NPAS2 369 383 369 402 r rose:plum
ELF1 349 378 341 391 r rose
HIF1A 330 370 320 379 r rose
PRRX1 312 359 302 363 r red:rose
RORA 297 345 287 348 r amber:coral:red
NFIA 283 328 273 331 r lime:amber:red
TRPS1 273 310 262 312 r amber:rose
GLI3 265 292 254 293 r amber
ETV5 261 271 250 272 r amber
ESR2 260 251 249 251 r amber
MEOX2 263 230 252 229 r amber
FOXP1 268 209 257 209 r gold
CREB5 277 190 266 188 r rust
SOX6 288 172 277 169 r rust:forest
TCF7L1 305 157 293 152 r leaf
TCF7L2 322 145 310 136 r forest
ETV1 340 136 332 124 r leaf:gold
MYBL1 361 130 341 111 c gold
",header=TRUE)
n$rank=seq_len(nrow(n))
n$predicted=n$gene%in%c('TCF7L2','TCF7L1','SOX6','TRPS1','ELF1','NFATC2','MAF','DDIT3','HES1')
b=read.table(text='r start end fill title tx ty x1 y1 x2 y2
211 95 202 #DAB953 Proliferative 94 295 155 297 181 293
211 247 319 #DAB953 NA NA NA NA NA NA NA
200 95 202 #DF7833 AC-like 226 452 245 437 276 416
200 247 319 #2466A1 Neuronal-like 516 37 480 50 464 76
193 222 284 #409978 OPC-NPC-like 185 100 NA NA NA NA
193 -41 130 #A63152 Gliosis–hypoxia 648 310 NA NA NA NA',header=TRUE,comment.char='')
b$start[5]=202
write.csv(b,file.path(out,'bands.csv'),row.names=FALSE)
write.csv(data.frame(hub='MYT1L',opened=.03,closed=.97,start=-63.5,end=-44),file.path(out,'summary.csv'),row.names=FALSE)
t=readxl::read_excel('table11.xlsx',sheet='B_DARs_MYT1Lbound',skip=2)
tr=t[t[['Topic Regulator (TR)']]==1,]
n$positive=sapply(n$gene,function(g)sum(tr[['Gene Name']]==g & tr$Fold>0))
n$negative=sapply(n$gene,function(g)sum(tr[['Gene Name']]==g & tr$Fold<0))
n$source=ifelse(n$positive+n$negative>0,'panel + Table 11B','panel only')
stopifnot(nrow(tr)==121,length(unique(tr[['Gene Name']]))==71,identical(n$gene[n$source=='panel only'],'NFATC2'))
write.csv(n,file.path(out,'nodes.csv'),row.names=FALSE)
