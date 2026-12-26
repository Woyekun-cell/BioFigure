// Orthographic ray integration on registered (z,y,section) grid.
// Native depth samples, bilinear interpolation in the image plane.
// [[Rcpp::plugins(cpp17)]]
#include <Rcpp.h>
#include <array>
#include <algorithm>
#include <cmath>
using namespace Rcpp;
using namespace std;
static inline float clamp01(float x){return min(1.f,max(0.f,x));}
struct Voxel { float mask=0, strength=0,r=0,g=0,b=0;
 void add(const Voxel &v,float w){mask+=w*v.mask;strength+=w*v.strength;r+=w*v.r;g+=w*v.g;b+=w*v.b;}
};
static void gauss(vector<Voxel>& a,int stride,int len,double sigma){
 double sum=0,w[5];
 for(int j=-2;j<=2;++j){w[j+2]=exp(-.5*j*j/(sigma*sigma));sum+=w[j+2];}
 vector<Voxel> b(a.size());
 for(int k=0;k<int(a.size());++k){
   int pos=k/stride%len;
   for(int j=max(-pos,-2);j<=min(len-1-pos,2);++j)b[k].add(a[k+j*stride],w[j+2]/sum);
 }
 a.swap(b);
}
// kind: 1 single channel, 2 additive channel overlay, 3 PC score, 4 cluster volume.
// [[Rcpp::export]]
IntegerMatrix trace_embryo(IntegerMatrix pos,NumericMatrix value,NumericMatrix pal,
                            int kind,bool dorsal=false,int ss=3, double exaggeration=4.1){
 const int Z=450,Y=120,X=19,st=Z*Y;
 int nr=pos.nrow(), depth=dorsal?Y:X;
 if (value.nrow()!=nr || pos.ncol()!=3 || pal.ncol()!=3 || ss<1 || ss>6)stop("Bad volume geometry");
 vector<Voxel> vol(Z*Y*X);
 for(int i=0;i<nr;i++){
  int a=pos(i,0),b=pos(i,1),c=pos(i,2);
  if(a<0||a>=X||b<0||b>=Y||c<0||c>=Z)stop("Bad coordinate");
  Voxel &v=vol[st*a+Z*b+c];v.mask=1;
  if(kind==1||kind==3){v.strength=value(i,0);}
  else if(kind==2){
   for(int j=0;j<4;++j){
    float t=pow(clamp01(value(i,j)),2.55);
    v.strength+=t;v.r+=t*pal(j,0);v.g+=t*pal(j,1);v.b+=t*pal(j,2);
   }
  }else{
   int j=int(value(i,0))-1;if(j>=pal.nrow())stop("Bad label");
   if(j>=0){v.strength=1;v.r=pal(j,0);v.g=pal(j,1);v.b=pal(j,2);}
  }
 }
 gauss(vol,1,Z,kind==4?.83:(kind==2?.8:.4));gauss(vol,Z,Y,kind==4?.83:(kind==2?.8:.4));gauss(vol,st,X,kind==4?.5:(kind==2?.62:.4));
 int w=Z*ss,h=dorsal?round(ss*X*exaggeration):Y*ss;
 int vstep=dorsal?st:Z, dstep=dorsal?Z:st;
 IntegerMatrix dst(h,w);
 vector<Voxel> image(w*h);
 vector<float> zbuf(w*h,0.f);
 for(int y=0;y<h;++y){
  float py=(y+.5f)*(dorsal?X:Y)/h-.5f;py=max(0.f,min(py,(dorsal?X:Y)-1.0001f));int ay=floor(py);float fy=py-ay;
  if(ay<0||ay>=(dorsal?X:Y)-1)continue;
  for(int x=0;x<w;++x){
   float px=(x+.5f)/ss-.5f; int ax=floor(px);float fx=px-ax;
   if(ax<0||ax>=Z-1)continue;
   int start=ay*vstep+ax;
   float weight=0,signal=0,tr=1,meanDepth=0,opacity=0,rawDepth=0,tt=1;
   float col[3]={0,0,0};
   for(int d=0;d<depth;d++){
    const Voxel* u=&vol[start+d*dstep];
    if(u[0].mask+u[1].mask+u[vstep].mask+u[vstep+1].mask<.0001) continue;
    Voxel t;
    t.add(u[0],(1-fx)*(1-fy));t.add(u[1],fx*(1-fy));
    t.add(u[vstep],(1-fx)*fy);t.add(u[vstep+1],fx*fy);
    float mask=t.mask;if(mask<.003)continue;
    float base=clamp01(mask*(dorsal?.34f:.70f));
    opacity+=tt*base;rawDepth+=tt*base*d;tt*=1-base;
    float v=t.strength/mask;
    float a=0;
    if(kind==1 || kind==3){
      float power=min(1.f,abs(v));
      a=mask*(kind==1?(.012f+.37f*power*power):(.075f+.29f*power))*(dorsal?.20f:1.f);
      signal+=tr*a*v;
    }else{
      a=kind==4?clamp01(1.58f*(t.strength-.23f)):clamp01(t.strength*(dorsal?.117f:.49f));
      if(a<.00001)continue;
      float k=tr*a/t.strength;
      col[0]+=k*t.r;col[1]+=k*t.g;col[2]+=k*t.b;
    }
    weight+=tr*a;meanDepth+=tr*a*d;tr*=1-a;
   }
   if(opacity<.002f)continue;
   int q=x+w*y;
   Voxel &m=image[q];
   m.mask=clamp01(opacity*1.20f);
   if(kind==1||kind==3){
     float t=signal/max(weight,.0001f);
     t=kind==1?clamp01(t*1.20f):clamp01(.5f+t*.93f);
     int i=round(t*(pal.nrow()-1));
     m.r=pal(i,0);m.g=pal(i,1);m.b=pal(i,2);
   }else{
     float gain=kind==4?clamp01(weight*1.16f):clamp01(sqrt(weight)*1.36f);
     float gain2=gain/max(weight,.0001f);
     m.r=col[0]*gain2+(1-gain)*.15f;
     m.g=col[1]*gain2+(1-gain)*.195f;
     m.b=col[2]*gain2+(1-gain)*.265f;
     if(kind==2) {
       float grey=.29*m.r+.55*m.g+.16*m.b;
       float hi=max(m.r,max(m.g,m.b));
       float glow=min(1.14f,.94f/max(.10f,hi));
       m.r=clamp01((grey+1.28f*(m.r-grey))*glow);
       m.g=clamp01((grey+1.28f*(m.g-grey))*glow);
       m.b=clamp01((grey+1.28f*(m.b-grey))*glow);
     }
     m.strength=gain;
   }
   zbuf[q]=((kind==4 && weight>.13f)?meanDepth/weight:rawDepth/opacity)*(dorsal?.6f:1.7f);
  }
 }
 // Average visible depths within a narrow screen-space radius to tame discrete
 // depth steps in the normal field. The projected values are left unchanged.
 if(kind==2 || kind==4){
   vector<float> tmp(w*h);
   for(int k=0;k<4;++k){
     int len=(k%2)?h:w,stride=(k%2)?w:1;
     int radius=kind==2?2*ss:max(1,(int)(ss*.80f));
     for(int n=0;n<w*h;n++){
       if(image[n].mask<.02)continue;
       int j=n/stride%len;
       float m=0,zn=0;
       for(int u=max(-j,-radius);u<=min(len-j-1,radius);u++){
          int ind=n+u*stride;
          float t=image[ind].mask;
          zn+=t*zbuf[ind];m+=t;
       }
       tmp[n]=zn/max(m,.0001f);
     }
     tmp.swap(zbuf);
   }
 }
 // Diffuse relief is calculated from the front depth, not from a 2D contour.
 for(int y=0;y<h;++y)for(int x=0;x<w;++x){
   int q=x+w*y;auto m=image[q];
   if(m.mask<.002f){dst(y,x)=0xffffff;continue;}
   float light=1,spec=0;
   if(kind==2||kind==4){
     int b=ss;
     auto delta=[&](int i){return image[i].mask>.25f?zbuf[i]:zbuf[q]+1.6f;};
     float nx=(delta(min(w-1,x+b)+y*w)-delta(max(0,x-b)+y*w))*.37f;
     float ny=(delta(x+min(h-1,y+b)*w)-delta(x+max(0,y-b)*w))*.37f;
     float diffuse=clamp01((.78f-.36f*nx-.51f*ny)/sqrt(1+nx*nx+ny*ny));
     light=.65f+.42f*diffuse;spec=.052f*pow(diffuse,7);
   }
   auto byte=[&](float a){return (int)round(255*(1-m.mask+m.mask*clamp01(a*light+spec)));};
   dst(y,x)=byte(m.r)*65536+byte(m.g)*256+byte(m.b);
 }
 return dst;
}
