"""Adds the nebula, stars and engine glow behind render_cobra.py's picture; see there for how to run both."""
import sys,numpy as np
from pathlib import Path
from PIL import Image
from scipy import ndimage
d=sys.argv[1];rng=np.random.default_rng(1984);N=1024;y,x=np.mgrid[0:N,0:N]/N
def cloud(seed):
    r=np.random.default_rng(seed);o=np.zeros((N,N))
    for k in (3,6,12,24,48): o+=np.asarray(Image.fromarray(r.random((k+1,k+1)).astype('float32')).resize((N,N),Image.BICUBIC))/k**.8
    return (o-o.min())/(o.max()-o.min())
for v,(top,bot,n1,n2) in {'B':((16,43,84),(10,16,48),(25,100,140),(72,50,146))}.items():
    t=((x*.35+y*.65))[...,None];bg=np.array(top)*(1-t)+np.array(bot)*t
    for s,c,a in ((5,n1,.75),(9,n2,.62)):
        m=np.clip(cloud(s)*1.7-.62,0,1)[...,None]*a;bg=bg*(1-m)+np.array(c)*m
    im=Image.fromarray(np.clip(bg,0,255).astype('uint8'));st=np.zeros((N,N),'float32')
    for _ in range(170): st[rng.integers(N),rng.integers(N)]=rng.uniform(.5,1)*3
    big=np.zeros((N,N),'float32')
    for _ in range(16): big[rng.integers(N),rng.integers(N)]=1
    g=lambda a,s:ndimage.gaussian_filter(a,s)
    s=np.clip(g(st,1)*3,0,1)+np.clip(g(big,2)*20,0,1)+np.clip(g(big,7)*90,0,.5)
    a=np.asarray(im,float);a=a+(255-a)*np.clip(s,0,1)[...,None];im=Image.fromarray(a.astype('uint8')).convert('RGBA')
    f=Image.open(f'{d}/elite_{v}_raw.png').convert('RGBA');im.alpha_composite(f)
    F=np.asarray(f,float);r_,g_,b_,al=[F[...,i] for i in range(4)];X,Y=np.meshgrid(np.arange(N),np.arange(N));hot=((b_>245)&(g_>235)&(r_>150)&(al>200)&(X>220)&(X<760)&(Y>480)&(Y<760)).astype('float32')[...,None]*np.array([90,200,255.]) if v=='B' else np.zeros((N,N,3))
    glow=sum(np.stack([g(hot[...,i].astype('float32'),s) for i in range(3)],2)*k for s,k in ((8,.7),(26,.9)));a=np.asarray(im.convert('RGB'),float);a=255-(255-a)*(255-np.clip(glow,0,255))/255
    Image.fromarray(a.astype('uint8')).save(Path(__file__).resolve().parents[2]/'assets/AppIcon_artwork.png')
