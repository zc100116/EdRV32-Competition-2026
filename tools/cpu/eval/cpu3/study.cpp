// Experiment only: timestamp limit model for in-order and out-of-order cores.
// usage: spike log on stdin; m <begin pc> <end pc> <name>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <vector>
#include <queue>
#include <unordered_map>
#include <algorithm>
#include <string>
using namespace std; typedef uint32_t u; typedef int64_t L;
enum {ALU,LD,ST,BR,JAL,JALR,MUL,DIV,SYS};
struct I{u pc,ad;uint8_t k,rd,r1,r2;uint8_t f,g;uint8_t dl;uint8_t len;uint16_t mm;uint16_t cg;}; // f: bit0 miss(small pred) bit1 miss(big pred) bit2 F2 fix bit3 taken; g: 2b D level,2b I level (0 hit,1 L2,2 mem)
struct Cache{int s,w;vector<u>t;Cache(int kb,int ways):s(kb*1024/32/ways),w(ways),t(s*ways,~0u){}
 bool acc(u a){u l=a>>5;u*p=&t[(l%s)*w];for(int i=0;i<w;i++)if(p[i]==l){for(;i;i--)p[i]=p[i-1];p[0]=l;return true;}for(int i=w-1;i;i--)p[i]=p[i-1];p[0]=l;return false;}};
// Predictor variants. Branches are keyed by the address of their last halfword.
// key: TAGE key is 0 pc>>1 (as in the other models), 1 the word, 2 the word with the halfword bit in the tag.
// lag: the history leaves out the newest lag branches.
// first: the first group after a mispredict uses 0 the right history, 1 the wrong-path history
// (last branch flipped, then two zeros), 2 only the base table.
struct Tage{int first=0;bool cold=false;int key,lag,nt,lg;vector<int>hl;vector<uint8_t>base;struct E{u tag;int8_t c;uint8_t us;bool v;};vector<vector<E>>T;vector<uint8_t>h;size_t hp=0;
 Tage(int k,int la):key(k),lag(la),nt(2),lg(9),hl{12,96},base(4096,1),T(2,vector<E>(512,E{0,0,0,false})),h(1024,0){}
 u fold(int n,int w){u r=0,x=0;int b=0;bool st=cold&&first==1;for(int i=0;i<n;i++){u v=st?(i<2?0:i==2?!h[(hp-1)&1023]:h[(hp-1-(i-2))&1023]):h[(hp-1-lag-i)&1023];x|=v<<b;if(++b==w){r^=x;x=0;b=0;}}return r^x;}
 bool pred_train(u pc,u L,bool t,bool&basep){u K=key?L>>2:pc>>1,ix[8],tg[8];int pr=-1,al=-1;for(int i=0;i<nt;i++){ix[i]=(K^fold(hl[i],lg))&511;tg[i]=((K>>lg)^fold(hl[i],10)^(fold(hl[i],9)>>1)^(key==2?(L>>1&1)<<9:0))&1023;
   E&e=T[i][ix[i]];if(e.v&&e.tag==tg[i]&&!(cold&&first==2)){al=pr;pr=i;}}
  uint8_t&b=base[K&4095];basep=b>=2;bool ap=al>=0?T[al][ix[al]].c>=4:basep;bool p=pr>=0?T[pr][ix[pr]].c>=4:basep;
  if(pr>=0){E&e=T[pr][ix[pr]];if(p!=ap){if(p==t){if(e.us<3)e.us++;}else if(e.us)e.us--;}if(t){if(e.c<7)e.c++;}else if(e.c)e.c--;}
  if(t){if(b<3)b++;}else if(b)b--;
  if(p!=t&&!(cold&&first==2))for(int i=pr+1;i<nt;i++){E&e=T[i][ix[i]];if(!e.v||!e.us){e=E{tg[i],(int8_t)(t?4:3),0,true};break;}e.us--;}
  h[hp++&1023]=t;return p;}};
