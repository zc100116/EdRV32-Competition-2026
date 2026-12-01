// Experiment only: small kernels whose data exceeds L1. K selects the kernel.
typedef unsigned u; typedef unsigned char b;
extern volatile u tohost; static u seed=12345;
static u rnd(void){seed^=seed<<13;seed^=seed>>17;seed^=seed<<5;return seed;}
static u out;
#if K==0 // hash table, 1 MiB, insert + lookup
static struct {u k,v;} t[1<<17];
static void init(void){}
static void run(void){for(u i=0;i<25000;i++){u k=rnd()|1;u h=(k*2654435761u)>>15;while(t[h].k&&t[h].k!=k)h=(h+1)&0x1ffff;t[h].k=k;t[h].v+=i;out+=t[h].v;}
 seed=12345;for(u i=0;i<40000;i++){u k=rnd()|1;u h=(k*2654435761u)>>15;while(t[h].k&&t[h].k!=k)h=(h+1)&0x1ffff;out^=t[h].v;}}
#elif K==1 // binary search tree, 32k nodes of 32 bytes
struct n{struct n*l,*r;u k,p[5];};static struct n a[32768];static struct n*root;static u cnt;
static void ins(u k){struct n**p=&root;while(*p)p=k<(*p)->k?&(*p)->l:&(*p)->r;a[cnt].k=k;*p=&a[cnt++];}
static void init(void){for(u i=0;i<32768;i++)ins(rnd());}
static void run(void){for(u i=0;i<8000;i++){u k=rnd();struct n*p=root;while(p){out+=p->p[0]+1;p=k<p->k?p->l:p->r;}}}
#elif K==2 // quicksort through a compare callback, 256 KiB
static u a[65536];typedef int(*cmp)(const void*,const void*);
static int c(const void*x,const void*y){u p=*(const u*)x,q=*(const u*)y;return p<q?-1:p>q;}
static void qs(u*l,u*r,cmp f){while(r-l>12){u p=l[(r-l)/2];u*i=l,*j=r;while(i<=j){while(f(i,&p)<0)i++;while(f(j,&p)>0)j--;if(i<=j){u t=*i;*i++=*j;*j--=t;}}
 if(j-l<r-i){qs(l,j,f);l=i;}else{qs(i,r,f);r=j;}}
 for(u*i=l+1;i<=r;i++){u v=*i,*j=i;while(j>l&&f(j-1,&v)>0){*j=j[-1];j--;}*j=v;}}
static void init(void){for(u i=0;i<65536;i++)a[i]=rnd();}
static void run(void){qs(a,a+12000,c);out=a[5];}
#elif K==3 // LZ-style match finder over 256 KiB of skewed text
static b s[262144],d[300000];static u h[16384];
static void init(void){for(u i=0;i<sizeof s;i++){u r=rnd();s[i]=(r&48)&&i>4000?s[i-1-(r>>20)%3900]:'a'+(r>>8)%26;}}
static void run(void){u o=0;for(u i=1;i+8<60000;){u w=s[i]|s[i+1]<<8|s[i+2]<<16;u x=(w*2654435761u)>>18;u m=h[x];h[x]=i;u l=0;
 if(m&&i-m<60000)while(l<250&&i+l<60000&&s[m+l]==s[i+l])l++;if(l>3){d[o++]=l;d[o++]=i-m;d[o++]=(i-m)>>8;i+=l;}else d[o++]=s[i++];}out=o;}
#elif K==4 // bytecode interpreter with indirect dispatch
static b p[4096];static u r[16];
static void init(void){for(u i=0;i<4096;i++)p[i]=rnd()>>9;}
static void run(void){for(u n=0;n<40;n++)for(u i=0;i<4000;i+=2){u op=p[i]&15,x=p[i+1]&15,y=p[i+1]>>4;
 switch(op){case 0:r[x]+=r[y];break;case 1:r[x]-=r[y];break;case 2:r[x]^=r[y];break;case 3:r[x]=r[y]<<3;break;case 4:r[x]=r[y]>>5;break;
 case 5:r[x]|=y;break;case 6:r[x]&=~y;break;case 7:r[x]*=r[y]|1;break;case 8:r[x]=p[r[y]&4095];break;case 9:if(r[x]&1)i+=2;break;
 case 10:r[x]=i;break;case 11:r[x]+=y;break;case 12:r[x]=-r[y];break;case 13:r[x]=r[y]<r[x];break;case 14:p[4000+x]=r[y];break;default:out+=r[x];}}}
#else // copy and checksum, 1 MiB, like page/socket buffer traffic
static u a[131072],e[131072];
static void init(void){for(u i=0;i<131072;i+=64)a[i]=i;}
static void run(void){for(u n=0;n<2;n++){for(u i=0;i<131072;i+=4){u w=a[i],x=a[i+1],y=a[i+2],z=a[i+3];e[i]=w;e[i+1]=x;e[i+2]=y;e[i+3]=z;}
 u s=0;for(u i=0;i<131072;i++){s+=e[i];s+=s<e[i];}out+=s;}}
#endif
__attribute__((noinline)) void start_time(void){__asm__ volatile("nop");}
__attribute__((noinline)) void stop_time(void){__asm__ volatile("nop");}
int main(void){init();start_time();run();stop_time();__asm__ volatile(""::"r"(out));return 0;}
