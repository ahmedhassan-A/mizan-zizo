"""Local SDF raymarch of small 3D icon objects (bar24, bar18, silver, pound, dollar, lock, bell)
-> assets/3d/<name>.png (RGBA, cropped square, default render size 192). numpy + Pillow only; original scenes,
no external assets. Run from anywhere: python3 tools/render_assets.py [size] [name...]"""
import numpy as np, sys
from pathlib import Path
OUT_DIR=Path(__file__).resolve().parent.parent/'assets'/'3d'  # repo-relative output folder
from PIL import Image
S=int(sys.argv[1]) if len(sys.argv)>1 and sys.argv[1].isdigit() else 192
NAMES=[a for a in sys.argv[1:] if not a.isdigit()]
SS=3
def rbox(p,b,r):
    q=np.abs(p)-b+r
    return np.linalg.norm(np.maximum(q,0),axis=-1)+np.minimum(np.max(q,axis=-1),0)-r
def cyl(p,r,h,rr):
    d0=np.hypot(p[...,0],p[...,2])-r+rr;d1=np.abs(p[...,1])-h+rr
    return np.minimum(np.maximum(d0,d1),0)+np.hypot(np.maximum(d0,0),np.maximum(d1,0))-rr
def bar(p,w,h,d,taper=.22):
    k=1-taper*np.clip((p[...,1]+h)/(2*h),0,1);q=p.copy();q[...,0]/=k
    return rbox(q,np.array([w,h,d]),.07)*.9
def coin(p,r=.8,h=.12):
    d=cyl(p,r,h,.04);rad=np.hypot(p[...,0],p[...,2])
    return d+.014*np.exp(-((rad-r*.68)/.05)**2)*(p[...,1]>0)
def torus(p,R,r):
    q=np.stack([np.hypot(p[...,0],p[...,1])-R,p[...,2]],-1);return np.linalg.norm(q,axis=-1)-r
def lock(p):
    body=rbox(p-np.array([0,-.35,0]),np.array([.62,.46,.32]),.12)
    sh=torus(p-np.array([0,.28,0]),.36,.1);sh=np.where(p[...,1]>.28,sh,9.0)
    sh=np.minimum(sh,cyl(np.stack([p[...,0]-.36,p[...,1]-.1,p[...,2]],-1),.1,.2,.02))
    sh=np.minimum(sh,cyl(np.stack([p[...,0]+.36,p[...,1]-.1,p[...,2]],-1),.1,.2,.02))
    return np.minimum(body,sh)*.9
def bell(p):
    y=p[...,1]
    prof=np.hypot(p[...,0],p[...,2])-np.where(y<-.55,.82,np.maximum(.82*np.sqrt(np.clip(1-np.clip((y+.55)/1.25,0,None)**1.6,0,1)),.18))
    d=np.maximum(prof,np.maximum(y-.6,-.7-y))*.7
    ball=np.linalg.norm(p-np.array([0,-.82,0]),axis=-1)-.17
    top=np.linalg.norm(p-np.array([0,.68,0]),axis=-1)-.12
    return np.minimum(np.minimum(d,ball),top)
def gear(p):
    th=np.arctan2(p[...,2],p[...,0]);r=np.hypot(p[...,0],p[...,2])
    tooth=np.clip(np.sin(8*th)*1.6,-1,1)*.5+.5
    rr=.66+.2*tooth*np.clip((r-.3)*4,0,1)
    d=np.maximum(r-rr,np.abs(p[...,1])-.18)*.45
    d=np.maximum(d,-(r-.26))
    return d-.03
def target(p):
    d=coin(p,.9,.14);r=np.hypot(p[...,0],p[...,2])
    for rad in (.28,.58):
        d=d-.05*np.exp(-((r-rad)/.07)**2)*(p[...,1]>0)
    return d-.0
def crescent(p):
    a=cyl(p,.85,.16,.05);b=cyl(p-np.array([.42,0,.1]),.68,.4,.05)
    return np.maximum(a,-b)
def scale(p):
    post=cyl(p-np.array([0,-.2,0]),.07,.75,.02)
    beam=rbox(p-np.array([0,.55,0]),np.array([.95,.06,.06]),.03)
    pans=np.minimum(cyl(p-np.array([-.82,-.1,0]),.34,.04,.02),cyl(p-np.array([.82,-.1,0]),.34,.04,.02))
    base=cyl(p-np.array([0,-.95,0]),.36,.06,.03)
    for sx in(-.82,.82):
        pans=np.minimum(pans,cyl(p-np.array([sx,.22,0]),.025,.34,.01))
        pans=np.minimum(pans,cyl(p-np.array([sx,-.02,0]),.34,.07,.03))
    return np.minimum(np.minimum(post,beam),np.minimum(pans,base))*.9
