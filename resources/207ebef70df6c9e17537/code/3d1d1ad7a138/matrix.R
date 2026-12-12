d=readxl::read_excel("fig2.xlsx",skip=1,.name_repair="minimal")
m=apply(d[-1],2,as.numeric);rownames(m)=d[[1]]
tissues=strsplit("Lung Kidney Liver Spleen BoneMarrow Blood LymphNode Omentum Thymus Skin Oral Tongue Heart Breast Vagina Prostate Ovary Uterus Pancreas Ureter CommonBileDuct Colon SmallIntestine Stomach Rectum Bladder Eye Trachea Esophagus Fat Vasculature SkeletalMuscle SalivaryGland Testis"," ")[[1]]
sy=c("Respiratory","Urinary","Digestive","Immune","Immune","Circulatory","Immune","Digestive","Immune","Skin","Digestive","Digestive","Circulatory",rep("Reproductive",5),"Endocrine","Urinary",rep("Digestive",5),"Urinary","Nervous","Respiratory","Digestive","Endocrine","Circulatory","Locomotor","Digestive","Reproductive")
stopifnot(setequal(tissues,colnames(m)),length(sy)==34,all(is.finite(m)))
print(round(m[c(9,5,11,4,6,10,1,2,3,7,12,8),tissues[1:10]],2))
out=commandArgs(TRUE)[1];write.csv(m,file.path(out,"roe.csv"));write.csv(data.frame(tissue=tissues,system=sy),file.path(out,"systems.csv"),row.names=FALSE)