// btb: 0 direct by pc>>1, 1 two ways per 8-byte group, 2 one entry per word. itk: indirect key 0 pc>>1, 1 the group.
struct BP{Tage tg;u cgrp=0;bool cpend=false;int btb,itk;vector<u>btag,btgt,it,ras;vector<uint8_t>lru;u ih=0;
 BP(int b,int key,int lag,int ik,int f=0):tg(key,lag),btb(b),itk(ik),btag(512,~0u),btgt(512,0),it(1024,0),lru(256,0){tg.first=f;}
 bool run(u pc,int len,int k,int rd,int r1,bool taken,u next,bool&fix){fix=false;bool mis=false;u L=pc+len-2,x,tag=btb?L:pc;bool hit;tg.cold=cpend&&L>>3==cgrp;cpend=false;
  if(btb==1){u st=(L>>3)&255;hit=btag[st*2]==L||btag[st*2+1]==L;x=hit?st*2+(btag[st*2]!=L):st*2+lru[st];if(hit||taken)lru[st]=!(x&1);}
  else{x=btb?(L>>2)&511:(pc>>1)&511;hit=btag[x]==tag;}
  if(k==BR){if(hit){bool b;bool p=tg.pred_train(pc,L,taken,b);mis=p!=taken;fix=p!=b;if(taken&&btgt[x]!=next)mis=true;}else mis=taken;}
  else if(k==JAL)mis=!(hit&&btgt[x]==next);
  else {bool ret=(r1==1||r1==5)&&rd==0;if(ret){mis=ras.empty()||ras.back()!=next;if(!ras.empty())ras.pop_back();}
   else{u j=((itk?L>>3:pc>>1)^ih)&1023;mis=it[j]!=next;it[j]=next;}ih=((ih<<3)^(next>>1))&1023;}
  if(k!=BR&&(rd==1||rd==5)){ras.push_back(pc+len);if(ras.size()>16u)ras.erase(ras.begin());}
  if(taken){btag[x]=tag;btgt[x]=next;}if(mis){cpend=true;cgrp=next>>3;}return mis;}};
