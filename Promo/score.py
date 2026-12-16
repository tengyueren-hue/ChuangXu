import numpy as n,wave
sr=48000; rng=n.random.default_rng(17);y=n.zeros((30*sr,2))
def add(start,v,pan=0):
 i=int(start*sr);q=y[i:i+len(v)];q+=v[:len(q),None]*[1-pan,1+pan]
def time(d):return n.arange(int(sr*d))/sr
def osc(t,f):return n.sin(t*f*2*n.pi)
def note(at,key,vol,dur,pan=0,kind='key'):
 t=time(dur);f=440*2**((key-69)/12)
 a=osc(t,f)
 if kind=='key':a=.72*a+.19*osc(t,2.003*f)+.09*osc(t,3*f)*n.exp(-t*10)
 if kind=='pad':a=(a+osc(t,1.004*f)+osc(t,.996*f))/3
 env=(1-n.exp(-t*(8 if kind=='pad' else 230)))*n.exp(-t*(1.6 if kind=='pad' else 4)/dur)*n.minimum(1,(dur-t)/.11)
 add(at,vol*env*a,pan)
 if kind=='key':add(at+.375,.16*vol*env*a,-pan)
chords=[[38,54,57,61,64],[33,52,56,59,61],[37,52,56,59,64],[42,52,57,61,68]]
for bar in range(14):
 s=2*bar;ch=chords[bar%4] if bar<13 else [33,52,56,59,61]
 for j,k in enumerate(ch[1:]):
  note(s+j*.015,k,.082,3.5,(-1)**j*.34,'pad')
  note(s+j*.042,k,.077,1.7,(-1)**j*.23)
 for beat in ([0,.75,1.5] if 2<=bar<13 else [0]):
  note(s+beat,ch[0],.22,.85 if bar<13 else 3.2,0,'bass')
 for j,key in enumerate([[76,73,69,73],[71,73,76,80],[76,71,68,71],[73,69,68,64]][bar%4] if bar<13 else [76,73,71,69]):
  if bar in [3,6,9,11] and j==2:continue
  note(s+[0,.375,1,1.25][j],key,.098 if j==0 else .07,1.35 if bar<13 else 2.7,.19*(-1)**j)
 if 2<=bar<13:
  for beat in [0,1]:
   t=time(.32);add(s+beat,.27*n.sin(6.28*(52*t+2.9*(1-n.exp(-t*39))))*n.exp(-t*15))
   t=time(.16);v=rng.normal(size=len(t));add(s+beat+.5,.053*(v*.6+osc(t,178))*n.exp(-t*27))
  for beat in [.25,.75,1.25,1.75]:
   t=time(.12);v=rng.normal(size=len(t));add(s+beat,.018*n.diff(v,prepend=0)*n.exp(-t*46),.3)
for s in [1.2,3.8,9.95,15.11,19.8,21.9,24.05,25.65]:
 t=time(.85);v=n.convolve(rng.normal(size=len(t)),n.ones(23)/23,'same')
 add(s,v*.12*n.sin(t/.85*n.pi)**3)
for s in [2.4,4.8,5.05,5.3,9.73,11.78,12.47,14.69,16.98,17.71,19.88,23.62,26.7]:
 t=time(.11);add(s,.14*osc(t,780*n.exp(-t*17))*n.exp(-t*70))
y*=n.minimum(1,n.arange(len(y))[::-1]/sr/1.65)[:,None]
with wave.open('score.wav','wb') as w:
 w.setparams((2,2,sr,0,'NONE','NONE'));w.writeframes((n.tanh(y*1.62)*29500).astype('<i2').tobytes())
