"""Local SDF raymarch of a stacked gold ingot pair -> assets/3d/ingots.png (RGBA, cropped square).
Original scene, numpy + Pillow only, no external assets. Run from anywhere: python3 tools/render_ingots.py [size]"""
import numpy as np, sys
from pathlib import Path
OUT_DIR=Path(__file__).resolve().parent.parent/'assets'/'3d'  # repo-relative output folder
from PIL import Image
W=H=int(sys.argv[1]) if len(sys.argv)>1 else 512
SS=2
def rbox(p,c,b,r):
    q=np.abs(p-c)-b+r
    return np.linalg.norm(np.maximum(q,0),axis=-1)+np.minimum(np.max(q,axis=-1),0)-r
def ingot(p,c,w,h,d,taper):
    # taper: narrower at top
    q=p-c
    k=1.0-taper*np.clip((q[...,1]+h)/(2*h),0,1)
    q2=q.copy(); q2[...,0]=q[...,0]/k
    return rbox(q2,np.zeros(3),np.array([w,h,d]),0.07)*0.9
def scene(p):
    a=ingot(p,np.array([-0.05,-0.55,0.0]),1.15,0.30,0.6,0.22)
    b=ingot(p,np.array([0.12,-0.02,0.05]),0.85,0.26,0.5,0.22)
    return np.minimum(a,b), np.where(a<b,0,1)
def sdf(p): return scene(p)[0]
def normal(p):
    e=1e-3
    n=np.stack([sdf(p+np.array([e,0,0]))-sdf(p-np.array([e,0,0])),
                sdf(p+np.array([0,e,0]))-sdf(p-np.array([0,e,0])),
                sdf(p+np.array([0,0,e]))-sdf(p-np.array([0,0,e]))],-1)
    return n/np.linalg.norm(n,axis=-1,keepdims=True)
def env(d):
    y=d[...,1:2]
    sky=np.array([1.0,0.93,0.78]); gr=np.array([0.02,0.012,0.006])
    t=np.clip(y*0.5+0.5,0,1)
    c=gr*(1-t)+sky*t**1.5*0.9
    # softbox lights
    for dirv,s,i in [((-0.5,0.8,0.6),0.18,3.5),((0.8,0.3,0.5),0.12,2.0)]:
        dv=np.array(dirv);dv/=np.linalg.norm(dv)
        c=c+i*np.clip((np.sum(d*dv,-1,keepdims=True)-(1-s))/s,0,1)**2*np.array([1,0.95,0.85])
    sb=np.clip((d[...,1:2]-.55)/.2,0,1)*np.clip(1-np.abs(d[...,0:1]+.1)/.65,0,1)*np.clip(1-np.abs(d[...,2:3]-.3)/.7,0,1)
    c=c+.5*sb*np.array([1,.96,.88])
    rim=np.clip(1-np.abs(d[...,0:1]-.92)/.08,0,1)*np.clip(d[...,1:2]+.2,0,1);c=c+1.6*rim*np.array([1,.9,.7])
    return c
def march(o,d):
    t=np.zeros(o.shape[0]);hit=np.zeros(o.shape[0],bool)
    for _ in range(90):
        p=o+d*t[:,None];s=sdf(p)
        hit|=s<2e-3
        t=np.where(hit|(t>8),t,t+s)
    return t,hit&(t<8)
def render():
    cam=np.array([1.6,0.9,4.2]);tgt=np.array([0,-0.25,0])
    f=tgt-cam;f/=np.linalg.norm(f);r=np.cross(f,[0,1,0]);r/=np.linalg.norm(r);u=np.cross(r,f)
    n=W*SS
    xs=(np.arange(n)+0.5)/n*2-1;ys=1-(np.arange(n)+0.5)/n*2
    X,Y=np.meshgrid(xs,ys);fov=0.40
    D=f+X[...,None]*r*fov+Y[...,None]*u*fov
    D=D.reshape(-1,3);D/=np.linalg.norm(D,axis=-1,keepdims=True)
    out=np.zeros((D.shape[0],4),np.float32)
    gold=np.array([1.0,0.66,0.20])
    key=np.array([-0.5,0.8,0.6]);key/=np.linalg.norm(key)
    for s in range(0,D.shape[0],200000):
        d=D[s:s+200000];o=np.tile(cam,(d.shape[0],1))
        t,hit=march(o,d)
        p=o+d*t[:,None];nrm=normal(p)
        refl=d-2*np.sum(d*nrm,-1,keepdims=True)*nrm
        fres=(1-np.clip(-np.sum(d*nrm,-1,keepdims=True),0,1))**4
        spec=env(refl)
        diff=np.clip(np.sum(nrm*key,-1,keepdims=True),0,1)
        # soft AO toward floor/other ingot
        ao=np.clip(sdf(p+nrm*0.25)/0.25,0.35,1)[:,None]
        gold0=gold
        hv=key-d;hv/=np.linalg.norm(hv,axis=-1,keepdims=True);T=np.cross(nrm,[0,1,0]);T/=np.linalg.norm(T,axis=-1,keepdims=True)+1e-9;Bt=np.cross(nrm,T)
        nh=np.clip(np.sum(hv*nrm,-1),.05,1);an=np.exp(-((np.sum(hv*T,-1)/.55)**2+(np.sum(hv*Bt,-1)/.14)**2)/nh**2)[:,None]*(1-np.clip(np.abs(nrm[:,1:2]),0,1)**6)
        gold1=gold0*(.82+.3*np.clip((p[:,1:2]+.8)/1.2,0,1))
        col=gold1*(0.05+0.45*diff)*ao+an*np.array([1,.86,.55])*.22*ao+spec**1.35*gold1*(1.0+0.4*fres)*ao
        col=col/(1+col*0.35)
        col=col**(1/2.0)*np.array([1.0,0.93,0.80])
        a=hit.astype(np.float32)
        # floor contact shadow (alpha, black) for pixels that miss
        fl=(~hit)&(d[:,1]<-1e-4)
        tf=(-0.85-o[:,1])/np.where(d[:,1]<-1e-4,d[:,1],-1)
        pf=o+d*tf[:,None]
        dist=np.sqrt(np.maximum(pf[:,0]+0.0,-9)**2*0.55+pf[:,2]**2*0.9)
        sh=np.clip(1-dist/1.25,0,1)**3*0.55
        sh=np.where(fl&(tf<30),sh,0)
        # reflection of ingot on floor, faded
        out[s:s+200000,:3]=np.where(hit[:,None],col,0)
        out[s:s+200000,3]=np.where(hit,1,sh)
    img=out.reshape(n,n,4)
    img=img.reshape(W,SS,W,SS,4).mean((1,3))
    rgb=np.clip(img[...,:3],0,1)
    return Image.fromarray((np.dstack([rgb,np.clip(img[...,3:],0,1)])*255).astype(np.uint8),'RGBA')
im=render()
a=np.array(im)[...,3]
ys,xs=np.where(a>200);m=int(W*0.04)
box=(max(xs.min()-m,0),max(ys.min()-m,0),min(xs.max()+m,W),min(ys.max()+m*2,H))
im=im.crop(box)
side=max(im.size);cv=Image.new('RGBA',(side,side),(0,0,0,0))
cv.paste(im,((side-im.width)//2,(side-im.height)//2));cv.save(str(OUT_DIR/'ingots.png'),optimize=True)