vector<I>t;
long pair_st=0;
struct C{const char*n;bool ooo;int w,fw,rob,iq,pr,alu,ld,br,lat_ld,mul,pen,fe,commit,mshr,big,l2,early,depth;int bi,ci;int qa,qb,qm;int bd,ps,ck,pl;int c1,sc;int hold,par,late,sqn,plb,io;};
static int DDR=40;
struct Slots{vector<L>cy;vector<uint8_t>n;Slots():cy(1<<14,-1),n(1<<14,0){}int get(L c){int i=c&16383;return cy[i]==c?n[i]:0;}void add(L c){int i=c&16383;if(cy[i]!=c){cy[i]=c;n[i]=0;}n[i]++;}};
typedef priority_queue<L,vector<L>,greater<L>> PQ;
static int frc(PQ&p,L d){PQ t=p;int n=0;while(!t.empty()&&t.top()<=d&&n<5){t.pop();n++;}return n;}
static L pst[3];
L run(const C&c){pst[0]=pst[1]=pst[2]=0;size_t n=t.size();L av[32]={0},aa[32]={0},cf[32]={0},lastck=-1,wk[32]={0},drain=0;PQ P[4],SQ,PL;L lastd=-1,lastsd=0;bool second=false,lastm=false;int lastb=0;Slots all,al,ld,br,ml,st;L divfree=0,ft=0,lastis=0,redir=0,imiss=0,blk=0,lastport=-9,rnl=0,cml=0;
 vector<L>rn(n>0?4096:1,0),cm(4096,0),ist(4096,0),wr(512,0);size_t nw=0;priority_queue<L,vector<L>,greater<L>>q;vector<L>ms(c.mshr,0);unordered_map<u,L>line,sw;size_t gleft=0;u cur=0;L memfree=0,lastmem=0,lastst=0;priority_queue<L,vector<L>,greater<L>>Q[3];Slots sq[2];int alt=0;int bind=0;priority_queue<L,vector<L>,greater<L>>pool[3],ckq;int amap[32];priority_queue<L,vector<L>,greater<L>>W[2];for(int z=0;z<32;z++)amap[z]=z%3;if(c.ps)for(int z=0;z<3;z++)for(int y=0;y<(z==2?c.pl:c.ps)-(z==0?10:z==1?11:10);y++)pool[z].push(0);
 int lv[3]={0,c.l2?14:DDR,c.l2?DDR+10:DDR};
 auto fill=[&](u a,int lev,L now){u l=a>>5;auto it=line.find(l);if(it!=line.end()&&it->second>now)return it->second;if(!lev)return now;
   auto m=min_element(ms.begin(),ms.end());L s=max(now,*m);if(!(c.l2&&lev==1)){s=max(s,memfree);memfree=s+8;}L d=s+lv[lev];*m=d;if(line.size()>20000)line.clear();line[l]=d;return d;};
 for(size_t i=0;i<n;i++){I&x=t[i];
  {u FB=c.fw*4,bs=x.pc/FB,be=(x.pc+x.len-1)/FB;int nf=0;if(!gleft)nf=1+(be!=bs);else if(be!=cur)nf=1;cur=be;gleft=1;
   for(;nf;nf--){ft=max(ft+1,redir);if(i>=64)ft=max(ft,(c.ooo?rn[(i-16)&4095]:ist[(i-16)&4095])-(c.fe));}}
  int cgv=x.cg>>(c.ci*4);int il=cgv>>2&3;if(il)ft+=lv[il];
  if(x.f&8)gleft=0;bool mis=x.mm>>c.bi&1;if((x.f&4)){ft+=1;}
  int dl=cgv&3;L need=max(av[x.r1],x.k==LD||x.r2==0?0:av[x.r2]);L s;
  if(!c.ooo){s=max(max(ft+c.fe,lastis),need);s=max(s,blk);if(x.k==SYS)s=max(s,lastis+1);
   for(;;s++){if(all.get(s)>=c.w)continue;if(x.k==LD||x.k==ST){if(ld.get(s)>=c.ld)continue;}if(x.k>=BR&&x.k<=JALR&&br.get(s)>=c.br)continue;if(x.k==MUL&&ml.get(s))continue;if(x.k==DIV&&s<divfree)continue;break;}
   all.add(s);if(x.k==LD||x.k==ST)ld.add(s);if(x.k>=BR&&x.k<=JALR)br.add(s);if(x.k==MUL)ml.add(s);
   if(s>lastis)lastis=s;L r=s+1,r2=s+2;
   if(x.k==LD){bool e=c.early&&aa[x.r1]<=s&&lastport!=s-1;r=s+(e?1:c.lat_ld);if(!e)lastport=s;r2=r+1;L f=fill(x.ad,dl,s+2);if(f>s+2){r=max(r,f+2);r2=r+1;if(c.mshr==1)blk=max(blk,f+2);}}
   else if(x.k==ST){L f=fill(x.ad,dl,s+2);lastport=s;if(f>s+2&&c.mshr==1)blk=max(blk,f+2);}
   else if(x.k==MUL){r=s+c.mul;r2=r;}else if(x.k==DIV){r=s+12;r2=r+1;divfree=r;}
   if(x.rd){av[x.rd]=r;aa[x.rd]=r2;}ist[i&4095]=s;
   if(mis){redir=s+c.pen+1-c.fe;gleft=0;}
   if(s>cml)cml=s;
  }else{
   L d=max(ft+c.fe,rnl);if(i>=(size_t)c.w)d=max(d,rn[(i-c.w)&4095]+1);if(i>=(size_t)c.rob)d=max(d,cm[(i-c.rob)&4095]+1);
   {bool im=!(x.k==LD||x.k==ST);if(im){if(x.k>=BR&&x.k<=JALR)bind=0;else if(x.k==MUL||x.k==DIV||x.k==SYS)bind=1;else if(x.rd&&0)bind=0;
     else if(c.bd==2){for(int z=0;z<2;z++)while(!W[z].empty()&&W[z].top()<=d)W[z].pop();bind=W[0].size()<W[1].size()?0:W[1].size()<W[0].size()?1:(alt^=1);}else if(c.bd==3){for(int z=0;z<2;z++)while(!W[z].empty()&&W[z].top()<=d)W[z].pop();int f0=frc(pool[0],d),f1=frc(pool[1],d);if(x.rd&&(f0<4||f1<4)&&f0!=f1)bind=f0<f1;else bind=W[0].size()<W[1].size()?0:W[1].size()<W[0].size()?1:(alt^=1);}else bind=(alt^=1);}}
   if(c.par==4&&!(x.k==LD||x.k==ST)&&lastd==d&&!lastm&&bind==lastb){bool any=!(x.k>=BR&&x.k<=JALR)&&!(x.k==MUL||x.k==DIV||x.k==SYS);if(any)bind=!bind;else{d++;pair_st++;}}
   int po=x.k==LD?2:bind;
   if(x.rd&&!c.ps){if(nw>=(size_t)c.pr)d=max(d,wr[(nw-c.pr)%512]+1);}
   if(c.c1&&(x.k==BR||x.k==JALR))d=max(d,lastck+1);
   if(c.ck&&(x.k==BR||x.k==JALR)){while(!ckq.empty()&&ckq.top()<=d)ckq.pop();while((int)ckq.size()>=c.ck){d=max(d,ckq.top()+1);ckq.pop();}}
   if(x.rd&&c.ps){if(pool[po].empty()){fprintf(stderr,"pool %d empty\n",po);exit(1);}if(pool[po].top()>d)pst[po]+=pool[po].top()-d;d=max(d,pool[po].top());pool[po].pop();}
   int tq=0;bool mm=x.k==LD||x.k==ST;for(int z=0;z<4;z++)while(!P[z].empty()&&P[z].top()<=d)P[z].pop();
   int bq=mm?2:0;if(c.par==1)tq=bq+(int)(i&1);else if(c.par==4&&!mm)tq=bind;else if(c.par>=2){int b=P[bq].size()<=P[bq+1].size()?0:1;
    if(lastd==d&&(c.par==3||lastm==mm))b=!lastb;tq=bq+b;}else tq=bq;
   {int cap=mm?c.qm:c.qa;if(c.par)cap/=2;while((int)P[tq].size()>=cap){d=max(d,P[tq].top()+1);P[tq].pop();}}
   if(c.sqn&&x.k==ST){while(!SQ.empty()&&SQ.top()<=d)SQ.pop();while((int)SQ.size()>=c.sqn){d=max(d,SQ.top()+1);SQ.pop();}}
   lastd=lastd==d&&second?-1:d;second=lastd==d&&rnl==d;lastm=mm;lastb=tq&1;rn[i&4095]=d;rnl=d;if(x.k==BR||x.k==JALR)lastck=d;L dt=0;if(x.k==ST&&c.early>=2){dt=x.r2?av[x.r2]:0;if(c.io)dt=lastsd=max(max(dt,d),lastsd+1);need=av[x.r1];}s=max(d+2,need);if(c.late){for(int z=0;z<2;z++){int r=z?(x.k==LD||x.k==ST?0:x.r2):x.r1;if(r&&wk[r]&&d+1>=wk[r]-1&&d+1<=wk[r]+1)s=max(s,wk[r]+3);}}if(c.sc&&x.k==ST)s=max(s,cf[x.r1]);
   bool mem=x.k==LD||x.k==ST;if(mem&&(c.early==1||c.early==2))s=max(s,lastmem);if(x.k==ST&&c.early==4)s=max(s,lastst);if(x.k==LD&&c.early==4)s=max(s,lastst+1);
   if(x.k==LD){auto it=sw.find(x.ad>>2);if(it!=sw.end())s=max(s,it->second);}
   for(;;s++){if(all.get(s)>=c.alu+c.ld)continue;if(x.k==LD||x.k==ST){if(ld.get(s)>=c.ld)continue;}else if(al.get(s)>=c.alu)continue;else if(c.qa&&c.qb&&sq[tq].get(s))continue;else if(c.bd&&sq[bind].get(s))continue;if(x.k>=BR&&x.k<=JALR&&br.get(s)>=c.br)continue;if(x.k==MUL&&ml.get(s))continue;if(x.k==DIV&&s<divfree)continue;break;}
   if(c.qa&&c.qb&&tq<2)sq[tq].add(s);if(c.bd&&!mem){sq[bind].add(s);W[bind].push(s);}if(c.ck&&(x.k==BR||x.k==JALR))ckq.push(s+3);
   if(mem)lastmem=max(lastmem,s);if(x.k==ST)lastst=max(lastst,s);
   all.add(s);if(x.k==LD||x.k==ST)ld.add(s);else al.add(s);if(x.k>=BR&&x.k<=JALR)br.add(s);if(x.k==MUL)ml.add(s);
   L r=s+1+c.depth,hc=max(cf[x.r1],x.k==LD?0:cf[x.r2]);
   if(x.k==LD&&dl&&c.plb){while(!PL.empty()&&PL.top()<=s)PL.pop();while((int)PL.size()>=c.plb){s=max(s,PL.top());PL.pop();}}
   if(x.k==LD){r=s+c.lat_ld;L f=fill(x.ad,dl,s+3);hc=r+2;if(f>s+3){r=max(r,f+2);hc=r;PL.push(r);}}else if(x.k==ST){if(sw.size()>20000)sw.clear();sw[x.ad>>2]=max(s+1,dt+1);}
   else if(x.k==MUL)r=s+c.mul;else if(x.k==DIV){r=s+12;divfree=r;}
   if(x.rd){av[x.rd]=r;cf[x.rd]=max(r,hc);wk[x.rd]=x.k==LD&&r==s+c.lat_ld?r:0;}
   {L fr=s;if(c.hold){if(x.k==LD&&c.hold==1)fr=max(s+5,r);else if(x.k==LD)fr=max(s,cf[x.r1]);else if(x.k==ST)fr=s;else if(x.k==MUL)fr=max(s+2,hc);else if(x.k==DIV)fr=max(r-1,hc);else fr=max(s,hc);}P[tq].push(fr);}
   L e=max(max(r,dt)+3,cml);if(x.k==ST){L f=fill(x.ad,dl,e);drain=max(drain+1,max(e+1,f));SQ.push(drain);}
   if(i>=(size_t)c.commit)e=max(e,cm[(i-c.commit)&4095]+1);
   if(x.k==SYS){rnl=max(rnl,e);}
   cm[i&4095]=e;cml=e;if(x.rd){wr[nw%512]=e;nw++;if(c.ps){pool[amap[x.rd]].push(e+1);amap[x.rd]=po;}}
   if(mis){redir=s+c.pen+1-c.fe-2;gleft=0;}
  }
 }return cml;}
