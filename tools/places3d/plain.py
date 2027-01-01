# plain.py PACK/area ...: levels without textures for the weakest devices, each triangle has one colour, with its light. "plain" is
# made from the level low and "plainer" from lowest. Triangles whose colour differs much inside are divided first.
import sys,re,os,numpy as np
from multiprocessing import Pool
from PIL import Image
FROM={'low':('plain',1.5),'lowest':('plainer',1.0)}  # the new level, and how many times as many triangles it may have
MOST=21000  # triangles of a part: 65536 corners
S=np.array([1,2,2/3**.5]); B=np.array([[a,b,4-a-b] for a in range(5) for b in range(5-a)],float)/4; B=B*.8+.2/3   # 15 places in a triangle
W=len(B)
def tex(name):
    if name not in pyr:
        i=Image.open(f'{src}/{name}').convert('RGB'); l=[np.asarray(i,float)]
        while l[-1].shape[0]>8: a=l[-1]; l.append((a[::2,::2]+a[1::2,::2]+a[::2,1::2]+a[1::2,1::2])/4)
        pyr[name]=l
    return pyr[name]
def look(name,uv,lev):
    l=tex(name); o=np.zeros(uv.shape[:-1]+(3,)); lev=np.clip(lev,0,len(l)-1)
    for k in np.unique(lev):
        w=lev==k; a=l[k]; h=a.shape[0]; q=np.clip(uv[w]*h-.5,0,h-1.001); i=q.astype(int); f=(q-i)[...,None]; x,y=i[...,0],i[...,1]; fx,fy=f[...,0,:],f[...,1,:]
        x1,y1=np.minimum(x+1,h-1),np.minimum(y+1,h-1)
        o[w]=(a[y,x]*(1-fx)+a[y,x1]*fx)*(1-fy)+(a[y1,x]*(1-fx)+a[y1,x1]*fx)*fy
    return o
def samples(T):
    P,U,L=T; h=tex(name)[0].shape[0]; e=(U[:,1:]-U[:,:1])*h; px=abs(e[:,0,0]*e[:,1,1]-e[:,0,1]*e[:,1,0])/2
    lev=np.floor(.5*np.log2(np.maximum(px/W,1))).astype(int)
    c=look(name,np.einsum('kc,ncd->nkd',B,U),lev)
    if lit: c=np.minimum(c*np.einsum('kc,ncd->nkd',B,L)*2/255,255)
    return c
def area(P): p=P*S; return np.linalg.norm(np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]),axis=1)/2+1e-6
def split(T,want):
    P,U,L=T
    for step in range(9):
        T=(P,U,L); n=len(P)
        if n>=want*.97: break
        a=area(P); c=samples(T)
        err=((c-c.mean(1,keepdims=True))**2).sum(2).mean(1)*a
        p=P*S; e=np.linalg.norm(p-np.roll(p,-1,1),axis=2); long=e.argmax(1); err[e.max(1)<5]=0
        room=int(min(want-n,n*.6)/2.6); pick=np.argsort(-err)[:max(room,1)]; pick=pick[err[pick]>60]
        if not len(pick): break
        _,ids=np.unique(np.round(P.reshape(-1,3)*16).astype(np.int64),axis=0,return_inverse=True); ids=ids.reshape(n,3); m=ids.max()+1
        ek=np.minimum(ids,np.roll(ids,-1,1)).astype(np.int64)*m+np.maximum(ids,np.roll(ids,-1,1)); marked=ek[pick,long[pick]]
        for _ in range(2):
            M=np.isin(ek,marked); ne=M.any(1)&~M[np.arange(n),long]; marked=np.union1d(marked,ek[ne,long[ne]])
        M=np.isin(ek,marked)
        for _ in range(3):
            h=np.nonzero(M.any(1))[0]
            if not len(h): break
            p=P[h]*S; e=np.where(M[h],np.linalg.norm(p-np.roll(p,-1,1),axis=2),-1); k=e.argmax(1); r=np.arange(len(h)); A,Bb,C=k,(k+1)%3,(k+2)%3; new=[]
            for X in (P,U,L):
                x=X[h]; mid=(x[r,A]+x[r,Bb])/2; new.append((np.stack([x[r,A],mid,x[r,C]],1),np.stack([mid,x[r,Bb],x[r,C]],1)))
            z=np.zeros(len(h),bool); m1=np.stack([z,z,M[h][r,C]],1); m2=np.stack([z,M[h][r,Bb],z],1)
            keep=np.ones(len(P),bool); keep[h]=False
            P,U,L=[np.concatenate([X[keep],a,b]) for X,(a,b) in zip((P,U,L),new)]; M=np.concatenate([M[keep],m1,m2])
    return P,U,L
