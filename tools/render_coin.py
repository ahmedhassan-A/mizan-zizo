"""Local SDF raymarch of a gold coin stack -> assets/3d/coins.png, or a single coin with OUT=coin1
(RGBA, cropped square). numpy + Pillow only, no external assets. Run: [OUT=coin1] python3 tools/render_coin.py [size]"""
import numpy as np, sys
from pathlib import Path
OUT_DIR=Path(__file__).resolve().parent.parent/'assets'/'3d'  # repo-relative output folder
from PIL import Image
W=int(sys.argv[1]) if len(sys.argv)>1 else 512
SS=2
def cyl(p,c,r,h,rr):
    q=p-c;d=np.stack([np.hypot(q[...,0],q[...,2])-r+rr,np.abs(q[...,1])-h+rr],-1)
    return np.minimum(np.maximum(d[...,0],d[...,1]),0)+np.linalg.norm(np.maximum(d,0),axis=-1)-rr
import os
OUT=os.environ.get('OUT','coins')
COINS=[((0,-0.62,0),0.9),((0.08,-0.42,0.03),0.9),((-0.05,-0.22,0),0.9),((0.12,0.0,0.05),0.9)]
if OUT=='coin1': COINS=[((0,-0.4,0),0.9)]
def sdf(p):
    s=np.full(p.shape[:-1],9.0)
    for c,r in COINS:
        d=cyl(p,np.array(c),r,0.085,0.035)
        # recessed face ring on the top face
        q=p-np.array(c);rad=np.hypot(q[...,0],q[...,2])
        d=d+0.012*np.exp(-((rad-0.62)/0.05)**2)*(q[...,1]>0)
        s=np.minimum(s,d)
    return s
def normal(p):
    e=1e-3;g=[]
    for i in range(3):
        v=np.zeros(3);v[i]=e;g.append(sdf(p+v)-sdf(p-v))
    n=np.stack(g,-1);return n/np.linalg.norm(n,axis=-1,keepdims=True)
KEY=np.array([-0.5,0.8,0.6]);KEY/=np.linalg.norm(KEY)
def env(d):
    t=np.clip(d[...,1:2]*0.5+0.5,0,1);c=np.array([0.02,0.012,0.006])*(1-t)+np.array([1,0.93,0.78])*t**1.5*0.9
    for dv,s,i in [(KEY,0.18,3.5),(np.array([0.8,0.3,0.5])/0.99,0.12,2.0)]:
        c=c+i*np.clip((np.sum(d*dv,-1,keepdims=True)-(1-s))/s,0,1)**2*np.array([1,.95,.85])
    sb=np.clip((d[...,1:2]-.55)/.2,0,1)*np.clip(1-np.abs(d[...,0:1]+.1)/.65,0,1)*np.clip(1-np.abs(d[...,2:3]-.3)/.7,0,1)
    c=c+.5*sb*np.array([1,.96,.88])
    rim=np.clip(1-np.abs(d[...,0:1]-.92)/.08,0,1)*np.clip(d[...,1:2]+.2,0,1);c=c+1.6*rim*np.array([1,.9,.7])
    return c
def render():
    cam=np.array([0.8,2.0,4.0]);tgt=np.array([0,-0.3,0])
    f=tgt-cam;f/=np.linalg.norm(f);r=np.cross(f,[0,1,0]);r/=np.linalg.norm(r);u=np.cross(r,f)
    n=W*SS;xs=(np.arange(n)+.5)/n*2-1;ys=1-(np.arange(n)+.5)/n*2
    X,Y=np.meshgrid(xs,ys);D=(f+X[...,None]*r*.4+Y[...,None]*u*.4).reshape(-1,3);D/=np.linalg.norm(D,axis=-1,keepdims=True)
    out=np.zeros((D.shape[0],4),np.float32);gold=np.array([1,.66,.2])
    for s in range(0,D.shape[0],200000):
        d=D[s:s+200000];o=np.tile(cam,(d.shape[0],1));t=np.zeros(d.shape[0]);hit=np.zeros(d.shape[0],bool)
        for _ in range(90):
            sv=sdf(o+d*t[:,None]);hit|=sv<2e-3;t=np.where(hit|(t>9),t,t+sv)
        hit&=t<9;p=o+d*t[:,None];nr=normal(p)
        rf=d-2*np.sum(d*nr,-1,keepdims=True)*nr;fr=(1-np.clip(-np.sum(d*nr,-1,keepdims=True),0,1))**4
        df=np.clip(np.sum(nr*KEY,-1,keepdims=True),0,1);ao=np.clip(sdf(p+nr*.2)/.2,.35,1)[:,None]
        gold0=gold
        hv=KEY-d;hv/=np.linalg.norm(hv,axis=-1,keepdims=True);T=np.cross(nr,[0,1,0]);T/=np.linalg.norm(T,axis=-1,keepdims=True)+1e-9;Bt=np.cross(nr,T)
        nh=np.clip(np.sum(hv*nr,-1),.05,1);an=np.exp(-((np.sum(hv*T,-1)/.55)**2+(np.sum(hv*Bt,-1)/.14)**2)/nh**2)[:,None]*(1-np.clip(np.abs(nr[:,1:2]),0,1)**6)
        gold1=gold0*(.82+.3*np.clip((p[:,1:2]+.8)/1.2,0,1))
        col=gold1*(.05+.45*df)*ao+an*np.array([1,.86,.55])*.22*ao+env(rf)**1.35*gold1*(1+.4*fr)*ao;col=col/(1+col*.35);col=col**.5*np.array([1,.93,.8])
        fl=(~hit)&(d[:,1]<-1e-4);tf=(-0.78-o[:,1])/np.where(d[:,1]<-1e-4,d[:,1],-1);pf=o+d*tf[:,None]
        sh=np.where(fl,np.clip(1-np.hypot(pf[:,0]*.8,pf[:,2])/(1.25 if OUT=="coins" else 0.95),0,1)**3*.55,0)
        out[s:s+200000,:3]=np.where(hit[:,None],col,0);out[s:s+200000,3]=np.where(hit,1,sh)
    img=out.reshape(n,n,4).reshape(W,SS,W,SS,4).mean((1,3))
    return Image.fromarray((np.dstack([np.clip(img[...,:3],0,1),np.clip(img[...,3:],0,1)])*255).astype(np.uint8),'RGBA')
im=render();a=np.array(im)[...,3];ys,xs=np.where(a>200);m=int(W*.04)
im=im.crop((max(xs.min()-m,0),max(ys.min()-m,0),min(xs.max()+m,W),min(ys.max()+2*m,W)))
side=max(im.size);cv=Image.new('RGBA',(side,side),(0,0,0,0));cv.paste(im,((side-im.width)//2,(side-im.height)//2));cv.save(str(OUT_DIR/f'{OUT}.png'),optimize=True)