int main(int ac,char**v){u bpc=strtoul(v[1],0,16),epc=strtoul(v[2],0,16);if(ac>4)DDR=atoi(v[4]);char ln[300];
 vector<BP> bp;bp.emplace_back(0,0,0,0);bp.emplace_back(1,1,0,0);bp.emplace_back(1,2,0,0);bp.emplace_back(2,1,0,0);
 bp.emplace_back(1,1,8,1);bp.emplace_back(1,1,2,1);bp.emplace_back(1,1,2,1,1);bp.emplace_back(1,1,2,1,2);
 vector<Cache> dd{Cache(32,2),Cache(16,4),Cache(32,8),Cache(16,2)},ii{Cache(32,2),Cache(16,4),Cache(32,8),Cache(16,2)},ll(4,Cache(256,8));long mc[8]={0},dc[4]={0},ic4[4]={0};
 bool on=false,have=false;I p{};u lastl=~0u;long m1=0,m2=0,fx=0,dm=0,d2=0,im=0;
 while(fgets(ln,300,stdin)){char*a=strstr(ln,": 3 0x");if(!a)continue;u pc=strtoul(a+4,0,16);char*w=strchr(a,'(');if(!w)continue;u op=strtoul(w+1,0,16);char*mm=strstr(ln," mem 0x");
  if(have){bool tk=pc!=p.pc+p.len;if(p.k>=BR&&p.k<=JALR){bool f1;p.mm=0;for(int v=0;v<8;v++)if(bp[v].run(p.pc,p.len,p.k,p.rd,p.r1,tk,pc,f1))p.mm|=1<<v;}
   if(tk)p.f|=8;if(on){t.push_back(p);for(int v=0;v<8;v++)mc[v]+=p.mm>>v&1;for(int v=0;v<4;v++){dc[v]+=(p.cg>>(v*4)&3)>0;ic4[v]+=(p.cg>>(v*4+2)&3)>0;}}}
  if(pc==bpc&&!on)on=true;else if(pc==epc&&on)break;
  I i{};i.pc=pc;u o=op&127;int rd=op>>7&31,r1=op>>15&31,r2=op>>20&31;
  i.len=(op&3)==3?4:2;
  if(i.len==2){int f3=op>>13&7,q=op&3,R=op>>7&31,S=op>>2&31,A=8+(op>>7&7),B=8+(op>>2&7);
   if(q==0){if(f3==0){i.rd=B;i.r1=2;}else if(f3==2){i.k=LD;i.rd=B;i.r1=A;}else if(f3==6){i.k=ST;i.r1=A;i.r2=B;}else i.k=SYS;}
   else if(q==1){if(f3==0){i.rd=R;i.r1=R;}else if(f3==1){i.k=JAL;i.rd=1;}else if(f3==2)i.rd=R;else if(f3==3){i.rd=R;if(R==2)i.r1=2;}
    else if(f3==4){i.rd=A;i.r1=A;if((op>>10&3)==3)i.r2=B;}else if(f3==5)i.k=JAL;else{i.k=BR;i.r1=A;}}
   else{if(f3==0){i.rd=R;i.r1=R;}else if(f3==2){i.k=LD;i.rd=R;i.r1=2;}else if(f3==6){i.k=ST;i.r1=2;i.r2=S;}
    else if(f3==4){if(!(op>>12&1)){if(!S){i.k=JALR;i.r1=R;}else{i.rd=R;i.r2=S;}}else if(!R&&!S)i.k=SYS;else if(!S){i.k=JALR;i.rd=1;i.r1=R;}else{i.rd=R;i.r1=R;i.r2=S;}}else i.k=SYS;}
  }else
  switch(o){case 0x37:case 0x17:i.rd=rd;break;case 0x6f:i.k=JAL;i.rd=rd;break;case 0x67:i.k=JALR;i.rd=rd;i.r1=r1;break;case 0x63:i.k=BR;i.r1=r1;i.r2=r2;break;
   case 3:i.k=LD;i.rd=rd;i.r1=r1;break;case 0x23:i.k=ST;i.r1=r1;i.r2=r2;break;case 0x13:i.rd=rd;i.r1=r1;break;
   case 0x33:i.rd=rd;i.r1=r1;i.r2=r2;if(op>>25==1)i.k=(op>>14&1)?DIV:MUL;break;default:i.k=SYS;}
  if(mm)i.ad=strtoul(mm+5,0,16);
  for(int v=0;v<4;v++){if((i.k==LD||i.k==ST)&&i.ad&&(i.ad>>28)!=4){if(!dd[v].acc(i.ad))i.cg|=(ll[v].acc(i.ad)?1:2)<<(v*4);}
   if(pc>>5!=lastl){if(!ii[v].acc(pc))i.cg|=(ll[v].acc(pc)?1:2)<<(v*4+2);}}
  lastl=pc>>5;
  p=i;have=true;}
 size_t n=t.size();printf("%s n=%zu mis",v[3],n);for(int q=0;q<8;q++)printf(" %ld",mc[q]);printf(" dmiss");for(int q=0;q<4;q++)printf(" %ld",dc[q]);printf(" imiss");for(int q=0;q<4;q++)printf(" %ld",ic4[q]);puts("");
 // name ooo w fw rob iq pr alu ld br lat mul pen fe commit mshr big l2 early
 C cs[]={
{"base W3 now",1,2,2,64,16,32,2,1,1,3,3,8,5,2,2,1,1,4,0,6,0,12,0,10,3,32,16,64,1,1,2,2,0,16,16,1},
{"pen 7",1,2,2,64,16,32,2,1,1,3,3,7,5,2,2,1,1,4,0,6,0,12,0,10,3,32,16,64,1,1,2,2,0,16,16,1},
{"pen 6",1,2,2,64,16,32,2,1,1,3,3,6,5,2,2,1,1,4,0,6,0,12,0,10,3,32,16,64,1,1,2,2,0,16,16,1},
{"load 2",1,2,2,64,16,32,2,1,1,2,3,8,5,2,2,1,1,4,0,6,0,12,0,10,3,32,16,64,1,1,2,2,0,16,16,1},
{"2 mem",1,2,2,64,16,32,2,2,1,3,3,8,5,2,2,1,1,4,0,6,0,12,0,10,3,32,16,64,1,1,2,2,0,16,16,1},
{"16B fetch",1,2,4,64,16,32,2,1,1,3,3,8,5,2,2,1,1,4,0,6,0,12,0,10,3,32,16,64,1,1,2,2,0,16,16,1},
{"pen 6 + load 2",1,2,2,64,16,32,2,1,1,2,3,6,5,2,2,1,1,4,0,6,0,12,0,10,3,32,16,64,1,1,2,2,0,16,16,1},
{"ROB 48",1,2,2,48,16,32,2,1,1,3,3,8,5,2,2,1,1,4,0,6,0,12,0,10,3,32,16,64,1,1,2,2,0,16,16,1},
{"int queue 8",1,2,2,64,16,32,2,1,1,3,3,8,5,2,2,1,1,4,0,6,0,8,0,10,3,32,16,64,1,1,2,2,0,16,16,1},
{"mem queue 8",1,2,2,64,16,32,2,1,1,3,3,8,5,2,2,1,1,4,0,6,0,12,0,8,3,32,16,64,1,1,2,2,0,16,16,1},
{"load table 8",1,2,2,64,16,32,2,1,1,3,3,8,5,2,2,1,1,4,0,6,0,12,0,10,3,32,16,64,1,1,2,2,0,16,8,1},
{"SQ 8",1,2,2,64,16,32,2,1,1,3,3,8,5,2,2,1,1,4,0,6,0,12,0,10,3,32,16,64,1,1,2,2,0,8,16,1},
{"ckpt 8",1,2,2,64,16,32,2,1,1,3,3,8,5,2,2,1,1,4,0,6,0,12,0,10,3,32,8,64,1,1,2,2,0,16,16,1},
{"3w 2ALU 1mem",1,3,4,64,16,32,2,1,1,3,3,8,5,3,2,1,1,4,0,6,0,18,0,10,3,32,16,64,1,1,2,2,0,16,16,1},
{"3w 2ALU 1mem pen6",1,3,4,64,16,32,2,1,1,3,3,6,5,3,2,1,1,4,0,6,0,18,0,10,3,32,16,64,1,1,2,2,0,16,16,1},
{"3w 3ALU 1mem",1,3,4,64,16,64,3,1,1,3,3,8,5,3,2,1,1,4,0,6,0,18,0,10,0,0,16,64,1,1,2,2,0,16,16,1},
{"3w 3ALU 2mem",1,3,4,64,16,64,3,2,1,3,3,8,5,3,2,1,1,4,0,6,0,18,0,14,0,0,16,64,1,1,2,2,0,16,16,1},
{"3w 3ALU 2mem pen6",1,3,4,64,16,64,3,2,1,3,3,6,5,3,2,1,1,4,0,6,0,18,0,14,0,0,16,64,1,1,2,2,0,16,16,1},
{"3w 3ALU 2mem pen6 load2",1,3,4,64,16,64,3,2,1,2,3,6,5,3,2,1,1,4,0,6,0,18,0,14,0,0,16,64,1,1,2,2,0,16,16,1},
{"3w 2ALU 2mem pen6",1,3,4,64,16,32,2,2,1,3,3,6,5,3,2,1,1,4,0,6,0,18,0,14,3,32,16,64,1,1,2,2,0,16,16,1},
{"pen6 load2 ROB48 mq8",1,2,2,48,16,32,2,1,1,2,3,6,5,2,2,1,1,4,0,6,0,12,0,8,3,32,16,64,1,1,2,2,0,16,16,1},
{"2w 3ALU 1mem",1,2,2,64,16,64,3,1,1,3,3,8,5,2,2,1,1,4,0,6,0,12,0,10,0,0,16,64,1,1,2,2,0,16,16,1},
{"2w 3ALU 1mem pen6 load2",1,2,2,64,16,64,3,1,1,2,3,6,5,2,2,1,1,4,0,6,0,12,0,10,0,0,16,64,1,1,2,2,0,16,16,1},
{"3w 3ALU 1mem pen6",1,3,4,64,16,64,3,1,1,3,3,6,5,3,2,1,1,4,0,6,0,18,0,10,0,0,16,64,1,1,2,2,0,16,16,1},
{"3w 3ALU 1mem pen6 load2",1,3,4,64,16,64,3,1,1,2,3,6,5,3,2,1,1,4,0,6,0,18,0,10,0,0,16,64,1,1,2,2,0,16,16,1}};
 L b=0;for(auto&c:cs){pair_st=0;L r=run(c);if(!b)b=r;printf("  %-42s %9ld IPC %.3f  vsW2 %.3f pair_stall %ld\n",c.n,(long)r,(double)n/r,(double)b/r,pair_st);}
}