def made(d):
    global src,name,lit,pyr
    src=d; pyr={}; stat={}; text=open(d+'/area.lua',encoding='utf8').read()
    text=re.sub(r'^  (plain|plainer) = \{\n.*?^  \},\n','',text,flags=re.M|re.S)
    for level,(new,more) in FROM.items():
        block=re.search(r'^  %s = \{\n(.*?)^  \},\n'%level,text,flags=re.M|re.S)
        if not block: continue
        rows=[]; s=stat[new]=[0,0]; pyr.clear()
        for line in block[1].splitlines():
            line=re.sub(r', (pieces = \{[^}]*\}|compressed = "[^"]*")','',line); f=re.search(r'file = "([^"]+)',line)[1]; name=re.search(r'texture = "([^"]+)',line)[1]
            n=int(re.search(r'vertices = (\d+)',line)[1]); lit='lit = true' in line; to=f.replace(level+'_',new+'_',1); assert to!=f,f
            b=open(f'{src}/{f}','rb').read(); v=np.frombuffer(b[:n*20],np.uint8).reshape(n,20); t=np.frombuffer(b[n*20:],'<u2').reshape(-1,3)
            P=v[:,:12].copy().view('<f4').astype(float)[t]; U=v[:,12:16].copy().view('<u2').astype(float)[t]/65535; L=v[:,16:19].astype(float)[t]
            q=P*S; ok=np.linalg.norm(np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]),axis=1)>1e-4; P,U,L=P[ok],U[ok],L[ok]
            T=split((P,U,L),min(len(P)*more,max(MOST,len(P)))); P,U,L=T; C=np.repeat(samples(T).mean(1)[:,None],3,1)
            C=np.round(np.clip(C,0,255)/2).astype(np.uint8)  # half of it, see LIT in src/ui/landview.lua
            k=np.concatenate([P.reshape(-1,3).astype('<f4').copy().view(np.uint8).reshape(-1,12),np.zeros((len(P)*3,4),np.uint8),C.reshape(-1,3),np.zeros((len(P)*3,1),np.uint8)],1)
            u,i=np.unique(k,axis=0,return_inverse=True); assert len(u)<65536,(f,len(u)); open(f'{src}/{to}','wb').write(u.tobytes()+i.astype('<u2').tobytes())
            line=line.replace(f'"{f}"',f'"{to}"').replace(f'"{name}"','"white.png", plain = true'); line=re.sub(r'vertices = \d+','vertices = %d'%len(u),line); rows.append(re.sub(r'corners = \d+','corners = %d'%(3*len(P)),line)+'\n')
            s[0]+=len(P); s[1]+=len(u)*20+len(P)*6
        text=text.replace(block[0],block[0]+f'  {new} = {{\n'+''.join(rows)+'  },\n')
    open(d+'/area.lua','w',encoding='utf8',newline='\n').write(text); Image.new('RGB',(4,4),(255,255,255)).save(d+'/white.png')
    return os.path.basename(d)+': '+', '.join(f'{k} {a} triangles, {b/2**20:.1f} MB' for k,(a,b) in stat.items())
if __name__=='__main__':
    with Pool(4) as p:
        for line in p.imap_unordered(made,[d.rstrip('/') for d in sys.argv[1:]]): print(line,flush=True)
