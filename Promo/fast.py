from film import *
W,H=1080,1440
y,x=np.mgrid[:H,:W]
v=np.exp(-((x-490)**2/540**2+(y-760)**2/650**2))
bg2=I.fromarray(np.stack([11+38*v,17+74*v,39+146*v],2).astype('uint8'))
@cache(8)
def hardware(w,h):
 m=I.new('RGBA',(w+120,h+196));x=y=60
 d=D.Draw(m)
 d.ellipse((w/2-136,h+124,w/2+256,h+158),fill=(0,0,8,160))
 m=m.filter(B.GaussianBlur(12));d=D.Draw(m)
 for i in range(76):
  c=int(75+125*(i/75)**.6)
  d.line((w/2-5-i*.25,h+54+i,w/2+125+i*.25,h+54+i),fill=(c-10,c-4,c+10))
 d.polygon([(w/2-24,h+118),(w/2+144,h+118),(w/2+214,h+134),(w/2-94,h+134)],fill='#dbe4ef')
 box(m,w/2-94,h+133,308,7,'#8391ab',3)
 box(m,x,y,w,h+6,'#69738b',32,'#c0c9df',2)
 box(m,x,y,w,h,'#080a10',31,'#e4edff',3)
 box(m,x+5,y+5,w-10,h-10,None,27,'#30323c',2)
 box(m,x+w-68,y+h-15,7,4,'#d7faff',2)
 return m
@cache(8)
def desktop(w,h):
 m=land.resize((w,h));box(m,0,0,w,32,'#dce6ff')
 txt(m,16,16,'◆   Finder    文件    编辑    显示    前往',16)
 txt(m,w-16,16,'◉    100%    09:41',16,ink,True,'rm')
 return m
def monitor(im,x,y,w,h):
 put(im,hardware(w,h),x-60,y-60);im.paste(desktop(w-42,h-46),(x+21,y+21))
@cache(8)
def gloss(w,h):
 m=I.new('RGBA',(w,h));d=D.Draw(m)
 d.polygon([(26,6),(w*.58,6),(w*.26,h-6),(6,h-6),(6,26)],fill=(255,255,255,17))
 d.line((w*.58,6,w*.26,h-6),fill=(255,255,255,26),width=2)
 return m
def frame(t):
 im=bg2.copy()
 j=int(t//3)
 title=['Mac 双屏，拖过去就排好','拖住标题栏，交换位置','竖屏放不下？往下滑','每块屏幕，单独设布局'][j]
 put(im,scale(icon,54,54),72,65);txt(im,143,92,'窗序   /   macOS',31,white)
 for k in range(4):box(im,805+k*52,89,42,7,'#8ceaff' if j==k else '#475571',3)
 txt(im,540,201,title,77,white,True,'mm')
 u=t%3
 if j==0:
  for y in (295,862):monitor(im,87,y,906,478)
  a=e(u,.32,1.46);b=e(u,1.52,2.08)
  win(im,0,mix((120,360,408,378),(120,360,840,378),b))
  win(im,1,mix((120,927,840,378),(120,927,408,378),b))
  r=mix((544,360,416,378),(544,927,416,378),a)
  r=(r[0]-int(145*math.sin(a*math.pi)),*r[1:])
  win(im,2,r,0<a<1)
  for y in (295,862):put(im,gloss(906,478),87,y)
  cursor(im,r[0]+200,r[1]+24+96*e(u,2,2.5),e(u,.08,.43) if u<1.5 else e(u,1.5,1.9))
 if j==1:
  monitor(im,34,389,1012,770)
  a=e(u,.22,1.23);b=e(u,1.65,2.2)
  A=(68,454,475,668);C=(557,454,455,668)
  win(im,0,mix(A,C,b))
  if a>.78 and not b:
   box(im,*A,None,16,'#67ffed',8)
   box(im,173,571,265,78,blue,36);txt(im,305,610,'松开交换',38,white,True,'mm')
  r=mix(mix(C,(128,675,455,440),a),A,b)
  win(im,2,r,0<a and b<1)
  put(im,gloss(1012,770),34,389)
  cursor(im,r[0]+238,r[1]+23+124*e(u,2.2,2.62),e(u,.06,.4) if u<1.65 else e(u,1.65,2))
 if j==2:
  monitor(im,184,290,712,1016)
  p=I.new('RGB',(646,914),'#5264ba')
  v=2*e(u,.17,1.68)-e(u,1.91,2.69)
  for k,i in enumerate([0,1,4,2]):
   yy=round((k-v)*464)
   if -450<yy<914:win(p,i,(0,yy,646,450))
  im.paste(p,(217,355));put(im,gloss(712,1016),184,290)
  box(im,864,519,9,440,'#2a3657',4);box(im,864,519+v*143,9,154,white,4)
  cursor(im,868,570+v*143,e(u,.06,.46))
 if j==3:
  for i,(x,y,w,h) in enumerate([(33,554,567,428),(625,362,422,620)]):
   y+=round((1-e(u,0,.5+i*.16))*90)
   monitor(im,x,y,w,h)
   for k,app in enumerate([[0,2],[1,4,2]][i]):
    r=(x+30+k*258,y+63,248,331) if not i else (x+30,y+63+k*178,362,168)
    win(im,app,r,False,(415,555) if not i else (640,298))
   put(im,gloss(w,h),x,y)
   txt(im,x+w/2,1133,['横屏分栏','竖屏分行'][i],40,'#9de6ff',True,'mm')
  put(im,scale(icon,106,106),379,1232);txt(im,512,1284,'窗序',84,white)
 return im
if len(sys.argv)==1:
 out=I.new('RGB',(1080,1080))
 for j,t in enumerate([0,1,2.4,4.4,5.6,6.8,8.7,11]):
  out.paste(scale(frame(t),270,360),(270*(j%4),360*(j//4)))
 out.crop((0,0,1080,720)).save('fast-check.jpg',quality=94)
else:
 for k in range(360):sys.stdout.buffer.write(frame(k/30).tobytes())