SCENES={
 'bar24':(lambda p:bar(p-np.array([0,-.1,0]),.95,.34,.55),'gold'),
 'bar18':(lambda p:bar(p-np.array([0,-.1,0]),.95,.34,.55),'rose'),
 'silver':(lambda p:bar(p-np.array([0,-.1,0]),.95,.34,.55),'silver'),
 'pound':(lambda p:coin(p-np.array([0,-.1,0]),.9,.14),'gold'),
 'dollar':(lambda p:coin(p-np.array([0,-.1,0]),.9,.12),'green'),
 'lock':(lock,'gold'),
 'bell':(bell,'gold'),
 'gear':(gear,'gold'),
 'target':(lambda p:target(p-np.array([0,-.1,0])),'gold'),
 'crescent':(lambda p:crescent(p-np.array([0,-.1,0])),'gold'),
 'scale':(scale,'gold'),
}
MAT={'gold':np.array([1,.66,.2]),'rose':np.array([.95,.58,.42]),'silver':np.array([.82,.85,.9]),'green':np.array([.45,.8,.55])}
KEY=np.array([-.5,.8,.6]);KEY/=np.linalg.norm(KEY)
def env(d):
    t=np.clip(d[...,1:2]*.5+.5,0,1);c=np.array([.02,.012,.006])*(1-t)+np.array([1,.93,.78])*t**1.5*.9
    for dv,s,i in [(KEY,.18,3.5),(np.array([.8,.3,.5])/.99,.12,2.)]:
        c=c+i*np.clip((np.sum(d*dv,-1,keepdims=True)-(1-s))/s,0,1)**2*np.array([1,.95,.85])
    sb=np.clip((d[...,1:2]-.55)/.2,0,1)*np.clip(1-np.abs(d[...,0:1]+.1)/.65,0,1)*np.clip(1-np.abs(d[...,2:3]-.3)/.7,0,1)
    c=c+.5*sb*np.array([1,.96,.88])
    rim=np.clip(1-np.abs(d[...,0:1]-.92)/.08,0,1)*np.clip(d[...,1:2]+.2,0,1);c=c+1.6*rim*np.array([1,.9,.7])
    return c
def render(f,mat,tilt):
    cam=np.array([0.9,tilt,4.2]);tgt=np.array([0,-.1,0])
    fw=tgt-cam;fw/=np.linalg.norm(fw);r=np.cross(fw,[0,1,0]);r/=np.linalg.norm(r);u=np.cross(r,fw)
    n=S*SS;xs=(np.arange(n)+.5)/n*2-1;ys=1-(np.arange(n)+.5)/n*2
    X,Y=np.meshgrid(xs,ys);D=(fw+X[...,None]*r*.38+Y[...,None]*u*.38).reshape(-1,3);D/=np.linalg.norm(D,axis=-1,keepdims=True)
    o=np.tile(cam,(D.shape[0],1));t=np.zeros(D.shape[0]);hit=np.zeros(D.shape[0],bool)
    for _ in range(80):
        s=f(o+D*t[:,None]);hit|=s<2e-3;t=np.where(hit|(t>9),t,t+s)
    hit&=t<9;p=o+D*t[:,None];e=1e-3
    g=[f(p+np.eye(3)[i]*e)-f(p-np.eye(3)[i]*e) for i in range(3)];nr=np.stack(g,-1);nr/=np.linalg.norm(nr,axis=-1,keepdims=True)+1e-9
    rf=D-2*np.sum(D*nr,-1,keepdims=True)*nr;fr=(1-np.clip(-np.sum(D*nr,-1,keepdims=True),0,1))**4
    df=np.clip(np.sum(nr*KEY,-1,keepdims=True),0,1);ao=np.clip(f(p+nr*.2)/.2,.35,1)[:,None]
    m=MAT[mat];hv=KEY-D;hv/=np.linalg.norm(hv,axis=-1,keepdims=True);T=np.cross(nr,[0,1,0]);T/=np.linalg.norm(T,axis=-1,keepdims=True)+1e-9;B=np.cross(nr,T)
    nh=np.clip(np.sum(hv*nr,-1),.05,1);an=np.exp(-((np.sum(hv*T,-1)/.55)**2+(np.sum(hv*B,-1)/.14)**2)/nh**2)[:,None]*(1-np.clip(np.abs(nr[:,1:2]),0,1)**6)
    grad=(.82+.3*np.clip((p[:,1:2]+.5)/1.0,0,1))
    col0=m*grad*(.05+.45*df)*ao+an*(np.array([1,.86,.55]) if mat!='silver' else 1.)*.22*ao;m=m*grad;col=col0+m*(.05+.45*df)*ao+env(rf)**1.35*m*(1+.4*fr)*ao;col=col/(1+col*.35);col=col**.5*np.array([1,.93,.8]) if mat!='silver' else col**.5
    a=np.where(hit,1.,0.)[:,None]
    img=np.concatenate([np.where(hit[:,None],col,0),a],-1).reshape(S,SS,S,SS,4).mean((1,3))
    rgb=np.clip(img[...,:3]/np.maximum(img[...,3:],1e-3),0,1)
    return Image.fromarray((np.dstack([rgb,img[...,3:]])*255).astype(np.uint8),'RGBA')
for name,(f,mat) in SCENES.items():
    if NAMES and name not in NAMES: continue
    im=render(f,mat,1.6);a=np.array(im)[...,3];ys,xs=np.where(a>128);m=int(S*.03)
    im=im.crop((max(xs.min()-m,0),max(ys.min()-m,0),min(xs.max()+m,S),min(ys.max()+m,S)))
    side=max(im.size);cv=Image.new('RGBA',(side,side),(0,0,0,0));cv.paste(im,((side-im.width)//2,(side-im.height)//2))
    cv.save(str(OUT_DIR/f'{name}.png'),optimize=True);print(name,cv.size)
