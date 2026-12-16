from PIL import Image as I, ImageDraw as D, ImageFont as F, ImageFilter as B
import glob,math,sys,subprocess,functools,numpy as np
cache=functools.lru_cache
pf=glob.glob('/System/Library/AssetsV2/com_apple_MobileAsset_Font8/*/AssetData/PingFang.ttc')[0]
ink='#101e39';blue='#185bfa';grey='#536987';white='#ffffff'
@cache(128)
def font(n,b):return F.truetype(pf,n,index=11 if b else 7)
def txt(im,x,y,s,n=28,c=ink,b=True,a='lm'):
 D.Draw(im).text((round(x),round(y)),s,font=font(n,b),fill=c,anchor=a,stroke_width=int(n>=68 and b),stroke_fill=c)
def box(im,x,y,w,h,c,r=0,edge=None,l=1):
 D.Draw(im).rounded_rectangle((round(x),round(y),round(x+w-1),round(y+h-1)),r,fill=c,outline=edge,width=l)
def ease(u):
 u=min(1,max(0,u));return u*u*u*(10-15*u+6*u*u)
def e(t,a,b):return ease((t-a)/(b-a))
def mix(a,b,f):return tuple(round(x+(y-x)*f) for x,y in zip(a,b))
def put(im,p,x,y):im.paste(p,(round(x),round(y)),p)
def scale(im,w,h):return im.resize((round(w),round(h)),I.Resampling.LANCZOS)
def bg():
 y,x=np.mgrid[0:1080,0:1920]/1080
 v=np.exp(-((x-1.55)**2+(y-.9)**2)*3);u=np.exp(-((x-.15)**2+(y-1.05)**2)*6)
 rgb=np.stack([248-70*v-30*u,251-35*v-17*u,255-4*u],2)
 return I.fromarray(np.clip(rgb+np.random.default_rng(8).normal(0,1.2,(*v.shape,1)),0,255).astype('uint8'))
base=bg()
icon=I.open('../build/AppIcon.iconset/icon_512x512@2x.png').convert('RGBA')
icon=icon.crop(icon.getbbox())
def art():
 y,x=np.mgrid[0:600,0:1000]/600
 a=np.stack([103+165*y,145+95*y,245-77*y],2)
 im=I.fromarray(np.clip(a,0,255).astype('uint8'));d=D.Draw(im)
 
 for j,c in enumerate(['#a1abec','#737adb','#454ebc','#1c2e7e','#101c50']):
  points=[(x,310+j*62+68*math.sin(x/175+j*1.23)+17*math.cos(x/70+j)+6*math.sin(x/23+j)) for x in range(1001)]
  d.polygon(points+[(1000,600),(0,600)],fill=c)
 
 return im
land=art()
@cache(32)
def tile(k,w,h):
 im=I.new('RGBA',(w,h),white);d=D.Draw(im)
 top=48; dark=k==3
 if dark:box(im,0,0,w,h,'#152440')
 box(im,0,0,w,top,'#243451' if dark else '#f6f8fc')
 for j,c in enumerate(['#ff675e','#ffbd40','#31c955']):box(im,18+j*20,18,12,12,c,6)
 txt(im,w/2,24,['海报设计','访问概览','今日计划','编辑器','项目讨论','音乐'][k],19,white if dark else '#445269',True,'mm')
 for j in range(3):box(im,w-39+j*7,23,4,4,'#889ab5',2)
 a=h-top
 if k==0:
  im.paste(land.resize((w,a),I.Resampling.BILINEAR),(0,top))
  nr=int(min(w*.094,a*.16));cx=w*.76;cy=top+a*.28
  d.ellipse((cx-nr,cy-nr,cx+nr,cy+nr),fill='#fff2cd')
  size=int(min(w*.09,a*.16))
  txt(im,w*.06,top+a*.18,'AURORA',size,white)
  txt(im,w*.063,top+a*.18+size*.9,'FIELD NOTES     /     VOL. 04',int(size*.31),white)
 elif k==1:
  txt(im,30,top+36,'本周访问量',20,grey)
  txt(im,30,top+88,'24,680',46);txt(im,205,top+92,'+ 18.6%',22,'#009e84')
  for j in range(4):box(im,30,top+134+(a-165)*j/3,w-60,1,'#e4eaf4')
  vals=[.18,.31,.25,.46,.43,.55,.35,.54,.66,.54,.64,.83,.75,1]
  for j,f in enumerate(vals):
   s=(w-60)/14;hh=(a-163)*f
   box(im,30+j*s,h-28-hh,s*.71,hh,blue if j==13 else '#86b3ff',6)
 elif k==2:
  txt(im,30,top+40,'周三  /  计划',28)
  for j,s in enumerate(['整理设计素材','确认首页方案','团队评审','导出宣传海报','同步项目进度','更新文档','准备发布']):
   y=top+99+j*64
   if y+18>h:break
   box(im,30,y-13,26,26,blue if j<2 else white,13,blue if j<2 else '#c4d0e0',2)
   if j<2:d.line([(36,y),(41,y+5),(50,y-5)],fill=white,width=3)
   txt(im,71,y,s,22,grey if j<2 else ink,False)
   box(im,30,y+31,w-60,1,'#e6ecf4')
 elif k==3:
  for j,s in enumerate(['import SwiftUI','','struct Canvas: View {','    var body: some View {','        HStack {','            Sidebar()','            Artwork()','        }','    }','}']):
   y=top+33+j*36;txt(im,25,y,str(j+1),17,'#6a819f');txt(im,70,y,s,22,['#bfa8ff','#98e9f8','#ffaf88'][j%3],False)
 elif k==4:
  for j,s in enumerate(['海报初稿好了，看看？','喜欢这版的配色！','下午一起过一下细节','好，三点见。','会议室已预订']):
   y=top+26+76*j
   if y+50>h:break
   z=22*len(s)+38;x=84 if j%2==0 else w-z-26
   if not j%2:box(im,24,y,46,46,['#ffc482','#ffb281','#84cfcb','#3abbed','#ffa580'][j],23)
   box(im,x,y,z,48,blue if j%2 else '#edf2fa',16);txt(im,x+18,y+24,s,21,white if j%2 else ink,False)
 else:
  box(im,0,top,w,a,'#f5e8ff');r=min(a-68,w*.35)
  box(im,34,top+34,r,r,'#7043f0',18)
  for j in range(6):d.ellipse((54+j*10,top+54+j*10,14+r-j*10,top+14+r-j*10),outline='#d3bfff',width=3)
  txt(im,r+67,top+a*.35,'Slow Motion',34);txt(im,r+67,top+a*.35+48,'Studio Mix',22,grey)
  for i in range(38):
   hh=12+abs(math.sin(i*.4)*math.cos(i*.15))*55
   box(im,r+67+i*(w-r-100)/38,top+a*.75-hh/2,5,hh,'#764df9',3)
 mask=I.new('L',im.size);box(mask,0,0,w,h,255,16);im.putalpha(mask);return im
@cache(40)
def shadow(w,h):
 im=I.new('RGBA',(w+120,h+120));box(im,60,75,w,h,(12,36,94,60),23)
 return im.filter(B.GaussianBlur(23))
def win(im,k,r,sh=False,ref=None):
 x,y,w,h=r
 if sh:put(im,shadow(w,h),x-60,y-60)
 p=tile(k,*(ref if ref and w<400 else (w,h)))
 if p.size!=(w,h):p=p.resize((w,h),I.Resampling.BILINEAR)
 put(im,p,x,y)
def shell(im,r,stand=False):
 x,y,w,h=r;put(im,shadow(w,h),x-60,y-55)
 if stand:
  box(im,x+w/2-47,y+h-5,94,64,'#a4b4cd',5);box(im,x+w/2-110,y+h+48,220,13,'#93a7c4',6)
 box(im,x,y,w,h,'#111e35',31);box(im,x+11,y+11,w-22,h-22,'#bdcff5',21)
def cursor(im,x,y,p=0):
 if 0<p<1: 
  r=15+42*p;box(im,x-r,y-r,2*r,2*r,None,r,blue,4)
 d=D.Draw(im);points=[(x+a,y+b) for a,b in [(0,0),(2,47),(14,36),(24,56),(34,51),(24,32),(41,31),(0,0)]]
 d.polygon(points,fill='#071227');d.line(points,fill=white,width=3,joint='curve')
def header(im,t,j,s,sub):
 pos=round(35*(1-e(t,0,.6)))
 txt(im,960,111+pos,s,70,ink,True,'mm');txt(im,960,199+pos,sub,32,grey,False,'mm')
 put(im,scale(icon,47,47),81,69);txt(im,143,93,'窗序',30)
 txt(im,1833,92,'0'+str(j)+'  /  04',24,blue,True,'rm')
def scene(i,t):
 im=base.copy()
 if i==0:
  put(im,scale(icon,96,96),777,73);txt(im,901,121,'窗序',70)
  txt(im,960,255,'窗口再多，也能井然有序。',69,ink,True,'mm')
  for j,(k,start,end) in enumerate([(0,(467,407),(329,365,722,584)),(1,(750,327),(1065,365,526,295)),(2,(590,569),(1065,674,526,275))]):
   f=e(t,1.05+j*.12,2.38+j*.12)
   r=mix((*start,end[2],end[3]),end,f);win(im,k,r,True)
 elif i==1:
  header(im,t,1,'每块屏幕，自己定','布局、间距和窗口数量，按屏幕独立保存')
  for j,(r,s,ks) in enumerate([((92,403,658,415),'横屏  ·  分栏',[3,2]),((778,403,580,415),'主屏  ·  网格',[0,1,4,2]),((1386,272,438,546),'竖屏  ·  分行',[1,4,2])]):
   x,y,w,h=r;y+=round(850*(1-e(t,j*.25,.8+j*.25)));shell(im,(x,y,w,h),True)
   nx=[2,2,1][j];ny=[1,2,3][j]
   for q,k in enumerate(ks):
    a=(w-46-10*(nx-1))//nx;b=(h-46-10*(ny-1))//ny
    ref=[(580,400),(500,356),(570,350)][j]
    win(im,k,(x+23+(q%nx)*(a+10),y+23+q//nx*(b+10),a,b),False,ref)
   txt(im,x+w/2,y+h+130,s,32,blue if j==int((t-1.5)/.92) else ink,True,'mm')
 elif i==2:
  header(im,t,2,'拖到新屏，自动排好','松开鼠标，窗口按目标屏幕的设置排列')
  shell(im,(78,322,868,538),True);shell(im,(974,322,868,538),True)
  a=e(t,.9,2.65);b=e(t,2.87,3.54)
  win(im,0,mix((101,345,403,492),(101,345,822,492),b),False,(822,492))
  win(im,1,mix((997,345,822,492),(997,345,404,492),b),False,(604,492))
  rect=mix((518,345,405,492),(1300,430,405,492),a)
  rect=mix((rect[0],rect[1]-round(110*math.sin(a*math.pi)),405,492),(1415,345,404,492),b)
  win(im,2,rect,0<a and b<1,(405,492))
  x,y=mix((746,370),(1528,455),a)
  cursor(im,x,y-round(110*math.sin(a*math.pi))+round(164*e(t,3.52,4.15)),max(e(t,.63,1),0) if t<2.7 else e(t,2.7,3.14))
 elif i==3:
  header(im,t,3,'拖到另一个窗口，直接换位','拖动标题栏，看到提示后松手')
  shell(im,(313,260,1294,718))
  win(im,1,(1024,284,559,329))
  A=(337,284,673,670);C=(1024,627,559,327)
  a=e(t,.76,2.3);b=e(t,2.94,3.72)
  win(im,0,mix(A,C,b),False,(673,670) if b<.6 else (559,327))
  if a>.75 and b==0:
   box(im,*A,None,16,blue,7)
   box(im,555,488,237,70,blue,35);txt(im,674,523,'松开交换',32,white,True,'mm')
  r=mix(mix(C,(404,616,559,327),a),A,b)
  win(im,2,r,0<a and b<1,(559,327) if b<.65 else (673,670))
  cursor(im,1304-620*a,651-11*a-102*math.sin(a*math.pi)+112*e(t,3.7,4.3),e(t,.6,.99) if t<2.94 else e(t,2.94,3.32))
 elif i==4:
  put(im,scale(icon,47,47),81,69);txt(im,143,93,'窗序',30);txt(im,182,302,'04   /   连续滚动',32,blue)
  txt(im,177,421,'四个窗口，',82);txt(im,177,537,'一张长面板。',82)
  txt(im,183,675,'每屏显示两行，沿右侧滑动，',36,grey,False)
  txt(im,183,734,'想看哪里，就停在哪里。',36,grey,False)
  x=1010; y=51
  shell(im,(x,y,716,978))
  v=.58*e(t,.9,2.18)+1.42*e(t,2.84,4.6)-e(t,5.3,6.48)
  panel=I.new('RGB',(676,938),'#bdcff5')
  for j,k in enumerate([0,1,4,2]):
   yy=round((j-v)*476)
   if -462<yy<938:win(panel,k,(0,yy,652,462))
  box(panel,661,306,13,326,'#869fce',6);box(panel,663,310+v*79,9,158,white,4)
  im.paste(panel,(x+20,y+20))
  cursor(im,x+686,472+v*79,e(t,.75,1.12))
 else:
  z=e(t,0,.9);w=round(168+96*z)
  put(im,scale(icon,w,w),960-w/2,335-w/2)
  txt(im,960,583,'窗序',100,ink,True,'mm')
  txt(im,960,718,'让每一块屏幕，都顺手。',48,ink,True,'mm')
  txt(im,960,873,'macOS  窗口管理工具',29,blue,True,'mm')
 return im
times=[0,4,9,14,19,26]
def frame(t):
 i=sum(t>=v for v in times)-1;u=t-times[i];im=scene(i,u)
 if i and u<.42:im=I.blend(scene(i-1,t-times[i-1]),im,e(u,0,.42))
 return im
if __name__=='__main__':
 if len(sys.argv)==1:
  out=I.new('RGB',(1440,1080))
  for j,t in enumerate([.4,3,7,10.9,12.95,16.65,18.2,21.4,23.9,25.6,26.5,29]):
   out.paste(scale(frame(t),480,270),(j%3*480,j//3*270))
  out.save('proof.jpg',quality=92)
 else:
  proc=subprocess.Popen(['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1920x1080','-r','30','-i','-','-vf','scale=out_color_matrix=bt709,format=yuv420p','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-c:v','libx264','-preset','veryfast','-crf','15','silent.mp4'],stdin=subprocess.PIPE)
  for j in range(900):proc.stdin.write(frame(j/30).tobytes())
  proc.stdin.close();sys.exit(proc.wait())
